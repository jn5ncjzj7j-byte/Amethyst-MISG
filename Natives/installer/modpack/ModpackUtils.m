#import "installer/FabricUtils.h"
#import "ModpackUtils.h"

@implementation ModpackUtils

+ (void)archive:(UZKArchive *)archive extractDirectory:(NSString *)dir toPath:(NSString *)path error:(NSError *__autoreleasing*)error {
    [self archive:archive extractDirectory:dir fromRoot:@"" toPath:path error:error];
}

+ (void)archive:(UZKArchive *)archive extractDirectory:(NSString *)dir fromRoot:(NSString *)root toPath:(NSString *)path error:(NSError *__autoreleasing*)error {
    NSString *normalizedDir = [dir stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    NSString *prefix = normalizedDir.length ? [normalizedDir stringByAppendingString:@"/"] : @"";
    NSArray<UZKFileInfo *> *entries = [archive listFileInfo:error];
    if (!entries) return;

    NSMutableArray<UZKFileInfo *> *selectedEntries = [NSMutableArray new];
    unsigned long long totalSize = 0;
    const NSUInteger maximumEntryCount = 20000;
    const unsigned long long maximumFileSize = 268435456;
    const unsigned long long maximumTotalSize = 1073741824;

    for (UZKFileInfo *fileInfo in entries) {
        NSString *archiveName = fileInfo.filename ?: @"";
        if (![archiveName hasPrefix:prefix] || archiveName.length <= prefix.length) continue;
        NSString *fileName = [archiveName substringFromIndex:prefix.length];
        NSArray *components = fileName.pathComponents;
        if (!fileName.length || fileName.isAbsolutePath || [fileName containsString:@"\\"] || [fileName containsString:@":"] || [components containsObject:@".."] || [components containsObject:@"."]) {
            if (error) *error = [NSError errorWithDomain:@"ModpackArchive" code:1 userInfo:@{NSLocalizedDescriptionKey: @"The modpack contains an unsafe archive path."}];
            return;
        }
        if (!fileInfo.isDirectory) {
            unsigned long long size = fileInfo.uncompressedSize;
            if (size > maximumFileSize || totalSize > maximumTotalSize - size) {
                if (error) *error = [NSError errorWithDomain:@"ModpackArchive" code:3 userInfo:@{NSLocalizedDescriptionKey: @"The modpack contains files that exceed the safe extraction size limits."}];
                return;
            }
            totalSize += size;
        }
        [selectedEntries addObject:fileInfo];
        if (selectedEntries.count > maximumEntryCount) {
            if (error) *error = [NSError errorWithDomain:@"ModpackArchive" code:4 userInfo:@{NSLocalizedDescriptionKey: @"The modpack contains too many archive entries."}];
            return;
        }
    }

    NSString *rootPath = [path stringByStandardizingPath];
    for (UZKFileInfo *fileInfo in selectedEntries) {
        NSString *archiveName = fileInfo.filename ?: @"";
        NSString *fileName = [archiveName substringFromIndex:prefix.length];
        NSString *destItemPath = [[rootPath stringByAppendingPathComponent:fileName] stringByStandardizingPath];
        if (![destItemPath hasPrefix:[rootPath stringByAppendingString:@"/"]]) {
            if (error) *error = [NSError errorWithDomain:@"ModpackArchive" code:2 userInfo:@{NSLocalizedDescriptionKey: @"The modpack archive path is outside the instance directory."}];
            return;
        }
        NSString *destDirPath = fileInfo.isDirectory ? destItemPath : destItemPath.stringByDeletingLastPathComponent;
        if (![NSFileManager.defaultManager createDirectoryAtPath:destDirPath withIntermediateDirectories:YES attributes:nil error:error]) return;
        if (fileInfo.isDirectory) continue;
        NSData *data = [archive extractData:fileInfo error:error];
        if (!data || data.length > maximumFileSize || ![data writeToFile:destItemPath options:NSDataWritingAtomic error:error]) {
            if (error && !*error) *error = [NSError errorWithDomain:@"ModpackArchive" code:5 userInfo:@{NSLocalizedDescriptionKey: @"A modpack file could not be safely extracted."}];
            return;
        }
        NSLog(@"[ModpackDL] Extracted %@", archiveName);
    }
}

+ (NSDictionary *)infoForDependencies:(NSDictionary *)dependency {
    NSMutableDictionary *info = [NSMutableDictionary new];
    NSString *minecraftVersion = dependency[@"minecraft"];
    if (dependency[@"forge"]) {
        info[@"id"] = [NSString stringWithFormat:@"%@-forge-%@", minecraftVersion, dependency[@"forge"]];
    } else if (dependency[@"fabric-loader"]) {
        info[@"id"] = [NSString stringWithFormat:@"fabric-loader-%@-%@", dependency[@"fabric-loader"], minecraftVersion];
        info[@"json"] = [NSString stringWithFormat:FabricUtils.endpoints[@"Fabric"][@"json"], minecraftVersion, dependency[@"fabric-loader"]];
    } else if (dependency[@"quilt-loader"]) {
        info[@"id"] = [NSString stringWithFormat:@"quilt-loader-%@-%@", dependency[@"quilt-loader"], minecraftVersion];
        info[@"json"] = [NSString stringWithFormat:FabricUtils.endpoints[@"Quilt"][@"json"], minecraftVersion, dependency[@"quilt-loader"]];
    } else if (minecraftVersion.length) {
        info[@"id"] = minecraftVersion;
    }
    return info;
}

@end
