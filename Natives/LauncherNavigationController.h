#import <UIKit/UIKit.h>

NSMutableArray<NSDictionary *> *localVersionList, *remoteVersionList;

@interface LauncherNavigationController : UINavigationController

@property(nonatomic) UIProgressView *progressViewMain, *progressViewSub;
@property(nonatomic) UILabel* progressText;

- (void)enterModInstallerWithPath:(NSString *)path hitEnterAfterWindowShown:(BOOL)hitEnter;
- (void)fetchLocalVersionList;
- (void)showVersionPicker;
- (void)showHomeVersionPickerFrom:(UIButton *)sender;
- (void)selectProfileNamed:(NSString *)name;
- (void)launchSelectedVersionFromHome:(UIButton *)sender;
- (void)setInteractionEnabled:(BOOL)enable forDownloading:(BOOL)downloading;
- (void)refreshPlayButtonState;

@end
