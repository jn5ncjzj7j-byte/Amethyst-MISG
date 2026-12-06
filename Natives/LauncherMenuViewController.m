#import "authenticator/BaseAuthenticator.h"
#import "AccountListViewController.h"
#import "AFNetworking.h"
#import "ALTServerConnection.h"
#import "HostManagerBridge.h"
#import "LauncherNavigationController.h"
#import "LauncherSplitViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherNewsViewController.h"
#import "LauncherPreferences.h"
#import "LauncherPreferencesViewController.h"
#import "LauncherProfilesViewController.h"
#import "LauncherProfileEditorViewController.h"
#import "installer/ModrinthModsViewController.h"
#import "PLProfiles.h"
#import "UIButton+AFNetworking.h"
#import "UIImageView+AFNetworking.h"
#import "UIKit+hook.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

#include "config.h"
#include <dlfcn.h>

@implementation LauncherMenuCustomItem

+ (LauncherMenuCustomItem *)title:(NSString *)title imageName:(NSString *)imageName action:(id)action {
    LauncherMenuCustomItem *item = [[LauncherMenuCustomItem alloc] init];
    item.title = title;
    item.imageName = imageName;
    item.action = action;
    return item;
}

+ (LauncherMenuCustomItem *)vcClass:(Class)class {
    id vc = [class new];
    LauncherMenuCustomItem *item = [[LauncherMenuCustomItem alloc] init];
    item.title = [vc title];
    item.imageName = [vc imageName];
    // View controllers are put into an array to keep its state
    item.vcArray = @[vc];
    return item;
}

@end


@interface LauncherHomeViewController ()
@property(nonatomic) UILabel *versionValueLabel;
@property(nonatomic) UILabel *runtimeValueLabel;
@property(nonatomic) UILabel *rendererValueLabel;
@property(nonatomic) UILabel *ramValueLabel;
@property(nonatomic) UIStackView *contentStack;
@property(nonatomic) UIButton *versionButton;
@property(nonatomic) UIView *brandHeaderView;
@property(nonatomic) UIView *heroView;
@property(nonatomic) CAGradientLayer *heroSkyLayer;
@property(nonatomic) CAGradientLayer *heroHorizonLayer;
@property(nonatomic) CAGradientLayer *heroPlanetShadeLayer;
@property(nonatomic) NSMutableArray<UIView *> *heroStars;
@property(nonatomic) UIView *heroPlanet;
@property(nonatomic) NSLayoutConstraint *heroPlanetCenterConstraint;
@property(nonatomic) NSLayoutConstraint *heroPlanetWidthConstraint;
@property(nonatomic) NSLayoutConstraint *heroPlanetHeightConstraint;
@property(nonatomic) CGSize lastHeroLayoutSize;
@property(nonatomic) UIStackView *launchRow;
@property(nonatomic) UIStackView *metadataRow;
@property(nonatomic) UIStackView *featureRow;
@property(nonatomic) NSLayoutConstraint *homeScrollLeadingConstraint;
@end

@implementation LauncherHomeViewController

- (NSString *)imageName {
    return @"house.fill";
}

- (instancetype)init {
    self = [super init];
    self.title = @"Home";
    return self;
}

- (UIColor *)nexaColorRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue {
    return [UIColor colorWithRed:red / 255.0 green:green / 255.0 blue:blue / 255.0 alpha:1.0];
}

- (UILabel *)labelWithText:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.numberOfLines = 1;
    return label;
}

- (void)styleFlatPanel:(UIView *)view radius:(CGFloat)radius {
    view.backgroundColor = [self nexaColorRed:15 green:15 blue:31];
    view.layer.cornerRadius = radius;
    view.layer.borderWidth = 1;
    view.layer.borderColor = [self nexaColorRed:54 green:43 blue:91].CGColor;
    view.layer.masksToBounds = YES;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [self nexaColorRed:5 green:6 blue:16];
    self.navigationItem.title = @"Home";
    self.navigationItem.rightBarButtonItem = [sidebarViewController drawAccountButton];
    self.brandHeaderView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 112, 36)];
    UIView *headerOrb = [[UIView alloc] initWithFrame:CGRectMake(0, 6, 24, 24)];
    headerOrb.backgroundColor = [self nexaColorRed:10 green:10 blue:28];
    headerOrb.layer.cornerRadius = 12;
    headerOrb.layer.borderWidth = 1.5;
    headerOrb.layer.borderColor = [self nexaColorRed:171 green:126 blue:255].CGColor;
    headerOrb.layer.shadowColor = [self nexaColorRed:129 green:89 blue:255].CGColor;
    headerOrb.layer.shadowOpacity = 0.9;
    headerOrb.layer.shadowRadius = 10;
    UILabel *headerName = [self labelWithText:@"Home" size:18 weight:UIFontWeightBold color:UIColor.whiteColor];
    headerName.frame = CGRectMake(34, 0, 78, 36);
    [self.brandHeaderView addSubview:headerOrb];
    [self.brandHeaderView addSubview:headerName];

    UIScrollView *scrollView = [UIScrollView new];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:scrollView];

    self.contentStack = [UIStackView new];
    self.contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.contentStack.axis = UILayoutConstraintAxisVertical;
    self.contentStack.spacing = 16;
    [scrollView addSubview:self.contentStack];

    self.homeScrollLeadingConstraint = [scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor];
    [NSLayoutConstraint activateConstraints:@[
        self.homeScrollLeadingConstraint,
        [scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scrollView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.contentStack.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor constant:24],
        [self.contentStack.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor constant:-24],
        [self.contentStack.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor constant:18],
        [self.contentStack.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor constant:-24],
        [self.contentStack.widthAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.widthAnchor constant:-48]
    ]];

    [self buildHero];
    [self buildMetadata];
    [self buildFeatureSection];
    [self buildNewsCard];
    [self refreshProfileInformation];
}

- (UIView *)makeCosmicHero {
    UIView *hero = [UIView new];
    hero.translatesAutoresizingMaskIntoConstraints = NO;
    hero.backgroundColor = [self nexaColorRed:5 green:7 blue:21];
    hero.layer.cornerRadius = 24;
    hero.layer.borderWidth = 1;
    hero.layer.borderColor = [self nexaColorRed:69 green:56 blue:124].CGColor;
    hero.clipsToBounds = YES;

    CAGradientLayer *sky = [CAGradientLayer layer];
    self.heroSkyLayer = sky;
    sky.frame = hero.bounds;
    sky.colors = @[
        (id)[self nexaColorRed:3 green:5 blue:17].CGColor,
        (id)[self nexaColorRed:18 green:14 blue:46].CGColor,
        (id)[self nexaColorRed:44 green:24 blue:77].CGColor
    ];
    sky.locations = @[@0.0, @0.65, @1.0];
    [hero.layer addSublayer:sky];

    self.heroStars = [NSMutableArray arrayWithCapacity:42];
    for (NSUInteger i = 0; i < 42; i++) {
        CGFloat x = (CGFloat)((i * 137 + 29) % 997) / 997.0;
        CGFloat y = (CGFloat)((i * 83 + 17) % 211) / 270.0;
        CGFloat diameter = (i % 7 == 0) ? 2.4 : 1.3;
        UIView *star = [[UIView alloc] initWithFrame:CGRectMake(x * CGRectGetWidth(hero.bounds), y * CGRectGetHeight(hero.bounds), diameter, diameter)];
        star.backgroundColor = [UIColor colorWithWhite:1 alpha:(i % 5 == 0) ? 0.95 : 0.55];
        star.layer.cornerRadius = diameter / 2.0;
        [hero addSubview:star];
        [self.heroStars addObject:star];
    }

    UIView *planet = [UIView new];
    planet.translatesAutoresizingMaskIntoConstraints = NO;
    planet.backgroundColor = [self nexaColorRed:16 green:19 blue:49];
    planet.layer.cornerRadius = 150;
    planet.layer.borderWidth = 2;
    planet.layer.borderColor = [self nexaColorRed:129 green:151 blue:255].CGColor;
    planet.layer.shadowColor = [self nexaColorRed:115 green:91 blue:255].CGColor;
    planet.layer.shadowOpacity = 0.9;
    planet.layer.shadowRadius = 32;
    planet.layer.shadowOffset = CGSizeZero;

    CAGradientLayer *planetShade = [CAGradientLayer layer];
    self.heroPlanetShadeLayer = planetShade;
    planetShade.frame = CGRectMake(0, 0, 300, 300);
    planetShade.cornerRadius = 150;
    planetShade.colors = @[
        (id)[self nexaColorRed:36 green:47 blue:88].CGColor,
        (id)[self nexaColorRed:13 green:15 blue:39].CGColor,
        (id)[self nexaColorRed:3 green:4 blue:16].CGColor
    ];
    planetShade.startPoint = CGPointMake(0.35, 0);
    planetShade.endPoint = CGPointMake(0.68, 1);
    [planet.layer addSublayer:planetShade];

    UIView *horizon = [UIView new];
    horizon.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *horizonGlow = [CAGradientLayer layer];
    horizonGlow.colors = @[
        (id)[UIColor colorWithRed:0.28 green:0.18 blue:0.72 alpha:0.0].CGColor,
        (id)[UIColor colorWithRed:0.55 green:0.34 blue:0.94 alpha:0.28].CGColor,
        (id)[UIColor colorWithRed:0.88 green:0.68 blue:1.0 alpha:0.52].CGColor,
        (id)[UIColor colorWithRed:0.34 green:0.22 blue:0.76 alpha:0.0].CGColor
    ];
    horizonGlow.locations = @[@0.0, @0.38, @0.52, @1.0];
    self.heroHorizonLayer = horizonGlow;
    horizonGlow.frame = CGRectMake(0, 0, CGRectGetWidth(hero.bounds), 52);
    horizonGlow.startPoint = CGPointMake(0, 0.5);
    horizonGlow.endPoint = CGPointMake(1, 0.5);
    [horizon.layer addSublayer:horizonGlow];
    [hero addSubview:planet];
    [hero addSubview:horizon];
    self.heroPlanet = planet;
    self.heroPlanetCenterConstraint = [planet.centerXAnchor constraintEqualToAnchor:hero.centerXAnchor constant:0];
    [NSLayoutConstraint activateConstraints:@[
        self.heroPlanetWidthConstraint = [planet.widthAnchor constraintEqualToConstant:300],
        self.heroPlanetHeightConstraint = [planet.heightAnchor constraintEqualToConstant:300],
        self.heroPlanetCenterConstraint,
        [planet.centerYAnchor constraintEqualToAnchor:hero.bottomAnchor constant:18],
        [horizon.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor],
        [horizon.trailingAnchor constraintEqualToAnchor:hero.trailingAnchor],
        [horizon.bottomAnchor constraintEqualToAnchor:hero.bottomAnchor constant:-42],
        [horizon.heightAnchor constraintEqualToConstant:52]
    ]];
    [hero bringSubviewToFront:horizon];

    UILabel *edition = [self labelWithText:@"NEXA  /  JAVA EDITION" size:12 weight:UIFontWeightBold color:[self nexaColorRed:196 green:171 blue:255]];
    UILabel *title = [self labelWithText:@"MINECRAFT" size:31 weight:UIFontWeightHeavy color:UIColor.whiteColor];
    UILabel *subtitle = [self labelWithText:@"Your next world starts here." size:14 weight:UIFontWeightMedium color:[self nexaColorRed:197 green:190 blue:222]];
    edition.translatesAutoresizingMaskIntoConstraints = NO;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    [hero addSubview:edition];
    [hero addSubview:title];
    [hero addSubview:subtitle];
    [NSLayoutConstraint activateConstraints:@[
        [edition.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor constant:26],
        [edition.topAnchor constraintEqualToAnchor:hero.topAnchor constant:28],
        [title.leadingAnchor constraintEqualToAnchor:edition.leadingAnchor],
        [title.topAnchor constraintEqualToAnchor:edition.bottomAnchor constant:10],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:hero.trailingAnchor constant:-24],
        [subtitle.leadingAnchor constraintEqualToAnchor:edition.leadingAnchor],
        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8],
        [subtitle.trailingAnchor constraintLessThanOrEqualToAnchor:hero.trailingAnchor constant:-24]
    ]];
    return hero;
}

- (void)buildHero {
    UIView *hero = [self makeCosmicHero];
    self.heroView = hero;
    [self.contentStack addArrangedSubview:hero];
    [hero.heightAnchor constraintEqualToConstant:218].active = YES;
}

- (void)buildLaunchControls {
    UIStackView *row = [UIStackView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 14;
    row.alignment = UIStackViewAlignmentFill;
    row.distribution = UIStackViewDistributionFill;

    self.versionButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.versionButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.versionButton.backgroundColor = [self nexaColorRed:20 green:18 blue:39];
    self.versionButton.layer.cornerRadius = 14;
    self.versionButton.layer.borderWidth = 1;
    self.versionButton.layer.borderColor = [self nexaColorRed:80 green:62 blue:132].CGColor;
    self.versionButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [self.versionButton setTitle:@"  Select version" forState:UIControlStateNormal];
    [self.versionButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.versionButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    UIImage *versionIcon = [UIImage systemImageNamed:@"cube.fill"];
    [self.versionButton setImage:versionIcon forState:UIControlStateNormal];
    self.versionButton.tintColor = [self nexaColorRed:175 green:119 blue:255];
    self.versionButton.imageEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 10);
    self.versionButton.titleEdgeInsets = UIEdgeInsetsMake(0, 20, 0, 0);
    UIImageView *versionChevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.down"]];
    versionChevron.translatesAutoresizingMaskIntoConstraints = NO;
    versionChevron.tintColor = [self nexaColorRed:188 green:151 blue:255];
    [self.versionButton addSubview:versionChevron];
    [NSLayoutConstraint activateConstraints:@[
        [versionChevron.trailingAnchor constraintEqualToAnchor:self.versionButton.trailingAnchor constant:-16],
        [versionChevron.centerYAnchor constraintEqualToAnchor:self.versionButton.centerYAnchor],
        [versionChevron.widthAnchor constraintEqualToConstant:12],
        [versionChevron.heightAnchor constraintEqualToConstant:9]
    ]];
    [self.versionButton addTarget:self action:@selector(selectVersion) forControlEvents:UIControlEventTouchUpInside];

    UIButton *play = [UIButton buttonWithType:UIButtonTypeCustom];
    play.translatesAutoresizingMaskIntoConstraints = NO;
    play.backgroundColor = [self nexaColorRed:117 green:49 blue:232];
    play.layer.cornerRadius = 14;
    play.layer.borderWidth = 1;
    play.layer.borderColor = [self nexaColorRed:174 green:117 blue:255].CGColor;
    [play setTitle:@"Play" forState:UIControlStateNormal];
    [play setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    play.titleLabel.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    [play setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    play.tintColor = UIColor.whiteColor;
    play.imageEdgeInsets = UIEdgeInsetsMake(0, -8, 0, 8);
    [play addTarget:self action:@selector(playSelectedVersion:) forControlEvents:UIControlEventTouchUpInside];

    [row addArrangedSubview:self.versionButton];
    [row addArrangedSubview:play];
    self.launchRow = row;
    [self.contentStack addArrangedSubview:row];
    [self.versionButton.widthAnchor constraintGreaterThanOrEqualToAnchor:row.widthAnchor multiplier:0.52].active = YES;
    [play.heightAnchor constraintEqualToConstant:62].active = YES;
    [self.versionButton.heightAnchor constraintEqualToConstant:62].active = YES;
}

- (void)selectVersion {
    LauncherNavigationController *navigation = (LauncherNavigationController *)self.splitViewController.viewControllers.lastObject;
    [navigation showHomeVersionPickerFrom:self.versionButton];
}

- (void)playSelectedVersion:(UIButton *)sender {
    LauncherNavigationController *navigation = (LauncherNavigationController *)self.splitViewController.viewControllers.lastObject;
    [navigation launchSelectedVersionFromHome:sender];
}

- (UIView *)metadataCardWithTitle:(NSString *)title valueLabel:(UILabel **)valueLabel symbol:(NSString *)symbol {
    UIView *card = [UIView new];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [self styleFlatPanel:card radius:13];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = [self nexaColorRed:170 green:105 blue:255];
    icon.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *caption = [self labelWithText:title.uppercaseString size:10 weight:UIFontWeightBold color:[self nexaColorRed:139 green:133 blue:160]];
    caption.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *value = [self labelWithText:@"—" size:14 weight:UIFontWeightSemibold color:UIColor.whiteColor];
    value.translatesAutoresizingMaskIntoConstraints = NO;
    value.adjustsFontSizeToFitWidth = YES;
    value.minimumScaleFactor = 0.72;
    *valueLabel = value;

    [card addSubview:icon];
    [card addSubview:caption];
    [card addSubview:value];
    [NSLayoutConstraint activateConstraints:@[
        [icon.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:12],
        [icon.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:23],
        [icon.heightAnchor constraintEqualToConstant:23],
        [caption.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:10],
        [caption.topAnchor constraintEqualToAnchor:card.topAnchor constant:11],
        [caption.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-8],
        [value.leadingAnchor constraintEqualToAnchor:caption.leadingAnchor],
        [value.topAnchor constraintEqualToAnchor:caption.bottomAnchor constant:4],
        [value.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-8],
        [value.bottomAnchor constraintLessThanOrEqualToAnchor:card.bottomAnchor constant:-8],
        [card.heightAnchor constraintEqualToConstant:64]
    ]];
    return card;
}

- (void)buildMetadata {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10;
    row.distribution = UIStackViewDistributionFillEqually;
    UILabel *runtimeValueLabel = nil;
    UILabel *rendererValueLabel = nil;
    UILabel *ramValueLabel = nil;
    [row addArrangedSubview:[self metadataCardWithTitle:@"Java" valueLabel:&runtimeValueLabel symbol:@"cup.and.saucer.fill"]];
    [row addArrangedSubview:[self metadataCardWithTitle:@"Renderer" valueLabel:&rendererValueLabel symbol:@"display"]];
    [row addArrangedSubview:[self metadataCardWithTitle:@"Memory" valueLabel:&ramValueLabel symbol:@"memorychip"]];
    self.runtimeValueLabel = runtimeValueLabel;
    self.rendererValueLabel = rendererValueLabel;
    self.ramValueLabel = ramValueLabel;
    self.metadataRow = row;
    [self.contentStack addArrangedSubview:row];

    UIButton *configure = [UIButton buttonWithType:UIButtonTypeSystem];
    configure.translatesAutoresizingMaskIntoConstraints = NO;
    configure.backgroundColor = [self nexaColorRed:20 green:18 blue:39];
    configure.layer.cornerRadius = 12;
    configure.layer.borderWidth = 1;
    configure.layer.borderColor = [self nexaColorRed:80 green:62 blue:132].CGColor;
    [configure setTitle:@"Configure selected version" forState:UIControlStateNormal];
    [configure setTitleColor:[self nexaColorRed:205 green:181 blue:255] forState:UIControlStateNormal];
    configure.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [configure setImage:[UIImage systemImageNamed:@"slider.horizontal.3"] forState:UIControlStateNormal];
    configure.tintColor = [self nexaColorRed:205 green:181 blue:255];
    configure.imageEdgeInsets = UIEdgeInsetsMake(0, -8, 0, 8);
    [configure addTarget:self action:@selector(configureSelectedVersion) forControlEvents:UIControlEventTouchUpInside];
    [self.contentStack addArrangedSubview:configure];
    [configure.heightAnchor constraintEqualToConstant:46].active = YES;
}

- (void)configureSelectedVersion {
    NSString *profileName = PLProfiles.current.selectedProfileName;
    NSMutableDictionary *profile = [PLProfiles.current.profiles[profileName] mutableCopy];
    if (!profile) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"No profile selected" message:@"Select or create a Minecraft profile before configuring its Java version, renderer, or memory." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    LauncherProfileEditorViewController *editor = [LauncherProfileEditorViewController new];
    editor.profile = profile;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:navigation animated:YES completion:nil];
}

- (UIView *)makeFeatureCard:(NSString *)title subtitle:(NSString *)subtitle symbol:(NSString *)symbol index:(NSUInteger)index {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = [self nexaColorRed:15 green:15 blue:31];
    button.layer.cornerRadius = 16;
    button.layer.borderWidth = 1;
    button.layer.borderColor = [self nexaColorRed:54 green:43 blue:91].CGColor;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = [self nexaColorRed:174 green:105 blue:255];
    icon.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *name = [self labelWithText:title size:16 weight:UIFontWeightSemibold color:UIColor.whiteColor];
    name.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *detail = [self labelWithText:subtitle size:12 weight:UIFontWeightMedium color:[self nexaColorRed:160 green:151 blue:185]];
    detail.translatesAutoresizingMaskIntoConstraints = NO;

    [button addSubview:icon];
    [button addSubview:name];
    [button addSubview:detail];
    [NSLayoutConstraint activateConstraints:@[
        [icon.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:16],
        [icon.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:31],
        [icon.heightAnchor constraintEqualToConstant:31],
        [name.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:12],
        [name.topAnchor constraintEqualToAnchor:button.topAnchor constant:20],
        [name.trailingAnchor constraintLessThanOrEqualToAnchor:button.trailingAnchor constant:-10],
        [detail.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [detail.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:5],
        [detail.trailingAnchor constraintLessThanOrEqualToAnchor:button.trailingAnchor constant:-8]
    ]];
    [button.heightAnchor constraintEqualToConstant:94].active = YES;
    button.tag = index;
    [button addTarget:self action:@selector(featureCardTapped:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)featureCardTapped:(UIButton *)sender {
    [sidebarViewController openOptionAtIndex:sender.tag];
}

- (void)buildFeatureSection {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 12;
    row.distribution = UIStackViewDistributionFillEqually;
    [row addArrangedSubview:[self makeFeatureCard:@"Mods" subtitle:@"Manage mods" symbol:@"puzzlepiece.extension.fill" index:4]];
    [row addArrangedSubview:[self makeFeatureCard:@"Resource Packs" subtitle:@"Customize visuals" symbol:@"folder.fill" index:5]];
    [row addArrangedSubview:[self makeFeatureCard:@"Shaders" subtitle:@"Graphics settings" symbol:@"sparkles" index:6]];
    self.featureRow = row;
    [self.contentStack addArrangedSubview:row];
}

- (void)buildNewsCard {
    UIView *panel = [UIView new];
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    [self styleFlatPanel:panel radius:16];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"megaphone.fill"]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = [self nexaColorRed:174 green:105 blue:255];
    UILabel *title = [self labelWithText:@"News & Updates" size:18 weight:UIFontWeightBold color:UIColor.whiteColor];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *detail = [self labelWithText:@"Your latest NEXA launcher updates" size:13 weight:UIFontWeightMedium color:[self nexaColorRed:169 green:159 blue:194]];
    detail.translatesAutoresizingMaskIntoConstraints = NO;
    UIButton *open = [UIButton buttonWithType:UIButtonTypeSystem];
    open.translatesAutoresizingMaskIntoConstraints = NO;
    [open setTitle:@"View all  →" forState:UIControlStateNormal];
    [open setTitleColor:[self nexaColorRed:190 green:135 blue:255] forState:UIControlStateNormal];
    open.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [open addTarget:self action:@selector(openNews) forControlEvents:UIControlEventTouchUpInside];

    [panel addSubview:icon];
    [panel addSubview:title];
    [panel addSubview:detail];
    [panel addSubview:open];
    [NSLayoutConstraint activateConstraints:@[
        [icon.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:18],
        [icon.topAnchor constraintEqualToAnchor:panel.topAnchor constant:18],
        [icon.widthAnchor constraintEqualToConstant:23],
        [icon.heightAnchor constraintEqualToConstant:23],
        [title.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:12],
        [title.centerYAnchor constraintEqualToAnchor:icon.centerYAnchor],
        [open.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-16],
        [open.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [detail.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [detail.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:7],
        [detail.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-18],
        [detail.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-18],
        [panel.heightAnchor constraintEqualToConstant:92]
    ]];
    [open setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.contentStack addArrangedSubview:panel];
}

- (void)openNews {
    [sidebarViewController openOptionAtIndex:3];
}

- (void)refreshProfileInformation {
    NSString *profileName = PLProfiles.current.selectedProfileName ?: @"Default";
    NSDictionary *profile = PLProfiles.current.profiles[profileName];
    NSString *version = profile[@"lastVersionId"] ?: @"Choose a version";
    NSString *javaVersion = [PLProfiles resolveKeyForCurrentProfile:@"javaVersion"] ?: @"0";
    NSString *runtime = [javaVersion isEqualToString:@"0"] ? @"Auto" : [NSString stringWithFormat:@"Java %@", javaVersion];
    NSString *rendererKey = [PLProfiles resolveKeyForCurrentProfile:@"renderer"] ?: @"(default)";
    NSArray *rendererKeys = getRendererKeys(YES);
    NSArray *rendererNames = getRendererNames(YES);
    NSUInteger rendererIndex = [rendererKeys indexOfObject:rendererKey];
    NSString *renderer = rendererIndex != NSNotFound && rendererIndex < rendererNames.count ? rendererNames[rendererIndex] : rendererKey;
    NSString *ram = getPrefBool(@"java.auto_ram") ? @"Auto" : [NSString stringWithFormat:@"%ld MB", (long)getPrefInt(@"java.allocated_memory")];
    self.runtimeValueLabel.text = runtime;
    self.rendererValueLabel.text = renderer;
    self.ramValueLabel.text = ram;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat availableWidth = CGRectGetWidth(self.view.bounds);
    if (availableWidth > 0) {
        BOOL sidebarOverlaysDetail = self.splitViewController.displayMode == UISplitViewControllerDisplayModeOneOverSecondary;
        CGFloat sidebarInset = sidebarOverlaysDetail ? self.splitViewController.primaryColumnWidth : 0;
        if (fabs(self.homeScrollLeadingConstraint.constant - sidebarInset) > 0.5) {
            self.homeScrollLeadingConstraint.constant = sidebarInset;
        }
        CGFloat effectiveWidth = MAX(0, availableWidth - sidebarInset);
        UILayoutConstraintAxis launchAxis = effectiveWidth < 620 ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
        UILayoutConstraintAxis metadataAxis = effectiveWidth < 680 ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
        UILayoutConstraintAxis featureAxis = effectiveWidth < 820 ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
        if (self.launchRow.axis != launchAxis) self.launchRow.axis = launchAxis;
        if (self.metadataRow.axis != metadataAxis) self.metadataRow.axis = metadataAxis;
        if (self.featureRow.axis != featureAxis) self.featureRow.axis = featureAxis;
        CGFloat accountWidth = MIN(220, MAX(150, effectiveWidth * 0.28));
        CGRect accountFrame = CGRectMake(0, 0, accountWidth, 46);
        if (!CGRectEqualToRect(sidebarViewController.accountButton.frame, accountFrame)) {
            sidebarViewController.accountButton.frame = accountFrame;
        }
    }

    CGRect heroBounds = self.heroView.bounds;
    if (!CGSizeEqualToSize(heroBounds.size, self.lastHeroLayoutSize)) {
        self.lastHeroLayoutSize = heroBounds.size;
        self.heroSkyLayer.frame = heroBounds;
        self.heroHorizonLayer.frame = CGRectMake(0, 0, CGRectGetWidth(heroBounds), 52);
        self.heroPlanetCenterConstraint.constant = MIN(110, MAX(0, CGRectGetWidth(heroBounds) * 0.18));
        CGFloat planetSize = MIN(300, MAX(180, CGRectGetWidth(heroBounds) * 0.58));
        self.heroPlanetWidthConstraint.constant = planetSize;
        self.heroPlanetHeightConstraint.constant = planetSize;
        self.heroPlanet.layer.cornerRadius = planetSize / 2.0;
        self.heroPlanetShadeLayer.frame = CGRectMake(0, 0, planetSize, planetSize);
        self.heroPlanetShadeLayer.cornerRadius = planetSize / 2.0;
        self.heroPlanetCenterConstraint.constant = MIN(72, CGRectGetWidth(heroBounds) * 0.12);
        [self.heroStars enumerateObjectsUsingBlock:^(UIView *star, NSUInteger index, BOOL *stop) {
            CGFloat x = (CGFloat)((index * 137 + 29) % 997) / 997.0;
            CGFloat y = (CGFloat)((index * 83 + 17) % 211) / 270.0;
            CGRect frame = star.frame;
            frame.origin.x = x * CGRectGetWidth(heroBounds);
            frame.origin.y = y * CGRectGetHeight(heroBounds);
            star.frame = frame;
        }];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationItem.rightBarButtonItem = [sidebarViewController drawAccountButton];
    [self refreshProfileInformation];
}

@end

@interface LauncherMenuViewController()
@property(nonatomic) NSMutableArray<LauncherMenuCustomItem*> *options;
@property(nonatomic) UILabel *statusLabel;
@property(nonatomic) int lastSelectedIndex;
@property(nonatomic) NSUInteger activeOptionIndex;
@property(nonatomic) UIView *nexaFooterView;
@property(nonatomic) UILabel *clockLabel;
@property(nonatomic) UILabel *dateLabel;
@property(nonatomic) UILabel *jitStatusLabel;
@property(nonatomic) NSTimer *clockTimer;
@end

@implementation LauncherMenuViewController

#define contentNavigationController ((LauncherNavigationController *)self.splitViewController.viewControllers[1])

- (void)viewDidLoad {
    [super viewDidLoad];
    
    self.isInitialVc = YES;
    
    UIView *brandView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 126, 34)];
    UIView *brandOrb = [[UIView alloc] initWithFrame:CGRectMake(0, 5, 24, 24)];
    brandOrb.backgroundColor = [UIColor colorWithRed:9.0/255.0 green:10.0/255.0 blue:28.0/255.0 alpha:1.0];
    brandOrb.layer.cornerRadius = 12;
    brandOrb.layer.borderWidth = 1.5;
    brandOrb.layer.borderColor = [UIColor colorWithRed:171.0/255.0 green:126.0/255.0 blue:255.0/255.0 alpha:1.0].CGColor;
    brandOrb.layer.shadowColor = [UIColor colorWithRed:129.0/255.0 green:89.0/255.0 blue:255.0/255.0 alpha:1.0].CGColor;
    brandOrb.layer.shadowOpacity = 0.95;
    brandOrb.layer.shadowRadius = 13;
    CAGradientLayer *brandOrbGlow = [CAGradientLayer layer];
    brandOrbGlow.frame = brandOrb.bounds;
    brandOrbGlow.cornerRadius = 12;
    brandOrbGlow.colors = @[
        (id)[UIColor colorWithRed:116.0/255.0 green:139.0/255.0 blue:255.0/255.0 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:36.0/255.0 green:26.0/255.0 blue:87.0/255.0 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:5.0/255.0 green:6.0/255.0 blue:19.0/255.0 alpha:1.0].CGColor
    ];
    brandOrbGlow.startPoint = CGPointMake(0.3, 0);
    brandOrbGlow.endPoint = CGPointMake(0.7, 1);
    [brandOrb.layer addSublayer:brandOrbGlow];
    UILabel *brandTitle = [[UILabel alloc] initWithFrame:CGRectMake(34, 0, 90, 34)];
    brandTitle.text = @"NEXA";
    brandTitle.textColor = UIColor.whiteColor;
    brandTitle.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    brandTitle.attributedText = [[NSAttributedString alloc] initWithString:@"NEXA" attributes:@{NSKernAttributeName: @2}];
    [brandView addSubview:brandOrb];
    [brandView addSubview:brandTitle];
    self.navigationItem.titleView = brandView;
    
    self.options = @[
        [LauncherMenuCustomItem vcClass:LauncherHomeViewController.class],
        [LauncherMenuCustomItem vcClass:LauncherProfilesViewController.class],
        [LauncherMenuCustomItem vcClass:LauncherPreferencesViewController.class],
        [LauncherMenuCustomItem vcClass:LauncherNewsViewController.class],
        [LauncherMenuCustomItem vcClass:ModrinthModsViewController.class],
        [LauncherMenuCustomItem vcClass:LauncherResourcePacksViewController.class],
        [LauncherMenuCustomItem vcClass:LauncherShaderPacksViewController.class],
    ].mutableCopy;
    if (realUIIdiom != UIUserInterfaceIdiomTV) {
        [self.options addObject:(id)[LauncherMenuCustomItem
                                     title:localize(@"launcher.menu.custom_controls", nil)
                                     imageName:@"MenuCustomControls" action:^{
            [contentNavigationController performSelector:@selector(enterCustomControls)];
        }]];
    }
    [self.options addObject:
     (id)[LauncherMenuCustomItem
          title:localize(@"launcher.menu.execute_jar", nil)
          imageName:@"MenuInstallJar" action:^{
        [contentNavigationController performSelector:@selector(enterModInstaller)];
    }]];
    
    [self.options addObject:
     (id)[LauncherMenuCustomItem
          title:localize(@"login.menu.sendlogs", nil)
          imageName:@"square.and.arrow.up" action:^{
        NSString *latestlogPath = [NSString stringWithFormat:@"file://%s/latestlog.old.txt", getenv("AME_HOME")];
        NSLog(@"Path is %@", latestlogPath);
        UIActivityViewController *activityVC;
        if (realUIIdiom != UIUserInterfaceIdiomTV) {
            activityVC = [[UIActivityViewController alloc]
                          initWithActivityItems:@[[NSURL URLWithString:latestlogPath]]
                          applicationActivities:nil];
        } else {
            dlopen("/System/Library/PrivateFrameworks/SharingUI.framework/SharingUI", RTLD_GLOBAL);
            activityVC =
            [[NSClassFromString(@"SFAirDropSharingViewControllerTV") alloc]
             performSelector:@selector(initWithSharingItems:)
             withObject:@[[NSURL URLWithString:latestlogPath]]];
        }
        if (activityVC.popoverPresentationController) {
            activityVC.popoverPresentationController.sourceView = self.view;
            activityVC.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
        }
        [self presentViewController:activityVC animated:YES completion:nil];
    }]];
    
    NSDateFormatter *dateFormatter = [[NSDateFormatter alloc] init];
    dateFormatter.dateFormat = @"MM-dd";
    NSString* date = [dateFormatter stringFromDate:NSDate.date];
    if([date isEqualToString:@"06-29"] || [date isEqualToString:@"06-30"] || [date isEqualToString:@"07-01"]) {
        [self.options addObject:(id)[LauncherMenuCustomItem
                                     title:@"Technoblade never dies!"
                                     imageName:@"" action:^{
            openLink(self, [NSURL URLWithString:@"https://youtu.be/DPMluEVUqS0"]);
        }]];
    }
    
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.backgroundColor = [UIColor colorWithRed:13.0/255.0 green:16.0/255.0 blue:25.0/255.0 alpha:1.0];
    self.tableView.rowHeight = 64;
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 164, 0);
    self.tableView.scrollIndicatorInsets = self.tableView.contentInset;

    self.nexaFooterView = [[UIView alloc] init];
    self.nexaFooterView.backgroundColor = [UIColor colorWithRed:13.0/255.0 green:16.0/255.0 blue:25.0/255.0 alpha:1.0];
    self.clockLabel = [UILabel new];
    self.clockLabel.textColor = UIColor.whiteColor;
    self.clockLabel.font = [UIFont monospacedDigitSystemFontOfSize:22 weight:UIFontWeightSemibold];
    self.dateLabel = [UILabel new];
    self.dateLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    self.dateLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    [self.nexaFooterView addSubview:self.clockLabel];
    [self.nexaFooterView addSubview:self.dateLabel];
    self.jitStatusLabel = [UILabel new];
    self.jitStatusLabel.text = @"JIT ON";
    self.jitStatusLabel.textColor = [UIColor colorWithRed:190.0/255.0 green:156.0/255.0 blue:255.0/255.0 alpha:1.0];
    self.jitStatusLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
    self.jitStatusLabel.textAlignment = NSTextAlignmentCenter;
    self.jitStatusLabel.backgroundColor = [UIColor colorWithRed:73.0/255.0 green:39.0/255.0 blue:125.0/255.0 alpha:0.28];
    self.jitStatusLabel.layer.cornerRadius = 8;
    self.jitStatusLabel.layer.masksToBounds = YES;
    [self.nexaFooterView addSubview:self.jitStatusLabel];
    [self updateNexaJITStatus];

    NSArray *shortcutSymbols = @[@"chevron.left.forwardslash.chevron.right", @"", @"doc.text"];
    for (NSUInteger i = 0; i < shortcutSymbols.count; i++) {
        UIButton *shortcut = [UIButton buttonWithType:UIButtonTypeSystem];
        UIImage *shortcutImage = i == 1 ? [self discordShortcutImage] : [UIImage systemImageNamed:shortcutSymbols[i]];
        [shortcut setImage:[shortcutImage imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
        shortcut.backgroundColor = [UIColor colorWithRed:18.0/255.0 green:17.0/255.0 blue:34.0/255.0 alpha:1.0];
        shortcut.layer.cornerRadius = 13;
        shortcut.layer.borderWidth = 1;
        shortcut.layer.borderColor = [UIColor colorWithRed:53.0/255.0 green:43.0/255.0 blue:83.0/255.0 alpha:1.0].CGColor;
        shortcut.tintColor = [UIColor colorWithRed:202.0/255.0 green:174.0/255.0 blue:255.0/255.0 alpha:1.0];
        shortcut.tag = i;
        shortcut.accessibilityLabel = @[@"GitHub", @"NEXA Discord Server", @"Changelog"][i];
        [shortcut addTarget:self action:@selector(nexaShortcutTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.nexaFooterView addSubview:shortcut];
    }
    [self.view addSubview:self.nexaFooterView];
    [self updateNexaClock];
    self.clockTimer = [NSTimer scheduledTimerWithTimeInterval:30 target:self selector:@selector(updateNexaClock) userInfo:nil repeats:YES];

    
    self.navigationController.toolbarHidden = YES;
    self.toolbarItems = @[];
    
    // Setup the account button
    self.accountBtnItem = [self drawAccountButton];
    
    [self updateAccountInfo];
    
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:0 inSection:0];
    [self.tableView selectRowAtIndexPath:indexPath animated:YES scrollPosition:UITableViewScrollPositionNone];
    [self tableView:self.tableView didSelectRowAtIndexPath:indexPath];
    self.lastSelectedIndex = 0;
    
    if (getEntitlementValue(@"get-task-allow")) {
        [self displayProgress:localize(@"login.jit.checking", nil)];
        if (isJITEnabled(false)) {
            [self displayProgress:localize(@"login.jit.enabled", nil)];
            [self displayProgress:nil];
        } else if (@available(iOS 17.0, *)) {
            // enabling JIT for 17.0+ is done when we actually launch the game
        } else {
            [self enableJITWithAltKit];
        }
    } else if (!NSProcessInfo.processInfo.macCatalystApp && !getenv("SIMULATOR_DEVICE_NAME")) {
        [self displayProgress:localize(@"login.jit.fail", nil)];
        [self displayProgress:nil];
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:localize(@"login.jit.fail.title", nil)
            message:localize(@"login.jit.fail.description_unsupported", nil)
            preferredStyle:UIAlertControllerStyleAlert];
        UIAlertAction* okAction = [UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDefault handler:^(id action){
            exit(-1);
        }];
        [alert addAction:okAction];
        [self presentViewController:alert animated:YES completion:nil];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self restoreHighlightedSelection];
    [self updateNexaJITStatus];
}

- (UIBarButtonItem *)drawAccountButton {
    if (!self.accountBtnItem) {
        self.accountButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.accountButton addTarget:self action:@selector(selectAccount:) forControlEvents:UIControlEventTouchUpInside];
        self.accountButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        self.accountButton.backgroundColor = [UIColor colorWithRed:17.0/255.0 green:16.0/255.0 blue:34.0/255.0 alpha:1.0];
        self.accountButton.layer.cornerRadius = 15;
        self.accountButton.layer.borderWidth = 1;
        self.accountButton.layer.borderColor = [UIColor colorWithRed:78.0/255.0 green:62.0/255.0 blue:120.0/255.0 alpha:1.0].CGColor;
        self.accountButton.clipsToBounds = YES;
        self.accountButton.titleEdgeInsets = UIEdgeInsetsMake(0, 8, 0, -4);
        self.accountButton.imageEdgeInsets = UIEdgeInsetsMake(7, 8, 7, 4);
        self.accountButton.imageView.contentMode = UIViewContentModeScaleAspectFit;
        self.accountButton.imageView.layer.cornerRadius = 18;
        self.accountButton.imageView.clipsToBounds = YES;
        self.accountButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        self.accountButton.titleLabel.textColor = UIColor.whiteColor;
        self.accountButton.titleLabel.numberOfLines = 2;
        self.accountButton.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        self.accountButton.titleLabel.adjustsFontSizeToFitWidth = YES;
        self.accountButton.titleLabel.minimumScaleFactor = 0.82;
        self.accountButton.frame = CGRectMake(0, 0, 250, 52);
        self.accountBtnItem = [[UIBarButtonItem alloc] initWithCustomView:self.accountButton];
    }

    [self updateAccountInfo];
    
    return self.accountBtnItem;
}

- (void)dealloc {
    [self.clockTimer invalidate];
}

- (void)restoreHighlightedSelection {
    // Restore the selected row when the view appears again
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:self.lastSelectedIndex inSection:0];
    [self.tableView selectRowAtIndexPath:indexPath animated:NO scrollPosition:UITableViewScrollPositionNone];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return 3;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 64;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat footerHeight = 194;
    CGFloat sidebarWidth = CGRectGetWidth(self.view.bounds);
    CGFloat footerBottom = CGRectGetHeight(self.view.bounds) - self.view.safeAreaInsets.bottom;
    self.nexaFooterView.frame = CGRectMake(0, footerBottom - footerHeight, sidebarWidth, footerHeight);
    self.clockLabel.frame = CGRectMake(34, 18, MAX(0, sidebarWidth - 46), 28);
    self.dateLabel.frame = CGRectMake(34, 46, MAX(0, sidebarWidth - 46), 18);
    CGFloat buttonGap = 10;
    CGFloat buttonWidth = MIN(50, MAX(42, (sidebarWidth - 64 - buttonGap * 2) / 3.0));
    CGFloat totalWidth = buttonWidth * 3 + buttonGap * 2;
    CGFloat centeredStartX = (sidebarWidth - totalWidth) / 2.0 + 14;
    CGFloat maximumStartX = MAX(12, sidebarWidth - totalWidth - 12);
    CGFloat startX = MIN(MAX(16, centeredStartX), maximumStartX);
    self.jitStatusLabel.frame = CGRectMake(startX, 90, totalWidth, 22);
    for (UIView *view in self.nexaFooterView.subviews) {
        if (![view isKindOfClass:UIButton.class]) continue;
        UIButton *button = (UIButton *)view;
        button.frame = CGRectMake(startX + button.tag * (buttonWidth + buttonGap), 122, buttonWidth, 52);
        button.imageView.contentMode = UIViewContentModeScaleAspectFit;
    }
}

- (void)updateNexaJITStatus {
    BOOL enabled = isJITEnabled(false);
    self.jitStatusLabel.hidden = !enabled;
    self.jitStatusLabel.text = enabled ? @"JIT ON" : nil;
}

- (UIImage *)discordShortcutImage {
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(48, 40)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        UIBezierPath *body = [UIBezierPath bezierPath];
        [body moveToPoint:CGPointMake(7, 7)];
        [body addCurveToPoint:CGPointMake(21, 2) controlPoint1:CGPointMake(11, 4) controlPoint2:CGPointMake(16, 2)];
        [body addCurveToPoint:CGPointMake(24, 5) controlPoint1:CGPointMake(22, 3) controlPoint2:CGPointMake(23, 4)];
        [body addCurveToPoint:CGPointMake(27, 2) controlPoint1:CGPointMake(25, 4) controlPoint2:CGPointMake(26, 3)];
        [body addCurveToPoint:CGPointMake(41, 7) controlPoint1:CGPointMake(32, 2) controlPoint2:CGPointMake(37, 4)];
        [body addCurveToPoint:CGPointMake(46, 30) controlPoint1:CGPointMake(47, 14) controlPoint2:CGPointMake(47, 23)];
        [body addCurveToPoint:CGPointMake(33, 37) controlPoint1:CGPointMake(42, 35) controlPoint2:CGPointMake(38, 37)];
        [body addLineToPoint:CGPointMake(29, 31)];
        [body addCurveToPoint:CGPointMake(19, 31) controlPoint1:CGPointMake(26, 32) controlPoint2:CGPointMake(22, 32)];
        [body addLineToPoint:CGPointMake(15, 37)];
        [body addCurveToPoint:CGPointMake(2, 30) controlPoint1:CGPointMake(10, 37) controlPoint2:CGPointMake(5, 35)];
        [body addCurveToPoint:CGPointMake(7, 7) controlPoint1:CGPointMake(1, 22) controlPoint2:CGPointMake(2, 14)];
        [body closePath];
        [UIColor.whiteColor setFill];
        [body fill];
        UIBezierPath *leftEye = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(13, 17, 5, 6)];
        UIBezierPath *rightEye = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(30, 17, 5, 6)];
        [[UIColor colorWithRed:18.0/255.0 green:17.0/255.0 blue:34.0/255.0 alpha:1.0] setFill];
        [leftEye fill];
        [rightEye fill];
    }];
}

- (void)updateNexaClock {
    NSDateFormatter *timeFormatter = [NSDateFormatter new];
    timeFormatter.dateFormat = @"HH:mm";
    NSDateFormatter *dateFormatter = [NSDateFormatter new];
    dateFormatter.dateFormat = @"EEE, d MMM";
    self.clockLabel.text = [timeFormatter stringFromDate:NSDate.date];
    self.dateLabel.text = [dateFormatter stringFromDate:NSDate.date];
}

- (void)nexaShortcutTapped:(UIButton *)sender {
    if (sender.tag == 0) {
        openLink(self, [NSURL URLWithString:@"https://github.com/jn5ncjzj7j-byte/Amethyst-iOS"]);
    } else if (sender.tag == 1) {
        openLink(self, [NSURL URLWithString:@"https://discord.gg/5ptqkyZxEy"]);
    } else {
        [self openOptionAtIndex:3];
    }
}

- (void)openOptionAtIndex:(NSUInteger)index {
    if (index >= self.options.count) return;
    if (index < 3) {
        NSIndexPath *path = [NSIndexPath indexPathForRow:index inSection:0];
        [self.tableView selectRowAtIndexPath:path animated:NO scrollPosition:UITableViewScrollPositionNone];
    }
    LauncherMenuCustomItem *selected = self.options[index];
    if (selected.action) {
        selected.action();
        return;
    }
    if (selected.vcArray.count == 0) return;
    UIViewController *destination = selected.vcArray.firstObject;
    BOOL alreadyShowingDestination = contentNavigationController.topViewController == destination;
    if (!self.isInitialVc && index == self.activeOptionIndex && alreadyShowingDestination) {
        contentNavigationController.toolbarHidden = index != 0 && index != 1;
        return;
    }
    if (self.isInitialVc) {
        self.isInitialVc = NO;
    } else if (self.activeOptionIndex < self.options.count) {
        self.options[self.activeOptionIndex].vcArray = contentNavigationController.viewControllers;
    }
    if (!alreadyShowingDestination) {
        [contentNavigationController setViewControllers:selected.vcArray animated:NO];
    }
    self.activeOptionIndex = index;
    if (index < 3) self.lastSelectedIndex = (int)index;
    contentNavigationController.toolbarHidden = index != 0 && index != 1;
    selected.vcArray[0].navigationItem.rightBarButtonItem = self.accountBtnItem;
    NSMutableArray<UIBarButtonItem *> *leftItems = [NSMutableArray arrayWithObject:self.splitViewController.displayModeButtonItem];
    if ([selected.vcArray[0] respondsToSelector:@selector(importLocalFile)]) {
        UIImage *sourceImage = [UIImage imageNamed:@"ImportContent"];
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(24, 24)];
        UIImage *smallImage = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            CGFloat scale = MIN(24 / sourceImage.size.width, 24 / sourceImage.size.height);
            CGSize size = CGSizeMake(sourceImage.size.width * scale, sourceImage.size.height * scale);
            [sourceImage drawInRect:CGRectMake((24 - size.width) / 2, (24 - size.height) / 2, size.width, size.height)];
        }];
        UIBarButtonItem *importItem = [[UIBarButtonItem alloc] initWithImage:[smallImage imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] style:UIBarButtonItemStylePlain target:selected.vcArray[0] action:@selector(importLocalFile)];
        importItem.tintColor = UIColor.labelColor;
        importItem.accessibilityLabel = localize(@"preference.title.import_content", nil);
        [leftItems addObject:importItem];
    }
    selected.vcArray[0].navigationItem.leftBarButtonItems = leftItems;
    selected.vcArray[0].navigationItem.leftItemsSupplementBackButton = YES;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"cell"];
    }

    cell.backgroundColor = UIColor.clearColor;
    cell.textLabel.hidden = NO;
    cell.textLabel.alpha = 1.0;
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.textLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    cell.textLabel.numberOfLines = 1;
    cell.textLabel.lineBreakMode = NSLineBreakByClipping;
    cell.textLabel.text = @[@"Home", @"Versions", @"Settings"][indexPath.row];
    UIView *selectedBackground = [UIView new];
    selectedBackground.backgroundColor = [UIColor colorWithRed:64.0/255.0 green:37.0/255.0 blue:112.0/255.0 alpha:1.0];
    cell.selectedBackgroundView = selectedBackground;
    cell.imageView.tintColor = [UIColor colorWithRed:177.0/255.0 green:143.0/255.0 blue:245.0/255.0 alpha:1.0];
    NSArray *symbols = @[@"house.fill", @"square.stack.3d.up.fill", @"slider.horizontal.3"];
    cell.imageView.image = [UIImage systemImageNamed:symbols[indexPath.row]];
    
    UIImage *origImage = [UIImage systemImageNamed:[self.options[indexPath.row]
        performSelector:@selector(imageName)]];
    if (origImage) {
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(40, 40)];
        UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext*_Nonnull myContext) {
            CGFloat scaleFactor = 40/origImage.size.height;
            [origImage drawInRect:CGRectMake(20 - origImage.size.width*scaleFactor/2, 0, origImage.size.width*scaleFactor, 40)];
        }];
        cell.imageView.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    
    if (cell.imageView.image == nil) {
        cell.imageView.layer.magnificationFilter = kCAFilterNearest;
        cell.imageView.layer.minificationFilter = kCAFilterNearest;
        cell.imageView.image = [UIImage imageNamed:[self.options[indexPath.row]
            performSelector:@selector(imageName)]];
        cell.imageView.image = [cell.imageView.image _imageWithSize:CGSizeMake(40, 40)];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [self openOptionAtIndex:indexPath.row];
}

- (void)selectAccount:(UIButton *)sender {
    AccountListViewController *vc = [[AccountListViewController alloc] init];
    vc.whenDelete = ^void(NSString* name) {
        if ([name isEqualToString:getPrefObject(@"internal.selected_account")]) {
            BaseAuthenticator.current = nil;
            setPrefObject(@"internal.selected_account", @"");
            [self updateAccountInfo];
        }
    };
    vc.whenItemSelected = ^void() {
        setPrefObject(@"internal.selected_account", BaseAuthenticator.current.authData[@"username"]);
        [self updateAccountInfo];
        if (sender != self.accountButton) {
            // Called from the play button, so call back to continue
            [sender sendActionsForControlEvents:UIControlEventTouchUpInside];
        }
    };
    vc.modalPresentationStyle = UIModalPresentationPopover;
    vc.preferredContentSize = CGSizeMake(350, 250);

    UIPopoverPresentationController *popoverController = vc.popoverPresentationController;
    popoverController.sourceView = sender;
    popoverController.sourceRect = sender.bounds;
    popoverController.permittedArrowDirections = UIPopoverArrowDirectionAny;
    popoverController.delegate = vc;
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)updateAccountInfo {
    NSDictionary *selected = BaseAuthenticator.current.authData;

    if (selected == nil) {
        [self.accountButton setAttributedTitle:[[NSAttributedString alloc] initWithString:localize(@"login.option.select", nil)] forState:UIControlStateNormal];
        [self.accountButton setImage:[UIImage imageNamed:@"DefaultAccount"] forState:UIControlStateNormal];
        self.accountButton.frame = CGRectMake(0, 0, 250, 52);
        return;
    }

    // Remove the prefix "Demo." if there is
    BOOL isDemo = [selected[@"username"] hasPrefix:@"Demo."];
    NSMutableAttributedString *title = [[NSMutableAttributedString alloc] initWithString:[selected[@"username"] substringFromIndex:(isDemo?5:0)]];

    // Check if we're switching between demo and full mode
    BOOL shouldUpdateProfiles = (getenv("DEMO_LOCK")!=NULL) != isDemo;

    // Reset states
    unsetenv("DEMO_LOCK");
    setenv("GAME_DIR", [NSString stringWithFormat:@"%s/Library/Application Support/minecraft", getenv("AME_HOME")].UTF8String, 1);

    id subtitle;
    if (isDemo) {
        subtitle = localize(@"login.option.demo", nil);
        setenv("DEMO_LOCK", "1", 1);
        setenv("GAME_DIR", [NSString stringWithFormat:@"%s/.demo", getenv("AME_HOME")].UTF8String, 1);
    } else if (selected[@"xboxGamertag"] == nil) {
        subtitle = localize(@"login.option.local", nil);
    } else {
        // Display the Xbox gamertag for online accounts
        subtitle = selected[@"xboxGamertag"];
    }

    subtitle = [[NSAttributedString alloc] initWithString:subtitle attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:12]}];
    [title appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:nil]];
    [title appendAttributedString:subtitle];
    
    [self.accountButton setAttributedTitle:title forState:UIControlStateNormal];
    
    // TODO: Add caching mechanism for profile pictures
    NSURL *url = [NSURL URLWithString:[selected[@"profilePicURL"] stringByReplacingOccurrencesOfString:@"\\/" withString:@"/"]];
    UIImage *placeholder = [UIImage imageNamed:@"DefaultAccount"];
    [self.accountButton setImageForState:UIControlStateNormal withURL:url placeholderImage:placeholder];
    [self.accountButton.imageView setImageWithURL:url placeholderImage:placeholder];
    self.accountButton.frame = CGRectMake(0, 0, 250, 52);

    // Update profiles and local version list if needed
    if (shouldUpdateProfiles) {
        [contentNavigationController fetchLocalVersionList];
        [contentNavigationController performSelector:@selector(reloadProfileList)];
    }

    // Update tableView whenever we have
    UITableViewController *tableVC = contentNavigationController.viewControllers.lastObject;
    if ([tableVC isKindOfClass:UITableViewController.class]) {
        [tableVC.tableView reloadData];
    }
}

- (void)displayProgress:(NSString *)status {
    if (status.length) {
        NSLog(@"[Launcher] %@", status);
    }
}

- (void)enableJITWithAltKit {
    [ALTServerManager.sharedManager startDiscovering];
    [ALTServerManager.sharedManager autoconnectWithCompletionHandler:^(ALTServerConnection *connection, NSError *error) {
        if (error) {
            NSLog(@"[AltKit] Could not auto-connect to server. %@", error.localizedRecoverySuggestion);
            [self displayProgress:localize(@"login.jit.fail", nil)];
            [self displayProgress:nil];
        }
        [connection enableUnsignedCodeExecutionWithCompletionHandler:^(BOOL success, NSError *error) {
            if (success) {
                NSLog(@"[AltKit] Successfully enabled JIT compilation!");
                [ALTServerManager.sharedManager stopDiscovering];
                [self displayProgress:localize(@"login.jit.enabled", nil)];
                [self displayProgress:nil];
                dispatch_async(dispatch_get_main_queue(), ^{ [self updateNexaJITStatus]; });
            } else {
                NSLog(@"[AltKit] Error enabling JIT: %@", error.localizedRecoverySuggestion);
                [self displayProgress:localize(@"login.jit.fail", nil)];
                [self displayProgress:nil];
            }
            [connection disconnect];
        }];
    }];
}

- (NSArray<NSURL *> *)collectDiagnosticReportItems {
    NSFileManager *fm = NSFileManager.defaultManager;
    const char *homeEnv = getenv("AME_HOME");
    if (!homeEnv || !*homeEnv) return @[];
    NSString *home = @(homeEnv);
    NSMutableArray<NSURL *> *items = [NSMutableArray array];

    for (NSString *name in @[@"latestlog.txt", @"latestlog.old.txt", @"mobilegl.log"]) {
        NSString *path = [home stringByAppendingPathComponent:name];
        if ([fm fileExistsAtPath:path]) {
            [items addObject:[NSURL fileURLWithPath:path]];
        }
    }

    NSDirectoryEnumerator *enumerator =
        [fm enumeratorAtURL:[NSURL fileURLWithPath:home]
  includingPropertiesForKeys:@[NSURLIsDirectoryKey]
                     options:NSDirectoryEnumerationSkipsHiddenFiles
                errorHandler:nil];
    NSUInteger hsErrFound = 0;
    static NSSet<NSString *> *skipDirNames;
    if (!skipDirNames) {
        skipDirNames = [NSSet setWithArray:@[@"versions", @"libraries", @"assets", @"java_runtimes"]];
    }
    for (NSURL *url in enumerator) {
        NSNumber *isDir = nil;
        [url getResourceValue:&isDir forKey:NSURLIsDirectoryKey error:nil];
        NSString *name = url.lastPathComponent;
        if (isDir.boolValue && [skipDirNames containsObject:name]) {
            [enumerator skipDescendants];
            continue;
        }
        if (!isDir.boolValue && [name hasPrefix:@"hs_err_pid"] && [url.pathExtension isEqualToString:@"log"]) {
            [items addObject:url];
            hsErrFound++;
            if (hsErrFound >= 3) break; // don't attach an unbounded number
        }
    }

    NSMutableString *info = [NSMutableString string];
    [info appendFormat:@"Amethyst version: %@-%s\n", NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"], CONFIG_TYPE];
    [info appendFormat:@"Commit: %s (%s)\n", CONFIG_COMMIT, CONFIG_BRANCH];
    [info appendFormat:@"Device: %@\n", [HostManager GetModelName]];
    [info appendFormat:@"OS: %@\n", UIDevice.currentDevice.completeOSVersion];
    const char *installType = getenv("AME_DETECTEDINST");
    [info appendFormat:@"Install type: %s\n", installType ? installType : "unknown"];
    [info appendFormat:@"Renderer: %@\n", [PLProfiles resolveKeyForCurrentProfile:@"renderer"]];

    NSString *infoPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"amethyst_diagnostic_info.txt"];
    NSError *writeError = nil;
    if ([info writeToFile:infoPath atomically:YES encoding:NSUTF8StringEncoding error:&writeError]) {
        [items addObject:[NSURL fileURLWithPath:infoPath]];
    } else {
        NSLog(@"[LauncherMenuViewController] Failed to write diagnostic info file: %@", writeError);
    }

    return items;
}

@end