#import "installer/FabricUtils.h"
#import "ModpackUtils.h"

@implementation ModpackUtils

+ (void)archive:(UZKArchive *)archive extractDirectory:(NSString *)dir toPath:(NSString *)path error:(NSError *__autoreleasing*)error {
    [self archive:archive extractDirectory:dir fromRoot:@"" toPath:path error:error];
}

+ (void)archive:(UZKArchive *)archive extractDirectory:(NSString *)dir fromRoot:(NSString *)root toPath:(NSString *)path error:(NSError *__autoreleasing*)error {
    NSString *normalizedDir = [dir stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    NSString *prefix = normalizedDir.length ? [normalizedDir stringByAppendingString:@"/"] : @"";
    [archive performOnFilesInArchive:^(UZKFileInfo *fileInfo, BOOL *stop) {
        NSString *archiveName = fileInfo.filename ?: @"";
        if (![archiveName hasPrefix:prefix] || archiveName.length <= prefix.length) return;
        NSString *fileName = [archiveName substringFromIndex:prefix.length];
        NSArray *components = fileName.pathComponents;
        if (fileName.isAbsolutePath || [components containsObject:@".."] || [components containsObject:@"."] || !fileName.length) {
            if (error) *error = [NSError errorWithDomain:@"ModpackArchive" code:1 userInfo:@{NSLocalizedDescriptionKey: @"The modpack contains an unsafe archive path."}];
            *stop = YES;
            return;
        }
        NSString *destItemPath = [[path stringByAppendingPathComponent:fileName] stringByStandardizingPath];
        NSString *rootPath = [path stringByStandardizingPath];
        if (![destItemPath hasPrefix:[rootPath stringByAppendingString:@"/"]]) {
            if (error) *error = [NSError errorWithDomain:@"ModpackArchive" code:2 userInfo:@{NSLocalizedDescriptionKey: @"The modpack archive path is outside the instance directory."}];
            *stop = YES;
            return;
        }
        NSString *destDirPath = fileInfo.isDirectory ? destItemPath : destItemPath.stringByDeletingLastPathComponent;
        BOOL createdDir = [NSFileManager.defaultManager createDirectoryAtPath:destDirPath withIntermediateDirectories:YES attributes:nil error:error];
        if (!createdDir) {
            *stop = YES;
            return;
        }
        if (fileInfo.isDirectory) return;
        NSData *data = [archive extractData:fileInfo error:error];
        BOOL written = data && [data writeToFile:destItemPath options:NSDataWritingAtomic error:error];
        *stop = !written;
        if (written) NSLog(@"[ModpackDL] Extracted %@", archiveName);
    } error:error];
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
