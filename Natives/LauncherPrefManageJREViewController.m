#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <AVFoundation/AVFoundation.h>
#import "WFWorkflowProgressView.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "LauncherPrefManageJREViewController.h"
#import "NSFileManager+NRFileManager.h"
#import "UIKit+hook.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

#include <dlfcn.h>
#include <CommonCrypto/CommonDigest.h>
#include <lzma.h>
#include <objc/runtime.h>

// 0 is reserved for default pickers
// INT_MAX is reserved for invalid runtimes
#define DEFAULT_JRE 0
#define INVALID_JRE INT_MAX

// https://www.gnu.org/software/tar/manual/html_node/Standard.html
typedef struct {
    char name[100];
    char mode[8];
    char unused1[8+8];
    char size[12];
    char unused2[12+8];
    char typeflag;
    char linkname[100];
    char unused3[6+2+32+32+8+8+155+12];
} TarHeader;

static WFWorkflowProgressView* currentProgressView;

@interface LauncherPrefManageJREViewController ()<UIContextMenuInteractionDelegate, UIDocumentPickerDelegate>
@property(nonatomic) NSMutableDictionary<NSNumber *, NSMutableArray *> *javaRuntimes;
@property(nonatomic) NSMutableArray<NSNumber *> *sortedJavaVersions;
@property(nonatomic) NSArray<NSString *> *selectedRTTags;
@property(nonatomic) NSMutableDictionary<NSString *, id> *selectedRuntimes;
@property(nonatomic) UIMenu* currentMenu;
@property(nonatomic, weak) NSIndexPath* installingIndexPath;
@property(nonatomic) NSArray<NSDictionary *> *catalogRuntimes;
@property(nonatomic) BOOL prefetchingRuntimes;
- (void)actionCheckAndInstallMissingRuntimes;
+ (LauncherPrefManageJREViewController *)sharedRuntimeManager;
- (void)installMissingCatalogRuntimes:(NSArray<NSDictionary *> *)runtimes index:(NSUInteger)index;
- (BOOL)isCatalogRuntimeInstalled:(NSDictionary *)runtime;
- (void)preferredJavaButtonTapped:(UIButton *)sender;

- (void)installCatalogRuntimes:(NSArray<NSDictionary *> *)runtimes index:(NSUInteger)index successes:(NSUInteger)successes failures:(NSUInteger)failures;
- (void)downloadCatalogRuntime:(NSDictionary *)runtime completion:(void (^)(BOOL success))completion;
+ (NSDictionary *)parseRuntimeInfo:(NSString *)path;
@end

@interface NEXAJavaRequirementViewController : UIViewController
@property(nonatomic) NSArray<NSDictionary *> *runtimes;
@property(nonatomic) NSString *activeRuntimeID;
@property(nonatomic) UILabel *runtimeLabel;
@property(nonatomic) UILabel *statusLabel;
@property(nonatomic) UILabel *percentLabel;
@property(nonatomic) UIProgressView *progressBar;
@property(nonatomic) UIButton *activityButton;
@property(nonatomic) CAGradientLayer *backgroundGradient;
@property(nonatomic) CAEmitterLayer *particleLayer;
@property(nonatomic) AVQueuePlayer *backgroundPlayer;
@property(nonatomic) AVPlayerLooper *backgroundLooper;
@property(nonatomic) AVPlayerLayer *backgroundVideoLayer;
@property(nonatomic) NSMutableDictionary<NSString *, NSString *> *statuses;
@property(nonatomic) NSMutableDictionary<NSString *, NSString *> *progressValues;
- (instancetype)initWithRuntimes:(NSArray<NSDictionary *> *)runtimes activeRuntimeID:(NSString *)identifier;
- (void)setActiveRuntimeID:(NSString *)identifier;
- (void)updateRuntime:(NSString *)identifier status:(NSString *)status progress:(NSString *)progress;
- (void)updateDownloadProgress:(NSString *)identifier fraction:(double)fraction;
@end

static __weak NEXAJavaRequirementViewController *NEXAActiveJavaRequirementScreen;

@implementation NEXAJavaRequirementViewController

- (instancetype)initWithRuntimes:(NSArray<NSDictionary *> *)runtimes activeRuntimeID:(NSString *)identifier {
    self = [super init];
    if (self) {
        self.runtimes = runtimes ?: @[];
        self.activeRuntimeID = identifier;
        self.statuses = [NSMutableDictionary new];
        self.progressValues = [NSMutableDictionary new];
        self.modalPresentationStyle = UIModalPresentationFullScreen;
        self.modalInPresentation = YES;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:5.0/255.0 green:7.0/255.0 blue:24.0/255.0 alpha:1.0];

    NSURL *backgroundURL = [[NSBundle mainBundle] URLForResource:@"JavaInstallerBackground" withExtension:@"mp4"];
    if (backgroundURL) {
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:backgroundURL];
        self.backgroundPlayer = [AVQueuePlayer queuePlayerWithItems:@[]];
        self.backgroundPlayer.muted = YES;
        self.backgroundLooper = [AVPlayerLooper playerLooperWithPlayer:self.backgroundPlayer templateItem:item];
        self.backgroundVideoLayer = [AVPlayerLayer playerLayerWithPlayer:self.backgroundPlayer];
        self.backgroundVideoLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        self.backgroundVideoLayer.frame = self.view.bounds;
        [self.view.layer addSublayer:self.backgroundVideoLayer];
    }

    self.backgroundGradient = [CAGradientLayer layer];
    self.backgroundGradient.colors = @[
        (__bridge id)[UIColor colorWithRed:13.0/255.0 green:18.0/255.0 blue:49.0/255.0 alpha:0.30].CGColor,
        (__bridge id)[UIColor colorWithRed:26.0/255.0 green:9.0/255.0 blue:54.0/255.0 alpha:0.38].CGColor,
        (__bridge id)[UIColor colorWithRed:4.0/255.0 green:7.0/255.0 blue:22.0/255.0 alpha:0.48].CGColor
    ];
    self.backgroundGradient.startPoint = CGPointMake(0.0, 0.0);
    self.backgroundGradient.endPoint = CGPointMake(1.0, 1.0);
    [self.view.layer insertSublayer:self.backgroundGradient atIndex:(self.backgroundVideoLayer ? 1 : 0)];

    self.particleLayer = [CAEmitterLayer layer];
    self.particleLayer.emitterPosition = CGPointMake(self.view.bounds.size.width * 0.5, self.view.bounds.size.height * 0.5);
    self.particleLayer.emitterShape = kCAEmitterLayerRectangle;
    self.particleLayer.emitterSize = self.view.bounds.size;
    self.particleLayer.renderMode = kCAEmitterLayerAdditive;
    CAEmitterCell *particle = [CAEmitterCell emitterCell];
    particle.birthRate = 2.0;
    particle.lifetime = 9.0;
    particle.velocity = 8.0;
    particle.velocityRange = 5.0;
    particle.scale = 0.025;
    particle.scaleRange = 0.02;
    particle.alphaSpeed = -0.08;
    particle.contents = (id)[self particleImage].CGImage;
    self.particleLayer.emitterCells = @[particle];
    [self.view.layer addSublayer:self.particleLayer];

    UIView *content = [UIView new];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:content];

    UILabel *eyebrow = [UILabel new];
    eyebrow.translatesAutoresizingMaskIntoConstraints = NO;
    eyebrow.text = @"AMETHYST • JAVA SETUP";
    eyebrow.textColor = [UIColor colorWithRed:0.72 green:0.65 blue:1.0 alpha:1.0];
    eyebrow.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    eyebrow.textAlignment = NSTextAlignmentCenter;
    eyebrow.attributedText = [[NSAttributedString alloc] initWithString:@"AMETHYST • JAVA SETUP" attributes:@{NSKernAttributeName: @2.0}];
    [content addSubview:eyebrow];

    UILabel *heading = [UILabel new];
    heading.translatesAutoresizingMaskIntoConstraints = NO;
    heading.text = @"Preparing your game";
    heading.textColor = UIColor.whiteColor;
    heading.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    heading.textAlignment = NSTextAlignmentCenter;
    heading.numberOfLines = 2;
    [content addSubview:heading];

    self.runtimeLabel = [UILabel new];
    self.runtimeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.runtimeLabel.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
    self.runtimeLabel.font = [UIFont systemFontOfSize:20 weight:UIFontWeightSemibold];
    self.runtimeLabel.textAlignment = NSTextAlignmentCenter;
    [content addSubview:self.runtimeLabel];

    self.statusLabel = [UILabel new];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.text = @"Connecting to the runtime server…";
    self.statusLabel.textColor = [UIColor colorWithWhite:0.76 alpha:1.0];
    self.statusLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightRegular];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.numberOfLines = 2;
    [content addSubview:self.statusLabel];

    self.percentLabel = [UILabel new];
    self.percentLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.percentLabel.text = @"0%";
    self.percentLabel.textColor = UIColor.whiteColor;
    self.percentLabel.font = [UIFont monospacedDigitSystemFontOfSize:42 weight:UIFontWeightSemibold];
    self.percentLabel.textAlignment = NSTextAlignmentCenter;
    [content addSubview:self.percentLabel];

    self.progressBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.progressBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.progressBar.progressTintColor = [UIColor colorWithRed:0.67 green:0.49 blue:1.0 alpha:1.0];
    self.progressBar.trackTintColor = [UIColor colorWithWhite:1.0 alpha:0.16];
    self.progressBar.progress = 0.0;
    self.progressBar.transform = CGAffineTransformMakeScale(1.0, 2.4);
    self.progressBar.layer.cornerRadius = 4.0;
    self.progressBar.clipsToBounds = YES;
    [content addSubview:self.progressBar];

    self.activityButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.activityButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.activityButton.enabled = NO;
    self.activityButton.userInteractionEnabled = NO;
    self.activityButton.layer.cornerRadius = 22.0;
    self.activityButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    self.activityButton.layer.borderWidth = 1.0;
    self.activityButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
    [self.activityButton setTitle:@"PLEASE KEEP AMETHYST OPEN" forState:UIControlStateDisabled];
    [self.activityButton setTitleColor:UIColor.whiteColor forState:UIControlStateDisabled];
    self.activityButton.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    [content addSubview:self.activityButton];

    UILabel *footer = [UILabel new];
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    footer.text = @"Downloading and installing the required Java runtime";
    footer.textColor = [UIColor colorWithWhite:0.58 alpha:1.0];
    footer.font = [UIFont systemFontOfSize:12];
    footer.textAlignment = NSTextAlignmentCenter;
    footer.numberOfLines = 2;
    [content addSubview:footer];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [content.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],
        [content.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:40],
        [content.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-40],
        [eyebrow.topAnchor constraintEqualToAnchor:content.topAnchor],
        [eyebrow.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [eyebrow.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [heading.topAnchor constraintEqualToAnchor:eyebrow.bottomAnchor constant:22],
        [heading.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [heading.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [self.runtimeLabel.topAnchor constraintEqualToAnchor:heading.bottomAnchor constant:28],
        [self.runtimeLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.runtimeLabel.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [self.statusLabel.topAnchor constraintEqualToAnchor:self.runtimeLabel.bottomAnchor constant:12],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [self.percentLabel.topAnchor constraintEqualToAnchor:self.statusLabel.bottomAnchor constant:42],
        [self.percentLabel.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.percentLabel.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [self.progressBar.topAnchor constraintEqualToAnchor:self.percentLabel.bottomAnchor constant:18],
        [self.progressBar.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:12],
        [self.progressBar.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-12],
        [self.progressBar.heightAnchor constraintEqualToConstant:5],
        [self.activityButton.topAnchor constraintEqualToAnchor:self.progressBar.bottomAnchor constant:42],
        [self.activityButton.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],
        [self.activityButton.widthAnchor constraintEqualToConstant:260],
        [self.activityButton.heightAnchor constraintEqualToConstant:44],
        [footer.topAnchor constraintEqualToAnchor:self.activityButton.bottomAnchor constant:22],
        [footer.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [footer.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [footer.bottomAnchor constraintEqualToAnchor:content.bottomAnchor]
    ]];
    NEXAActiveJavaRequirementScreen = self;
    [self setActiveRuntimeID:self.activeRuntimeID];
}

- (UIImage *)particleImage {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(8, 8), NO, 0);
    [[UIColor colorWithWhite:1.0 alpha:1.0] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(2, 2, 4, 4)] fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.backgroundVideoLayer.frame = self.view.bounds;
    self.backgroundGradient.frame = self.view.bounds;
    self.particleLayer.frame = self.view.bounds;
    self.particleLayer.emitterPosition = CGPointMake(self.view.bounds.size.width * 0.5, self.view.bounds.size.height * 0.5);
    self.particleLayer.emitterSize = self.view.bounds.size;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.backgroundPlayer play];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.backgroundPlayer pause];
}

- (void)dealloc {
    [self.backgroundPlayer pause];
    self.backgroundLooper = nil;
    self.backgroundVideoLayer.player = nil;
}

- (void)setActiveRuntimeID:(NSString *)identifier {
    _activeRuntimeID = [identifier copy];
    NSDictionary *runtime = nil;
    NSUInteger position = 0;
    for (NSUInteger i = 0; i < self.runtimes.count; i++) {
        NSDictionary *item = self.runtimes[i];
        if ([item[@"id"] isEqualToString:identifier]) {
            runtime = item;
            position = i + 1;
            break;
        }
    }
    if (self.runtimeLabel) {
        self.runtimeLabel.text = runtime ? [NSString stringWithFormat:@"Java %@  ·  %lu of %lu", runtime[@"java_version"], (unsigned long)position, (unsigned long)self.runtimes.count] : @"Preparing Java runtime";
    }
    if (self.statusLabel && self.statuses[identifier]) self.statusLabel.text = self.statuses[identifier];
}

- (void)updateRuntime:(NSString *)identifier status:(NSString *)status progress:(NSString *)progress {
    if (!identifier.length) return;
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self updateRuntime:identifier status:status progress:progress];
        });
        return;
    }
    if (status) self.statuses[identifier] = status;
    if (progress) self.progressValues[identifier] = progress;
    if (![identifier isEqualToString:self.activeRuntimeID]) return;
    if (status) self.statusLabel.text = status;
    if (progress.length) {
        self.statusLabel.text = progress;
        if ([progress hasSuffix:@"%"]) {
            double value = [[progress stringByReplacingOccurrencesOfString:@"%" withString:@""] doubleValue] / 100.0;
            [self.progressBar setProgress:(float)MAX(0.0, MIN(1.0, value)) animated:YES];
            self.percentLabel.text = [NSString stringWithFormat:@"%.0f%%", value * 100.0];
        }
    }
    if ([status isEqualToString:@"Installed"]) {
        [self.progressBar setProgress:1.0 animated:YES];
        self.percentLabel.text = @"100%";
    }
}

- (void)updateDownloadProgress:(NSString *)identifier fraction:(double)fraction {
    if (!identifier.length || ![identifier isEqualToString:self.activeRuntimeID]) return;
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self updateDownloadProgress:identifier fraction:fraction];
        });
        return;
    }
    double value = MAX(0.0, MIN(1.0, fraction));
    [self.progressBar setProgress:(float)value animated:YES];
    self.percentLabel.text = [NSString stringWithFormat:@"%.0f%%", value * 100.0];
    self.statusLabel.text = @"Downloading Java runtime…";
}

@end

@interface NEXAJavaDownloadProgressObserver : NSObject
@property(nonatomic, weak) NEXAJavaRequirementViewController *screen;
@property(nonatomic, copy) NSString *runtimeID;
@property(nonatomic) unsigned long long totalBytes;
@end

@implementation NEXAJavaDownloadProgressObserver

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey,id> *)change context:(void *)context {
    if (![keyPath isEqualToString:@"fractionCompleted"] || ![object isKindOfClass:NSProgress.class]) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    NSString *identifier = self.runtimeID;
    NEXAJavaRequirementViewController *screen = self.screen;
    if (!identifier.length || !screen) return;
    NSProgress *progress = object;
    long long received = (long long)(progress.fractionCompleted * self.totalBytes);
    NSString *current = [NSByteCountFormatter stringFromByteCount:received countStyle:NSByteCountFormatterCountStyleMemory];
    NSString *total = [NSByteCountFormatter stringFromByteCount:self.totalBytes countStyle:NSByteCountFormatterCountStyleMemory];
    dispatch_async(dispatch_get_main_queue(), ^{
        [screen updateDownloadProgress:identifier fraction:progress.fractionCompleted];
        [screen updateRuntime:identifier status:@"Downloading…" progress:[NSString stringWithFormat:@"Downloading %@/%@", current, total]];
    });
}

@end

@implementation LauncherPrefManageJREViewController

+ (LauncherPrefManageJREViewController *)sharedRuntimeManager {
    static LauncherPrefManageJREViewController *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[LauncherPrefManageJREViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        [manager loadViewIfNeeded];
    });
    return manager;
}

+ (void)prefetchMissingRuntimes {
    LauncherPrefManageJREViewController *manager = self.sharedRuntimeManager;
    @synchronized (manager) {
        if (manager.prefetchingRuntimes) return;
        manager.prefetchingRuntimes = YES;
    }
    [manager refreshRuntimeCatalog:^(NSError *error) {
        if (error) {
            manager.prefetchingRuntimes = NO;
            NSLog(@"[JavaRuntime] Automatic catalog check failed: %@", error.localizedDescription);
            return;
        }
        NSMutableArray *missing = [NSMutableArray new];
        for (NSDictionary *runtime in manager.catalogRuntimes) {
            if (![manager isCatalogRuntimeInstalled:runtime]) [missing addObject:runtime];
        }
        if (missing.count) {
            [manager installMissingCatalogRuntimes:missing index:0];
        } else {
            manager.prefetchingRuntimes = NO;
        }
    }];
}

+ (BOOL)hasInstalledRuntimeForJavaVersion:(NSInteger)version {
    if (version < 8) return NO;
    LauncherPrefManageJREViewController *manager = self.sharedRuntimeManager;
    for (NSNumber *installedVersion in manager.sortedJavaVersions) {
        if (installedVersion.integerValue >= version &&
            installedVersion.integerValue != DEFAULT_JRE &&
            installedVersion.integerValue != INVALID_JRE &&
            manager.javaRuntimes[installedVersion].count > 0) return YES;
    }
    return NO;
}

+ (void)ensureRuntimeForJavaVersion:(NSInteger)version completion:(void (^)(BOOL success))completion {
    if (version < 8) {
        if (completion) completion(NO);
        return;
    }
    LauncherPrefManageJREViewController *manager = self.sharedRuntimeManager;
    [manager refreshRuntimeCatalog:^(NSError *error) {
        if (error) {
            if (completion) completion(NO);
            return;
        }
        NSString *root = [NSString stringWithFormat:@"%s/java_runtimes", getenv("AME_HOME")];
        for (NSNumber *installedVersion in manager.sortedJavaVersions) {
            if (installedVersion.integerValue >= version && installedVersion.integerValue != DEFAULT_JRE && manager.javaRuntimes[installedVersion].count) {
                if (completion) completion(YES);
                return;
            }
        }
        NSDictionary *match = nil;
        for (NSDictionary *runtime in manager.catalogRuntimes) {
            NSInteger candidate = [runtime[@"java_version"] integerValue];
            if (candidate >= version && (!match || candidate < [match[@"java_version"] integerValue])) match = runtime;
        }
        if (!match) {
            if (completion) completion(NO);
            return;
        }
        NSString *path = [root stringByAppendingPathComponent:match[@"id"]];
        if ([manager isCatalogRuntimeInstalled:match]) {
            [manager addRuntimePath:path markInternal:NO];
            if (completion) completion(YES);
            return;
        }
        if ([NSFileManager.defaultManager fileExistsAtPath:path]) {
            [NSFileManager.defaultManager removeItemAtPath:path error:nil];
        }
        NSMutableArray *orderedRuntimes = [manager.catalogRuntimes mutableCopy] ?: [NSMutableArray new];
        [orderedRuntimes sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [b[@"java_version"] compare:a[@"java_version"]];
        }];
        NEXAJavaRequirementViewController *requirements = [[NEXAJavaRequirementViewController alloc] initWithRuntimes:orderedRuntimes activeRuntimeID:match[@"id"]];
        NEXAActiveJavaRequirementScreen = requirements;
        UISplitViewController *split = (id)currentVC();
        LauncherNavigationController *navigation = split.viewControllers.count > 1 ? (id)split.viewControllers[1] : nil;
        UIViewController *presenter = navigation.topViewController ?: navigation;
        if (presenter && !presenter.presentedViewController) {
            [presenter presentViewController:requirements animated:YES completion:nil];
        }
        [manager downloadCatalogRuntime:match completion:^(BOOL success) {
            void (^finish)(void) = ^{
                if (success) {
                    manager.selectedRuntimes[@([match[@"java_version"] integerValue]).stringValue] = match[@"id"];
                    setPrefObject(@"java.java_homes", manager.selectedRuntimes);
                }
                if (requirements.presentingViewController) {
                    [requirements dismissViewControllerAnimated:YES completion:^{
                        NEXAActiveJavaRequirementScreen = nil;
                        if (completion) completion(success);
                    }];
                } else {
                    NEXAActiveJavaRequirementScreen = nil;
                    if (completion) completion(success);
                }
            };
            dispatch_async(dispatch_get_main_queue(), finish);
        }];
    }];
}

- (BOOL)isCatalogRuntimeInstalled:(NSDictionary *)runtime {
    NSString *identifier = runtime[@"id"];
    NSString *path = [NSString stringWithFormat:@"%s/java_runtimes/%@", getenv("AME_HOME"), identifier];
    if (![NSFileManager.defaultManager fileExistsAtPath:path]) return NO;
    NSDictionary *info = [LauncherPrefManageJREViewController parseRuntimeInfo:path];
    NSString *version = info[@"JAVA_VERSION"];
    NSInteger major = [self majorVersionForFullVersion:version ?: @""].integerValue;
    return !info[@"Error"] &&
        [info[@"OS_NAME"] isEqualToString:@"Darwin"] &&
        [info[@"OS_ARCH"] isEqualToString:@"aarch64"] &&
        major == [runtime[@"java_version"] integerValue];
}

- (void)installMissingCatalogRuntimes:(NSArray<NSDictionary *> *)runtimes index:(NSUInteger)index {
    if (index != 0) return;
    __block NSUInteger nextIndex = 0;
    __block NSUInteger activeCount = 0;
    __block NSUInteger successes = 0;
    __block NSUInteger failures = 0;
    __block BOOL finished = NO;
    __block void (^pump)(void);
    pump = ^{
        while (activeCount < 1 && nextIndex < runtimes.count) {
            NSDictionary *runtime = runtimes[nextIndex++];
            activeCount++;
            [self downloadCatalogRuntime:runtime completion:^(BOOL success) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    activeCount--;
                    if (success) {
                        successes++;
                        self.selectedRuntimes[@([runtime[@"java_version"] integerValue]).stringValue] = runtime[@"id"];
                        setPrefObject(@"java.java_homes", self.selectedRuntimes);
                    } else {
                        failures++;
                        NSLog(@"[JavaRuntime] Automatic installation failed for Java %@ (%@)", runtime[@"java_version"], runtime[@"id"]);
                    }
                    if (nextIndex == runtimes.count && activeCount == 0 && !finished) {
                        finished = YES;
                        pump = nil;
                        self.prefetchingRuntimes = NO;
                        NEXAJavaRequirementViewController *screen = NEXAActiveJavaRequirementScreen;
                        if (screen.presentingViewController) {
                            [screen dismissViewControllerAnimated:YES completion:^{
                                NEXAActiveJavaRequirementScreen = nil;
                            }];
                        } else {
                            NEXAActiveJavaRequirementScreen = nil;
                        }
                        NSLog(@"[JavaRuntime] Automatic runtime sync finished. Installed: %lu, failed: %lu", (unsigned long)successes, (unsigned long)failures);
                    } else {
                        pump();
                    }
                });
            }];
        }
    };
    pump();
}

+ (LauncherPrefManageJREViewController *)currentInstance {
    UIViewController *root = UIWindow.mainWindow.rootViewController;
    if (![root isKindOfClass:UISplitViewController.class]) return nil;

    UISplitViewController *splitVC = (UISplitViewController *)root;
    for (UIViewController *controller in splitVC.viewControllers) {
        if (![controller isKindOfClass:LauncherNavigationController.class]) continue;

        LauncherNavigationController *nav = (LauncherNavigationController *)controller;
        UIViewController *top = nav.topViewController;
        if ([top isKindOfClass:LauncherPrefManageJREViewController.class]) {
            return (LauncherPrefManageJREViewController *)top;
        }
    }
    return nil;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    [self setTitle:localize(@"preference.title.manage_runtime", nil)];

    UIBarButtonItem *importButton = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"plus"] style:UIBarButtonItemStylePlain target:self action:@selector(actionImportRuntime)];
    UIBarButtonItem *downloadButton = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"icloud.and.arrow.down"] style:UIBarButtonItemStylePlain target:self action:@selector(actionCheckAndInstallMissingRuntimes)];
    self.navigationItem.rightBarButtonItems = @[importButton, downloadButton];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;

    self.javaRuntimes = @{
        @(DEFAULT_JRE): @[@"preference.manage_runtime.default.1165", @"preference.manage_runtime.default.117", @"26.1 and newer", @"launcher.menu.execute_jar"]
    }.mutableCopy;
    self.sortedJavaVersions = @[@(DEFAULT_JRE)].mutableCopy;

    self.selectedRTTags = @[@"1_16_5_older", @"1_17_newer", @"26_1_newer", @"execute_jar"];
    self.selectedRuntimes = getPrefObject(@"java.java_homes");
    NSMutableDictionary *defaultJavaHomes = [self.selectedRuntimes[@"0"] mutableCopy] ?: [NSMutableDictionary new];
    if (!defaultJavaHomes[@"1_16_5_older"]) defaultJavaHomes[@"1_16_5_older"] = @"8";
    if (!defaultJavaHomes[@"1_17_newer"]) defaultJavaHomes[@"1_17_newer"] = @"17";
    if (!defaultJavaHomes[@"26_1_newer"]) defaultJavaHomes[@"26_1_newer"] = @"25";
    NSUserDefaults *runtimeDefaults = NSUserDefaults.standardUserDefaults;
    if (![runtimeDefaults boolForKey:@"java.execute_jar_default_21_migrated"]) {
        if (!defaultJavaHomes[@"execute_jar"] || [defaultJavaHomes[@"execute_jar"] isEqualToString:@"8"]) {
            defaultJavaHomes[@"execute_jar"] = @"21";
        }
        [runtimeDefaults setBool:YES forKey:@"java.execute_jar_default_21_migrated"];
    }
    self.selectedRuntimes[@"0"] = defaultJavaHomes;
    setPrefObject(@"java.java_homes", self.selectedRuntimes);

    [self scanInstalledRuntimes];

    self.catalogRuntimes = @[];
    [self refreshRuntimeCatalog:nil];

    // Load WFWorkflowProgressView
    dlopen("/System/Library/PrivateFrameworks/WorkflowUIServices.framework/WorkflowUIServices", RTLD_GLOBAL);
}

+ (void)actionCancelImportRuntime {
    UISplitViewController *splitVC = (id)currentVC();
    LauncherNavigationController *nav = (id)splitVC.viewControllers[1];
    [nav.progressViewMain.observedProgress cancel];
}

- (void)actionImportRuntime {
    UIDocumentPickerViewController *documentPicker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[[UTType typeWithMIMEType:@"application/x-xz"]]];
    documentPicker.delegate = self;
    documentPicker.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:documentPicker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentAtURL:(NSURL *)url {
    LauncherNavigationController *nav = (id)self.navigationController;
    [nav setInteractionEnabled:NO forDownloading:NO];

    [url startAccessingSecurityScopedResource];
    NSUInteger xzSize = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil].fileSize;

    NSProgress *totalProgress = [NSProgress progressWithTotalUnitCount:xzSize];
    NSProgress *fileProgress = [NSProgress progressWithTotalUnitCount:0];
    nav.progressViewMain.observedProgress = totalProgress;
    nav.progressViewSub.observedProgress = fileProgress;

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{

        NSString *outPath = [NSString stringWithFormat:@"%s/java_runtimes/%@", getenv("AME_HOME"),
            [url.path substringToIndex:url.path.length-7].lastPathComponent];
        NSString *error = [LauncherPrefManageJREViewController extractTarXZ:url.path
        to:outPath progress:totalProgress fileProgress:fileProgress
        fileCallback:^(NSString* name) {
            NSString *completedSize = [NSByteCountFormatter stringFromByteCount:fileProgress.completedUnitCount countStyle:NSByteCountFormatterCountStyleMemory];
            NSString *totalSize = [NSByteCountFormatter stringFromByteCount:fileProgress.totalUnitCount countStyle:NSByteCountFormatterCountStyleMemory];
            nav.progressText.text = [NSString stringWithFormat:@"(%@ / %@) %@", completedSize, totalSize, name];
            currentProgressView.fractionCompleted = totalProgress.fractionCompleted;
        }];
        [url stopAccessingSecurityScopedResource];

        if (error) {
            showDialog(localize(@"Error", nil), error);
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            LauncherPrefManageJREViewController *vc = LauncherPrefManageJREViewController.currentInstance;
            currentProgressView = nil;

            if ((error || totalProgress.cancelled) && vc.installingIndexPath) {
                [vc removeRuntimeAtIndexPath:vc.installingIndexPath];
            } else {
                NSNumber *version = self.sortedJavaVersions[vc.installingIndexPath.section];
                NSString *name = self.javaRuntimes[version][vc.installingIndexPath.row];
                objc_setAssociatedObject(name, @"installing", @(NO), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            vc.installingIndexPath = nil;
            [vc.tableView reloadData];

            [nav setInteractionEnabled:YES forDownloading:NO];
            nav.progressViewMain.observedProgress = nil;
            nav.progressViewSub.observedProgress = nil;
            nav.progressText.text = @"";
        });
    });
}


- (void)refreshRuntimeCatalog:(void (^)(NSError *error))completion {
    NSURL *url = [NSURL URLWithString:@"https://raw.githubusercontent.com/jn5ncjzj7j-byte/MISG-Resources/main/manifest.json"];
    if (!url || ![url.scheme.lowercaseString isEqualToString:@"https"]) {
        if (completion) completion([NSError errorWithDomain:@"MISGRuntimeCatalog" code:1 userInfo:@{NSLocalizedDescriptionKey: @"The runtime catalog URL is invalid."}]);
        return;
    }

    [[[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSError *catalogError = error;
        if (!catalogError && (![response isKindOfClass:NSHTTPURLResponse.class] || ((NSHTTPURLResponse *)response).statusCode != 200 || ![response.URL.scheme.lowercaseString isEqualToString:@"https"] || !data)) {
            catalogError = [NSError errorWithDomain:@"MISGRuntimeCatalog" code:2 userInfo:@{NSLocalizedDescriptionKey: @"The runtime catalog server returned an unsuccessful response."}];
        }

        id json = nil;
        if (!catalogError) {
            json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&catalogError];
        }
        if (!catalogError && (![json isKindOfClass:NSDictionary.class] || [json[@"schema_version"] integerValue] != 1 || ![json[@"runtimes"] isKindOfClass:NSArray.class])) {
            catalogError = [NSError errorWithDomain:@"MISGRuntimeCatalog" code:3 userInfo:@{NSLocalizedDescriptionKey: @"The runtime catalog has an unsupported or invalid format."}];
        }

        NSMutableArray *available = [NSMutableArray new];
        NSMutableSet *identifiers = [NSMutableSet new];
        NSRegularExpression *identifierPattern = [NSRegularExpression regularExpressionWithPattern:@"^[A-Za-z0-9._-]+$" options:0 error:nil];
        if (!catalogError) {
            for (id item in json[@"runtimes"]) {
                if (![item isKindOfClass:NSDictionary.class]) continue;
                NSDictionary *runtime = item;
                NSString *identifier = runtime[@"id"];
                NSString *name = runtime[@"name"];
                NSString *downloadURL = runtime[@"download_url"];
                NSString *checksum = runtime[@"sha256"];
                NSNumber *javaVersion = runtime[@"java_version"];
                NSNumber *size = runtime[@"size_bytes"];
                NSString *platform = runtime[@"platform"];
                NSString *architecture = runtime[@"architecture"];
                NSString *status = runtime[@"status"];
                NSURL *packageURL = [NSURL URLWithString:downloadURL ?: @""];
                if (![identifier isKindOfClass:NSString.class] || !identifier.length ||
                    [identifierPattern numberOfMatchesInString:identifier options:0 range:NSMakeRange(0, identifier.length)] != 1 ||
                    [identifiers containsObject:identifier] ||
                    ![name isKindOfClass:NSString.class] || !name.length ||
                    ![javaVersion isKindOfClass:NSNumber.class] || javaVersion.integerValue < 8 ||
                    ![size isKindOfClass:NSNumber.class] || size.longLongValue <= 0 ||
                    ![checksum isKindOfClass:NSString.class] || checksum.length != 64 ||
                    [checksum rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet]].location != NSNotFound ||
                    ![platform isEqualToString:@"ios"] || ![architecture isEqualToString:@"arm64"] ||
                    ![status isEqualToString:@"available"] ||
                    ![packageURL.scheme.lowercaseString isEqualToString:@"https"] || !packageURL.host.length) continue;
                [identifiers addObject:identifier];
                [available addObject:runtime];
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (!catalogError) self.catalogRuntimes = available.copy;
            if (completion) completion(catalogError);
        });
    }] resume];
}

- (void)actionCheckAndInstallMissingRuntimes {
    [self refreshRuntimeCatalog:^(NSError *error) {
        if (error || self.catalogRuntimes.count == 0) {
            NSString *message = error.localizedDescription ?: @"No verified iOS runtime packages are currently available in the catalog.";
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Runtime Check Failed" message:message preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
            return;
        }

        NSMutableArray<NSDictionary *> *missing = [NSMutableArray new];
        for (NSDictionary *runtime in self.catalogRuntimes) {
            if (![self isCatalogRuntimeInstalled:runtime]) {
                [missing addObject:runtime];
            }
        }

        if (missing.count == 0) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Java Runtimes Up to Date" message:@"Every runtime in the MISG catalog is already installed." preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
            return;
        }

        NSMutableArray<NSString *> *names = [NSMutableArray new];
        unsigned long long totalSize = 0;
        for (NSDictionary *runtime in missing) {
            [names addObject:[NSString stringWithFormat:@"Java %@ · %@", runtime[@"java_version"], runtime[@"name"]]];
            totalSize += [runtime[@"size_bytes"] unsignedLongLongValue];
        }
        NSString *message = [NSString stringWithFormat:@"%@\n\n%lu missing runtime package(s) · %@ total", [names componentsJoinedByString:@"\n"], (unsigned long)missing.count, [NSByteCountFormatter stringFromByteCount:(long long)totalSize countStyle:NSByteCountFormatterCountStyleFile]];
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Missing Java Runtimes" message:message preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Install Missing" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSString *activeRuntimeID = missing.firstObject[@"id"];
            NEXAJavaRequirementViewController *requirements = [[NEXAJavaRequirementViewController alloc] initWithRuntimes:missing activeRuntimeID:activeRuntimeID];
            NEXAActiveJavaRequirementScreen = requirements;
            [self presentViewController:requirements animated:YES completion:^{
                [self installCatalogRuntimes:missing index:0 successes:0 failures:0];
            }];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    }];
}

- (void)installCatalogRuntimes:(NSArray<NSDictionary *> *)runtimes index:(NSUInteger)index successes:(NSUInteger)successes failures:(NSUInteger)failures {
    __block NSUInteger nextIndex = index;
    __block NSUInteger activeCount = 0;
    __block NSUInteger completedSuccesses = successes;
    __block NSUInteger completedFailures = failures;
    __block BOOL finished = NO;
    __block void (^pump)(void);
    pump = ^{
        while (activeCount < 3 && nextIndex < runtimes.count) {
            NSDictionary *runtime = runtimes[nextIndex++];
            activeCount++;
            NEXAJavaRequirementViewController *screen = NEXAActiveJavaRequirementScreen;
            [screen updateRuntime:runtime[@"id"] status:@"Queued" progress:@"Waiting for a download slot"];
            [self downloadCatalogRuntime:runtime completion:^(BOOL success) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    activeCount--;
                    if (success) completedSuccesses++;
                    else completedFailures++;
                    LauncherNavigationController *nav = (id)self.navigationController;
                    nav.progressText.text = [NSString stringWithFormat:@"Java runtimes: %lu/%lu finished", (unsigned long)(completedSuccesses + completedFailures), (unsigned long)runtimes.count];
                    [self.tableView reloadData];
                    if (nextIndex == runtimes.count && activeCount == 0 && !finished) {
                        finished = YES;
                        pump = nil;
                        NSString *message = [NSString stringWithFormat:@"Installed: %lu\nFailed: %lu\n\nOpen Manage Java Runtimes to review the installed versions.", (unsigned long)completedSuccesses, (unsigned long)completedFailures];
                        void (^presentSummary)(void) = ^{
                            if (self.viewIfLoaded.window) {
                                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Runtime Sync Finished" message:message preferredStyle:UIAlertControllerStyleAlert];
                                [alert addAction:[UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDefault handler:nil]];
                                [self presentViewController:alert animated:YES completion:nil];
                            } else {
                                NSLog(@"[JavaRuntime] %@", message);
                            }
                            [self.tableView reloadData];
                        };
                        NEXAJavaRequirementViewController *screen = NEXAActiveJavaRequirementScreen;
                        if (screen.presentingViewController) {
                            [screen dismissViewControllerAnimated:YES completion:^{
                                NEXAActiveJavaRequirementScreen = nil;
                                presentSummary();
                            }];
                        } else {
                            NEXAActiveJavaRequirementScreen = nil;
                            presentSummary();
                        }
                    } else {
                        pump();
                    }
                });
            }];
        }
    };
    pump();
}

- (NSString *)sha256ForFileAtPath:(NSString *)path {
    NSInputStream *stream = [NSInputStream inputStreamWithFileAtPath:path];
    [stream open];
    if (stream.streamStatus == NSStreamStatusError) {
        [stream close];
        return nil;
    }

    CC_SHA256_CTX context;
    CC_SHA256_Init(&context);
    uint8_t buffer[65536];
    NSInteger count;
    while ((count = [stream read:buffer maxLength:sizeof(buffer)]) > 0) {
        CC_SHA256_Update(&context, buffer, (CC_LONG)count);
    }
    BOOL failed = stream.streamError != nil;
    [stream close];
    if (failed || count < 0) return nil;

    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest, &context);
    NSMutableString *result = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [result appendFormat:@"%02x", digest[i]];
    }
    return result;
}

- (void)downloadCatalogRuntime:(NSDictionary *)runtime completion:(void (^)(BOOL success))completion {
    NSString *identifier = runtime[@"id"];
    NSString *downloadURL = runtime[@"download_url"];
    NSURL *url = [NSURL URLWithString:downloadURL];
    if (![url.scheme.lowercaseString isEqualToString:@"https"] || !url.host.length) { if (completion) completion(NO); return; }

    static NSMutableDictionary<NSString *, NSMutableArray *> *runtimeWaiters;
    static dispatch_once_t waitersOnce;
    dispatch_once(&waitersOnce, ^{
        runtimeWaiters = [NSMutableDictionary new];
    });
    @synchronized (runtimeWaiters) {
        if (runtimeWaiters[identifier]) {
            if (completion) [runtimeWaiters[identifier] addObject:[completion copy]];
            return;
        }
        runtimeWaiters[identifier] = [NSMutableArray new];
        if (completion) [runtimeWaiters[identifier] addObject:[completion copy]];
    }
    NSString *runtimeDirectory = [NSString stringWithFormat:@"%s/java_runtimes/%@", getenv("AME_HOME"), identifier];
    if ([NSFileManager.defaultManager fileExistsAtPath:runtimeDirectory]) {
        NSDictionary *info = [LauncherPrefManageJREViewController parseRuntimeInfo:runtimeDirectory];
        NSString *version = info[@"JAVA_VERSION"];
        NSInteger major = [self majorVersionForFullVersion:version ?: @""].integerValue;
        BOOL valid = !info[@"Error"] &&
            [info[@"OS_NAME"] isEqualToString:@"Darwin"] &&
            [info[@"OS_ARCH"] isEqualToString:@"aarch64"] &&
            major == [runtime[@"java_version"] integerValue];
        if (valid) {
            [self addRuntimePath:runtimeDirectory markInternal:NO];
            [NEXAActiveJavaRequirementScreen updateRuntime:identifier status:@"Installed" progress:@"Ready to use"];
            NSArray *callbacks;
            @synchronized (runtimeWaiters) {
                callbacks = [runtimeWaiters[identifier] copy];
                [runtimeWaiters removeObjectForKey:identifier];
            }
            NSNumber *javaVersion = runtime[@"java_version"];
            self.selectedRuntimes[javaVersion.stringValue] = identifier;
            setPrefObject(@"java.java_homes", self.selectedRuntimes);
            for (void (^callback)(BOOL) in callbacks) callback(YES);
            return;
        }
        [NSFileManager.defaultManager removeItemAtPath:runtimeDirectory error:nil];
    }
    LauncherNavigationController *nav = nil;
    UISplitViewController *split = (id)currentVC();
    if ([split isKindOfClass:UISplitViewController.class] && split.viewControllers.count > 1) nav = (id)split.viewControllers[1];
    NEXAJavaRequirementViewController *requirements = NEXAActiveJavaRequirementScreen;
    if (!requirements) {
        NSMutableArray *ordered = [self.catalogRuntimes mutableCopy] ?: [NSMutableArray new];
        [ordered sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [b[@"java_version"] compare:a[@"java_version"]];
        }];
        requirements = [[NEXAJavaRequirementViewController alloc] initWithRuntimes:ordered activeRuntimeID:identifier];
        NEXAActiveJavaRequirementScreen = requirements;
        UIViewController *presenter = nav.topViewController ?: nav;
        if (presenter && !presenter.presentedViewController) [presenter presentViewController:requirements animated:YES completion:nil];
    }
    [requirements setActiveRuntimeID:identifier];
    [requirements updateRuntime:identifier status:@"Downloading…" progress:@"0 MB"];
    __block void (^startAttempt)(NSUInteger);
    startAttempt = ^(NSUInteger attempt) {
        __block NSURLSessionDownloadTask *task = nil;
        NEXAJavaDownloadProgressObserver *progressObserver = [NEXAJavaDownloadProgressObserver new];
        progressObserver.screen = requirements;
        progressObserver.runtimeID = identifier;
        progressObserver.totalBytes = [runtime[@"size_bytes"] unsignedLongLongValue];
        task = [[NSURLSession sharedSession] downloadTaskWithURL:url completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
            @try {
                [task.progress removeObserver:progressObserver forKeyPath:@"fractionCompleted"];
            } @catch (NSException *exception) {
            }
            __block NSString *message = nil;
            NSString *temporaryArchive = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.tar.xz", identifier]];
            if (!error && [response isKindOfClass:NSHTTPURLResponse.class] && ((NSHTTPURLResponse *)response).statusCode == 200 && [response.URL.scheme.lowercaseString isEqualToString:@"https"] && location) {
                NSError *moveError = nil;
                [NSFileManager.defaultManager removeItemAtPath:temporaryArchive error:nil];
                [NSFileManager.defaultManager moveItemAtURL:location toURL:[NSURL fileURLWithPath:temporaryArchive] error:&moveError];
                if (moveError) {
                    message = moveError.localizedDescription;
                } else {
                    unsigned long long actualSize = [NSFileManager.defaultManager attributesOfItemAtPath:temporaryArchive error:nil].fileSize;
                    NSString *actualChecksum = [self sha256ForFileAtPath:temporaryArchive];
                    if (actualSize != [runtime[@"size_bytes"] unsignedLongLongValue]) {
                        message = @"The downloaded archive size does not match the catalog.";
                    } else if (![actualChecksum.lowercaseString isEqualToString:[runtime[@"sha256"] lowercaseString]]) {
                        message = @"The downloaded archive failed SHA-256 verification.";
                    } else {
                        NSProgress *extractProgress = [NSProgress progressWithTotalUnitCount:actualSize];
                        NSProgress *fileProgress = [NSProgress progressWithTotalUnitCount:0];
                        dispatch_async(dispatch_get_main_queue(), ^{
                            [requirements updateRuntime:identifier status:@"Installing…" progress:@"Installing Java runtime…"];
                        });
                        NSString *outputPath = runtimeDirectory;
                        message = [LauncherPrefManageJREViewController extractTarXZ:temporaryArchive to:outputPath progress:extractProgress fileProgress:fileProgress fileCallback:^(NSString *fileName) {
                            NSString *completed = [NSByteCountFormatter stringFromByteCount:fileProgress.completedUnitCount countStyle:NSByteCountFormatterCountStyleMemory];
                            NSString *total = [NSByteCountFormatter stringFromByteCount:fileProgress.totalUnitCount countStyle:NSByteCountFormatterCountStyleMemory];
                            [requirements updateRuntime:identifier status:@"Installing…" progress:[NSString stringWithFormat:@"Extracting %@ · %@/%@", fileName.lastPathComponent, completed, total]];
                        }];
                    }
                }
            } else {
                message = error.localizedDescription ?: [NSString stringWithFormat:@"The runtime server returned an unsuccessful response (HTTP %ld).", (long)[(NSHTTPURLResponse *)response statusCode]];
            }

            [NSFileManager.defaultManager removeItemAtPath:temporaryArchive error:nil];
            if (!message) {
                NSDictionary *runtimeInfo = [LauncherPrefManageJREViewController parseRuntimeInfo:runtimeDirectory];
                NSString *installedVersion = runtimeInfo[@"JAVA_VERSION"];
                NSInteger installedMajor = [self majorVersionForFullVersion:installedVersion ?: @""].integerValue;
                if (runtimeInfo[@"Error"] || !installedVersion.length) {
                    message = runtimeInfo[@"Error"] ?: @"The runtime archive does not contain a valid release file.";
                } else if (![runtimeInfo[@"OS_NAME"] isEqualToString:@"Darwin"] || ![runtimeInfo[@"OS_ARCH"] isEqualToString:@"aarch64"]) {
                    message = [NSString stringWithFormat:@"The runtime is not compatible with iOS ARM64 (OS: %@, architecture: %@).", runtimeInfo[@"OS_NAME"] ?: @"unknown", runtimeInfo[@"OS_ARCH"] ?: @"unknown"];
                } else if (installedMajor != [runtime[@"java_version"] integerValue]) {
                    message = [NSString stringWithFormat:@"The archive contains Java %@, but the catalog declares Java %@.", installedVersion, runtime[@"java_version"]];
                }
            }

            if (message && attempt < 3) {
                [NSFileManager.defaultManager removeItemAtPath:temporaryArchive error:nil];
                [NSFileManager.defaultManager removeItemAtPath:runtimeDirectory error:nil];
                dispatch_async(dispatch_get_main_queue(), ^{
                    [requirements updateRuntime:identifier status:[NSString stringWithFormat:@"Retrying (%lu/3)…", (unsigned long)(attempt + 1)] progress:message];
                });
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(attempt * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    startAttempt(attempt + 1);
                });
                return;
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                NSNumber *runtimeVersion = @([runtime[@"java_version"] integerValue]);
                if (!message) {
                    [self addRuntimePath:runtimeDirectory markInternal:NO];
                    NSUInteger registeredIndex = [self.javaRuntimes[runtimeVersion] indexOfObject:identifier];
                    if (registeredIndex == NSNotFound) {
                        message = @"The runtime archive did not register a valid Darwin ARM64 Java runtime.";
                    } else {
                        objc_setAssociatedObject(self.javaRuntimes[runtimeVersion][registeredIndex], @"installing", @(NO), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        NSString *selectedRuntime = self.selectedRuntimes[runtimeVersion.stringValue];
                        if (![selectedRuntime isKindOfClass:NSString.class] || !selectedRuntime.length) {
                            self.selectedRuntimes[runtimeVersion.stringValue] = identifier;
                        }
                    }
                }

                if (message) {
                    for (NSNumber *version in self.sortedJavaVersions.copy) {
                        NSMutableArray *installedRuntimes = self.javaRuntimes[version];
                        NSUInteger registeredIndex = [installedRuntimes indexOfObject:identifier];
                        if (registeredIndex == NSNotFound) continue;
                        [installedRuntimes removeObjectAtIndex:registeredIndex];
                        if ([self.selectedRuntimes[version.stringValue] isEqualToString:identifier]) {
                            if (installedRuntimes.count > 0) {
                                self.selectedRuntimes[version.stringValue] = installedRuntimes.firstObject;
                            } else {
                                [self.selectedRuntimes removeObjectForKey:version.stringValue];
                            }
                        }
                        if (installedRuntimes.count == 0) {
                            [self.javaRuntimes removeObjectForKey:version];
                            [self.sortedJavaVersions removeObject:version];
                        }
                    }
                } else {
                    self.selectedRuntimes[runtimeVersion.stringValue] = identifier;
                }

                setPrefObject(@"java.java_homes", self.selectedRuntimes);
                if (message) [NSFileManager.defaultManager removeItemAtPath:runtimeDirectory error:nil];
                [requirements updateRuntime:identifier status:message ? @"Failed" : @"Installed" progress:message ?: @"Ready to use"];
                [self.tableView reloadData];                NSArray *callbacks;
                @synchronized (runtimeWaiters) {
                    callbacks = [runtimeWaiters[identifier] copy];
                    [runtimeWaiters removeObjectForKey:identifier];
                }
                for (void (^callback)(BOOL) in callbacks) callback(message == nil);
                startAttempt = nil;
            });
        }];
        [task.progress addObserver:progressObserver forKeyPath:@"fractionCompleted" options:NSKeyValueObservingOptionInitial context:NULL];
        [task resume];
    };
    startAttempt(1);
}


#pragma mark Table view

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sortedJavaVersions.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    NSNumber *version = self.sortedJavaVersions[section];
    switch (self.sortedJavaVersions[section].intValue) {
        case DEFAULT_JRE: return localize(@"preference.manage_runtime.header.default", nil);
        case INVALID_JRE: return localize(@"preference.manage_runtime.header.invalid", nil);
        default: return [NSString stringWithFormat:@"Java %@", self.sortedJavaVersions[section]];
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (self.sortedJavaVersions[section].intValue) {
        case DEFAULT_JRE: return localize(@"preference.manage_runtime.footer.default", nil);
        case 8: return localize(@"preference.manage_runtime.footer.java8", nil);
        case 17: return localize(@"preference.manage_runtime.footer.java17", nil);
        default: return nil;
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.javaRuntimes[self.sortedJavaVersions[section]].count;
}

- (UITableViewCell *)tableView:(nonnull UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    switch (indexPath.section) {
        case 0: return [self tableView:tableView cellForDefaultRowAtIndexPath:indexPath];
        default: return [self tableView:tableView cellForRuntimeRowAtIndexPath:indexPath];
    }
}

- (UITableViewCell *)tableView:(nonnull UITableView *)tableView cellForDefaultRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"DefaultCell"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"DefaultCell"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    cell.textLabel.text = localize(self.javaRuntimes[@DEFAULT_JRE][indexPath.row], nil);
    cell.textLabel.numberOfLines = 1;
    cell.textLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    cell.detailTextLabel.text = nil;
    NSInteger minimumVersion = indexPath.row == 1 ? 17 : (indexPath.row == 2 ? 25 : (indexPath.row == 3 ? 21 : 8));
    BOOL hasCompatibleRuntime = NO;
    for (NSNumber *runtimeMajor in self.sortedJavaVersions) {
        if (runtimeMajor.integerValue >= minimumVersion && runtimeMajor.integerValue != INVALID_JRE && self.javaRuntimes[runtimeMajor].count) {
            hasCompatibleRuntime = YES;
            break;
        }
    }
    UIButton *versionButton = [UIButton buttonWithType:UIButtonTypeSystem];
    versionButton.frame = CGRectMake(0, 0, 104, 34);
    versionButton.tag = indexPath.row;
    versionButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    versionButton.titleLabel.adjustsFontSizeToFitWidth = YES;
    versionButton.titleLabel.minimumScaleFactor = 0.8;
    versionButton.layer.cornerRadius = 9;
    versionButton.layer.borderWidth = 1;
    versionButton.layer.borderColor = (hasCompatibleRuntime ? self.view.tintColor : UIColor.systemGrayColor).CGColor;
    versionButton.backgroundColor = [(hasCompatibleRuntime ? self.view.tintColor : UIColor.systemGrayColor) colorWithAlphaComponent:0.12];
    NSDictionary *defaults = self.selectedRuntimes[@"0"];
    NSString *selectedVersion = defaults[self.selectedRTTags[indexPath.row]];
    [versionButton setTitle:selectedVersion.length ? [NSString stringWithFormat:@"Java %@", selectedVersion] : @"Auto" forState:UIControlStateNormal];
    [versionButton setTitleColor:hasCompatibleRuntime ? self.view.tintColor : UIColor.systemGrayColor forState:UIControlStateNormal];
    versionButton.enabled = hasCompatibleRuntime;
    versionButton.accessibilityLabel = [NSString stringWithFormat:@"%@, %@%@", cell.textLabel.text, versionButton.currentTitle, hasCompatibleRuntime ? @"" : @", no compatible Java runtime installed"];
    [versionButton addTarget:self action:@selector(preferredJavaButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
    cell.accessoryView = versionButton;
    cell.accessoryType = UITableViewCellAccessoryNone;
    return cell;
}

- (UITableViewCell *)tableView:(nonnull UITableView *)tableView cellForRuntimeRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"RTCell"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"RTCell"];
    }
    NSNumber *version = self.sortedJavaVersions[indexPath.section];
    NSString *name = self.javaRuntimes[version][indexPath.row];
    BOOL isInternal = [objc_getAssociatedObject(name, @"internalJRE") boolValue];
    BOOL isInstalling = [objc_getAssociatedObject(name, @"installing") boolValue];
    if (isInternal) {
        cell.textLabel.text = [NSString stringWithFormat:@"[Internal] %@", name];
    } else {
        cell.textLabel.text = name;
    }

    if (isInstalling) {
        self.installingIndexPath = indexPath;

        LauncherNavigationController *nav = (id)self.navigationController;
        if (!currentProgressView) {
            currentProgressView = [[NSClassFromString(@"WFWorkflowProgressView") alloc] initWithFrame:CGRectMake(0, 0, 30, 30)];
            currentProgressView.resolvedTintColor = self.view.tintColor;
            [currentProgressView addTarget:LauncherPrefManageJREViewController.class
                action:@selector(actionCancelImportRuntime) forControlEvents:UIControlEventPrimaryActionTriggered];
        }

        cell.accessoryView = currentProgressView;
    } else {
        cell.accessoryView = nil;
    }

    // Set checkmark; with internal runtime it's a bit tricky to check
    if ([self.selectedRuntimes[version.stringValue] isEqualToString:name] ||
      (isInternal && [self.selectedRuntimes[version.stringValue] isEqualToString:@"internal"])) {
        cell.accessoryType = UITableViewCellAccessoryCheckmark;
    } else {
        cell.accessoryType = UITableViewCellAccessoryNone;
    }

    // Display size
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        unsigned long long folderSize = 0;
        NSString *directory = [NSString stringWithFormat:@"%@/java_runtimes/%@",
            isInternal ? NSBundle.mainBundle.bundlePath : @(getenv("AME_HOME")),
            name];
        [NSFileManager.defaultManager nr_getAllocatedSize:&folderSize ofDirectoryAtURL:[NSURL fileURLWithPath:directory] error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ - %@",
                [self javaVersionForPath:directory],
                [NSByteCountFormatter stringFromByteCount:folderSize countStyle:NSByteCountFormatterCountStyleMemory]];
        });
    });

    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    if (indexPath.section == 0) {
        [self tableView:tableView openPickerAtIndexPath:indexPath
            minVersion:(indexPath.row == 1 ? 17 : (indexPath.row == 3 ? 25 : 8))];
        return;
    } else if (self.sortedJavaVersions[indexPath.section].intValue == INVALID_JRE) {
        // TODO: do something, like alert explaining that the runtime has missing files
        return;
    }

    // Update preference
    NSNumber *version = self.sortedJavaVersions[indexPath.section];
    NSString *name = self.javaRuntimes[version][indexPath.row];
    BOOL isInternal = [objc_getAssociatedObject(name, @"internalJRE") boolValue];
    if (isInternal) {
        self.selectedRuntimes[version.stringValue] = @"internal";
    } else {
        self.selectedRuntimes[version.stringValue] = name;
    }
    setPrefObject(@"java.java_homes", self.selectedRuntimes);

    // Update checkmark
    NSInteger runtimeCount = [self tableView:tableView numberOfRowsInSection:indexPath.section];
    for (int i = 0; i < runtimeCount; i++) {
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:indexPath.section]];
        if (i == indexPath.row) {
            cell.accessoryType = UITableViewCellAccessoryCheckmark;
        } else {
            cell.accessoryType = UITableViewCellAccessoryNone;
        }
    }
}

#pragma mark Context Menu configuration

- (void)preferredJavaButtonTapped:(UIButton *)sender {
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:sender.tag inSection:0];
    [self tableView:self.tableView openPickerAtIndexPath:indexPath minVersion:(sender.tag == 1 ? 17 : (sender.tag == 2 ? 25 : (sender.tag == 3 ? 21 : 8)))];
}

- (void)tableView:(UITableView *)tableView openPickerAtIndexPath:(NSIndexPath *)indexPath minVersion:(NSInteger)minVer {
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    UIButton *versionButton = [cell.accessoryView isKindOfClass:UIButton.class] ? (UIButton *)cell.accessoryView : nil;
    NSMutableArray *menuItems = [NSMutableArray new];
    for (NSNumber *runtimeMajor in self.sortedJavaVersions) {
        NSInteger major = runtimeMajor.integerValue;
        if (major < minVer || major == DEFAULT_JRE || major == INVALID_JRE) continue;
        NSString *versionTitle = [NSString stringWithFormat:@"Java %@", runtimeMajor];
        NSString *selectedMajor = runtimeMajor.stringValue;
        [menuItems addObject:[UIAction
            actionWithTitle:versionTitle
            image:nil
            identifier:nil
            handler:^(UIAction *action) {
                ((NSMutableDictionary *)self.selectedRuntimes[@"0"])[self.selectedRTTags[indexPath.row]] = selectedMajor;
                setPrefObject(@"java.java_homes", self.selectedRuntimes);
                [versionButton setTitle:versionTitle forState:UIControlStateNormal];
                versionButton.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", cell.textLabel.text, versionTitle];
            }]];
    }

    if (menuItems.count == 0) {
        [menuItems addObject:[UIAction
            actionWithTitle:localize(@"None", nil)
            image:nil
            identifier:nil
            handler:^(UIAction *action){}]];
    }

    self.currentMenu = [UIMenu menuWithTitle:cell.textLabel.text children:menuItems];
    versionButton.interactions = @[];
    UIContextMenuInteraction *interaction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    [versionButton addInteraction:interaction];
    [interaction _presentMenuAtLocation:CGPointZero];
}

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configurationForMenuAtLocation:(CGPoint)location
{
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> * _Nonnull suggestedActions) {
        return self.currentMenu;
    }];
}

- (_UIContextMenuStyle *)_contextMenuInteraction:(UIContextMenuInteraction *)interaction
styleForMenuWithConfiguration:(UIContextMenuConfiguration *)configuration
{
    _UIContextMenuStyle *style = [_UIContextMenuStyle defaultStyle];
    style.preferredLayout = 3; // _UIContextMenuLayoutCompactMenu
    return style;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (editingStyle != UITableViewCellEditingStyleDelete) return;

    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    NSString *title = localize(@"preference.title.confirm", nil);
    NSString *message = [NSString stringWithFormat:localize(@"preference.title.confirm.delete_runtime", nil), cell.textLabel.text];
    UIAlertController *confirmAlert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleActionSheet];
    confirmAlert.popoverPresentationController.sourceView = cell;
    confirmAlert.popoverPresentationController.sourceRect = cell.bounds;
    UIAlertAction *ok = [UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDestructive handler:^(UIAlertAction * _Nonnull action) {
        NSError *error;
        NSString *directory = [NSString stringWithFormat:@"%s/java_runtimes/%@", getenv("AME_HOME"), cell.textLabel.text];
        [NSFileManager.defaultManager removeItemAtPath:directory error:&error];
        if(!error) {
            [self removeRuntimeAtIndexPath:indexPath];
            [self.tableView reloadData];
        } else {
            showDialog(localize(@"Error", nil), error.localizedDescription);
        }
    }];
    UIAlertAction *cancel = [UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil];
    [confirmAlert addAction:cancel];
    [confirmAlert addAction:ok];
    [self presentViewController:confirmAlert animated:YES completion:nil];
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath
{
    NSNumber *version = self.sortedJavaVersions[indexPath.section];
    NSString *name = self.javaRuntimes[version][indexPath.row];
    BOOL isInternal = [objc_getAssociatedObject(name, @"internalJRE") boolValue];
    BOOL isInstalling = [objc_getAssociatedObject(name, @"installing") boolValue] && currentProgressView.fractionCompleted > 0.0f;
    if (isInternal || isInstalling) {
        return UITableViewCellEditingStyleNone;
    } else {
        return UITableViewCellEditingStyleDelete;
    }
}

#pragma mark Version parser

- (NSString *)javaVersionForPath:(NSString *)path {
    NSDictionary *runtimeInfo = [LauncherPrefManageJREViewController parseRuntimeInfo:path];
    NSString *version = runtimeInfo[@"JAVA_VERSION"];
    if (![version isKindOfClass:NSString.class] || !version.length) {
        return [NSString stringWithFormat:@"Error: %@", runtimeInfo[@"Error"] ?: @"Runtime release file is missing JAVA_VERSION"];
    }
    return version;
}

- (NSNumber *)majorVersionForFullVersion:(NSString *)version {
    if ([version hasPrefix:@"1.8.0"]) {
        return @8;
    } else if ([version hasPrefix:@"Error: "]){
        return @(INVALID_JRE);
    } else {
        return @([version componentsSeparatedByString:@"."][0].intValue);
    }
}
- (NSNumber *)majorVersionForPath:(NSString *)path {
    return [self majorVersionForFullVersion:[self javaVersionForPath:path]];
}

- (void)addRuntimePath:(NSString *)path markInternal:(BOOL)markInternal {
    [self addRuntimePath:path majorVersion:[self majorVersionForPath:path] markInternal:markInternal];
}

- (void)addRuntimePath:(NSString *)path majorVersion:(NSNumber *)majorVer markInternal:(BOOL)markInternal {
    if (!self.javaRuntimes[majorVer]) {
        self.javaRuntimes[majorVer] = [NSMutableArray new];
        [self.sortedJavaVersions addObject:majorVer];
        [self.sortedJavaVersions sortUsingSelector:@selector(compare:)];
    }

    NSString *file = path.lastPathComponent;
    objc_setAssociatedObject(file, @"internalJRE", @(markInternal), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!markInternal) {
        NSString *installingDir = [path stringByAppendingPathComponent:@".installing"];
        BOOL markInstalling = [NSFileManager.defaultManager fileExistsAtPath:installingDir isDirectory:nil];
        objc_setAssociatedObject(file, @"installing", @(markInstalling), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    if (![self.javaRuntimes[majorVer] containsObject:file]) [self.javaRuntimes[majorVer] addObject:file];
}

- (void)removeRuntimeAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    NSNumber *version = self.sortedJavaVersions[indexPath.section];
    NSString *name = self.javaRuntimes[version][indexPath.row];

    [self.javaRuntimes[version] removeObject:name];
    if (self.javaRuntimes[version].count == 0) {
        [self.javaRuntimes removeObjectForKey:version];
        [self.selectedRuntimes removeObjectForKey:version.stringValue];
        [self.sortedJavaVersions removeObject:version];
    } else if (cell.accessoryType == UITableViewCellAccessoryCheckmark) {
        self.selectedRuntimes[version.stringValue] = self.javaRuntimes[version][0];
    }

    setPrefObject(@"java.java_homes", self.selectedRuntimes);
}

- (void)scanInstalledRuntimes {
    NSString *internalPath = [NSString stringWithFormat:@"%@/java_runtimes", NSBundle.mainBundle.bundlePath];
    NSString *externalPath = [NSString stringWithFormat:@"%s/java_runtimes", getenv("AME_HOME")];
    dispatch_group_t group = dispatch_group_create();
    dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_UTILITY, 0);
    __block NSArray<NSDictionary *> *internalRuntimes = @[];
    __block NSArray<NSDictionary *> *externalRuntimes = @[];

    void (^scanPath)(NSString *, BOOL, void (^)(NSArray<NSDictionary *> *)) = ^(NSString *directory, BOOL internal, void (^completion)(NSArray<NSDictionary *> *)) {
        NSMutableArray<NSDictionary *> *found = [NSMutableArray new];
        NSArray<NSString *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtPath:directory error:nil] ?: @[];
        for (NSString *file in files) {
            NSString *runtimePath = [directory stringByAppendingPathComponent:file];
            BOOL isDirectory = NO;
            if (![NSFileManager.defaultManager fileExistsAtPath:runtimePath isDirectory:&isDirectory] || !isDirectory) continue;
            NSDictionary *info = [LauncherPrefManageJREViewController parseRuntimeInfo:runtimePath];
            NSString *version = info[@"JAVA_VERSION"];
            NSInteger major = 0;
            if ([version isKindOfClass:NSString.class] && version.length) {
                major = [version hasPrefix:@"1.8.0"] ? 8 : [version componentsSeparatedByString:@"."].firstObject.integerValue;
            }
            NSNumber *majorVersion = major >= 8 ? @(major) : @(INVALID_JRE);
            [found addObject:@{@"path": runtimePath, @"major": majorVersion, @"internal": @(internal)}];
        }
        completion(found.copy);
    };

    dispatch_group_async(group, queue, ^{
        scanPath(internalPath, YES, ^(NSArray<NSDictionary *> *runtimes) {
            internalRuntimes = runtimes;
        });
    });
    dispatch_group_async(group, queue, ^{
        scanPath(externalPath, NO, ^(NSArray<NSDictionary *> *runtimes) {
            externalRuntimes = runtimes;
        });
    });

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        for (NSDictionary *runtime in internalRuntimes) {
            [self addRuntimePath:runtime[@"path"] majorVersion:runtime[@"major"] markInternal:YES];
        }
        for (NSDictionary *runtime in externalRuntimes) {
            [self addRuntimePath:runtime[@"path"] majorVersion:runtime[@"major"] markInternal:NO];
        }

        BOOL addedDefaultRuntimeSelection = NO;
        for (NSNumber *runtimeMajor in self.sortedJavaVersions) {
            if (runtimeMajor.integerValue == DEFAULT_JRE || runtimeMajor.integerValue == INVALID_JRE) continue;
            NSString *majorKey = runtimeMajor.stringValue;
            id currentSelection = self.selectedRuntimes[majorKey];
            if ([currentSelection isKindOfClass:NSString.class] && [currentSelection length] > 0) continue;
            NSArray<NSString *> *availableRuntimes = self.javaRuntimes[runtimeMajor];
            if (availableRuntimes.count == 0) continue;
            NSString *selectedRuntime = availableRuntimes.firstObject;
            for (NSString *candidate in availableRuntimes) {
                if ([objc_getAssociatedObject(candidate, @"internalJRE") boolValue]) {
                    selectedRuntime = @"internal";
                    break;
                }
            }
            self.selectedRuntimes[majorKey] = selectedRuntime;
            addedDefaultRuntimeSelection = YES;
        }
        if (addedDefaultRuntimeSelection) {
            setPrefObject(@"java.java_homes", self.selectedRuntimes);
        }
        [self.tableView reloadData];
    });
}

#pragma mark Extract tar.xz

+ (NSDictionary *)parseRuntimeInfo:(NSString *)path {
    NSError *error;
    NSString *releaseFile = [path stringByAppendingPathComponent:@"release"];
    NSString *content = [NSString stringWithContentsOfFile:releaseFile encoding:NSUTF8StringEncoding error:&error];
    if (error) {
        return @{@"Error": error.localizedDescription};
    }

    NSMutableDictionary *dict = [NSMutableDictionary new];
    for (NSString *line in [content componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        if (!line.length) continue;
        NSRange separator = [line rangeOfString:@"="];
        if (separator.location == NSNotFound || separator.location == 0) continue;
        NSString *key = [[line substringToIndex:separator.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSString *value = [[line substringFromIndex:separator.location + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (value.length >= 2 && [value hasPrefix:@"\""] && [value hasSuffix:@"\""]) {
            value = [value substringWithRange:NSMakeRange(1, value.length - 2)];
        }
        if (key.length) dict[key] = value;
    }
    return dict;
}

+ (NSString *)validateRuntimeInfo:(NSString *)path {
    NSDictionary *dict = [self parseRuntimeInfo:path];
    NSString *javaVersion = dict[@"JAVA_VERSION"];
    NSInteger javaMajorVersion = [javaVersion hasPrefix:@"1.8.0"] ? 8 : [javaVersion componentsSeparatedByString:@"."].firstObject.integerValue;

    if (dict[@"Error"]) {
        return dict[@"Error"];
    } else if (![javaVersion isKindOfClass:NSString.class] || !javaVersion.length) {
        return @"Runtime release file is missing JAVA_VERSION";
    } else if (![dict[@"OS_ARCH"] isEqualToString:@"aarch64"]) {
        return [NSString stringWithFormat:@"Wrong runtime architecture: %@ (need aarch64)", dict[@"OS_ARCH"]];
    } else if (![dict[@"OS_NAME"] isEqualToString:@"Darwin"]) {
        return [NSString stringWithFormat:@"Wrong runtime platform: %@ (need Darwin)", dict[@"OS_NAME"]];
    } else if (javaMajorVersion < 8) {
        return [NSString stringWithFormat:@"Unsupported Java version: %@", javaVersion];
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        LauncherPrefManageJREViewController *shared = self.sharedRuntimeManager;
        [shared addRuntimePath:path markInternal:NO];
        [shared.tableView reloadData];
        LauncherPrefManageJREViewController *visible = self.currentInstance;
        if (visible && visible != shared) {
            [visible addRuntimePath:path markInternal:NO];
            [visible.tableView reloadData];
        }
    });

    dispatch_async(dispatch_get_main_queue(), ^{
        LauncherPrefManageJREViewController *controller = self.currentInstance;
        if (controller.installingIndexPath) {
            [controller.tableView scrollToRowAtIndexPath:controller.installingIndexPath
                atScrollPosition:UITableViewScrollPositionBottom animated:YES];
        }
    });
    return nil;
}

+ (NSString *)lzmaErrorDescriptionForCode:(int)code {
    switch (code) {
        case LZMA_MEM_ERROR:
            return @"Memory allocation failed";
        case LZMA_FORMAT_ERROR:
            return @"The input is not in the .xz format";
        case LZMA_OPTIONS_ERROR:
            return @"Unsupported compression options";
        case LZMA_DATA_ERROR:
            return @"Compressed file is corrupt";
        case LZMA_BUF_ERROR:
            return @"Compressed file is truncated or otherwise corrupt";
        default:
            return @"Unknown error, possibly a bug";
    }
}

// Reference: https://github.com/xz-mirror/xz/blob/master/doc/examples/02_decompress.c
+ (NSString *)extractTarXZ:(NSString *)inPath to:(NSString *)outPath progress:(NSProgress *)progress fileProgress:(NSProgress *)fileProgress fileCallback:(void(^)(NSString* name))fileCallback {
    NSString *installingDir = [outPath stringByAppendingPathComponent:@".installing"];
    [NSFileManager.defaultManager createDirectoryAtPath:installingDir withIntermediateDirectories:YES attributes:nil error:nil];

    NSInputStream *inFile = [NSInputStream inputStreamWithFileAtPath:inPath];
    [inFile open];

    NSString *msg = nil;
    lzma_stream strm = LZMA_STREAM_INIT;
    lzma_action action = LZMA_RUN;
    uint8_t inbuf[BUFSIZ], outbuf[512];

    lzma_ret ret = lzma_stream_decoder(&strm, UINT64_MAX, LZMA_CONCATENATED);
    if (ret != LZMA_OK) {
        return [self lzmaErrorDescriptionForCode:ret];
    }

    strm.next_in = NULL;
    strm.avail_in = 0;
    strm.next_out = outbuf;
    strm.avail_out = sizeof(outbuf);

    TarHeader currFileHeader = {0};
    NSString *currFileName = nil;
    NSOutputStream *currFileOut = nil;
    NSUInteger currFileOff = 0;
    NSUInteger currFileSize = 0;

    while (!progress.cancelled) {
        if (strm.avail_in == 0 && inFile.hasBytesAvailable) {
            strm.next_in = inbuf;
            strm.avail_in = [inFile read:inbuf maxLength:sizeof(inbuf)];

            if (strm.avail_in == -1) {
                msg = inFile.streamError.localizedDescription;
                break;
            }

            if (!inFile.hasBytesAvailable) {
                action = LZMA_FINISH;
            }
        }

        ret = lzma_code(&strm, action);
        if (strm.avail_out == 0 || ret == LZMA_STREAM_END) {
            if (currFileOut) {
                size_t remaining = currFileSize - currFileOff;
                size_t write_size = MIN(sizeof(outbuf), remaining);
                currFileOff += write_size;
                // Avoid overloading the main queue
                if (currFileOff % 102400 == 0) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        fileProgress.completedUnitCount = currFileOff;
                        fileCallback(currFileName);
                    });
                }
                if ([currFileOut write:outbuf maxLength:write_size] != write_size) {
                    msg = [NSString stringWithFormat:@"%s: %@", currFileHeader.name, currFileOut.streamError];
                    break;
                } else if (currFileOff >= currFileSize) {
                    [currFileOut close];
                    currFileOut = nil;
                    if ([currFileName isEqualToString:@"release"]) {
                        msg = [LauncherPrefManageJREViewController validateRuntimeInfo:outPath];
                        if (msg) goto cleanup;
                    }
                }
            } else {
                memcpy(&currFileHeader, outbuf, sizeof(outbuf));
                if (currFileHeader.name[0] == '\0') {
                    // EOF
                    break;
                }
                NSString *relativePath = [NSString stringWithUTF8String:currFileHeader.name] ?: @"";
                while ([relativePath hasPrefix:@"./"]) relativePath = [relativePath substringFromIndex:2];
                if ([relativePath isEqualToString:@"."]) relativePath = @"";
                NSString *rootPath = outPath.stringByStandardizingPath;
                NSString *rootPrefix = [rootPath stringByAppendingString:@"/"];
                NSString *absPath = [[rootPath stringByAppendingPathComponent:relativePath] stringByStandardizingPath];
                BOOL isInsideRuntime = [absPath isEqualToString:rootPath] || [absPath hasPrefix:rootPrefix];
                if (((!relativePath.length && currFileHeader.typeflag != '5') || relativePath.isAbsolutePath) || !isInsideRuntime) {
                    msg = @"The runtime archive contains an invalid file path.";
                    goto cleanup;
                }
                NSError *error = nil;
                switch (currFileHeader.typeflag) {
                    case '0':
                    case '\0': { // File
                        currFileName = relativePath;
                        currFileOff = fileProgress.completedUnitCount = 0;
                        currFileSize = fileProgress.totalUnitCount = strtol(currFileHeader.size, NULL, 8);
                        NSLog(@"[RuntimeUnpack] Extracting %@", currFileName);
                        dispatch_async(dispatch_get_main_queue(), ^{
                            fileCallback(currFileName);
                        });

                        NSString *parentPath = absPath.stringByDeletingLastPathComponent;
                        [NSFileManager.defaultManager createDirectoryAtPath:parentPath withIntermediateDirectories:YES attributes:nil error:&error];
                        if (error) {
                            msg = [NSString stringWithFormat:@"%@: %@", relativePath, error.localizedDescription];
                            goto cleanup;
                        }
                        currFileOut = [NSOutputStream outputStreamToFileAtPath:absPath append:NO];
                        [currFileOut open];
                        if (currFileOut.streamError) {
                            msg = [NSString stringWithFormat:@"%@: %@", relativePath, currFileOut.streamError.localizedDescription];
                            goto cleanup;
                        }
                        if (currFileSize == 0) {
                            [currFileOut close];
                            currFileOut = nil;
                            if ([currFileName isEqualToString:@"release"]) {
                                msg = [LauncherPrefManageJREViewController validateRuntimeInfo:outPath];
                                if (msg) goto cleanup;
                            }
                        }
                    } break;
                    case '2': {
                        NSString *linkName = [NSString stringWithUTF8String:currFileHeader.linkname] ?: @"";
                        if (!linkName.length || linkName.isAbsolutePath) {
                            msg = @"The runtime archive contains an invalid symbolic link.";
                            goto cleanup;
                        }
                        NSString *targetPath = [[[absPath stringByDeletingLastPathComponent] stringByAppendingPathComponent:linkName] stringByStandardizingPath];
                        if (![targetPath isEqualToString:rootPath] && ![targetPath hasPrefix:rootPrefix]) {
                            msg = @"The runtime archive contains a symbolic link outside its directory.";
                            goto cleanup;
                        }
                        NSString *parentPath = absPath.stringByDeletingLastPathComponent;
                        [NSFileManager.defaultManager createDirectoryAtPath:parentPath withIntermediateDirectories:YES attributes:nil error:&error];
                        if (error || symlink(linkName.fileSystemRepresentation, absPath.fileSystemRepresentation) != 0) {
                            msg = [NSString stringWithFormat:@"%@: unable to create symbolic link", relativePath];
                            goto cleanup;
                        }
                    } break;
                    case '5': { // Folder
                        [NSFileManager.defaultManager createDirectoryAtPath:absPath withIntermediateDirectories:YES attributes:nil error:&error];
                        if (error) {
                            msg = [NSString stringWithFormat:@"%s: %@", currFileHeader.name, error];
                            goto cleanup;
                        }
                    } break;
                    default: // Ignore everything else
                        if ((currFileHeader.typeflag < '0' || currFileHeader.typeflag > '7')
                        && currFileHeader.typeflag != 'x' && currFileHeader.typeflag != 'g') {
                            msg = [NSString stringWithFormat:@"Invalid typeflag %c", currFileHeader.typeflag];
                            goto cleanup;
                        }
                        NSLog(@"[RuntimeUnpack] Skipped %s (typeflag %c)", currFileHeader.name, currFileHeader.typeflag);
                        break;
                }
            }

            strm.next_out = outbuf;
            strm.avail_out = sizeof(outbuf);

            progress.completedUnitCount = strm.total_in;
        }

        if (ret == LZMA_STREAM_END) {
            break;
        } else if (ret != LZMA_OK) {
            msg = [self lzmaErrorDescriptionForCode:ret];
            break;
        }
    }

cleanup:
    if (msg || progress.cancelled) {
        [NSFileManager.defaultManager removeItemAtPath:outPath error:nil];
    } else {
        [NSFileManager.defaultManager removeItemAtPath:installingDir error:nil];
    }
    lzma_end(&strm);
    [inFile close];
    [currFileOut close];
    return msg;
}

@end
