#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <libgen.h>
#include <limits.h>
#include <os/proc.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include <mach/mach.h>
#include <mach/task.h>
#include <mach/thread_status.h>
#include <mach/exception_types.h>

#include "renderer_info.h"
#include "utils.h"
#include "ctxbridges/vk_preflight.h"

#import "ios_uikit_bridge.h"
#import "JavaLauncher.h"
#import "LauncherPreferences.h"
#import "LWJGLVersions.h"
#import "MinecraftOptionUtils.h"
#import "MobileGLConfig.h"
#import "MoltenVKConfig.h"
#import "KosmicKrispConfig.h"
#import "PLLogOutputView.h"
#import "PLProfiles.h"
#import "RendererCrashTracker.h"
#import "ZinkConfig.h"

#define fm NSFileManager.defaultManager

extern char **environ;

BOOL validateVirtualMemorySpace(size_t size) {
    size <<= 20; // convert to MB
    void *map = mmap(0, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    // check if process successfully maps and unmaps a contiguous range
    if(map == MAP_FAILED || munmap(map, size) != 0)
        return NO;
    return YES;
}


void init_loadDefaultEnv() {
    /* Define default env */

    // Silent Caciocavallo NPE error in locating Android-only lib
    setenv("LD_LIBRARY_PATH", "", 1);

    // Ignore mipmap for performance(?) seems does not affect iOS
    //setenv("LIBGL_MIPMAP", "3", 1);

    // Disable overloaded functions hack for Minecraft 1.17+
    setenv("LIBGL_NOINTOVLHACK", "1", 1);

    // Fix white color on banner and sheep, since GL4ES 1.1.5
    setenv("LIBGL_NORMALIZE", "1", 1);

    // Override OpenGL version to 4.1 for Zink
    setenv("MESA_GL_VERSION_OVERRIDE", "4.1", 1);

    // MoltenVK 1.4.3 performance defaults for Apple GPUs.
    // Use setenv(..., 0) so per-profile/user Java environment overrides win.
    setenv("MVK_CONFIG_FAST_MATH_ENABLED", "2", 0);
    setenv("MVK_CONFIG_SYNCHRONOUS_QUEUE_SUBMITS", "0", 0);
    setenv("MVK_CONFIG_PREFILL_METAL_COMMAND_BUFFERS", "0", 0);
    setenv("MVK_CONFIG_USE_COMMAND_POOLING", "1", 0);
    setenv("MVK_CONFIG_USE_MTLHEAP", "1", 0);
    setenv("MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS", "1", 0);
    setenv("MVK_CONFIG_VK_SEMAPHORE_SUPPORT_STYLE", "1", 0);
    setenv("MVK_CONFIG_RESUME_LOST_DEVICE", "1", 0);
    // errors only, the default info level dumps ~160 lines of extensions on every instance (the verbose graphics pref below raises it)
    setenv("MVK_CONFIG_LOG_LEVEL", "1", 0);

    // Runs JVM in a separate thread
    setenv("HACK_IGNORE_START_ON_FIRST_THREAD", "1", 1);
}

void init_loadCustomEnv() {
    NSString *envvars = getPrefObject(@"java.env_variables");
    if (envvars == nil) return;
    NSLog(@"[JavaLauncher] Reading custom environment variables");
    for (NSString *line in [envvars componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
        if (![line containsString:@"="]) {
            NSLog(@"[JavaLauncher] Warning: skipped empty value custom env variable: %@", line);
            continue;
        }
        NSRange range = [line rangeOfString:@"="];
        NSString *key = [line substringToIndex:range.location];
        NSString *value = [line substringFromIndex:range.location+range.length];
        setenv(key.UTF8String, value.UTF8String, 1);
        NSLog(@"[JavaLauncher] Added custom env variable: %@", line);
    }
}

static BOOL AMAppendJVMArg(const char ***argv, int *argc, size_t *capacity, const char *argument) {
    if (!argv || !argc || !capacity || !argument || *argc < -1 || *argc == INT_MAX) return NO;

    size_t requiredCapacity = (size_t)*argc + 2;
    if (requiredCapacity > *capacity) {
        size_t newCapacity = *capacity;
        if (newCapacity == 0) newCapacity = 128;
        while (newCapacity < requiredCapacity) {
            if (newCapacity > SIZE_MAX / 2) {
                newCapacity = requiredCapacity;
                break;
            }
            newCapacity *= 2;
        }
        if (newCapacity > SIZE_MAX / sizeof(const char *)) return NO;

        const char **newArgv = realloc((void *)*argv, newCapacity * sizeof(const char *));
        if (!newArgv) return NO;
        *argv = newArgv;
        *capacity = newCapacity;
    }

    (*argv)[++(*argc)] = argument;
    (*argv)[*argc + 1] = NULL;
    return YES;
}

BOOL init_loadCustomJvmFlags(int* argc, const char*** argv, size_t *capacity) {
    NSString *jvmargs = [PLProfiles resolveKeyForCurrentProfile:@"javaArgs"];
    if (jvmargs == nil) return YES;
    // Make the separator happy
    jvmargs = [jvmargs stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    jvmargs = [@" " stringByAppendingString:jvmargs];

    NSLog(@"[JavaLauncher] Reading custom JVM flags");
    NSArray *argsToPurge = @[@"Xms", @"Xmx", @"d32", @"d64"];
    for (NSString *arg in [jvmargs componentsSeparatedByString:@" -"]) {
        NSString *jvmarg = [arg stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (jvmarg.length == 0) continue;
        BOOL ignore = NO;
        for (NSString *argToPurge in argsToPurge) {
            if ([jvmarg hasPrefix:argToPurge]) {
                NSLog(@"[JavaLauncher] Ignored JVM flag: -%@", jvmarg);
                ignore = YES;
                break;
            }
        }
        if (ignore) continue;

        const char *flag = [@"-" stringByAppendingString:jvmarg].UTF8String;
        if (!AMAppendJVMArg(argv, argc, capacity, flag)) return NO;

        NSLog(@"[JavaLauncher] Added custom JVM flag: %s", (*argv)[*argc]);
    }
    return YES;
}

static BOOL versionNeedsLegacyOpenGL(NSString *versionId) {
    if (![versionId isKindOfClass:NSString.class]) return NO;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"(?<![\\d.])(\\d+)\\.(\\d+)(?:\\.(\\d+))?" options:0 error:nil];
    __block BOOL legacy = NO;
    [re enumerateMatchesInString:versionId options:0 range:NSMakeRange(0, versionId.length)
                      usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
        NSInteger major = [[versionId substringWithRange:[match rangeAtIndex:1]] integerValue];
        NSInteger minor = [[versionId substringWithRange:[match rangeAtIndex:2]] integerValue];
        if (major == 1 && minor <= 12) {
            legacy = YES;
            *stop = YES;
        }
    }];
    return legacy;
}

static BOOL versionIsMinecraft261OrNewer(NSString *versionId) {
    if (![versionId isKindOfClass:NSString.class]) return NO;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"(?<![\\d.])(\\d{2})\\.(\\d+)" options:0 error:nil];
    __block BOOL found = NO;
    [re enumerateMatchesInString:versionId options:0 range:NSMakeRange(0, versionId.length)
                      usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags f, BOOL *stop) {
        int major = [versionId substringWithRange:[m rangeAtIndex:1]].intValue;
        int minor = [versionId substringWithRange:[m rangeAtIndex:2]].intValue;
        if (major > 26 || (major == 26 && minor >= 1)) {
            found = YES;
            *stop = YES;
        }
    }];
    return found;
}

static BOOL versionHasVulkanBackend(NSString *versionId) {
    if (![versionId isKindOfClass:NSString.class]) return NO;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"(?<![\\d.])(\\d{2})\\.(\\d+)" options:0 error:nil];
    __block BOOL found = NO;
    [re enumerateMatchesInString:versionId options:0 range:NSMakeRange(0, versionId.length)
                      usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags f, BOOL *stop) {
        int major = [versionId substringWithRange:[m rangeAtIndex:1]].intValue;
        int minor = [versionId substringWithRange:[m rangeAtIndex:2]].intValue;
        if (major > 26 || (major == 26 && minor >= 2)) {
            found = YES;
            *stop = YES;
        }
    }];
    return found;
}

int launchJVM(NSString *username, id launchTarget, int width, int height, int minVersion) {
    NSLog(@"[JavaLauncher] Beginning JVM launch");
    [RendererCrashTracker recordCheckpoint:@"launchJVM entered"];
    [RendererCrashTracker recordMemorySnapshot];

    init_loadDefaultEnv();
    init_loadCustomEnv();

    DeviceGetJITFlags(YES); // refresh JIT flags right after loading env
    BOOL requiresTXMWorkaround = DeviceHasJITFlags(JIT_FLAG_FORCE_MIRRORED | JIT_FLAG_HAS_TXM);
    BOOL jit26AlwaysAttached = requiresTXMWorkaround ? YES : getPrefBool(@"debug.debug_always_attached_jit");
    if (requiresTXMWorkaround) {
        NSLog(@"[JIT] Keeping the Universal JIT session attached on TXM devices so the dyld library-validation hook can load external Java runtimes.");
    }
    if (requiresTXMWorkaround) {
        static void *result;
        if(!result) result = JIT26CreateRegionLegacy(getpagesize());
        if ((uint32_t)(uintptr_t)result != 0x690000E0) {
            munmap(result, getpagesize());
            // we can't continue since legacy script only allows calling breakpoint once
            NSString *inBundleScriptPath = [NSBundle.mainBundle pathForResource:@"UniversalJIT26" ofType:@"js"];
            NSString *lcAppInfoPath = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"LCAppInfo.plist"];
            NSMutableDictionary *lcAppInfo = [NSMutableDictionary dictionaryWithContentsOfFile:lcAppInfoPath];
            if(lcAppInfo) {
                // if this is inside LiveContainer, we assign script ourselves and prompt user to restart Amethyst
                lcAppInfo[@"jitLaunchScriptJs"] = [[NSData dataWithContentsOfFile:inBundleScriptPath] base64EncodedStringWithOptions:0];
                if([lcAppInfo writeToFile:lcAppInfoPath atomically:YES]) {
                    showDialog(localize(@"Error", nil), @"Amethyst was launched with a legacy script. We have updated the script to Universal, please restart LiveContainer to continue.");
                    [PLLogOutputView handleExitCode:1];
                    return 1;
                }
            }
            [NSFileManager.defaultManager copyItemAtPath:inBundleScriptPath toPath:[NSString stringWithFormat:@"%s/UniversalJIT26.js", getenv("AME_HOME")] error:nil];
            showDialog(localize(@"Error", nil), @"Support for legacy script has been removed. Please switch to Universal JIT script. To import it, long-press on Amethyst when enabling JIT in StikDebug and tap \"Assign Script\", then go to Amethyst's Documents directory and pick it. (on sideloaded StikDebug, the builtin script is named Amethyst-MeloNX.js)");
            [PLLogOutputView handleExitCode:1];
            return 1;
        }
        JIT26SendJITScript([NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"UniversalJIT26Extension" ofType:@"js"] encoding:NSUTF8StringEncoding error:nil]);
        JIT26SetDetachAfterFirstBr(!jit26AlwaysAttached);
        // make sure we don't get stuck in EXC_BAD_ACCESS
        task_set_exception_ports(mach_task_self(), EXC_MASK_BAD_ACCESS, 0, EXCEPTION_DEFAULT, MACHINE_THREAD_STATE);
    }
    if (!requiresTXMWorkaround || jit26AlwaysAttached) {
        if (jit26AlwaysAttached) {
            // Only allow StikDebug to catch our breakpoints to prevent any stutters
            task_set_exception_ports(mach_task_self(), EXC_MASK_ALL & ~EXC_MASK_BREAKPOINT, 0,
                EXCEPTION_DEFAULT, THREAD_STATE_NONE);
        }
        // Activate Library Validation bypass for external runtime and dylibs (JNA, etc)
        init_bypassDyldLibValidation();
    } else {
        NSLog(@"[DyldLVBypass] Hook disabled! Loading unsigned dylib will cause code signature error.");
    }

    BOOL launchJar = NO;
    NSString *gameDir;
    NSString *rendererName = @"unknown";
    NSString *defaultJRETag;
    AMLWJGLVersion *lwjgl = nil;
    BOOL vulkanUnavailable = NO;
    BOOL gameHasVulkanBackend = NO;
    BOOL lwjglVersionMismatch = NO;
    NSCAssert(launchTarget, @"Unexpected nil launchTarget");
    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        BOOL legacyMinecraftVersion = versionNeedsLegacyOpenGL(launchTarget[@"id"]) ||
            versionNeedsLegacyOpenGL(launchTarget[@"inheritsFrom"]);
        if (legacyMinecraftVersion) {
            minVersion = 8;
            NSLog(@"[MISG RENDERER] Using the Java 8 runtime for legacy Minecraft compatibility");
        } else {
            int preferredJavaVersion = [PLProfiles resolveKeyForCurrentProfile:@"javaVersion"].intValue;
            if (preferredJavaVersion > 0) {
                if (minVersion > preferredJavaVersion) {
                    NSLog(@"[JavaLauncher] Profile's preferred Java version (%d) does not meet the minimum version (%d), dropping request", preferredJavaVersion, minVersion);
                } else {
                    NSDebugLog(@"[PLProfiles] Applying javaVersion");
                    minVersion = preferredJavaVersion;
                }
            }
        }
        if (minVersion <= 8) {
            defaultJRETag = @"1_16_5_older";
        } else if (versionIsMinecraft261OrNewer(launchTarget[@"id"]) ||
                   versionIsMinecraft261OrNewer(launchTarget[@"inheritsFrom"])) {
            defaultJRETag = @"26_1_newer";
        } else {
            defaultJRETag = @"1_17_newer";
        }


        AMLWJGLSelection *lwjglPick = [AMLWJGLVersions selectForRequiredVersion:launchTarget[@"lwjglVersion"]
                                                                       versionId:launchTarget[@"id"]];
        lwjgl = lwjglPick.version;
        if (lwjglPick.warning) {
            lwjglVersionMismatch = YES;
            NSLog(@"[LWJGL] %@", lwjglPick.warning);
        }

        // Setup AME_RENDERER
        NSString *renderer = @"misg-rendered";
        gameHasVulkanBackend = versionHasVulkanBackend(launchTarget[@"id"]) || versionHasVulkanBackend(launchTarget[@"inheritsFrom"]);
        if (![renderer isKindOfClass:NSString.class]) {
            NSLog(@"[JavaLauncher] Invalid renderer preference; using a supported default");
            renderer = @"auto";
        }
        if ([renderer isEqualToString:@"misg-rendered"]) {
            NSString *versionForRenderer = launchTarget[@"id"] ?: launchTarget[@"inheritsFrom"] ?: @"unknown version";
            BOOL needsLegacyGL = versionNeedsLegacyOpenGL(versionForRenderer) ||
                versionNeedsLegacyOpenGL(launchTarget[@"inheritsFrom"]);
            NSString *selectedBackend = gameHasVulkanBackend ? @RENDERER_NAME_MOLTENVK :
                (needsLegacyGL ? @RENDERER_NAME_GL4ES : @RENDERER_NAME_VK_ZINK);
            NSLog(@"[MISG RENDERER] Selected backend: %@ for %@%@", selectedBackend, versionForRenderer,
                  needsLegacyGL ? @" (legacy OpenGL compatibility)" : @"");
            renderer = selectedBackend;
        }
        if (ame_renderer_from_name(renderer.UTF8String) == AME_RENDERER_UNKNOWN) {
            NSLog(@"[JavaLauncher] Unknown renderer preference %@; using a supported default", renderer);
            renderer = gameHasVulkanBackend ? @RENDERER_NAME_MOLTENVK : @"auto";
        }
        if (gameHasVulkanBackend && ame_renderer_from_name(renderer.UTF8String) == AME_RENDERER_AUTO) {
            renderer = @RENDERER_NAME_MOLTENVK;
        }
        NSLog(@"[JavaLauncher] RENDERER is set to %@\n", renderer);
        [RendererCrashTracker recordCheckpoint:[NSString stringWithFormat:@"renderer selected: %@", renderer]];
        setenv("AME_RENDERER", renderer.UTF8String, 1);

        // Apply Zink-specific environment variables if Zink renderer is selected
        if ([renderer hasPrefix:@"libOSMesa"]) {
            [ZinkConfig applyZinkEnvironmentFromPreferences];
            NSString *configSummary = [ZinkConfig activeConfigSummary];
            NSLog(@"[ZinkConfig] ========== Zink Renderer Active (Mesa 25) ==========");
            NSLog(@"[ZinkConfig] %@", configSummary);
            setenv("ZINK_ACTIVE_CONFIG", configSummary.UTF8String, 1);
        }

       
        if (isMobileGLRenderer(renderer.UTF8String)) {
            [MobileGLConfig applyEnvironmentFromPreferences];
            NSLog(@"[MobileGLConfig] %@", [MobileGLConfig activeConfigSummary]);
        } else {
            unsetenv("MOBILEGL_BACKEND_TYPE");
            unsetenv("MOBILEGL_LOG_FILE_PATH");
        }

        ame_renderer_t vulkanKind = ame_renderer_from_name(renderer.UTF8String);
        if (ame_renderer_is_vulkan_native(vulkanKind)) {
            // env first, the driver reads its config once when it is loaded
            const char *vulkanFile = ame_vulkan_library_file(vulkanKind);
            NSString *vulkanPath = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:
                                    [@"Frameworks/" stringByAppendingString:[NSString stringWithUTF8String:vulkanFile]]];
            if (vulkanKind == AME_RENDERER_KOSMICKRISP) {
                [KosmicKrispConfig applyEnvironmentFromPreferences];
            } else {
                [MoltenVKConfig applyEnvironmentFromPreferences];
            }

            setenv("AME_VULKAN_DRIVER", vulkanPath.UTF8String, 1);
            ame_vk_preflight_t pf = ame_vk_preflight(vulkanPath.UTF8String);
            if (pf.ok) {
                NSLog(@"[Vulkan] %s Vulkan %u.%u.%u, %@", vulkanFile, pf.apiVersion >> 22, (pf.apiVersion >> 12) & 0x3ff, pf.apiVersion & 0xfff,
                      vulkanKind == AME_RENDERER_KOSMICKRISP ? [KosmicKrispConfig activeConfigSummary]
                                                             : [MoltenVKConfig activeConfigSummary]);
            } else {
                NSLog(@"[Vulkan] %s preflight failed: %s", vulkanFile, pf.error);
                vulkanUnavailable = YES;
                renderer = @"auto";
                setenv("AME_RENDERER", "auto", 1);
            }
        }

        // MobileGlues wants a writable dir for its log/cache, the default one is android's /sdcard
        if (!strcmp(renderer.UTF8String, "libmobileglues.dylib") && getenv("AME_HOME")) {
            NSString *mgDir = [NSString stringWithFormat:@"%s/mobileglues", getenv("AME_HOME")];
            [NSFileManager.defaultManager createDirectoryAtPath:mgDir withIntermediateDirectories:YES attributes:nil error:nil];
            setenv("MG_DIR_PATH", mgDir.UTF8String, 1);
        }

        // Setup gameDir
        NSString *profileGameDirectory = [PLProfiles resolveKeyForCurrentProfile:@"gameDir"];
        if (profileGameDirectory.isAbsolutePath) {
            gameDir = profileGameDirectory.stringByStandardizingPath;
        } else {
            NSString *instanceRoot = [NSString stringWithFormat:@"%s/instances/%@",
                getenv("AME_HOME"), getPrefObject(@"general.game_directory")];
            gameDir = [[instanceRoot stringByAppendingPathComponent:profileGameDirectory ?: @"."] stringByStandardizingPath];
        }

        NSError *gameDirectoryError = nil;
        if (![fm createDirectoryAtPath:gameDir withIntermediateDirectories:YES attributes:nil error:&gameDirectoryError]) {
            NSString *message = [NSString stringWithFormat:@"Unable to prepare Minecraft game directory: %@", gameDirectoryError.localizedDescription ?: @"unknown error"];
            NSLog(@"[JavaLauncher] %@", message);
            showDialog(localize(@"Error", nil), message);
            return -1;
        }
        for (NSString *directoryName in @[@"logs", @"crash-reports", @"screenshots", @"resourcepacks", @"saves"]) {
            NSString *directoryPath = [gameDir stringByAppendingPathComponent:directoryName];
            NSError *directoryError = nil;
            if (![fm createDirectoryAtPath:directoryPath withIntermediateDirectories:YES attributes:nil error:&directoryError]) {
                NSLog(@"[JavaLauncher] Could not prepare %@: %@", directoryName, directoryError.localizedDescription ?: @"unknown error");
            }
        }

        NSString *modsDirectory = [gameDir stringByAppendingPathComponent:@"mods"];
        NSArray<NSString *> *modFiles = [fm contentsOfDirectoryAtPath:modsDirectory error:nil];
        BOOL hasGGTU = NO;
        for (NSString *modFile in modFiles) {
            NSString *lowerName = modFile.lowercaseString;
            if ([lowerName hasSuffix:@".jar"] &&
                ([lowerName containsString:@"ggtu"] || [lowerName containsString:@"resolutionscaler"])) {
                hasGGTU = YES;
                break;
            }
        }
        ame_renderer_t activeRenderer = ame_renderer_from_name(getenv("AME_RENDERER"));
        rendererName = [NSString stringWithUTF8String:getenv("AME_RENDERER") ?: "unknown"];
        NSString *versionName = [launchTarget isKindOfClass:NSDictionary.class] ? (launchTarget[@"id"] ?: @"unknown") : @"unknown";
        [RendererCrashTracker beginGameSessionWithDetails:[NSString stringWithFormat:@"version=%@; renderer=%@; GGTU_or_ResolutionScaler=%@; gameDir=%@", versionName, rendererName, hasGGTU ? @"yes" : @"no", gameDir]];
        [RendererCrashTracker recordCheckpoint:@"renderer environment and game directory prepared"];
        if (hasGGTU && ame_renderer_is_vulkan_native(activeRenderer)) {
            NSLog(@"[RendererCompatibility] GGTU/NeoGGTU detected with a native Vulkan renderer. Its current Minecraft 26.3 GPU hooks target OpenGL; frame generation and upscaling will not initialize on this Vulkan session. Select a supported OpenGL renderer to test GGTU. Vulkan remains unchanged.");
        } else if (hasGGTU) {
            NSLog(@"[RendererCompatibility] GGTU/NeoGGTU detected with an OpenGL renderer. GGTU initialization still depends on the selected renderer's OpenGL context and GPU capabilities.");
        }
    } else {
        defaultJRETag = @"execute_jar";
        gameDir = @(getenv("GAME_DIR"));
        launchJar = YES;
        // same default a game without lwjglVersion gets
        lwjgl = [AMLWJGLVersions selectForRequiredVersion:nil versionId:nil].version;
    }
    if (!lwjgl) {
        UIKit_returnToSplitView();
        showDialog(localize(@"Error", nil), @"No LWJGL versions are listed in lwjgl_versions.txt, the app bundle is incomplete.");
        return 1;
    }
    NSLog(@"[JavaLauncher] Using LWJGL from %@", lwjgl.folder);
    NSLog(@"[JavaLauncher] Looking for Java %d or later", minVersion);
    NSString *javaHome = getSelectedJavaHome(defaultJRETag, minVersion);

    if (javaHome == nil) {
        UIKit_returnToSplitView();
        BOOL isExecuteJar = [defaultJRETag isEqualToString:@"execute_jar"];
        showDialog(localize(@"Error", nil), [NSString stringWithFormat:localize(@"java.error.missing_runtime", nil),
            isExecuteJar ? [launchTarget lastPathComponent] : PLProfiles.current.selectedProfile[@"lastVersionId"], minVersion]);
        return 1;
    } else if ([javaHome hasPrefix:@(getenv("AME_HOME"))]) {
        // Copy libawt_xawt.dylib
        NSString *dest = [NSString stringWithFormat:@"%@/lib/libawt_xawt.dylib", javaHome];
        NSString *source = [NSString stringWithFormat:@"%@/Frameworks/libawt_xawt.dylib", NSBundle.mainBundle.bundlePath];
        NSError *error;
        [fm removeItemAtPath:dest error:nil];
        [fm copyItemAtPath:source toPath:dest error:&error];
        if (error) {
            NSLog(@"[JavaLauncher] Copy libawt_xawt.dylib failed: %@", error.localizedDescription);
        }
    }

    setenv("JAVA_HOME", javaHome.UTF8String, 1);
    NSLog(@"[JavaLauncher] JAVA_HOME has been set to %@", javaHome);

    NSString *libjlipath8 = [NSString stringWithFormat:@"%@/lib/jli/libjli.dylib", javaHome];
    NSString *libjlipath11 = [NSString stringWithFormat:@"%@/lib/libjli.dylib", javaHome];
    char resolvedJLIPath[PATH_MAX] = {0};
    struct stat jliStat = {0};
    BOOL isJava8 = realpath(libjlipath8.fileSystemRepresentation, resolvedJLIPath) != NULL
        && stat(resolvedJLIPath, &jliStat) == 0
        && S_ISREG(jliStat.st_mode)
        && jliStat.st_size > 0;

    uint64_t physicalMemoryBytes = NSProcessInfo.processInfo.physicalMemory;
    uint64_t physicalMemoryMB = physicalMemoryBytes / (1024ULL * 1024ULL);
    BOOL lowMemoryDevice = physicalMemoryBytes <= (6ULL * 1024ULL * 1024ULL * 1024ULL);
    setenv("AME_LOW_MEMORY_DEVICE", lowMemoryDevice ? "1" : "0", 1);
    NSLog(@"[JavaLauncher] Device memory tier: %@ (physicalMemoryMB=%llu)", lowMemoryDevice ? @"low-memory" : @"standard", (unsigned long long)physicalMemoryMB);

    int allocmem;
    NSString *profileRAM = [PLProfiles resolveKeyForCurrentProfile:@"ramAllocation"];
    BOOL hasManualProfileRAM = profileRAM.length > 0 && ![profileRAM isEqualToString:@"auto"];
    BOOL usesAutoRAM = !hasManualProfileRAM && getPrefBool(@"java.auto_ram");
    BOOL hasIncreasedMemoryLimit = getEntitlementValue(@"com.apple.developer.kernel.increased-memory-limit");
    if (hasManualProfileRAM) {
        allocmem = profileRAM.intValue;
    } else if (usesAutoRAM) {
        uint64_t targetHeapMB = (physicalMemoryMB * 5ULL) / 8ULL;
        uint64_t availableMemoryBytes = 0;
        if (@available(iOS 13.0, *)) {
            availableMemoryBytes = os_proc_available_memory();
        }
        if (availableMemoryBytes > 0) {
            uint64_t availableMemoryMB = availableMemoryBytes / (1024ULL * 1024ULL);
            uint64_t availableHeapBudgetMB = (availableMemoryMB * 3ULL) / 5ULL;
            allocmem = (int)MIN(targetHeapMB, availableHeapBudgetMB);
            NSLog(@"[JavaLauncher] Auto RAM target=%llu MB (62.5%% of physical RAM), processAvailable=%llu MB, heapBudget=%llu MB, selected=%d MB", (unsigned long long)targetHeapMB, (unsigned long long)availableMemoryMB, (unsigned long long)availableHeapBudgetMB, allocmem);
            [RendererCrashTracker recordDiagnosticEvent:[NSString stringWithFormat:@"AUTO_RAM targetMB=%llu availableMB=%llu nativeHeadroomMB=%llu selectedHeapMB=%d", (unsigned long long)targetHeapMB, (unsigned long long)availableMemoryMB, (unsigned long long)(availableMemoryMB - availableHeapBudgetMB), allocmem]];
        } else {
            CGFloat fallbackRatio = getEntitlementValue(@"com.apple.private.memorystatus") ? 0.35 : 0.20;
            allocmem = (int)roundf((double)physicalMemoryMB * fallbackRatio);
            NSLog(@"[JavaLauncher] Auto RAM availability is unavailable; using conservative fallback=%d MB", allocmem);
            [RendererCrashTracker recordDiagnosticEvent:[NSString stringWithFormat:@"AUTO_RAM_FALLBACK physicalMB=%llu ratio=%.2f selectedHeapMB=%d", (unsigned long long)physicalMemoryMB, fallbackRatio, allocmem]];
        }
    } else {
        allocmem = getPrefInt(@"java.allocated_memory");
    }
    BOOL usesLowMemoryZinkRenderer = isJava8 && [rendererName isEqualToString:@"libOSMesa.8.dylib"];
    int requestedAllocmem = allocmem;
    if (usesLowMemoryZinkRenderer && allocmem > 768) {
        allocmem = 768;
        [RendererCrashTracker recordDiagnosticEvent:[NSString stringWithFormat:@"LEGACY_ZINK_HEAP_LIMIT requestedHeapMB=%d cappedHeapMB=%d", requestedAllocmem, allocmem]];
    }
    int safeHeapLimit = (int)roundf((double)physicalMemoryMB * 0.35);
    if (!hasIncreasedMemoryLimit && !usesAutoRAM && allocmem > safeHeapLimit) {
        allocmem = safeHeapLimit;
        [RendererCrashTracker recordDiagnosticEvent:[NSString stringWithFormat:@"MEMORY_SAFETY_LIMIT requestedHeapMB=%d cappedHeapMB=%d reason=no increased-memory-limit entitlement", requestedAllocmem, allocmem]];
    }
    NSLog(@"[JavaLauncher] Max RAM allocation is set to %d MB", allocmem);
    [RendererCrashTracker recordCheckpoint:[NSString stringWithFormat:@"Java memory allocation selected: %d MB (requested %d MB)", allocmem, requestedAllocmem]];
    [RendererCrashTracker recordMemorySnapshot];
    if (!validateVirtualMemorySpace(allocmem)) {
        UIKit_returnToSplitView();
        if (getEntitlementValue(@"com.apple.developer.kernel.increased-memory-limit")) {
            showDialog(localize(@"Error", nil), @"Insufficient contiguous virtual memory space. Lower memory allocation and try again.");
        } else {
            showDialog(localize(@"Error", nil), @"Insufficient contiguous virtual memory space. Increased Memory Limit entitlement is missing, please add it via GetMoreRam app.");
        }
        return 1;
    }

    NSString *graphicsBackend = nil;
    if (gameHasVulkanBackend) {
        BOOL vulkanRuns = !vulkanUnavailable && ame_renderer_is_vulkan_native(ame_renderer_from_name(getenv("AME_RENDERER")));
        if (vulkanRuns) {
            // Vulkan-only renderers have no GL to fall back to
            graphicsBackend = @"vulkan";
        } else if (vulkanUnavailable) {
            // the Vulkan driver failed its preflight, a saved "vulkan" could never start
            graphicsBackend = @"opengl";
        }
        // any other renderer (MobileGL, Zink, ...): leave options.txt alone so the in-game
        // Graphics API choice is kept between launches (#42)
        NSLog(@"[JavaLauncher] preferredGraphicsBackend=%@", graphicsBackend ?: @"(untouched)");
    }
    [MinecraftOptionUtils setupOptionsAtGameDir:gameDir graphicsBackend:graphicsBackend];
    NSString *optionsPath = [gameDir stringByAppendingPathComponent:@"options.txt"];
    [[MinecraftOptionUtils sharedInstance] loadFromPath:optionsPath];
    NSString *vsyncPreference = [[MinecraftOptionUtils sharedInstance] getValueForKey:@"enableVsync"];
    BOOL vsyncEnabled = !vsyncPreference ||
        ([vsyncPreference caseInsensitiveCompare:@"false"] != NSOrderedSame && ![vsyncPreference isEqualToString:@"0"]);
    setenv("AME_GAME_DIR", gameDir.fileSystemRepresentation, 1);
    setenv("AME_VSYNC", vsyncEnabled ? "1" : "0", 1);
    NSLog(@"[Vulkan] Minecraft VSync preference: %@", vsyncEnabled ? @"on" : @"off");
    
    int margc = -1;
    size_t margvCapacity = 128;
    const char **margv = calloc(margvCapacity, sizeof(const char *));
    if (!margv) return -3;

    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"%@/bin/java", javaHome].UTF8String)) {

        free(margv);

        return -3;

    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XstartOnFirstThread")) {
        free(margv);
        return -3;
    }
    if (!launchJar) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Djava.system.class.loader=net.kdt.pojavlaunch.PojavClassLoader")) {
            free(margv);
            return -3;
        }
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, usesLowMemoryZinkRenderer ? "-Xms64M" : "-Xms128M")) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Xmx%dM", allocmem].UTF8String)) {
        free(margv);
        return -3;
    }
    if (usesLowMemoryZinkRenderer) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XX:+UseSerialGC")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XX:CICompilerCount=1")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XX:TieredStopAtLevel=1")) {
            free(margv);
            return -3;
        }
    } else if (isJava8 && [launchTarget isKindOfClass:NSDictionary.class] &&
        (versionNeedsLegacyOpenGL(launchTarget[@"id"]) || versionNeedsLegacyOpenGL(launchTarget[@"inheritsFrom"]))) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XX:CICompilerCount=1")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XX:TieredStopAtLevel=1")) {
            free(margv);
            return -3;
        }
    }
    
    NSString *frameworksPath = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks"];
    NSString *lwjglNativeSubfolder = lwjgl.nativeSubfolder;
    NSString *javaLibraryPath = frameworksPath;
    if (lwjglNativeSubfolder) {
        javaLibraryPath = [NSString stringWithFormat:@"%@:%@",
                            [frameworksPath stringByAppendingPathComponent:lwjglNativeSubfolder],
                            frameworksPath];
        // sdl3_hook finds libSDL3 through this
        setenv("AME_LWJGL_NATIVE_SUBFOLDER", lwjglNativeSubfolder.UTF8String, 1);
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Djava.library.path=%@", javaLibraryPath].UTF8String)) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Dorg.lwjgl.librarypath=%@", javaLibraryPath].UTF8String)) {
        free(margv);
        return -3;
    }
    if (ame_renderer_is_vulkan_native(ame_renderer_from_name(getenv("AME_RENDERER")))) {
        NSString *vulkanShimPath = [frameworksPath stringByAppendingPathComponent:@"libame_vulkan.dylib"];
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Dorg.lwjgl.vulkan.libname=%@", vulkanShimPath].UTF8String)) {
            free(margv);
            return -3;
        }
        NSLog(@"[Vulkan] LWJGL Vulkan loader set to Amethyst presentation shim: %@", vulkanShimPath);
    }
    if ([lwjgl.version isEqualToString:@"3.4.3"]) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dorg.lwjgl.shaderc.spirv_tools.libname=SPIRV-Tools")) {
            free(margv);
            return -3;
        }
    }

    // video.resolution (percent) for the SDL path, java shrinks the pixel size it reports to minecraft
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Damethyst.resolutionScale=%.3f", getPrefFloat(@"video.resolution") / 100.0].UTF8String)) {
        free(margv);
        return -3;
    }

    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Damethyst.noUpcalls=true")) {

        free(margv);

        return -3;

    }

    if (lwjglNativeSubfolder) {
        NSString *sdlDylibPath = [[frameworksPath stringByAppendingPathComponent:lwjglNativeSubfolder] stringByAppendingPathComponent:@"libSDL3.dylib"];
        if ([fm fileExistsAtPath:sdlDylibPath]) {
            if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Ddev.isxander.sdl.library=%@", sdlDylibPath].UTF8String)) {
                free(margv);
                return -3;
            }
        }
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Dpojav.lwjglVersion=%@", lwjgl.folder].UTF8String)) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Duser.dir=%@", gameDir].UTF8String)) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Duser.home=%s", getenv("AME_HOME")].UTF8String)) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Duser.timezone=%@", NSTimeZone.localTimeZone.name].UTF8String)) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-DUIScreen.maximumFramesPerSecond=%d", (int)UIScreen.mainScreen.maximumFramesPerSecond].UTF8String)) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dorg.lwjgl.glfw.checkThread0=false")) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dorg.lwjgl.system.allocator=system")) {
        free(margv);
        return -3;
    }
    //margv[++margc] = "-Dorg.lwjgl.util.NoChecks=true";
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dlog4j2.formatMsgNoLookups=true")) {
        free(margv);
        return -3;
    }

    // minecraft runs with no log4j config here so everything under ERROR vanishes, give it a plain console one
    {
        NSString *logCfg = [NSString stringWithFormat:@"%s/log4j2-ame.xml", getenv("AME_HOME")];
        NSString *xml = @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            "<Configuration status=\"WARN\">\n"
            "<Appenders><Console name=\"Console\" target=\"SYSTEM_OUT\" direct=\"true\">\n"
            "<PatternLayout pattern=\"[%d{HH:mm:ss}] [%t/%level] (%logger{1}) %msg{nolookups}%n\"/>\n"
            "</Console></Appenders>\n"
            "<Loggers><Root level=\"info\"><AppenderRef ref=\"Console\"/></Root></Loggers>\n"
            "</Configuration>\n";
        if ([xml writeToFile:logCfg atomically:YES encoding:NSUTF8StringEncoding error:nil]) {
            if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Dlog4j.configurationFile=%@", logCfg].UTF8String)) {
                free(margv);
                return -3;
            }
            if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Damethyst.log4jConfig=%@", logCfg].UTF8String)) {
                free(margv);
                return -3;
            }
        }
    }

    // Preset OpenGL libname
    const char *glLibName = getenv("AME_RENDERER");
    if (glLibName) {
        if (!strcmp(glLibName, "auto") || ame_renderer_is_vulkan_native(ame_renderer_from_name(glLibName))) {
            // workaround only applies to 1.20.2+, MoltenVK games that ask for GL land here too
            glLibName = RENDERER_NAME_MTL_ANGLE;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Dorg.lwjgl.opengl.libname=%s", glLibName].UTF8String)) {
            free(margv);
            return -3;
        }
    }

    // read by GLFWVulkan.glfwVulkanSupported, absent means yes
    if (vulkanUnavailable && !AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dame.vulkan.available=false")) {
        free(margv);
        return -3;
    }

    // LWJGL's bare dylib lookup does not search Frameworks, so give it the bundled path of the selected driver
    ame_renderer_t lwjglVulkanKind = ame_renderer_from_name(getenv("AME_RENDERER"));
    NSString *bundledVulkan = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:
                               [@"Frameworks/" stringByAppendingString:[NSString stringWithUTF8String:ame_vulkan_library_file(lwjglVulkanKind)]]];
    NSString *vulkanShim = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks/libame_vulkan.dylib"];
    NSString *vulkanLibrary = ame_renderer_is_vulkan_native(lwjglVulkanKind) && [fm fileExistsAtPath:vulkanShim] ? vulkanShim : bundledVulkan;
    if ([fm fileExistsAtPath:vulkanLibrary]) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Dame.vulkan.libpath=%@", vulkanLibrary].UTF8String)) {
            free(margv);
            return -3;
        }
    }

    NSString *librariesPath = [NSString stringWithFormat:@"%@/libs", NSBundle.mainBundle.bundlePath];
    if (lwjglVersionMismatch) {
        // Sodium refuses to start when the game asks for a newer LWJGL than the bundled one (#48)
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dsodium.checks.issue2561=false")) {
            free(margv);
            return -3;
        }
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-javaagent:%@/patchjna_agent.jar=", librariesPath].UTF8String)) {
        free(margv);
        return -3;
    }
    BOOL useCosmeticaDNS = getPrefBool(@"general.cosmetica");
    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        useCosmeticaDNS = useCosmeticaDNS
            && !versionIsMinecraft261OrNewer(launchTarget[@"id"])
            && !versionIsMinecraft261OrNewer(launchTarget[@"inheritsFrom"]);
    }
    if (useCosmeticaDNS) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-javaagent:%@/arc_dns_injector.jar=23.95.137.176", librariesPath].UTF8String)) {
            free(margv);
            return -3;
        }
    }

    // Workaround random stack guard allocation crashes
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XX:+UnlockExperimentalVMOptions")) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XX:+DisablePrimordialThreadGuardPages")) {
        free(margv);
        return -3;
    }

    // On iOS 26, use mirror mapped JIT by default
    if (@available(iOS 26.0, *)) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XX:+MirrorMappedCodeCache")) {
            free(margv);
            return -3;
        }
    }

    // Disable Forge 1.16.x early progress window
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dfml.earlyprogresswindow=false")) {
        free(margv);
        return -3;
    }

    // Load java
    if (!isJava8) {
        memset(resolvedJLIPath, 0, sizeof(resolvedJLIPath));
        if (realpath(libjlipath11.fileSystemRepresentation, resolvedJLIPath) == NULL
            || stat(resolvedJLIPath, &jliStat) != 0
            || !S_ISREG(jliStat.st_mode)
            || jliStat.st_size <= 0) {
            NSString *message = [NSString stringWithFormat:@"The selected Java runtime is missing a usable JLI library. Checked %@ and %@. Verify that the runtime download and extraction completed successfully.", libjlipath8, libjlipath11];
            NSLog(@"[Init] %@", message);
            UIKit_returnToSplitView();
            showDialog(localize(@"Error", nil), message);
            return 1;
        }
    }
    NSString *resolvedJLIString = [NSString stringWithUTF8String:resolvedJLIPath];
    setenv("INTERNAL_JLI_PATH", resolvedJLIString.UTF8String, 1);
    NSLog(@"[Init] Loading %@ JLI from %@ (%lld bytes)", isJava8 ? @"Java 8" : @"Java 11+", resolvedJLIString, (long long)jliStat.st_size);
    void* libjli = dlopen(resolvedJLIString.fileSystemRepresentation, RTLD_GLOBAL);

    if (!libjli) {
        const char *error = dlerror();
        NSLog(@"[Init] JLI lib = NULL: %s", error);
        UIKit_returnToSplitView();
        showDialog(localize(@"Error", nil), @(error));
        return 1;
    }

    // Setup Caciocavallo
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Djava.awt.headless=false")) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dcacio.font.fontmanager=sun.awt.X11FontManager")) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dcacio.font.fontscaler=sun.font.FreetypeFontScaler")) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [NSString stringWithFormat:@"-Dcacio.managed.screensize=%dx%d", width, height].UTF8String)) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dswing.defaultlaf=javax.swing.plaf.metal.MetalLookAndFeel")) {
        free(margv);
        return -3;
    }
    if (isJava8) {
        // Setup Caciocavallo
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dawt.toolkit=net.java.openjdk.cacio.ctc.CTCToolkit")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Djava.awt.graphicsenv=net.java.openjdk.cacio.ctc.CTCGraphicsEnvironment")) {
            free(margv);
            return -3;
        }
    } else {
        // Required by Cosmetica to inject DNS
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-opens=java.base/java.net=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }

        // Setup Caciocavallo
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Dawt.toolkit=com.github.caciocavallosilano.cacio.ctc.CTCToolkit")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-Djava.awt.graphicsenv=com.github.caciocavallosilano.cacio.ctc.CTCGraphicsEnvironment")) {
            free(margv);
            return -3;
        }

        // Required by Caciocavallo17 to access internal API
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.desktop/java.awt=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.desktop/java.awt.peer=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.desktop/sun.awt.image=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.desktop/sun.java2d=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.desktop/java.awt.dnd.peer=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.desktop/sun.awt=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.desktop/sun.awt.event=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.desktop/sun.awt.datatransfer=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.desktop/sun.font=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=java.base/sun.security.action=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-opens=java.base/java.util=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-opens=java.desktop/java.awt=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-opens=java.desktop/sun.font=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-opens=java.desktop/sun.java2d=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-opens=java.base/java.lang.reflect=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }

        // TODO: workaround, will be removed once the startup part works without PLaunchApp
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "--add-exports=cpw.mods.bootstraplauncher/cpw.mods.bootstraplauncher=ALL-UNNAMED")) {
            free(margv);
            return -3;
        }
    }

    // Add Caciocavallo bootclasspath
    NSString *cacio_classpath = [NSString stringWithFormat:@"-Xbootclasspath/%s", isJava8 ? "p" : "a"];
    NSString *cacio_libs_path = [NSString stringWithFormat:@"%@/libs_caciocavallo%s", NSBundle.mainBundle.bundlePath, isJava8 ? "" : "17"];
    NSArray *files = [fm contentsOfDirectoryAtPath:cacio_libs_path error:nil];
    for(NSString *file in files) {
        if ([file hasSuffix:@".jar"]) {
            cacio_classpath = [NSString stringWithFormat:@"%@:%@/%@", cacio_classpath, cacio_libs_path, file];
        }
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, cacio_classpath.UTF8String)) {
        free(margv);
        return -3;
    }

    if (!getenv("JVM_KEEP_UseCompressedClassPointers") || !getEntitlementValue(@"com.apple.developer.kernel.extended-virtual-addressing")) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-XX:-UseCompressedClassPointers")) {
            free(margv);
            return -3;
        }
        NSLog(@"[JavaLauncher] Disabled compressed class pointers because extended virtual addressing is unavailable or not explicitly preserved");
    }

    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        for (NSString *arg in launchTarget[@"arguments"][@"jvm_processed"]) {
            if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, arg.UTF8String)) {
                free(margv);
                return -3;
            }
        }
    }

    if (!init_loadCustomJvmFlags(&margc, &margv, &margvCapacity)) {
        free(margv);
        return -3;
    }
    NSLog(@"[Init] Found JLI lib");

    NSString *classpath;
    if (lwjglNativeSubfolder) {
        classpath = [NSString stringWithFormat:@"%@/%@/*:%@/*",
                     librariesPath, lwjglNativeSubfolder, librariesPath];
    } else {
        classpath = [NSString stringWithFormat:@"%@/*", librariesPath];
    }
    if (launchJar) {
        classpath = [classpath stringByAppendingFormat:@":%@", launchTarget];
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-cp")) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, classpath.UTF8String)) {
        free(margv);
        return -3;
    }
    if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "net.kdt.pojavlaunch.PojavLauncher")) {
        free(margv);
        return -3;
    }

    if (launchJar) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, "-jar")) {
            free(margv);
            return -3;
        }
    } else {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, username.UTF8String)) {
            free(margv);
            return -3;
        }
    }

    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [launchTarget[@"id"] UTF8String])) {
            free(margv);
            return -3;
        }
    } else {
        if (!AMAppendJVMArg(&margv, &margc, &margvCapacity, [launchTarget UTF8String])) {
            free(margv);
            return -3;
        }
    }
    //margv[++margc] = "ghidra.GhidraRun";

    pJLI_Launch = (JLI_Launch_func *)dlsym(libjli, "JLI_Launch");

    if (NULL == pJLI_Launch) {
        NSLog(@"[Init] JLI_Launch = NULL");
        free(margv);
        return -2;
    }

    NSLog(@"[Init] Calling JLI_Launch");
    [RendererCrashTracker recordCheckpoint:@"JLI_Launch entered; Java and native renderer initialization follows"];

    char previousWorkingDirectory[PATH_MAX] = {0};
    BOOL canRestoreWorkingDirectory = getcwd(previousWorkingDirectory, sizeof(previousWorkingDirectory)) != NULL;
    if (chdir(gameDir.fileSystemRepresentation) == 0) {
        NSLog(@"[JavaLauncher] Process working directory set to %@", gameDir);
        [RendererCrashTracker recordCheckpoint:@"process working directory set to selected game directory"];
    } else {
        int workingDirectoryError = errno;
        NSLog(@"[JavaLauncher] Could not switch process working directory to %@: %s", gameDir, strerror(workingDirectoryError));
        [RendererCrashTracker recordDiagnosticEvent:[NSString stringWithFormat:@"GAME_DIRECTORY_CHDIR_FAILED errno=%d path=%@", workingDirectoryError, gameDir]];
    }

    // Cr4shed known issue: exit after crash dump,
    // reset signal handler so that JVM can catch them
    signal(SIGSEGV, SIG_DFL);
    signal(SIGPIPE, SIG_DFL);
    signal(SIGBUS, SIG_DFL);
    signal(SIGILL, SIG_DFL);
    signal(SIGFPE, SIG_DFL);

    // Free split VC
    tmpRootVC = nil;

    int exitCode = pJLI_Launch(++margc, margv,
                   0, NULL,
                   0, NULL,
                   "1.8.0-internal",
                   "1.8",
                   "java", "openjdk",
                   JNI_FALSE,
                   JNI_TRUE, JNI_FALSE, JNI_TRUE);
    free(margv);
    [RendererCrashTracker endGameSessionWithExitCode:exitCode];
    NSLog(@"[JavaLauncher] JVM returned with exit code %d; returning to launcher", exitCode);
    if (canRestoreWorkingDirectory && chdir(previousWorkingDirectory) != 0) {
        NSLog(@"[JavaLauncher] Could not restore process working directory: %s", strerror(errno));
    }
    UIKit_returnToSplitView();
    return exitCode;
}
