#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "authenticator/BaseAuthenticator.h"
#import "AFNetworking.h"
#import "ALTServerConnection.h"
#import "CustomControlsViewController.h"
#import "DownloadProgressViewController.h"
#import "JavaGUIViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "LauncherPrefManageJREViewController.h"
#import "MinecraftResourceDownloadTask.h"
#import "MinecraftResourceUtils.h"
#import "PickTextField.h"
#import "PLProfiles.h"
#import "UIKit+AFNetworking.h"
#import "UIKit+hook.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

#import <objc/runtime.h>
#include <sys/time.h>

#define AUTORESIZE_MASKS UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin

static void *ProgressObserverContext = &ProgressObserverContext;

@interface NEXAHomeVersionTextField : PickTextField
@end

@implementation NEXAHomeVersionTextField

- (BOOL)becomeFirstResponder {
    [self sendActionsForControlEvents:UIControlEventEditingDidBegin];
    return NO;
}

@end

@interface NEXAVersionPickerViewController : UITableViewController <UITextFieldDelegate>
@property(nonatomic) NSDictionary<NSString *, NSDictionary *> *profiles;
@property(nonatomic) NSArray<NSString *> *profileNames;
@property(nonatomic) NSArray<NSString *> *visibleNames;
@property(nonatomic) NSString *selectedProfileName;
@property(nonatomic) UITextField *searchField;
@property(nonatomic) UIView *searchHeader;
@property(nonatomic, copy) void (^selectionHandler)(NSString *name);
@end

@implementation NEXAVersionPickerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Select version";
    self.view.backgroundColor = [UIColor colorWithRed:10.0/255.0 green:9.0/255.0 blue:23.0/255.0 alpha:1.0];
    self.tableView.backgroundColor = self.view.backgroundColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.contentInset = UIEdgeInsetsMake(8, 0, 20, 0);
    self.tableView.rowHeight = 82;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.visibleNames = self.profileNames ?: @[];
    self.searchHeader = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 64)];
    self.searchField = [UITextField new];
    self.searchField.frame = CGRectMake(16, 8, MAX(0, CGRectGetWidth(self.searchHeader.bounds) - 32), 48);
    self.searchField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.searchField.delegate = self;
    self.searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Search profiles or Minecraft versions" attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.90 alpha:1.0]}];
    self.searchField.textColor = UIColor.whiteColor;
    self.searchField.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    self.searchField.tintColor = [UIColor colorWithRed:190.0/255.0 green:145.0/255.0 blue:255.0/255.0 alpha:1.0];
    self.searchField.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.searchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.searchField.returnKeyType = UIReturnKeySearch;
    self.searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.searchField.backgroundColor = [UIColor colorWithRed:19.0/255.0 green:17.0/255.0 blue:38.0/255.0 alpha:1.0];
    self.searchField.layer.cornerRadius = 11;
    self.searchField.layer.borderWidth = 1;
    self.searchField.layer.borderColor = [UIColor colorWithRed:65.0/255.0 green:51.0/255.0 blue:102.0/255.0 alpha:1.0].CGColor;
    UIView *searchInset = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 40, 48)];
    UIImageView *searchIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    searchIcon.tintColor = [UIColor colorWithRed:174.0/255.0 green:137.0/255.0 blue:235.0/255.0 alpha:1.0];
    searchIcon.frame = CGRectMake(13, 15, 18, 18);
    [searchInset addSubview:searchIcon];
    self.searchField.leftView = searchInset;
    self.searchField.leftViewMode = UITextFieldViewModeAlways;
    [self.searchField addTarget:self action:@selector(filterProfiles:) forControlEvents:UIControlEventEditingChanged];
    [self.searchHeader addSubview:self.searchField];
    self.tableView.tableHeaderView = self.searchHeader;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect headerFrame = self.searchHeader.frame;
    headerFrame.size.width = self.tableView.bounds.size.width;
    if (!CGRectEqualToRect(headerFrame, self.searchHeader.frame)) {
        self.searchHeader.frame = headerFrame;
        self.searchField.frame = CGRectMake(16, 8, MAX(0, CGRectGetWidth(self.searchHeader.bounds) - 32), 48);
        self.tableView.tableHeaderView = self.searchHeader;
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.visibleNames.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"nexa.profile"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"nexa.profile"];
    NSArray<NSString *> *names = self.visibleNames;
    if (indexPath.row >= names.count) return cell;
    NSString *name = names[indexPath.row];
    id rawProfile = self.profiles[name];
    NSDictionary *profile = [rawProfile isKindOfClass:NSDictionary.class] ? rawProfile : @{};
    NSString *version = [profile[@"lastVersionId"] isKindOfClass:NSString.class] ? profile[@"lastVersionId"] : @"Unknown version";
    BOOL selected = [name isEqualToString:self.selectedProfileName];
    cell.backgroundColor = UIColor.clearColor;
    cell.contentView.backgroundColor = UIColor.clearColor;
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    cell.textLabel.text = name;
    cell.detailTextLabel.text = version;
    cell.imageView.image = [UIImage systemImageNamed:@"cube.transparent.fill"];
    cell.imageView.tintColor = [UIColor colorWithRed:190.0/255.0 green:145.0/255.0 blue:255.0/255.0 alpha:1.0];
    cell.imageView.contentMode = UIViewContentModeScaleAspectFit;
    cell.imageView.layer.cornerRadius = 10;
    cell.imageView.backgroundColor = [UIColor colorWithRed:35.0/255.0 green:27.0/255.0 blue:61.0/255.0 alpha:1.0];
    cell.imageView.clipsToBounds = YES;
    cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryDisclosureIndicator;
    cell.tintColor = [UIColor colorWithRed:190.0/255.0 green:145.0/255.0 blue:255.0/255.0 alpha:1.0];
    UIView *card = [[UIView alloc] initWithFrame:CGRectZero];
    card.backgroundColor = [UIColor colorWithRed:19.0/255.0 green:17.0/255.0 blue:38.0/255.0 alpha:1.0];
    card.layer.cornerRadius = 14;
    card.layer.borderWidth = 1;
    card.layer.borderColor = selected ? [UIColor colorWithRed:135.0/255.0 green:91.0/255.0 blue:207.0/255.0 alpha:1.0].CGColor : [UIColor colorWithRed:54.0/255.0 green:43.0/255.0 blue:91.0/255.0 alpha:1.0].CGColor;
    card.frame = CGRectInset(cell.bounds, 16, 5);
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    cell.backgroundView = card;
    UIView *highlight = [[UIView alloc] initWithFrame:CGRectZero];
    highlight.backgroundColor = [UIColor colorWithRed:49.0/255.0 green:35.0/255.0 blue:77.0/255.0 alpha:1.0];
    highlight.layer.cornerRadius = 14;
    highlight.frame = card.frame;
    highlight.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    cell.selectedBackgroundView = highlight;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSString *> *names = self.visibleNames;
    if (indexPath.row >= names.count) return;
    NSString *name = names[indexPath.row];
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.selectionHandler) self.selectionHandler(name);
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSString *)normalizedSearchValue:(NSString *)value {
    NSString *lower = (value ?: @"").lowercaseString;
    NSMutableString *normalized = [NSMutableString stringWithCapacity:lower.length];
    NSCharacterSet *separators = [NSCharacterSet characterSetWithCharactersInString:@" ._-/\\\\:"];
    for (NSUInteger index = 0; index < lower.length; index++) {
        unichar character = [lower characterAtIndex:index];
        if (![separators characterIsMember:character]) {
            [normalized appendFormat:@"%C", character];
        }
    }
    return normalized;
}

- (void)cancelPicker {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)filterProfiles:(UITextField *)sender {
    NSString *query = [self normalizedSearchValue:sender.text];
    if (!query.length) {
        self.visibleNames = self.profileNames ?: @[];
    } else {
        NSMutableArray<NSString *> *matches = [NSMutableArray array];
        for (NSString *name in self.profileNames) {
            id rawProfile = self.profiles[name];
            NSDictionary *profile = [rawProfile isKindOfClass:NSDictionary.class] ? rawProfile : @{};
            NSString *version = [profile[@"lastVersionId"] isKindOfClass:NSString.class] ? profile[@"lastVersionId"] : @"";
            NSString *searchable = [self normalizedSearchValue:[NSString stringWithFormat:@"%@ %@", name, version]];
            if ([searchable containsString:query]) {
                [matches addObject:name];
            }
        }
        self.visibleNames = matches;
    }
    [self.tableView reloadData];
}

@end

@interface LauncherNavigationController () <UIDocumentPickerDelegate, UIPopoverPresentationControllerDelegate> {
}

@property(nonatomic) MinecraftResourceDownloadTask* task;
@property(nonatomic) UINavigationController* progressVC;
@property(nonatomic) NSArray* globalToolbarItems;
@property(nonatomic) PickTextField* versionTextField;
@property(nonatomic) UIButton* buttonInstall;
@property(nonatomic) UIBarButtonItem* buttonInstallItem;
@property(nonatomic) int profileSelectedAt;
@property(nonatomic) BOOL runtimeDownloadInProgress;
@property(nonatomic) BOOL gameVersionDownloadInProgress;

@end

@implementation LauncherNavigationController

- (void)viewDidLoad
{
    [super viewDidLoad];

    if ([self respondsToSelector:@selector(setNeedsUpdateOfScreenEdgesDeferringSystemGestures)]) {
        [self setNeedsUpdateOfScreenEdgesDeferringSystemGestures];
    }
    UIToolbar *targetToolbar = self.toolbar;
    self.versionTextField = [[NEXAHomeVersionTextField alloc] initWithFrame:CGRectMake(8, 5, MAX(220, targetToolbar.frame.size.width * 0.72 - 12), targetToolbar.frame.size.height - 10)];
    self.progressViewMain = [[UIProgressView alloc] initWithFrame:CGRectMake(0, 0, targetToolbar.frame.size.width, 0)];
    [self.versionTextField addTarget:self.versionTextField action:@selector(resignFirstResponder) forControlEvents:UIControlEventEditingDidEndOnExit];
    self.versionTextField.autoresizingMask = AUTORESIZE_MASKS;
    self.versionTextField.placeholder = @"Select Minecraft version";
    self.versionTextField.backgroundColor = [UIColor colorWithRed:18.0/255.0 green:16.0/255.0 blue:35.0/255.0 alpha:1.0];
    self.versionTextField.textColor = UIColor.whiteColor;
    self.versionTextField.layer.cornerRadius = 9;
    self.versionTextField.layer.borderWidth = 1;
    self.versionTextField.layer.borderColor = [UIColor colorWithRed:83.0/255.0 green:65.0/255.0 blue:132.0/255.0 alpha:1.0].CGColor;
    UIImageView *versionIconView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 34, 34)];
    versionIconView.contentMode = UIViewContentModeScaleAspectFit;
    versionIconView.clipsToBounds = YES;
    self.versionTextField.leftView = versionIconView;
    self.versionTextField.rightView = [[UIImageView alloc] initWithImage:[[UIImage imageNamed:@"SpinnerArrow"] _imageWithSize:CGSizeMake(24, 24)]];
    self.versionTextField.rightView.frame = CGRectMake(0, 0, 32, 32);
    self.versionTextField.leftViewMode = UITextFieldViewModeAlways;
    self.versionTextField.rightViewMode = UITextFieldViewModeAlways;
    self.versionTextField.textAlignment = NSTextAlignmentCenter;

    self.versionTextField.inputView = nil;
    [self.versionTextField addTarget:self action:@selector(showVersionPicker) forControlEvents:UIControlEventEditingDidBegin];
    [self reloadProfileList];

    self.buttonInstall = [UIButton buttonWithType:UIButtonTypeSystem];
    setButtonPointerInteraction(self.buttonInstall);
    [self.buttonInstall setTitle:localize(@"Play", nil) forState:UIControlStateNormal];
    self.buttonInstall.autoresizingMask = AUTORESIZE_MASKS;
    self.buttonInstall.backgroundColor = [UIColor colorWithRed:117.0/255.0 green:49.0/255.0 blue:232.0/255.0 alpha:1.0];
    self.buttonInstall.layer.cornerRadius = 9;
    self.buttonInstall.layer.borderWidth = 1;
    self.buttonInstall.layer.borderColor = [UIColor colorWithRed:174.0/255.0 green:117.0/255.0 blue:255.0/255.0 alpha:1.0].CGColor;
    self.buttonInstall.frame = CGRectMake(targetToolbar.frame.size.width * 0.76, 5, targetToolbar.frame.size.width * 0.23, targetToolbar.frame.size.height - 10);
    self.buttonInstall.tintColor = UIColor.whiteColor;
    self.buttonInstall.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    self.buttonInstall.enabled = NO;
    [self.buttonInstall addTarget:self action:@selector(performInstallOrShowDetails:) forControlEvents:UIControlEventTouchUpInside];
    self.progressViewMain.frame = CGRectMake(10, CGRectGetHeight(self.buttonInstall.bounds) - 5, MAX(0, CGRectGetWidth(self.buttonInstall.bounds) - 20), 3);
    self.progressViewMain.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.progressViewMain.progressTintColor = UIColor.whiteColor;
    self.progressViewMain.trackTintColor = [UIColor colorWithWhite:1 alpha:0.22];
    self.progressViewMain.layer.cornerRadius = 1.5;
    self.progressViewMain.clipsToBounds = YES;
    [self.buttonInstall addSubview:self.progressViewMain];
    [targetToolbar addSubview:self.versionTextField];
    [targetToolbar addSubview:self.buttonInstall];

    self.progressViewMain.autoresizingMask = AUTORESIZE_MASKS;
    self.progressViewMain.hidden = YES;
    self.progressText = [[UILabel alloc] initWithFrame:self.versionTextField.frame];
    self.progressText.adjustsFontSizeToFitWidth = YES;
    self.progressText.autoresizingMask = AUTORESIZE_MASKS;
    self.progressText.font = [self.progressText.font fontWithSize:14];
    self.progressText.textAlignment = NSTextAlignmentCenter;
    self.progressText.textColor = UIColor.whiteColor;
    self.progressText.userInteractionEnabled = NO;
    self.progressText.hidden = YES;
    [targetToolbar addSubview:self.progressText];

    [self fetchRemoteVersionList];
    [self refreshPlayButtonState];
    [LauncherPrefManageJREViewController prefetchMissingRuntimes];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applicationDidBecomeActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self
        selector:@selector(receiveNotification:) 
        name:@"InstallModpack"
        object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(receiveNotification:) name:@"ImportModpackArchive" object:nil];

    if ([BaseAuthenticator.current isKindOfClass:MicrosoftAuthenticator.class]) {
        // Perform token refreshment on startup
        [self setInteractionEnabled:NO forDownloading:NO];
        id callback = ^(id status, BOOL success) {
            status = [status description];
            self.progressText.text = status;
            if (status == nil) {
                [self setInteractionEnabled:YES forDownloading:NO];
            } else if (!success) {
                showDialog(localize(@"Error", nil), status);
            }
        };
        [BaseAuthenticator.current refreshTokenWithCallback:callback];
    }
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
    [LauncherPrefManageJREViewController prefetchMissingRuntimes];
    [self refreshPlayButtonState];
}

- (void)setViewControllers:(NSArray<UIViewController *> *)viewControllers animated:(BOOL)animated {
    [super setViewControllers:viewControllers animated:animated];
    if (!viewControllers.firstObject.toolbarItems && self.globalToolbarItems) {
        viewControllers.firstObject.toolbarItems = self.globalToolbarItems;
    }
}

- (BOOL)isVersionInstalled:(NSString *)versionId {
    NSString *localPath = [NSString stringWithFormat:@"%s/versions/%@", getenv("GAME_DIR"), versionId];
    BOOL isDirectory;
    [NSFileManager.defaultManager fileExistsAtPath:localPath isDirectory:&isDirectory];
    return isDirectory;
}

- (void)fetchLocalVersionList {
    if (!localVersionList) {
        localVersionList = [NSMutableArray new];
    }
    [localVersionList removeAllObjects];

    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *versionPath = [NSString stringWithFormat:@"%s/versions/", getenv("GAME_DIR")];
    NSArray *list = [fileManager contentsOfDirectoryAtPath:versionPath error:Nil];
    for (NSString *versionId in list) {
        if (![self isVersionInstalled:versionId]) continue;
        [localVersionList addObject:@{
            @"id": versionId,
            @"type": @"custom"
        }];
    }
}

- (void)fetchRemoteVersionList {
    [(id)(self.buttonInstall ?: self.buttonInstallItem) setEnabled:NO];
    NSArray<NSString *> *endpoints = @[
        @"https://piston-meta.mojang.com/mc/game/version_manifest_v2.json",
        @"https://launchermeta.mojang.com/mc/game/version_manifest_v2.json"
    ];
    __block void (^tryEndpoint)(NSUInteger);
    tryEndpoint = ^(NSUInteger index) {
        if (index >= endpoints.count) {
            NSDebugLog(@"[VersionList] All Mojang version manifest endpoints failed");
            self.buttonInstall.enabled = NO;
            [self refreshPlayButtonState];
            tryEndpoint = nil;
            return;
        }
        AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
        manager.requestSerializer.timeoutInterval = 25;
        [manager GET:endpoints[index] parameters:nil headers:nil progress:^(NSProgress * _Nonnull progress) {
            self.progressViewMain.progress = progress.fractionCompleted;
        } success:^(NSURLSessionTask *task, NSDictionary *responseObject) {
            NSArray *versions = [responseObject[@"versions"] isKindOfClass:NSArray.class] ? responseObject[@"versions"] : nil;
            NSDictionary *latest = [responseObject[@"latest"] isKindOfClass:NSDictionary.class] ? responseObject[@"latest"] : nil;
            if (!versions.count || ![latest[@"release"] isKindOfClass:NSString.class] || ![latest[@"snapshot"] isKindOfClass:NSString.class]) {
                NSDebugLog(@"[VersionList] Invalid version manifest from %@", endpoints[index]);
                tryEndpoint(index + 1);
                return;
            }
            remoteVersionList = @[
                @{@"id": @"latest-release", @"type": @"release"},
                @{@"id": @"latest-snapshot", @"type": @"snapshot"}
            ].mutableCopy;
            [remoteVersionList addObjectsFromArray:versions];
            setPrefObject(@"internal.latest_version", latest);
            NSDebugLog(@"[VersionList] Loaded %lu Minecraft versions from %@", (unsigned long)remoteVersionList.count, endpoints[index]);
            [self refreshPlayButtonState];
            tryEndpoint = nil;
        } failure:^(NSURLSessionTask *operation, NSError *error) {
            NSDebugLog(@"[VersionList] %@ failed: %@", endpoints[index], error.localizedDescription);
            tryEndpoint(index + 1);
        }];
    };
    tryEndpoint(0);
}

// Invoked by: startup, instance change event
- (void)reloadProfileList {
    // Reload local version list
    [self fetchLocalVersionList];
    // Reload launcher_profiles.json
    [PLProfiles updateCurrent];
    NSString *selectedName = PLProfiles.current.selectedProfileName;
    NSDictionary *selectedProfile = PLProfiles.current.profiles[selectedName];
    self.profileSelectedAt = (int)[PLProfiles.current.profiles.allKeys indexOfObject:selectedName];
    if (selectedProfile && selectedName.length) {
        self.versionTextField.text = selectedName;
        [self updateVersionFieldIconForProfile:selectedProfile];
    }
    [self refreshPlayButtonState];
}

- (NSInteger)requiredJavaVersionForSelectedProfile {
    NSDictionary *profile = PLProfiles.current.profiles[self.versionTextField.text];
    NSString *versionId = [profile[@"lastVersionId"] isKindOfClass:NSString.class] ? profile[@"lastVersionId"] : nil;
    if (!versionId.length) return 0;
    if ([versionId isEqualToString:@"latest-release"] || [versionId isEqualToString:@"latest-snapshot"]) {
        NSDictionary *latest = getPrefObject(@"internal.latest_version");
        NSString *key = [versionId isEqualToString:@"latest-release"] ? @"release" : @"snapshot";
        if ([latest[key] isKindOfClass:NSString.class]) versionId = latest[key];
    }
    NSString *metadataPath = [NSString stringWithFormat:@"%s/versions/%@/%@.json", getenv("GAME_DIR"), versionId, versionId];
    NSDictionary *metadata = parseJSONFromFile(metadataPath);
    NSDictionary *javaInfo = [metadata[@"javaVersion"] isKindOfClass:NSDictionary.class] ? metadata[@"javaVersion"] : nil;
    if (!javaInfo && [metadata[@"inheritsFrom"] isKindOfClass:NSString.class]) {
        NSString *parent = metadata[@"inheritsFrom"];
        NSString *parentPath = [NSString stringWithFormat:@"%s/versions/%@/%@.json", getenv("GAME_DIR"), parent, parent];
        NSDictionary *parentMetadata = parseJSONFromFile(parentPath);
        javaInfo = [parentMetadata[@"javaVersion"] isKindOfClass:NSDictionary.class] ? parentMetadata[@"javaVersion"] : nil;
    }
    NSInteger requiredJava = [javaInfo[@"majorVersion"] integerValue];
    if (requiredJava == 0) requiredJava = [javaInfo[@"version"] integerValue];
    if (requiredJava < 8) {
        NSArray<NSString *> *parts = [versionId componentsSeparatedByString:@"."];
        NSInteger major = parts.count > 0 ? parts[0].integerValue : 0;
        NSInteger minor = parts.count > 1 ? parts[1].integerValue : 0;
        if (major == 1 && minor > 0 && minor <= 16) requiredJava = 8;
        else if ((major > 26) || (major == 26 && minor >= 1)) requiredJava = 25;
        else requiredJava = 17;
    }
    NSInteger preferredJava = [PLProfiles resolveKeyForCurrentProfile:@"javaVersion"].integerValue;
    if (preferredJava >= requiredJava) requiredJava = preferredJava;
    return requiredJava;
}

- (void)refreshPlayButtonState {
    if (!self.buttonInstall || self.runtimeDownloadInProgress) return;
    if (self.gameVersionDownloadInProgress) {
        [self.buttonInstall setTitle:@"Downloading" forState:UIControlStateNormal];
        self.buttonInstall.enabled = YES;
        self.buttonInstall.userInteractionEnabled = YES;
        self.buttonInstall.alpha = 1.0;
        self.buttonInstall.tintColor = UIColor.whiteColor;
        return;
    }
    NSInteger requiredJava = [self requiredJavaVersionForSelectedProfile];
    BOOL ready = requiredJava >= 8 && [LauncherPrefManageJREViewController hasInstalledRuntimeForJavaVersion:requiredJava];
    UIColor *activeColor = [UIColor colorWithRed:117.0/255.0 green:49.0/255.0 blue:232.0/255.0 alpha:1.0];
    UIColor *inactiveColor = UIColor.systemGrayColor;
    self.buttonInstall.enabled = ready;
    self.buttonInstall.userInteractionEnabled = ready;
    self.buttonInstall.alpha = ready ? 1.0 : 0.78;
    self.buttonInstall.backgroundColor = ready ? activeColor : [inactiveColor colorWithAlphaComponent:0.28];
    self.buttonInstall.layer.borderColor = (ready ? [UIColor colorWithRed:174.0/255.0 green:117.0/255.0 blue:255.0/255.0 alpha:1.0] : inactiveColor).CGColor;
    [self.buttonInstall setTitle:localize(@"Play", nil) forState:UIControlStateNormal];
    self.buttonInstall.tintColor = ready ? UIColor.whiteColor : UIColor.secondaryLabelColor;
}

#pragma mark - Options
- (void)enterCustomControls {
    CustomControlsViewController *vc = [[CustomControlsViewController alloc] init];
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.setDefaultCtrl = ^(NSString *name){
        setPrefObject(@"control.default_ctrl", name);
    };
    vc.getDefaultCtrl = ^{
        return getPrefObject(@"control.default_ctrl");
    };
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)enterModInstaller {
    UIDocumentPickerViewController *documentPicker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[[UTType typeWithMIMEType:@"application/java-archive"]]
        asCopy:NO];
    documentPicker.delegate = self;
    documentPicker.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:documentPicker animated:YES completion:nil];
}

- (void)enterModInstallerWithPath:(NSString *)path hitEnterAfterWindowShown:(BOOL)hitEnter {
    JavaGUIViewController *vc = [[JavaGUIViewController alloc] init];
    vc.filepath = path;
    vc.hitEnterAfterWindowShown = hitEnter;
    if (!vc.requiredJavaVersion) {
        return;
    }
    [self invokeAfterJITEnabled:^{
        vc.modalPresentationStyle = UIModalPresentationFullScreen;
        NSLog(@"[ModInstaller] launching %@", vc.filepath);
        [self presentViewController:vc animated:YES completion:nil];
    }];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentAtURL:(NSURL *)url {
    NSString *extension = url.pathExtension.lowercaseString;
    if (![extension isEqualToString:@"jar"]) {
        showDialog(localize(@"Error", nil), @"Choose a Java .jar mod file.");
        return;
    }
    const char *home = getenv("AME_HOME");
    if (!home) {
        showDialog(localize(@"Error", nil), @"Amethyst's data directory is unavailable.");
        return;
    }
    NSString *destination = [NSString stringWithFormat:@"%s/imports/%@.jar", home, NSUUID.UUID.UUIDString];
    [self setInteractionEnabled:NO forDownloading:YES];
    NEXACopyImportedFile(url, destination, ^(NSURL *copiedURL, NSError *error) {
        [self setInteractionEnabled:YES forDownloading:YES];
        if (error || !copiedURL) {
            showDialog(localize(@"Error", nil), error.localizedDescription ?: @"Could not import the selected mod.");
            return;
        }
        [self enterModInstallerWithPath:copiedURL.path hitEnterAfterWindowShown:NO];
    });
}

- (void)setInteractionEnabled:(BOOL)enabled forDownloading:(BOOL)downloading {
    BOOL showingDownloadProgress = downloading && !enabled;
    self.runtimeDownloadInProgress = showingDownloadProgress;
    self.versionTextField.hidden = showingDownloadProgress;
    self.versionTextField.alpha = 1.0;
    self.versionTextField.enabled = enabled || downloading;
    self.progressText.hidden = !showingDownloadProgress;
    self.progressViewMain.hidden = !showingDownloadProgress;
    if (!showingDownloadProgress) self.progressText.text = nil;
    if (showingDownloadProgress) {
        [self.buttonInstall setTitle:@"Downloading" forState:UIControlStateNormal];
        self.buttonInstall.enabled = NO;
        self.buttonInstall.userInteractionEnabled = NO;
        self.buttonInstall.backgroundColor = [UIColor.systemGrayColor colorWithAlphaComponent:0.28];
        self.buttonInstall.layer.borderColor = UIColor.systemGrayColor.CGColor;
        self.buttonInstall.tintColor = UIColor.secondaryLabelColor;
    } else if (!enabled) {
        self.buttonInstall.enabled = NO;
        self.buttonInstall.userInteractionEnabled = NO;
    } else {
        [self refreshPlayButtonState];
    }
    UIApplication.sharedApplication.idleTimerDisabled = !enabled && !downloading;
}

- (void)setGameVersionDownloadInProgress:(BOOL)downloading {
    _gameVersionDownloadInProgress = downloading;
    self.versionTextField.hidden = NO;
    self.versionTextField.enabled = YES;
    self.versionTextField.userInteractionEnabled = YES;
    self.progressText.hidden = YES;
    self.progressText.text = nil;
    self.progressViewMain.hidden = !downloading;
    if (downloading) {
        [self.buttonInstall setTitle:@"Downloading" forState:UIControlStateNormal];
        self.buttonInstall.enabled = YES;
        self.buttonInstall.userInteractionEnabled = YES;
        self.buttonInstall.alpha = 1.0;
        self.buttonInstall.tintColor = UIColor.whiteColor;
    } else {
        self.progressViewMain.observedProgress = nil;
        [self refreshPlayButtonState];
    }
}

- (void)launchMinecraft:(UIButton *)sender {
    if (!self.versionTextField.hasText) {
        [self.versionTextField becomeFirstResponder];
        return;
    }

    NSDictionary *selectedProfile = PLProfiles.current.profiles[self.versionTextField.text];
    NSString *selectedVersionId = selectedProfile[@"lastVersionId"];
    if (![selectedVersionId isKindOfClass:NSString.class] || selectedVersionId.length == 0) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Select a version" message:@"Choose a valid Minecraft version before launching." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }

    if (BaseAuthenticator.current == nil) {
        // Present the account selector if none selected
        UIViewController *view = [(UINavigationController *)self.splitViewController.viewControllers[0]
        viewControllers][0];
        [view performSelector:@selector(selectAccount:) withObject:sender];
        return;
    }

    [self setGameVersionDownloadInProgress:YES];

    NSString *versionId = PLProfiles.current.profiles[self.versionTextField.text][@"lastVersionId"];
    NSDictionary *object = [remoteVersionList filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"(id == %@)", versionId]].firstObject;
    if (!object) {
        object = @{
            @"id": versionId,
            @"type": @"custom"
        };
    }

    self.task = [MinecraftResourceDownloadTask new];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        __weak LauncherNavigationController *weakSelf = self;
        self.task.handleError = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf setGameVersionDownloadInProgress:NO];
                weakSelf.task = nil;
                weakSelf.progressVC = nil;
            });
        };
        [self.task downloadVersion:object];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.progressViewMain.hidden = NO;
            self.progressViewMain.observedProgress = self.task.progress;
            [self.task.progress addObserver:self
                forKeyPath:@"fractionCompleted"
                options:NSKeyValueObservingOptionInitial
                context:ProgressObserverContext];
        });
    });
}

- (void)showVersionPicker {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self showVersionPicker];
        });
        return;
    }
    self.toolbarHidden = NO;
    [self.view layoutIfNeeded];
    [self.versionTextField resignFirstResponder];
    [self showHomeVersionPickerFrom:self.versionTextField];
}

- (void)updateVersionFieldIconForProfile:(NSDictionary *)profile {
    UIImageView *imageView = (UIImageView *)self.versionTextField.leftView;
    if (![imageView isKindOfClass:UIImageView.class]) return;
    imageView.contentMode = UIViewContentModeScaleAspectFit;
    imageView.clipsToBounds = YES;
    UIImage *fallback = [[UIImage imageNamed:@"DefaultProfile"] _imageWithSize:CGSizeMake(28, 28)];
    NSString *iconValue = [profile[@"icon"] isKindOfClass:NSString.class] ? profile[@"icon"] : nil;
    if ([iconValue hasPrefix:@"data:image/"] && [iconValue containsString:@","]) {
        NSString *encoded = [iconValue componentsSeparatedByString:@","].lastObject;
        NSData *imageData = [[NSData alloc] initWithBase64EncodedString:encoded options:NSDataBase64DecodingIgnoreUnknownCharacters];
        UIImage *profileImage = imageData.length ? [UIImage imageWithData:imageData] : nil;
        imageView.image = profileImage ? [profileImage _imageWithSize:CGSizeMake(28, 28)] : fallback;
        return;
    }
    NSURL *iconURL = iconValue.length ? [NSURL URLWithString:iconValue] : nil;
    if ([iconURL.scheme.lowercaseString isEqualToString:@"https"] || [iconURL.scheme.lowercaseString isEqualToString:@"http"]) {
        [imageView setImageWithURL:iconURL placeholderImage:fallback];
    } else {
        imageView.image = fallback;
    }
}

- (void)selectProfileNamed:(NSString *)name {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self selectProfileNamed:name];
        });
        return;
    }
    NSDictionary *profile = PLProfiles.current.profiles[name];
    if (![profile isKindOfClass:NSDictionary.class]) return;
    PLProfiles.current.selectedProfileName = name;
    self.versionTextField.text = name;
    self.profileSelectedAt = (int)[PLProfiles.current.profiles.allKeys indexOfObject:name];
    [self updateVersionFieldIconForProfile:profile];
    [self refreshPlayButtonState];
    UIViewController *home = self.viewControllers.lastObject;
    if ([home isKindOfClass:LauncherHomeViewController.class]) {
        [(LauncherHomeViewController *)home refreshProfileInformation];
    }
}

- (void)showHomeVersionPickerFrom:(UIView *)sender {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self showHomeVersionPickerFrom:sender];
        });
        return;
    }
    NSDictionary *profiles = PLProfiles.current.profiles ?: @{};
    NSArray<NSString *> *names = [[profiles allKeys] sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    if (names.count == 0) {
        UIAlertController *emptyAlert = [UIAlertController alertControllerWithTitle:@"No versions" message:@"Create a Minecraft profile first." preferredStyle:UIAlertControllerStyleAlert];
        [emptyAlert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:emptyAlert animated:YES completion:nil];
        return;
    }
    NEXAVersionPickerViewController *picker = [[NEXAVersionPickerViewController alloc] initWithStyle:UITableViewStylePlain];
    picker.profiles = profiles;
    picker.profileNames = names;
    picker.selectedProfileName = PLProfiles.current.selectedProfileName;
    __weak typeof(self) weakSelf = self;
    picker.selectionHandler = ^(NSString *name) {
        [weakSelf selectProfileNamed:name];
    };
    UINavigationController *pickerNavigation = [[UINavigationController alloc] initWithRootViewController:picker];
    pickerNavigation.modalPresentationStyle = UIModalPresentationFormSheet;
    pickerNavigation.preferredContentSize = CGSizeMake(MIN(560, MAX(360, CGRectGetWidth(self.view.bounds) - 48)), MIN(680, 56 + MIN(names.count, 8) * 60 + 100));
    pickerNavigation.navigationBar.tintColor = [UIColor colorWithRed:190.0/255.0 green:145.0/255.0 blue:255.0/255.0 alpha:1.0];
    picker.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:picker action:@selector(cancelPicker)];
    [self presentViewController:pickerNavigation animated:YES completion:nil];
}

- (void)launchSelectedVersionFromHome:(UIButton *)sender {
    if (!self.versionTextField.hasText) {
        [self showHomeVersionPickerFrom:sender];
        return;
    }
    [self performInstallOrShowDetails:sender];
}

- (void)performInstallOrShowDetails:(id)sender {
    BOOL usesBarButtonItem = [sender isKindOfClass:UIBarButtonItem.class];
    if (self.task) {
        if (!self.progressVC) {
            UIViewController *vc = [[DownloadProgressViewController alloc] initWithTask:self.task];
            self.progressVC = [[UINavigationController alloc] initWithRootViewController:vc];
            self.progressVC.modalPresentationStyle = UIModalPresentationPopover;
        } else if (self.progressVC.popoverPresentationController._isDismissing) {
            // FIXME: stock bug? it crashes when users dismisses and presents this vc too fast
            // "UIPopoverPresentationController () should have a non-nil sourceView or barButtonItem set before the presentation occurs."
            return;
        }
        
        if (usesBarButtonItem) {
            self.progressVC.popoverPresentationController.barButtonItem = sender;
        } else {
            self.progressVC.popoverPresentationController.sourceView = sender;
        }
        [self presentViewController:self.progressVC animated:YES completion:nil];
    } else {
        if (usesBarButtonItem) {
            sender = self.view;
        }
        [self launchMinecraft:sender];
    }
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context != ProgressObserverContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }

    // Calculate download speed and ETA
    static CGFloat lastMsTime;
    static NSUInteger lastSecTime, lastCompletedUnitCount;
    NSProgress *progress = self.task.textProgress;
    struct timeval tv;
    gettimeofday(&tv, NULL); 
    NSInteger completedUnitCount = self.task.progress.totalUnitCount * self.task.progress.fractionCompleted;
    progress.completedUnitCount = completedUnitCount;
    if (lastSecTime < tv.tv_sec) {
        CGFloat currentTime = tv.tv_sec + tv.tv_usec / 1000000.0;
        NSInteger throughput = (completedUnitCount - lastCompletedUnitCount) / (currentTime - lastMsTime);
        progress.throughput = @(throughput);
        progress.estimatedTimeRemaining = @((progress.totalUnitCount - completedUnitCount) / throughput);
        lastCompletedUnitCount = completedUnitCount;
        lastSecTime = tv.tv_sec;
        lastMsTime = currentTime;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        self.progressText.text = progress.localizedAdditionalDescription;

        if (!progress.finished) return;
        [self.progressVC dismissViewControllerAnimated:NO completion:nil];

        self.progressViewMain.observedProgress = nil;
        [self setGameVersionDownloadInProgress:NO];
        if (self.task.metadata) {
            __block NSDictionary *metadata = self.task.metadata;
            [self invokeAfterJITEnabled:^{
                NSInteger requiredJava = [metadata[@"javaVersion"][@"majorVersion"] integerValue];
                if (requiredJava == 0) requiredJava = [metadata[@"javaVersion"][@"version"] integerValue];
                NSInteger preferredJava = [PLProfiles resolveKeyForCurrentProfile:@"javaVersion"].integerValue;
                if (preferredJava >= requiredJava) requiredJava = preferredJava;
                if (requiredJava < 8) requiredJava = 17;
                self.buttonInstall.enabled = NO;
                [LauncherPrefManageJREViewController ensureRuntimeForJavaVersion:requiredJava completion:^(BOOL success) {
                    self.buttonInstall.enabled = YES;
                    if (success) {
                        UIKit_launchMinecraftSurfaceVC(self.view.window, metadata);
                    } else {
                        [self setInteractionEnabled:YES forDownloading:YES];
                        showDialog(localize(@"Error", nil), [NSString stringWithFormat:@"Java %ld is not installed and no verified runtime is available to download.", (long)requiredJava]);
                    }
                }];
            }];
        } else {
            [self reloadProfileList];
        }
        self.task = nil;
    });
}

- (void)receiveNotification:(NSNotification *)notification {
    BOOL importing = [notification.name isEqualToString:@"ImportModpackArchive"];
    BOOL downloading = [notification.name isEqualToString:@"InstallModpack"];
    if (!importing && !downloading) return;
    [self setInteractionEnabled:NO forDownloading:YES];
    self.task = [MinecraftResourceDownloadTask new];
    MinecraftResourceDownloadTask *task = self.task;
    __weak typeof(self) weakSelf = self;
    task.handleError = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf setInteractionEnabled:YES forDownloading:YES];
            weakSelf.task = nil;
            weakSelf.progressVC = nil;
        });
    };
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (importing) {
            NSString *archivePath = [notification.object isKindOfClass:NSString.class] ? notification.object : nil;
            if (!archivePath.length) { task.handleError(); return; }
            [task importModpackArchiveAtPath:archivePath];
        } else {
            NSDictionary *userInfo = notification.userInfo;
            [task downloadModpackFromAPI:notification.object detail:userInfo[@"detail"] atIndex:[userInfo[@"index"] unsignedLongValue]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.task != task) return;
            weakSelf.progressViewMain.observedProgress = task.progress;
            [task.progress addObserver:weakSelf forKeyPath:@"fractionCompleted" options:NSKeyValueObservingOptionInitial context:ProgressObserverContext];
        });
    });

}

- (void)invokeAfterJITEnabled:(void(^)(void))handler {
    localVersionList = remoteVersionList = nil;
    BOOL hasTrollStoreJIT = getEntitlementValue(@"jb.pmap_cs.custom_trust");
    BOOL isLiveContainer = getenv("LC_HOME_PATH") != NULL;

    if (isJITEnabled(false)) {
        [ALTServerManager.sharedManager stopDiscovering];
        handler();
        return;
    } else if (hasTrollStoreJIT) {
        NSURL *jitURL = [NSURL URLWithString:[NSString stringWithFormat:@"apple-magnifier://enable-jit?bundle-id=%@", NSBundle.mainBundle.bundleIdentifier]];
        [UIApplication.sharedApplication openURL:jitURL options:@{} completionHandler:nil];
        // Do not return, wait for TrollStore to enable JIT and jump back
    } else if (getPrefBool(@"debug.debug_skip_wait_jit")) {
        NSLog(@"Debug option skipped waiting for JIT. Java might not work.");
        handler();
        return;
    } else if (@available(iOS 17.4, *)) {
        NSString *scriptDataString = @"";
        if(DeviceHasJITFlags(JIT_FLAG_FORCE_MIRRORED | JIT_FLAG_HAS_TXM)) {
            NSData *scriptData = [NSData dataWithContentsOfFile:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"UniversalJIT26.js"]];
            scriptDataString = [@"&script-data=" stringByAppendingString:[scriptData base64EncodedStringWithOptions:0]];
        }
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:[NSString stringWithFormat:@"stikjit://enable-jit?bundle-id=%@&pid=%d%@", NSBundle.mainBundle.bundleIdentifier, getpid(), scriptDataString]] options:@{} completionHandler:nil];
    } else {
        // Assuming 16.7-17.3.1. SideStore still lacks this URL scheme at the time of writing, so it only jumps to SideStore.
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:[NSString stringWithFormat:@"sidestore://sidejit-enable?pid=%d", getpid()]] options:@{} completionHandler:nil];
    }

    self.progressText.text = localize(@"launcher.wait_jit.title", nil);

    UIAlertController* alert = [UIAlertController alertControllerWithTitle:localize(@"launcher.wait_jit.title", nil)
        message:hasTrollStoreJIT ? localize(@"launcher.wait_jit_trollstore.message", nil) : localize(@"launcher.wait_jit.message", nil)
        preferredStyle:UIAlertControllerStyleAlert];
/* TODO:
    UIAlertAction *cancel = [UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:^{
        
    }];
    [alert addAction:cancel];
*/
    [self presentViewController:alert animated:YES completion:nil];

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        while (!isJITEnabled(false)) {
            // Perform check for every 200ms
            usleep(1000*200);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [alert dismissViewControllerAnimated:YES completion:handler];
        });
    });
}

#pragma mark - UIPopoverPresentationControllerDelegate
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller traitCollection:(UITraitCollection *)traitCollection {
    return UIModalPresentationNone;
}

#pragma mark - View controller UI mode

- (BOOL)prefersHomeIndicatorAutoHidden {
    return YES;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.globalToolbarItems && !self.viewControllers.firstObject.toolbarItems) {
        self.viewControllers.firstObject.toolbarItems = self.globalToolbarItems;
    }
    CGFloat toolbarWidth = self.toolbar.bounds.size.width;
    CGFloat toolbarHeight = self.toolbar.bounds.size.height;
    if (toolbarWidth > 0 && toolbarHeight > 0) {
        CGFloat playWidth = MIN(124, MAX(88, toolbarWidth * 0.2));
        CGFloat controlHeight = MAX(34, toolbarHeight - 10);
        self.versionTextField.frame = CGRectMake(8, 5, MAX(160, toolbarWidth - playWidth - 24), controlHeight);
        self.buttonInstall.frame = CGRectMake(toolbarWidth - playWidth - 8, 5, playWidth, controlHeight);
        self.progressText.frame = self.versionTextField.frame;
        self.progressViewMain.frame = CGRectMake(0, 0, toolbarWidth, 2);
    }
}

@end
