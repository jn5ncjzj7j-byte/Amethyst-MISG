#include <CommonCrypto/CommonDigest.h>

#import "authenticator/BaseAuthenticator.h"
#import "installer/modpack/ModpackAPI.h"
#import "installer/modpack/ModrinthAPI.h"
#import "installer/modpack/CurseForgeAPI.h"
#import "AFNetworking.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "MinecraftResourceDownloadTask.h"
#import "PLProfiles.h"
#import "MinecraftResourceUtils.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface MinecraftResourceDownloadTask ()
@property AFURLSessionManager* manager;
@property(nonatomic, copy) NSString *modpackStagingPath;
@property(nonatomic, copy) NSString *modpackFinalPath;
@property(nonatomic, copy) NSString *pendingProfileName;
@property(nonatomic, copy) NSString *pendingVersionID;
@property(nonatomic, strong) NSData *pendingIconData;
@property(nonatomic) NSUInteger modpackPendingDownloadCount;
@property(nonatomic) NSUInteger modpackCompletedDownloadCount;
@property(nonatomic) BOOL modpackDownloadQueueSealed;
@property(nonatomic) BOOL modpackProgressFinalized;
- (void)markModpackDownloadCompleted;
- (void)updateModpackDownloadCompletion;
@end

@implementation MinecraftResourceDownloadTask

- (instancetype)init {
    self = [super init];
    // TODO: implement background download
    NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration defaultSessionConfiguration];
    configuration.timeoutIntervalForRequest = 86400;
    //backgroundSessionConfigurationWithIdentifier:@"net.kdt.pojavlauncher.downloadtask"];
    self.manager = [[AFURLSessionManager alloc] initWithSessionConfiguration:configuration];
    self.fileList = [NSMutableArray new];
    self.progressList = [NSMutableArray new];
    return self;
}

// Add file to the queue
- (NSURLSessionDownloadTask *)createDownloadTask:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha altName:(NSString *)altName toPath:(NSString *)path success:(void (^)())success {
    NSFileManager *fileManager = NSFileManager.defaultManager;
    BOOL fileExists = [fileManager fileExistsAtPath:path];
    if (fileExists && [self checkSHA:sha forFile:path altName:altName]) {
        if (success) success();
        return nil;
    } else if (![self checkAccessWithDialog:YES]) {
        return nil;
    }

    NSString *name = altName ?: path.lastPathComponent;
    NSURL *downloadURL = [url isKindOfClass:NSString.class] ? [NSURL URLWithString:url] : nil;
    if (!downloadURL.host.length || ![@[@"https", @"http"] containsObject:downloadURL.scheme.lowercaseString] || !path.length) {
        [self finishDownloadWithErrorString:[NSString stringWithFormat:@"Invalid download URL or destination for %@", name ?: @"download"]];
        return nil;
    }

    NSString *temporaryPath = [path stringByAppendingFormat:@".download-%@", NSUUID.UUID.UUIDString];
    NSURLRequest *request = [NSURLRequest requestWithURL:downloadURL];
    __block NSProgress *progress;
    __block NSURLSessionDownloadTask *task = [self.manager downloadTaskWithRequest:request progress:nil
    destination:^NSURL * _Nonnull(NSURL * _Nonnull targetPath, NSURLResponse * _Nonnull response) {
        NSLog(@"[MCDL] Downloading %@", name);
        progress = [self.manager downloadProgressForTask:task];
        NSError *directoryError;
        if (![fileManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&directoryError]) {
            return [NSURL fileURLWithPath:temporaryPath];
        }
        return [NSURL fileURLWithPath:temporaryPath];
    } completionHandler:^(NSURLResponse * _Nonnull response, NSURL * _Nullable filePath, NSError * _Nullable error) {
        if (self.progress.cancelled) {
            [fileManager removeItemAtPath:temporaryPath error:nil];
        } else if (error != nil) {
            [fileManager removeItemAtPath:temporaryPath error:nil];
            [self finishDownloadWithError:error file:name];
        } else if ([response isKindOfClass:NSHTTPURLResponse.class] && (((NSHTTPURLResponse *)response).statusCode < 200 || ((NSHTTPURLResponse *)response).statusCode >= 300)) {
            [fileManager removeItemAtPath:temporaryPath error:nil];
            NSInteger statusCode = ((NSHTTPURLResponse *)response).statusCode;
            NSError *httpError = [NSError errorWithDomain:NSURLErrorDomain code:statusCode userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"Download server returned HTTP %ld", (long)statusCode]}];
            [self finishDownloadWithError:httpError file:name];
        } else if (![self checkSHA:sha forFile:temporaryPath altName:altName]) {
            [fileManager removeItemAtPath:temporaryPath error:nil];
            [self finishDownloadWithErrorString:[NSString stringWithFormat:@"Failed to verify file %@: SHA1 mismatch", path.lastPathComponent]];
        } else {
            NSError *installError;
            BOOL installed = NO;
            if ([fileManager fileExistsAtPath:path]) {
                NSURL *resultURL;
                installed = [fileManager replaceItemAtURL:[NSURL fileURLWithPath:path] withItemAtURL:[NSURL fileURLWithPath:temporaryPath] backupItemName:nil options:0 resultingItemURL:&resultURL error:&installError] != nil;
            } else {
                installed = [fileManager moveItemAtPath:temporaryPath toPath:path error:&installError];
            }
            if (!installed) {
                [fileManager removeItemAtPath:temporaryPath error:nil];
                [self finishDownloadWithError:installError ?: [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil] file:name];
                return;
            }
            if (success) success();
            [self markModpackDownloadCompleted];
        }
    }];

    if (task) {
        [self addDownloadTaskToProgress:task size:size ?: 1];
        [self.fileList addObject:name];
    }

    return task;
}
- (NSURLSessionDownloadTask *)createDownloadTask:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha altName:(NSString *)altName toPath:(NSString *)path {
    return [self createDownloadTask:url size:size sha:sha altName:altName toPath:path success:nil];
}

- (void)addDownloadTaskToProgress:(NSURLSessionDownloadTask *)task size:(NSInteger)size {
    NSProgress *progress = [self.manager downloadProgressForTask:task];
    NSUInteger fileSize = size>0 ? size : 1;
    progress.kind = NSProgressKindFile;
    if (size > 0) {
        progress.totalUnitCount = fileSize;
    }
    [self.progressList addObject:progress];
    [self.progress addChild:progress withPendingUnitCount:fileSize];
    self.progress.totalUnitCount += fileSize;
    self.textProgress.totalUnitCount = self.progress.totalUnitCount;
    @synchronized (self) {
        if (self.modpackStagingPath.length) self.modpackPendingDownloadCount++;
    }
}

- (void)downloadVersionMetadata:(NSDictionary *)version success:(void (^)())success {
    // Download base json
    NSString *versionStr = version[@"id"];
    if ([versionStr isEqualToString:@"latest-release"] || [versionStr isEqualToString:@"latest-snapshot"]) {
        NSDictionary *latestVersions = getPrefObject(@"internal.latest_version");
        NSString *key = [versionStr isEqualToString:@"latest-release"] ? @"release" : @"snapshot";
        NSString *resolvedVersion = [latestVersions[key] isKindOfClass:NSString.class] ? latestVersions[key] : nil;
        if (!resolvedVersion.length) {
            [self finishDownloadWithErrorString:@"The Minecraft version list is unavailable. Check your internet connection and refresh the version list, then try again."];
            return;
        }
        versionStr = resolvedVersion;
    }

    if (!versionStr.length || [versionStr isEqualToString:@"(null)"]) {
        [self finishDownloadWithErrorString:@"The selected Minecraft version is invalid. Choose a version again and retry."];
        return;
    }

    NSString *path = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), versionStr];
    // Find it again to resolve latest-*
    version = (id)[MinecraftResourceUtils findVersion:versionStr inList:remoteVersionList];

    void(^completionBlock)(void) = ^{
        self.metadata = parseJSONFromFile(path);
        if (self.metadata[@"NSErrorObject"]) {
            [self finishDownloadWithErrorString:[self.metadata[@"NSErrorObject"] localizedDescription]];
            return;
        }
        if (self.metadata[@"inheritsFrom"]) {
            NSMutableDictionary *inheritsFromDict = parseJSONFromFile([NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), self.metadata[@"inheritsFrom"]]);
            if (inheritsFromDict) {
                [MinecraftResourceUtils processVersion:self.metadata inheritsFrom:inheritsFromDict];
                self.metadata = inheritsFromDict;
            }
        }
        [MinecraftResourceUtils tweakVersionJson:self.metadata];
        success();
    };

    if (!version) {
        // This is likely local version, check if json exists and has inheritsFrom
        NSMutableDictionary *json = parseJSONFromFile(path);
        if (json[@"NSErrorObject"]) {
            [self finishDownloadWithErrorString:[json[@"NSErrorObject"] localizedDescription]];
            return;
        } else if (json[@"inheritsFrom"]) {
            version = (id)[MinecraftResourceUtils findVersion:json[@"inheritsFrom"] inList:remoteVersionList];
            path = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), json[@"inheritsFrom"]];
        } else {
            completionBlock();
            return;
        }
    }

    versionStr = version[@"id"];
    NSString *url = version[@"url"];
    NSString *sha = url.stringByDeletingLastPathComponent.lastPathComponent;
    NSUInteger size = [version[@"size"] unsignedLongLongValue];

    NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:nil toPath:path success:completionBlock];
    [task resume];
}

#pragma mark - Minecraft installation

- (void)downloadAssetMetadataWithSuccess:(void (^)())success {
    NSDictionary *assetIndex = self.metadata[@"assetIndex"];
    if (!assetIndex) {
        success();
        return;
    }
    NSString *name = [NSString stringWithFormat:@"assets/indexes/%@.json", assetIndex[@"id"]];
    NSString *path = [@(getenv("GAME_DIR")) stringByAppendingPathComponent:name];
    NSString *url = assetIndex[@"url"];
    NSString *sha = url.stringByDeletingLastPathComponent.lastPathComponent;
    NSUInteger size = [assetIndex[@"size"] unsignedLongLongValue];
    NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:name toPath:path success:^{
        self.metadata[@"assetIndexObj"] = parseJSONFromFile(path);
        success();
    }];
    [task resume];
}

- (NSArray *)downloadClientLibraries {
    NSMutableArray *tasks = [NSMutableArray new];
    for (NSDictionary *library in self.metadata[@"libraries"]) {
        NSString *name = library[@"name"];
        if ([library[@"skip"] boolValue]) {
            NSLog(@"[MDCL] Skipped library %@", name);
            continue;
        }

        NSMutableDictionary *artifact = library[@"downloads"][@"artifact"];
        if (artifact == nil && [name containsString:@":"]) {
            NSLog(@"[MCDL] Unknown artifact object for %@, attempting to generate one", name);
            artifact = [[NSMutableDictionary alloc] init];
            NSString *prefix = library[@"url"] == nil ? @"https://libraries.minecraft.net/" : [library[@"url"] stringByReplacingOccurrencesOfString:@"http://" withString:@"https://"];
            NSArray *libParts = [name componentsSeparatedByString:@":"];
            artifact[@"path"] = [NSString stringWithFormat:@"%1$@/%2$@/%3$@/%2$@-%3$@.jar", [libParts[0] stringByReplacingOccurrencesOfString:@"." withString:@"/"], libParts[1], libParts[2]];
            artifact[@"url"] = [NSString stringWithFormat:@"%@%@", prefix, artifact[@"path"]];
            artifact[@"sha1"] = library[@"checksums"][0];
        }

        NSString *path = [NSString stringWithFormat:@"%s/libraries/%@", getenv("GAME_DIR"), artifact[@"path"]];
        NSString *sha = artifact[@"sha1"];
        NSUInteger size = [artifact[@"size"] unsignedLongLongValue];
        NSString *url = artifact[@"url"];
        NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:name toPath:path success:nil];
        if (task) {
            [tasks addObject:task];
        } else if (self.progress.cancelled) {
            return nil;
        }
    }
    return tasks;
}

- (NSArray *)downloadClientAssets {
    NSMutableArray *tasks = [NSMutableArray new];
    NSDictionary *assets = self.metadata[@"assetIndexObj"];
    if (!assets) {
        return @[];
    }
    for (NSString *name in assets[@"objects"]) {
        NSDictionary *object = assets[@"objects"][name];
        NSString *hash = object[@"hash"];
        NSString *pathname = [NSString stringWithFormat:@"%@/%@", [hash substringToIndex:2], hash];
        NSUInteger size = [object[@"size"] unsignedLongLongValue];

        NSString *path;
        if ([assets[@"map_to_resources"] boolValue]) {
            path = [NSString stringWithFormat:@"%s/resources/%@", getenv("GAME_DIR"), name];
        } else {
            path = [NSString stringWithFormat:@"%s/assets/objects/%@", getenv("GAME_DIR"), pathname];
        }

        /* Special case for 1.19+
         * Since 1.19-pre1, setting the window icon on macOS invokes ObjC.
         * However, if an IOException occurs, it won't try to set.
         * We skip downloading the icon file to workaround this. */
        if ([name hasSuffix:@"/minecraft.icns"]) {
            [NSFileManager.defaultManager removeItemAtPath:path error:nil];
            continue;
        }

        NSString *url = [NSString stringWithFormat:@"https://resources.download.minecraft.net/%@", pathname];
        NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:hash altName:name toPath:path success:nil];
        if (task) {
            [tasks addObject:task];
        } else if (self.progress.cancelled) {
            return nil;
        }
    }
    return tasks;
}

- (void)downloadVersion:(NSDictionary *)version {
    [self prepareForDownload];
    [self downloadVersionMetadata:version success:^{
        [self downloadAssetMetadataWithSuccess:^{
            NSArray *libTasks = [self downloadClientLibraries];
            NSArray *assetTasks = [self downloadClientAssets];
            // Drop the 1 byte we set initially
            self.progress.totalUnitCount--;
            self.textProgress.totalUnitCount--;
            if (self.progress.totalUnitCount == 0) {
                // We have nothing to download, invoke completion observer
                self.progress.totalUnitCount = 1;
                self.progress.completedUnitCount = 1;
                self.textProgress.totalUnitCount = 1;
                self.textProgress.completedUnitCount = 1;
                return;
            }
            [libTasks makeObjectsPerformSelector:@selector(resume)];
            [assetTasks makeObjectsPerformSelector:@selector(resume)];
            [self.metadata removeObjectForKey:@"assetIndexObj"];
        }];
    }];
}

#pragma mark - Modpack installation

- (void)importModpackArchiveAtPath:(NSString *)archivePath {
    [self prepareForDownload];
    NSString *extension = archivePath.pathExtension.lowercaseString;
    ModpackAPI *api;
    if ([extension isEqual:@"mrpack"]) {
        api = [ModrinthAPI new];
    } else if ([extension isEqual:@"zip"]) {
        api = [CurseForgeAPI new];
        if (![CurseForgeAPI isConfigured]) {
            [self finishDownloadWithErrorString:@"Add a CurseForge API key in Settings to import CurseForge modpacks."];
            return;
        }
    } else {
        [self finishDownloadWithErrorString:@"Unsupported modpack archive format."];
        return;
    }
    NSString *baseName = archivePath.lastPathComponent.stringByDeletingPathExtension;
    NSString *folder = [[baseName lowercaseString] stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789-_"] invertedSet];
    folder = [[folder componentsSeparatedByCharactersInSet:invalid] componentsJoinedByString:@"_"];
    if (!folder.length) folder = @"imported_modpack";
    NSString *modpackRoot = [NSString stringWithFormat:@"%s/modpack", getenv("GAME_DIR")];
    NSString *baseFolder = folder;
    NSUInteger suffix = 2;
    while ([NSFileManager.defaultManager fileExistsAtPath:[modpackRoot stringByAppendingPathComponent:folder]]) {
        folder = [NSString stringWithFormat:@"%@_%lu", baseFolder, (unsigned long)suffix++];
    }
    NSString *destination = [self beginModpackTransactionWithName:folder];
    if (!destination.length) return;
    if ([api isKindOfClass:ModrinthAPI.class]) {
        [api downloader:self submitDownloadTasksFromPackage:archivePath toPath:destination];
    } else {
        [(CurseForgeAPI *)api submitDownloadTasksFromArchive:archivePath downloader:self toPath:destination];
    }
}

- (void)downloadModpackFromAPI:(ModpackAPI *)api detail:(NSDictionary *)modDetail atIndex:(NSUInteger)selectedVersion {
    [self prepareForDownload];

    NSArray *urls = [modDetail[@"versionUrls"] isKindOfClass:NSArray.class] ? modDetail[@"versionUrls"] : @[];
    NSArray *sizes = [modDetail[@"versionSizes"] isKindOfClass:NSArray.class] ? modDetail[@"versionSizes"] : @[];
    NSArray *hashes = [modDetail[@"versionHashes"] isKindOfClass:NSArray.class] ? modDetail[@"versionHashes"] : @[];
    if (selectedVersion >= urls.count || selectedVersion >= sizes.count || selectedVersion >= hashes.count) {
        [self finishDownloadWithErrorString:@"The selected modpack version is incomplete. Reopen the modpack and choose another version."];
        return;
    }

    NSString *url = [urls[selectedVersion] isKindOfClass:NSString.class] ? urls[selectedVersion] : nil;
    NSNumber *sizeValue = [sizes[selectedVersion] isKindOfClass:NSNumber.class] ? sizes[selectedVersion] : nil;
    NSString *sha = [hashes[selectedVersion] isKindOfClass:NSString.class] ? hashes[selectedVersion] : nil;
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    NSURL *downloadURL = url.length ? [NSURL URLWithString:url] : nil;
    if (![downloadURL.scheme.lowercaseString isEqual:@"https"] || !downloadURL.host.length || !sizeValue || sizeValue.unsignedLongLongValue == 0 || sha.length != 40 || [sha rangeOfCharacterFromSet:hex.invertedSet].location != NSNotFound) {
        [self finishDownloadWithErrorString:@"The selected modpack version has invalid download information."];
        return;
    }

    NSString *rawName = [modDetail[@"title"] isKindOfClass:NSString.class] ? [modDetail[@"title"] lowercaseString] : @"imported_modpack";
    NSString *name = [rawName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789-_"] invertedSet];
    name = [[name componentsSeparatedByCharactersInSet:invalid] componentsJoinedByString:@"_"];
    if (!name.length) name = @"imported_modpack";
    NSString *modpackRoot = [NSString stringWithFormat:@"%s/modpack", getenv("GAME_DIR")];
    NSString *baseName = name;
    NSUInteger suffix = 2;
    while ([NSFileManager.defaultManager fileExistsAtPath:[modpackRoot stringByAppendingPathComponent:name]]) {
        name = [NSString stringWithFormat:@"%@_%lu", baseName, (unsigned long)suffix++];
    }
    NSString *packagePath = [NSTemporaryDirectory() stringByAppendingFormat:@"/%@-%@.zip", name, NSUUID.UUID.UUIDString];
    NSString *stagingPath = [self beginModpackTransactionWithName:name];
    if (!stagingPath.length) return;

    NSURLSessionDownloadTask *task = [self createDownloadTask:url size:sizeValue.unsignedLongLongValue sha:sha altName:nil toPath:packagePath success:^{
        [api downloader:self submitDownloadTasksFromPackage:packagePath toPath:stagingPath];
        [NSFileManager.defaultManager removeItemAtPath:packagePath error:nil];
    }];
    [task resume];
}

#pragma mark - Modpack transaction

- (NSString *)beginModpackTransactionWithName:(NSString *)name {
    NSString *root = [NSString stringWithFormat:@"%s/modpack", getenv("GAME_DIR")];
    NSError *error;
    if (![NSFileManager.defaultManager createDirectoryAtPath:root withIntermediateDirectories:YES attributes:nil error:&error]) {
        [self finishDownloadWithErrorString:error.localizedDescription ?: @"Unable to create the modpack directory."];
        return nil;
    }
    NSString *baseName = name.length ? name : @"imported_modpack";
    NSString *finalName = baseName;
    NSUInteger suffix = 2;
    while ([NSFileManager.defaultManager fileExistsAtPath:[root stringByAppendingPathComponent:finalName]]) {
        finalName = [NSString stringWithFormat:@"%@_%lu", baseName, (unsigned long)suffix++];
    }
    self.modpackFinalPath = [root stringByAppendingPathComponent:finalName];
    self.modpackStagingPath = [root stringByAppendingPathComponent:[NSString stringWithFormat:@".%@.staging-%@", finalName, NSUUID.UUID.UUIDString]];
    self.modpackPendingDownloadCount = 0;
    self.modpackCompletedDownloadCount = 0;
    self.modpackDownloadQueueSealed = NO;
    self.modpackProgressFinalized = NO;
    if (![NSFileManager.defaultManager createDirectoryAtPath:self.modpackStagingPath withIntermediateDirectories:YES attributes:nil error:&error]) {
        [self finishDownloadWithErrorString:error.localizedDescription ?: @"Unable to create a staging directory for the modpack."];
        self.modpackStagingPath = nil;
        self.modpackFinalPath = nil;
        return nil;
    }
    return self.modpackStagingPath;
}

- (void)setPendingModpackProfileName:(NSString *)name versionID:(NSString *)versionID iconData:(NSData *)iconData {
    self.pendingProfileName = name.length ? name : @"Imported Modpack";
    self.pendingVersionID = versionID ?: @"";
    self.pendingIconData = iconData;
}

- (void)finishModpackDownloadScheduling {
    @synchronized (self) {
        if (!self.modpackStagingPath.length || self.modpackDownloadQueueSealed) return;
        self.modpackDownloadQueueSealed = YES;
        [self updateModpackDownloadCompletion];
    }
}

- (void)markModpackDownloadCompleted {
    @synchronized (self) {
        if (!self.modpackStagingPath.length) return;
        self.modpackCompletedDownloadCount++;
        [self updateModpackDownloadCompletion];
    }
}

- (void)updateModpackDownloadCompletion {
    if (!self.modpackStagingPath.length || !self.modpackDownloadQueueSealed || self.modpackProgressFinalized) return;
    if (self.modpackCompletedDownloadCount < self.modpackPendingDownloadCount) return;

    self.modpackProgressFinalized = YES;
    if (self.progress.totalUnitCount > 1) {
        self.progress.totalUnitCount--;
        self.textProgress.totalUnitCount = self.progress.totalUnitCount;
    } else {
        self.progress.totalUnitCount = 1;
        self.progress.completedUnitCount = 1;
        self.textProgress.totalUnitCount = 1;
        self.textProgress.completedUnitCount = 1;
    }
}

- (BOOL)completeModpackInstallation {
    if (!self.modpackStagingPath.length || !self.modpackFinalPath.length) return YES;

    @synchronized (self) {
        if (!self.modpackDownloadQueueSealed ||
            self.modpackCompletedDownloadCount < self.modpackPendingDownloadCount ||
            !self.modpackProgressFinalized) {
            return NO;
        }

        NSFileManager *manager = NSFileManager.defaultManager;
        NSString *stagingPath = self.modpackStagingPath;
        NSString *finalPath = self.modpackFinalPath;
        NSError *error;
        if ([manager fileExistsAtPath:finalPath]) {
            error = [NSError errorWithDomain:NSCocoaErrorDomain
                                        code:NSFileWriteFileExistsError
                                    userInfo:@{NSLocalizedDescriptionKey: @"A modpack with this folder name already exists."}];
        } else if (![manager moveItemAtPath:stagingPath toPath:finalPath error:&error]) {
            error = error ?: [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
        }

        if (error) {
            [manager removeItemAtPath:stagingPath error:nil];
            self.modpackStagingPath = nil;
            self.modpackFinalPath = nil;
            [self finishDownloadWithErrorString:error.localizedDescription ?: @"Unable to finalize the modpack installation."];
            return NO;
        }

        PLProfiles *profiles = PLProfiles.current;
        NSString *baseName = self.pendingProfileName.length ? self.pendingProfileName : finalPath.lastPathComponent;
        NSString *profileName = baseName;
        NSUInteger suffix = 2;
        while (profiles.profiles[profileName]) profileName = [NSString stringWithFormat:@"%@ (%lu)", baseName, (unsigned long)suffix++];
        NSMutableDictionary *profile = [@{@"gameDir": [NSString stringWithFormat:@"modpack/%@", finalPath.lastPathComponent], @"name": profileName, @"lastVersionId": self.pendingVersionID ?: @""} mutableCopy];
        if (self.pendingIconData.length) profile[@"icon"] = [NSString stringWithFormat:@"data:image/png;base64,%@", [self.pendingIconData base64EncodedStringWithOptions:0]];
        profiles.profiles[profileName] = profile;
        profiles.selectedProfileName = profileName;
        self.modpackStagingPath = nil;
        self.modpackFinalPath = nil;
        return YES;
    }
}

#pragma mark - Utilities

- (void)prepareForDownload {
    // Create a fake progress which is used to update completedUnitCount properly
    // (completedUnitCount does not update unless subprogress completes)
    self.textProgress = [NSProgress new];
    self.textProgress.kind = NSProgressKindFile;
    self.textProgress.fileOperationKind = NSProgressFileOperationKindDownloading;
    self.textProgress.totalUnitCount = -1;

    self.progress = [NSProgress new];
    // Push 1 byte so it won't accidentally finish after downloading assets index
    self.progress.totalUnitCount = 1;
    [self.fileList removeAllObjects];
    [self.progressList removeAllObjects];
}

- (void)cancelDownload {
    if (self.progress.cancelled || self.progress.finished) return;

    [self.progress cancel];
    if (self.modpackStagingPath.length) {
        [NSFileManager.defaultManager removeItemAtPath:self.modpackStagingPath error:nil];
    }
    self.modpackStagingPath = nil;
    self.modpackFinalPath = nil;
    [self.manager invalidateSessionCancelingTasks:YES resetSession:YES];

    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.handleError) self.handleError();
    });
}

- (void)finishDownloadWithErrorString:(NSString *)error {
    [self.progress cancel];
    if (self.modpackStagingPath.length) [NSFileManager.defaultManager removeItemAtPath:self.modpackStagingPath error:nil];
    self.modpackStagingPath = nil;
    self.modpackFinalPath = nil;
    [self.manager invalidateSessionCancelingTasks:YES resetSession:YES];
    dispatch_async(dispatch_get_main_queue(), ^{
        showDialog(localize(@"Error", nil), error);
        if (self.handleError) self.handleError();
    });
}

- (void)finishDownloadWithError:(NSError *)error file:(NSString *)file {
    NSString *errorStr = [NSString stringWithFormat:localize(@"launcher.mcl.error_download", NULL), file, error.localizedDescription];
    NSLog(@"[MCDL] Error: %@ %@", errorStr, NSThread.callStackSymbols);
    [self finishDownloadWithErrorString:errorStr];
}

// Check if the account has permission to download
- (BOOL)checkAccessWithDialog:(BOOL)show {
    // for now
    BOOL accessible = [BaseAuthenticator.current.authData[@"username"] hasPrefix:@"Demo."] || BaseAuthenticator.current.authData[@"xboxGamertag"] != nil;
    if (!accessible) {
        [self.progress cancel];
        if (show) {
            [self finishDownloadWithErrorString:@"Minecraft can't be legally installed when logged in with a local account. Please switch to an online account to continue."];
        }
    }
    return accessible;
}

// Check SHA of the file
- (BOOL)checkSHAIgnorePref:(NSString *)sha forFile:(NSString *)path altName:(NSString *)altName logSuccess:(BOOL)logSuccess {
    if (sha.length == 0) {
        // When sha = skip, only check for file existence
        BOOL existence = [NSFileManager.defaultManager fileExistsAtPath:path];
        if (existence) {
            NSLog(@"[MCDL] Warning: couldn't find SHA for %@, have to assume it's good.", path);
        }
        return existence;
    }

    NSData *data = [NSData dataWithContentsOfFile:path];
    if (data == nil) {
        NSLog(@"[MCDL] SHA1 checker: file doesn't exist: %@", altName ? altName : path.lastPathComponent);
        return NO;
    }

    unsigned char digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *localSHA = [NSMutableString stringWithCapacity:CC_SHA1_DIGEST_LENGTH * 2];
    for(int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
        [localSHA appendFormat:@"%02x", digest[i]];
    }

    BOOL check = [sha.lowercaseString isEqualToString:localSHA];
    if (!check || (getPrefBool(@"general.debug_logging") && logSuccess)) {
        NSLog(@"[MCDL] SHA1 %@ for %@%@",
          (check ? @"passed" : @"failed"), 
          (altName ? altName : path.lastPathComponent),
          (check ? @"" : [NSString stringWithFormat:@" (expected: %@, got: %@)", sha, localSHA]));
    }
    return check;
}

- (BOOL)checkSHA:(NSString *)sha forFile:(NSString *)path altName:(NSString *)altName logSuccess:(BOOL)logSuccess {
    if (getPrefBool(@"general.check_sha")) {
        return [self checkSHAIgnorePref:sha forFile:path altName:altName logSuccess:logSuccess];
    } else {
        return [NSFileManager.defaultManager fileExistsAtPath:path];
    }
}

- (BOOL)checkSHA:(NSString *)sha forFile:(NSString *)path altName:(NSString *)altName {
    return [self checkSHA:sha forFile:path altName:altName logSuccess:altName==nil];
}

@end
