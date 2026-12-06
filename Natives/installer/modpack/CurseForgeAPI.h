#import <Foundation/Foundation.h>
#import "ModpackAPI.h"

@interface CurseForgeAPI : ModpackAPI
- (void)loadDetailsOfMod:(NSMutableDictionary *)item;
- (void)submitDownloadTasksFromArchive:(NSString *)packagePath downloader:(MinecraftResourceDownloadTask *)downloader toPath:(NSString *)destPath;
- (void)downloader:(MinecraftResourceDownloadTask *)downloader submitDownloadTasksFromPackage:(NSString *)packagePath toPath:(NSString *)destPath;
+ (BOOL)isConfigured;
+ (BOOL)isAvailable;
+ (NSString *)apiKey;
+ (BOOL)setAPIKey:(NSString *)key error:(NSError **)error;
+ (NSDictionary *)searchParameters:(NSDictionary *)filters classID:(NSNumber *)classID offset:(NSUInteger)offset;
+ (NSDictionary *)versionFromFile:(NSDictionary *)file;
@end
