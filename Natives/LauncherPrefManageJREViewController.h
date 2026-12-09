#import <UIKit/UIKit.h>

@interface LauncherPrefManageJREViewController : UITableViewController

+ (void)prefetchMissingRuntimes;
+ (BOOL)hasInstalledRuntimeForJavaVersion:(NSInteger)version;
+ (void)ensureRuntimeForJavaVersion:(NSInteger)version completion:(void (^)(BOOL success))completion;

@end

