#import "RendererCrashTracker.h"
#import <UIKit/UIKit.h>

#include <stdlib.h>
#include <mach/mach.h>
#include <mach/task_info.h>

static NSString * const kHealthFileName = @"renderer_health.plist";
static NSString * const kRendererKey = @"renderer";
static NSString * const kFailureCountKey = @"pendingFailureCount";

@implementation RendererCrashTracker

+ (nullable NSURL *)diagnosticReportURL {
    NSArray<NSURL *> *documents = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask];
    NSURL *directory = documents.firstObject;
    if (!directory) return nil;
    return [directory URLByAppendingPathComponent:@"AmethystDiagnostics.txt"];
}

+ (void)beginGameSessionWithDetails:(NSString *)details {
    NSURL *url = [self diagnosticReportURL];
    NSString *contents = url ? [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil] : nil;
    NSRange begin = [contents rangeOfString:@"GAME_SESSION_BEGIN" options:NSBackwardsSearch];
    NSRange end = [contents rangeOfString:@"GAME_SESSION_EXIT" options:NSBackwardsSearch];
    if (begin.location != NSNotFound && (end.location == NSNotFound || begin.location > end.location)) {
        [self recordDiagnosticEvent:@"Previous game session ended without a normal Java exit callback. A native crash or forced process termination is possible."];
    }
    [self recordDiagnosticEvent:[NSString stringWithFormat:@"APP version=%@ build=%@ iOS=%@ device=%@", NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"unknown", NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"] ?: @"unknown", UIDevice.currentDevice.systemVersion, UIDevice.currentDevice.model]];
    [self recordMemorySnapshot];
    [self recordDiagnosticEvent:[NSString stringWithFormat:@"GAME_SESSION_BEGIN %@", details ?: @""]];
}

+ (void)recordCheckpoint:(NSString *)checkpoint {
    if (checkpoint.length == 0) return;
    [self recordDiagnosticEvent:[NSString stringWithFormat:@"CHECKPOINT %@", checkpoint]];
}

+ (void)recordMemorySnapshot {
    task_vm_info_data_t vmInfo;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    kern_return_t result = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vmInfo, &count);
    if (result == KERN_SUCCESS) {
        unsigned long long footprintMB = vmInfo.phys_footprint / (1024ULL * 1024ULL);
        [self recordDiagnosticEvent:[NSString stringWithFormat:@"MEMORY physicalFootprintMB=%llu physicalMemoryMB=%llu", footprintMB, (unsigned long long)(NSProcessInfo.processInfo.physicalMemory / (1024ULL * 1024ULL))]];
        return;
    }
    mach_task_basic_info_data_t basicInfo;
    count = MACH_TASK_BASIC_INFO_COUNT;
    result = task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&basicInfo, &count);
    if (result == KERN_SUCCESS) {
        unsigned long long residentMB = basicInfo.resident_size / (1024ULL * 1024ULL);
        [self recordDiagnosticEvent:[NSString stringWithFormat:@"MEMORY residentMB=%llu physicalMemoryMB=%llu", residentMB, (unsigned long long)(NSProcessInfo.processInfo.physicalMemory / (1024ULL * 1024ULL))]];
    } else {
        [self recordDiagnosticEvent:[NSString stringWithFormat:@"MEMORY task_info_failed=%d", result]];
    }
}

+ (void)endGameSessionWithExitCode:(int)code {
    [self recordDiagnosticEvent:[NSString stringWithFormat:@"GAME_SESSION_EXIT exitCode=%d", code]];
}

+ (void)recordDiagnosticEvent:(NSString *)event {
    if (event.length == 0) return;
    @synchronized(self) {
        NSURL *url = [self diagnosticReportURL];
        if (!url) return;
        NSString *path = url.path;
        NSFileManager *manager = NSFileManager.defaultManager;
        if (![manager fileExistsAtPath:path]) {
            [@"Amethyst GGTU Diagnostic Report\n" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }
        NSString *timestamp = [[NSISO8601DateFormatter new] stringFromDate:NSDate.date];
        NSString *line = [NSString stringWithFormat:@"[%@] %@\n", timestamp, event];
        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
        if (!handle) return;
        @try {
            [handle seekToEndOfFile];
            [handle writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [handle synchronizeFile];
        } @catch (NSException *exception) {
        } @finally {
            [handle closeFile];
        }
    }
}

+ (nullable NSString *)healthFilePath {
    const char *home = getenv("AME_HOME");
    if (!home || !*home) return nil;
    return [[NSString stringWithUTF8String:home] stringByAppendingPathComponent:kHealthFileName];
}

+ (NSDictionary *)loadState {
    NSString *path = [self healthFilePath];
    if (!path) return @{};
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:path];
    return dict ?: @{};
}

+ (void)saveState:(NSDictionary *)state {
    NSString *path = [self healthFilePath];
    if (!path) return;
    [state writeToFile:path atomically:YES];
}

+ (NSUInteger)consecutiveFailuresForRenderer:(NSString *)renderer {
    if (renderer == nil) return 0;
    NSDictionary *state = [self loadState];
    NSString *trackedRenderer = state[kRendererKey];
    if (![trackedRenderer isEqualToString:renderer]) {
        return 0;
    }
    NSNumber *count = state[kFailureCountKey];
    return count ? count.unsignedIntegerValue : 0;
}

+ (void)recordLaunchAttemptForRenderer:(NSString *)renderer {
    if (renderer == nil) return;
    NSDictionary *state = [self loadState];
    NSString *trackedRenderer = state[kRendererKey];
    NSUInteger currentCount = 0;
    if ([trackedRenderer isEqualToString:renderer]) {
        NSNumber *count = state[kFailureCountKey];
        currentCount = count ? count.unsignedIntegerValue : 0;
    }
    [self saveState:@{
        kRendererKey: renderer,
        kFailureCountKey: @(currentCount + 1),
    }];
}

+ (void)markLaunchStableForRenderer:(NSString *)renderer {
    if (renderer == nil) return;
    NSDictionary *state = [self loadState];
    NSString *trackedRenderer = state[kRendererKey];
    // Only clear if this is still the same renderer that was recorded - this
    // stops a stale delayed block from an earlier launch clearing a count
    // that belongs to a renderer the user has since switched to.
    if (![trackedRenderer isEqualToString:renderer]) return;
    [self saveState:@{
        kRendererKey: renderer,
        kFailureCountKey: @(0),
    }];
}

@end
