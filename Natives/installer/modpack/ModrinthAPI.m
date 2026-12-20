#import "MinecraftResourceDownloadTask.h"
#import "ModrinthAPI.h"
#import "utils.h"
#import "ModrinthSearchFilters.h"
#import "PLProfiles.h"

@implementation ModrinthAPI

- (instancetype)init {
    return [super initWithURL:@"https://api.modrinth.com/v2"];
}

- (NSArray<NSString *> *)modCategories {
    NSArray *records = [self categoriesForContentType:@"mod"];
    return records ? [records valueForKey:@"id"] : nil;
}
- (NSArray<NSDictionary *> *)categoriesForContentType:(NSString *)type {
    id response = [self getEndpoint:@"tag/category" params:nil];
    if (!response) return nil;
    if (![response isKindOfClass:NSArray.class]) {
        self.lastError = [NSError errorWithDomain:@"Modrinth" code:4 userInfo:@{NSLocalizedDescriptionKey: localize(@"content.modrinth.invalid_categories", nil)}];
        return nil;
    }
    NSMutableArray *records = [NSMutableArray new];
    for (NSString *name in [ModrinthSearchFilters categoriesFromTags:response contentType:type]) [records addObject:@{@"id": name, @"slug": name}];
    return records;
}

- (NSMutableArray *)searchModWithFilters:(NSDictionary *)searchFilters previousPageResult:(NSMutableArray *)modrinthSearchResult {
    int limit = 50;

    NSDictionary *params = [ModrinthSearchFilters searchParameters:searchFilters offset:modrinthSearchResult.count limit:limit];
    NSDictionary *response = [self getEndpoint:@"search" params:params];
    if (!response) {
        return nil;
    }

    if (![response isKindOfClass:NSDictionary.class] || ![response[@"hits"] isKindOfClass:NSArray.class]) {
        self.lastError = [NSError errorWithDomain:@"Modrinth" code:1 userInfo:@{NSLocalizedDescriptionKey: localize(@"content.modrinth.invalid_search", nil)}];
        return nil;
    }
    NSMutableArray *result = modrinthSearchResult ? [modrinthSearchResult mutableCopy] : [NSMutableArray new];
    for (NSDictionary *hit in response[@"hits"]) {
        if (![hit isKindOfClass:NSDictionary.class] || ![hit[@"project_id"] isKindOfClass:NSString.class]) continue;
        BOOL isModpack = [hit[@"project_type"] isEqualToString:@"modpack"];
        [result addObject:@{
            @"apiSource": @(1), // Constant MODRINTH
            @"isModpack": @(isModpack),
            @"id": hit[@"project_id"],
            @"provider": @"modrinth",
            @"contentType": [ModrinthSearchFilters contentTypeForFilters:searchFilters],
            @"websiteUrl": [NSString stringWithFormat:@"https://modrinth.com/%@/%@", [ModrinthSearchFilters contentTypeForFilters:searchFilters], hit[@"project_id"]],
            @"title": [hit[@"title"] isKindOfClass:NSString.class] ? hit[@"title"] : @"",
            @"description": [hit[@"description"] isKindOfClass:NSString.class] ? hit[@"description"] : @"",
            @"imageUrl": [hit[@"icon_url"] isKindOfClass:NSString.class] ? hit[@"icon_url"] : @"",
            @"author": [hit[@"author"] isKindOfClass:NSString.class] ? hit[@"author"] : @""
        }.mutableCopy];
    }
    self.reachedLastPage = result.count >= [response[@"total_hits"] unsignedLongValue];
    return result;
}

- (NSArray<NSDictionary *> *)versionsForProject:(NSString *)projectID filters:(NSDictionary *)filters {
    id response = [self getEndpoint:[NSString stringWithFormat:@"project/%@/version", projectID] params:[ModrinthSearchFilters versionParameters:filters]];
    if (!response) return nil;
    if (![response isKindOfClass:NSArray.class]) {
        self.lastError = [NSError errorWithDomain:@"Modrinth" code:2 userInfo:@{NSLocalizedDescriptionKey: localize(@"content.modrinth.invalid_versions", nil)}];
        return nil;
    }
    // Search facets describe projects; only version tags prove this particular version matches both filters.
    return [ModrinthSearchFilters versions:response matchingFilters:filters];
}

- (NSDictionary<NSString *, NSDictionary *> *)versionsForFileHashes:(NSArray<NSString *> *)hashes {
    if (!hashes.count) return @{};
    id response = [self postEndpoint:@"version_files" params:@{@"hashes": hashes, @"algorithm": @"sha1"}];
    if (!response) return nil;
    if (![response isKindOfClass:NSDictionary.class]) {
        self.lastError = [NSError errorWithDomain:@"Modrinth" code:3 userInfo:@{NSLocalizedDescriptionKey: localize(@"content.modrinth.invalid_files", nil)}];
        return nil;
    }
    return response;
}

- (NSDictionary *)projectForID:(NSString *)projectID {
    id item = [self getEndpoint:[@"project/" stringByAppendingString:projectID] params:nil];
    if (![item isKindOfClass:NSDictionary.class] || ![item[@"id"] isKindOfClass:NSString.class]) return nil;
    return @{@"id": item[@"id"], @"provider": @"modrinth", @"contentType": @"mod", @"title": item[@"title"] ?: projectID, @"description": item[@"description"] ?: @"", @"imageUrl": [item[@"icon_url"] isKindOfClass:NSString.class] ? item[@"icon_url"] : @"", @"author": @"", @"websiteUrl": [@"https://modrinth.com/mod/" stringByAppendingString:projectID]};
}
- (NSDictionary *)versionForID:(NSString *)versionID projectID:(NSString *)projectID {
    id item = [self getEndpoint:[@"version/" stringByAppendingString:versionID] params:nil];
    return [item isKindOfClass:NSDictionary.class] && [item[@"id"] isKindOfClass:NSString.class] ? item : nil;
}

- (void)loadDetailsOfMod:(NSMutableDictionary *)item {
    if (![item[@"id"] isKindOfClass:NSString.class] || ![item[@"id"] length]) {
        self.lastError = [NSError errorWithDomain:@"Modrinth" code:5 userInfo:@{NSLocalizedDescriptionKey:@"The selected modpack has an invalid project ID."}];
        return;
    }
    id response = [self getEndpoint:[NSString stringWithFormat:@"project/%@/version", item[@"id"]] params:nil];
    if (![response isKindOfClass:NSArray.class]) {
        if (!self.lastError) self.lastError = [NSError errorWithDomain:@"Modrinth" code:6 userInfo:@{NSLocalizedDescriptionKey:@"Modrinth returned an invalid version list for this modpack."}];
        return;
    }

    NSMutableArray *names = [NSMutableArray new];
    NSMutableArray *mcNames = [NSMutableArray new];
    NSMutableArray *urls = [NSMutableArray new];
    NSMutableArray *hashes = [NSMutableArray new];
    NSMutableArray *sizes = [NSMutableArray new];
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];

    for (id value in response) {
        if (![value isKindOfClass:NSDictionary.class]) continue;
        NSDictionary *version = value;
        NSString *name = [version[@"name"] isKindOfClass:NSString.class] ? version[@"name"] : nil;
        NSArray *files = [version[@"files"] isKindOfClass:NSArray.class] ? version[@"files"] : @[];
        id rawFile = files.firstObject;
        NSDictionary *file = [rawFile isKindOfClass:NSDictionary.class] ? rawFile : nil;
        NSString *url = [file[@"url"] isKindOfClass:NSString.class] ? file[@"url"] : nil;
        NSDictionary *hashesMap = [file[@"hashes"] isKindOfClass:NSDictionary.class] ? file[@"hashes"] : @{};
        NSString *sha = [hashesMap[@"sha1"] isKindOfClass:NSString.class] ? hashesMap[@"sha1"] : nil;
        NSNumber *size = [file[@"size"] isKindOfClass:NSNumber.class] ? file[@"size"] : nil;
        NSURL *downloadURL = [url isKindOfClass:NSString.class] ? [NSURL URLWithString:url] : nil;
        if (!name.length || ![downloadURL.scheme.lowercaseString isEqual:@"https"] || !downloadURL.host.length || sha.length != 40 || [sha rangeOfCharacterFromSet:hex.invertedSet].location != NSNotFound || size.unsignedLongLongValue == 0) continue;

        NSArray *gameVersions = [version[@"game_versions"] isKindOfClass:NSArray.class] ? version[@"game_versions"] : @[];
        [names addObject:name];
        [mcNames addObject:[gameVersions.firstObject isKindOfClass:NSString.class] ? gameVersions.firstObject : @"Unknown Minecraft version"];
        [sizes addObject:size];
        [urls addObject:url];
        [hashes addObject:sha];
    }

    if (!names.count) {
        self.lastError = [NSError errorWithDomain:@"Modrinth" code:7 userInfo:@{NSLocalizedDescriptionKey:@"This modpack has no valid downloadable versions."}];
        return;
    }

    item[@"versionNames"] = names;
    item[@"mcVersionNames"] = mcNames;
    item[@"versionSizes"] = sizes;
    item[@"versionUrls"] = urls;
    item[@"versionHashes"] = hashes;
    item[@"versionDetailsLoaded"] = @(YES);
}

- (void)downloader:(MinecraftResourceDownloadTask *)downloader submitDownloadTasksFromPackage:(NSString *)packagePath toPath:(NSString *)destPath {
    NSError *error;
    UZKArchive *archive = [[UZKArchive alloc] initWithPath:packagePath error:&error];
    if (!archive || error) {
        [downloader finishDownloadWithErrorString:[NSString stringWithFormat:localize(@"content.modpack.error_open", nil), error.localizedDescription ?: @"Invalid archive"]];
        return;
    }

    __block NSDictionary *indexDict;
    __block NSString *archiveRoot = @"";
    __block NSString *indexError = nil;
    [archive performOnFilesInArchive:^(UZKFileInfo *fileInfo, BOOL *stop) {
        NSString *filename = [fileInfo.filename isKindOfClass:NSString.class] ? fileInfo.filename : @"";
        if (![[filename.lastPathComponent lowercaseString] isEqualToString:@"modrinth.index.json"]) return;
        if (fileInfo.isDirectory || fileInfo.uncompressedSize > 4194304) {
            indexError = @"The modrinth.index.json file exceeds the safe size limit.";
            return;
        }
        NSError *readError;
        NSData *candidateData = [archive extractData:fileInfo error:&readError];
        if (!candidateData.length || candidateData.length > 4194304) {
            indexError = readError.localizedDescription;
            return;
        }
        NSError *jsonError;
        id candidate = [NSJSONSerialization JSONObjectWithData:candidateData options:kNilOptions error:&jsonError];
        if (![candidate isKindOfClass:NSDictionary.class] ||
            ![candidate[@"name"] isKindOfClass:NSString.class] ||
            ![candidate[@"files"] isKindOfClass:NSArray.class]) {
            indexError = jsonError.localizedDescription ?: @"The modrinth.index.json file is invalid.";
            return;
        }
        indexDict = candidate;
        archiveRoot = filename.stringByDeletingLastPathComponent;
        if ([archiveRoot isEqualToString:@"."]) archiveRoot = @"";
        *stop = YES;
    } error:&error];

    if (error || !indexDict) {
        NSString *reason = error.localizedDescription ?: indexError ?: @"No valid modrinth.index.json was found anywhere in this archive.";
        [downloader finishDownloadWithErrorString:[NSString stringWithFormat:localize(@"content.modpack.error_index", nil), reason]];
        return;
    }

    PLProfiles *profiles = PLProfiles.current;

    for (id value in indexDict[@"files"]) {
        if (![value isKindOfClass:NSDictionary.class]) continue;
        NSDictionary *indexFile = value;
        NSArray *downloads = [indexFile[@"downloads"] isKindOfClass:NSArray.class] ? indexFile[@"downloads"] : @[];
        NSString *url = nil;
        for (id candidate in downloads) {
            if (![candidate isKindOfClass:NSString.class]) continue;
            NSURL *candidateURL = [NSURL URLWithString:candidate];
            if ([candidateURL.scheme.lowercaseString isEqualToString:@"https"] && candidateURL.host.length) {
                url = candidate;
                break;
            }
        }
        NSString *relativePath = [indexFile[@"path"] isKindOfClass:NSString.class] ? indexFile[@"path"] : @"";
        NSArray *components = relativePath.pathComponents;
        if (!relativePath.length || relativePath.isAbsolutePath || [components containsObject:@".."] || [components containsObject:@"."]) {
            [downloader finishDownloadWithErrorString:@"The modpack contains an unsafe file path."];
            return;
        }
        if (!url.length) continue;
        NSString *path = [[destPath stringByAppendingPathComponent:relativePath] stringByStandardizingPath];
        NSString *rootPath = [destPath stringByStandardizingPath];
        if (![path hasPrefix:[rootPath stringByAppendingString:@"/"]]) {
            [downloader finishDownloadWithErrorString:@"The modpack contains a file outside its instance directory."];
            return;
        }
        NSString *sha = [indexFile[@"hashes"] isKindOfClass:NSDictionary.class] && [indexFile[@"hashes"][@"sha1"] isKindOfClass:NSString.class] ? indexFile[@"hashes"][@"sha1"] : nil;
        NSUInteger size = [indexFile[@"fileSize"] respondsToSelector:@selector(unsignedLongLongValue)] ? [indexFile[@"fileSize"] unsignedLongLongValue] : 0;
        NSURLSessionDownloadTask *task = [downloader createDownloadTask:url size:size sha:sha altName:nil toPath:path];
        if (task) {
            [downloader.fileList addObject:relativePath];
            [task resume];
        } else if (downloader.progress.cancelled) {
            return;
        }
    }

    NSString *overridesPath = [archiveRoot stringByAppendingPathComponent:@"overrides"];
    NSString *clientOverridesPath = [archiveRoot stringByAppendingPathComponent:@"client-overrides"];
    if (archiveRoot.length) [ModpackUtils archive:archive extractDirectory:@"overrides" fromRoot:@"" toPath:destPath error:&error];
    if (!error) [ModpackUtils archive:archive extractDirectory:overridesPath fromRoot:archiveRoot toPath:destPath error:&error];
    if (error) {
        [downloader finishDownloadWithErrorString:[NSString stringWithFormat:localize(@"content.modpack.error_overrides", nil), error.localizedDescription]];
        return;
    }

    if (!error && archiveRoot.length) [ModpackUtils archive:archive extractDirectory:@"client-overrides" fromRoot:@"" toPath:destPath error:&error];
    if (!error) [ModpackUtils archive:archive extractDirectory:clientOverridesPath fromRoot:archiveRoot toPath:destPath error:&error];
    if (error) {
        [downloader finishDownloadWithErrorString:[NSString stringWithFormat:localize(@"content.modpack.error_client_overrides", nil), error.localizedDescription]];
        return;
    }

    if (downloader.progressList.count) {
        downloader.progress.totalUnitCount--;
        downloader.textProgress.totalUnitCount--;
    } else {
        downloader.progress.totalUnitCount = 1;
        downloader.progress.completedUnitCount = 1;
        downloader.textProgress.totalUnitCount = 1;
        downloader.textProgress.completedUnitCount = 1;
    }

    [NSFileManager.defaultManager removeItemAtPath:packagePath error:nil];

    NSDictionary<NSString *, NSString *> *depInfo = [ModpackUtils infoForDependencies:[indexDict[@"dependencies"] isKindOfClass:NSDictionary.class] ? indexDict[@"dependencies"] : @{}];
    if (depInfo[@"json"]) {
        NSString *jsonPath = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), depInfo[@"id"]];
        NSURLSessionDownloadTask *task = [downloader createDownloadTask:depInfo[@"json"] size:0 sha:nil altName:nil toPath:jsonPath];
        [task resume];
    }

    NSString *profileName = [indexDict[@"name"] isKindOfClass:NSString.class] ? indexDict[@"name"] : @"Imported Modpack";
    NSString *baseProfileName = profileName;
    NSUInteger profileSuffix = 2;
    while (profiles.profiles[profileName]) profileName = [NSString stringWithFormat:@"%@ (%lu)", baseProfileName, (unsigned long)profileSuffix++];
    NSString *tmpIconPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"icon.png"];
    profiles.profiles[profileName] = @{
        @"gameDir": [NSString stringWithFormat:@"modpack/%@", destPath.lastPathComponent],
        @"name": profileName,
        @"lastVersionId": depInfo[@"id"] ?: @""
    }.mutableCopy;
    NSData *iconData = [NSData dataWithContentsOfFile:tmpIconPath];
    if (iconData.length) profiles.profiles[profileName][@"icon"] = [NSString stringWithFormat:@"data:image/png;base64,%@", [iconData base64EncodedStringWithOptions:0]];
    profiles.selectedProfileName = profileName;
}
@end
