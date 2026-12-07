#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface RendererCrashTracker : NSObject

+ (NSUInteger)consecutiveFailuresForRenderer:(NSString *)renderer;
+ (void)recordLaunchAttemptForRenderer:(NSString *)renderer;
+ (void)markLaunchStableForRenderer:(NSString *)renderer;
+ (void)recordDiagnosticEvent:(NSString *)event;
+ (void)recordCheckpoint:(NSString *)checkpoint;
+ (void)recordMemorySnapshot;
+ (void)beginGameSessionWithDetails:(NSString *)details;
+ (void)endGameSessionWithExitCode:(int)code;
+ (nullable NSURL *)diagnosticReportURL;

@end

NS_ASSUME_NONNULL_END