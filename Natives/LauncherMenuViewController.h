#import <UIKit/UIKit.h>

#define sidebarNavController ((UINavigationController *)self.splitViewController.viewControllers[0])
#define sidebarViewController ((LauncherMenuViewController *)sidebarNavController.viewControllers[0])

@interface LauncherMenuCustomItem : NSObject
@property(nonatomic) NSString *title, *imageName;
@property(nonatomic, copy) void (^action)(void);
@property(nonatomic) NSArray<UIViewController *> *vcArray;
@end

@interface LauncherHomeViewController : UIViewController
- (void)refreshProfileInformation;
@end

@interface LauncherMenuViewController : UITableViewController

@property NSString* listPath;
@property(nonatomic) UIButton *accountButton;
@property(nonatomic) UIBarButtonItem *accountBtnItem;
@property(nonatomic) BOOL isInitialVc;
@property(nonatomic) UIView *nexaFooterView;
@property(nonatomic) UILabel *clockLabel;
@property(nonatomic) UILabel *dateLabel;
@property(nonatomic) UILabel *jitStatusLabel;

- (void)restoreHighlightedSelection;
- (void)openOptionAtIndex:(NSUInteger)index;
- (void)selectAccount:(UIButton *)sender;
- (void)updateAccountInfo;
- (UIBarButtonItem *)drawAccountButton;

@end
