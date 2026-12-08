#import <UIKit/UIKit.h>

@interface LauncherPrefManageJREViewController : UITableViewController

+ (void)prefetchMissingRuntimes;
+ (void)ensureRuntimeForJavaVersion:(NSInteger)version completion:(void (^)(BOOL success))completion;

@end

