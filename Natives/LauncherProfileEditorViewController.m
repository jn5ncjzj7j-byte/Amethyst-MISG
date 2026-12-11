#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "LauncherProfileEditorViewController.h"
#import "MinecraftResourceUtils.h"
#import "PickTextField.h"
#import "PLProfiles.h"
#import "UIKit+hook.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface NEXAVersionTapTextField : PickTextField
@end

@implementation NEXAVersionTapTextField

- (BOOL)becomeFirstResponder {
    [self sendActionsForControlEvents:UIControlEventEditingDidBegin];
    return NO;
}

@end

@interface NEXAMinecraftVersionPickerController : UIViewController <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property(nonatomic) NSArray *allVersions;
@property(nonatomic) NSArray *visibleVersions;
@property(nonatomic) NSString *selectedVersion;
@property(nonatomic) NSString *selectedType;
@property(nonatomic) UITextField *searchField;
@property(nonatomic) UITableView *tableView;
@property(nonatomic) UIStackView *filterStack;
@property(nonatomic, copy) void (^selectionHandler)(NSString *);
@end

@implementation NEXAMinecraftVersionPickerController

- (instancetype)initWithCurrentVersion:(NSString *)version selectionHandler:(void (^)(NSString *))handler {
    self = [super init];
    if (self) {
        self.selectedVersion = version ?: @"";
        self.selectionHandler = handler;
        self.selectedType = @"installed";
        if (![MinecraftResourceUtils findVersion:self.selectedVersion inList:localVersionList]) {
            NSDictionary *remote = (id)[MinecraftResourceUtils findVersion:self.selectedVersion inList:remoteVersionList];
            NSString *type = [remote[@"type"] isKindOfClass:NSString.class] ? remote[@"type"] : nil;
            if (type.length) self.selectedType = type;
        }
    }
    return self;
}

- (UIColor *)nexaColor:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue {
    return [UIColor colorWithRed:red / 255.0 green:green / 255.0 blue:blue / 255.0 alpha:1.0];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Choose Minecraft Version";
    self.view.backgroundColor = [self nexaColor:7 green:8 blue:19];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Cancel" style:UIBarButtonItemStylePlain target:self action:@selector(closePicker)];
    self.navigationController.navigationBar.tintColor = [self nexaColor:194 green:151 blue:255];

    self.searchField = [UITextField new];
    self.searchField.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Search versions..." attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.90 alpha:1.0]}];
    self.searchField.textColor = UIColor.whiteColor;
    self.searchField.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    self.searchField.tintColor = [self nexaColor:194 green:151 blue:255];
    self.searchField.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    self.searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.searchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.searchField.delegate = self;
    [self.searchField addTarget:self action:@selector(searchChanged:) forControlEvents:UIControlEventEditingChanged];
    self.searchField.backgroundColor = [self nexaColor:19 green:17 blue:38];
    self.searchField.layer.cornerRadius = 12;
    self.searchField.layer.borderWidth = 1;
    self.searchField.layer.borderColor = [self nexaColor:65 green:51 blue:102].CGColor;
    UIView *searchInset = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 42, 44)];
    UIImageView *searchIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    searchIcon.tintColor = [self nexaColor:174 green:137 blue:235];
    searchIcon.frame = CGRectMake(14, 13, 18, 18);
    [searchInset addSubview:searchIcon];
    self.searchField.leftView = searchInset;
    self.searchField.leftViewMode = UITextFieldViewModeAlways;
    [self.view addSubview:self.searchField];

    self.filterStack = [UIStackView new];
    self.filterStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.filterStack.axis = UILayoutConstraintAxisHorizontal;
    self.filterStack.spacing = 7;
    self.filterStack.distribution = UIStackViewDistributionFillEqually;
    NSArray *filters = @[@"Installed", @"Release", @"Snapshot", @"Old Beta", @"Old Alpha"];
    NSArray *keys = @[@"installed", @"release", @"snapshot", @"old_beta", @"old_alpha"];
    for (NSUInteger index = 0; index < filters.count; index++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = index;
        button.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        button.layer.cornerRadius = 9;
        button.layer.borderWidth = 1;
        button.accessibilityLabel = filters[index];
        [button setTitle:filters[index] forState:UIControlStateNormal];
        [button addTarget:self action:@selector(selectFilter:) forControlEvents:UIControlEventTouchUpInside];
        [self.filterStack addArrangedSubview:button];
    }
    [self.view addSubview:self.filterStack];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 66;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:self.tableView];

    [NSLayoutConstraint activateConstraints:@[
        [self.searchField.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:14],
        [self.searchField.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [self.searchField.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18],
        [self.searchField.heightAnchor constraintEqualToConstant:48],
        [self.filterStack.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:12],
        [self.filterStack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.filterStack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [self.filterStack.heightAnchor constraintEqualToConstant:36],
        [self.tableView.topAnchor constraintEqualToAnchor:self.filterStack.bottomAnchor constant:8],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
    [self updateFilterAppearance];
    [self applyFilter];
}

- (void)closePicker {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)selectFilter:(UIButton *)sender {
    NSArray *keys = @[@"installed", @"release", @"snapshot", @"old_beta", @"old_alpha"];
    self.selectedType = keys[sender.tag];
    [self updateFilterAppearance];
    [self applyFilter];
}

- (void)updateFilterAppearance {
    NSArray *keys = @[@"installed", @"release", @"snapshot", @"old_beta", @"old_alpha"];
    for (UIButton *button in self.filterStack.arrangedSubviews) {
        BOOL selected = [keys[button.tag] isEqualToString:self.selectedType];
        button.backgroundColor = selected ? [self nexaColor:83 green:48 blue:139] : [self nexaColor:19 green:17 blue:38];
        button.layer.borderColor = (selected ? [self nexaColor:174 green:126 blue:255] : [self nexaColor:61 green:49 blue:91]).CGColor;
        [button setTitleColor:selected ? UIColor.whiteColor : [self nexaColor:177 green:169 blue:194] forState:UIControlStateNormal];
    }
}

- (void)applyFilter {
    NSArray *source = [self.selectedType isEqualToString:@"installed"] ? localVersionList : [remoteVersionList filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"type == %@", self.selectedType]];
    NSString *query = self.searchField.text.lowercaseString ?: @"";
    NSMutableArray *matches = [NSMutableArray array];
    for (id item in source) {
        NSString *identifier = [item isKindOfClass:NSString.class] ? item : ([item[@"id"] isKindOfClass:NSString.class] ? item[@"id"] : @"");
        if (!query.length || [identifier.lowercaseString containsString:query]) [matches addObject:item];
    }
    self.allVersions = source;
    self.visibleVersions = matches;
    [self.tableView reloadData];
}

- (void)searchChanged:(UITextField *)sender {
    [self applyFilter];
}

- (void)textFieldDidChangeSelection:(UITextField *)textField {
    [self applyFilter];
}

- (BOOL)textField:(UITextField *)textField shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString *)string {
    NSString *value = [textField.text stringByReplacingCharactersInRange:range withString:string];
    dispatch_async(dispatch_get_main_queue(), ^{ [self applyFilter]; });
    return YES;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.visibleVersions.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"nexa.minecraft.version"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"nexa.minecraft.version"];
    id item = self.visibleVersions[indexPath.row];
    NSString *identifier = [item isKindOfClass:NSString.class] ? item : item[@"id"];
    cell.backgroundColor = UIColor.clearColor;
    cell.contentView.backgroundColor = UIColor.clearColor;
    cell.textLabel.text = identifier;
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    cell.detailTextLabel.text = [self.selectedType isEqualToString:@"installed"] ? @"Installed on this device" : self.selectedType.capitalizedString;
    cell.detailTextLabel.textColor = [self nexaColor:151 green:143 blue:171];
    cell.accessoryType = [identifier isEqualToString:self.selectedVersion] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.tintColor = [self nexaColor:191 green:145 blue:255];
    UIView *card = [[UIView alloc] initWithFrame:CGRectInset(cell.bounds, 14, 4)];
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    card.backgroundColor = [self nexaColor:17 green:16 blue:34];
    card.layer.cornerRadius = 12;
    card.layer.borderWidth = 1;
    card.layer.borderColor = [identifier isEqualToString:self.selectedVersion] ? [self nexaColor:132 green:87 blue:204].CGColor : [self nexaColor:49 green:42 blue:73].CGColor;
    cell.backgroundView = card;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    id item = self.visibleVersions[indexPath.row];
    NSString *identifier = [item isKindOfClass:NSString.class] ? item : item[@"id"];
    if (self.selectionHandler) self.selectionHandler(identifier);
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

@interface LauncherProfileEditorViewController()
@property(nonatomic) NSString* oldName;
@property(nonatomic) NSString *initialAutoGameDir;

@property(nonatomic) NSArray<NSDictionary *> *versionList;
@property(nonatomic) PickTextField* versionTextField;
@end

@implementation LauncherProfileEditorViewController

- (void)viewDidLoad {
    // Setup navigation bar & appearance
    self.title = localize(@"Edit profile", nil);
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(actionDone)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(actionClose)];
    self.navigationController.modalInPresentation = YES;
    self.prefSectionsVisible = YES;

    // Setup preference getter and setter
    __weak LauncherProfileEditorViewController *weakSelf = self;
    self.getPreference = ^id(NSString *section, NSString *key){
        NSString *value = weakSelf.profile[key];
        if (value.length > 0 || ![weakSelf isPickFieldAtSection:section key:key]) {
            return value;
        } else {
            return @"(default)";
        }
    };
    self.setPreference = ^(NSString *section, NSString *key, NSString *value){
        if ([value isEqualToString:@"(default)"] && [weakSelf isPickFieldAtSection:section key:key]) {
            [weakSelf.profile removeObjectForKey:key];
        } else if (value) {
            weakSelf.profile[key] = value;
        }
    };

    // Obtain all the lists
    self.oldName = [self.profile[@"name"] isKindOfClass:NSString.class] ? self.profile[@"name"] : @"";
    NSString *initialVersion = [self.profile[@"lastVersionId"] isKindOfClass:NSString.class] ? self.profile[@"lastVersionId"] : @"latest-release";
    if (!self.oldName.length) self.profile[@"name"] = initialVersion;
    NSString *initialName = self.profile[@"name"];
    NSString *currentGameDir = self.profile[@"gameDir"];
    NSString *defaultGameDir = [PLProfiles defaultGameDirectoryForProfileName:initialName versionID:initialVersion];
    if (!currentGameDir.length || [currentGameDir isEqualToString:@"."]) {
        self.profile[@"gameDir"] = defaultGameDir;
        currentGameDir = defaultGameDir;
    }
    self.initialAutoGameDir = [currentGameDir isEqualToString:defaultGameDir] ? defaultGameDir : nil;
    NSArray *rendererKeys = getRendererKeys(YES);
    NSArray *rendererList = getRendererNames(YES);
    NSArray *touchControlList = [self listFilesAtPath:[NSString stringWithFormat:@"%s/controlmap", getenv("AME_HOME")]];
    NSArray *gamepadControlList = [self listFilesAtPath:[NSString stringWithFormat:@"%s/controlmap/gamepads", getenv("AME_HOME")]];
    NSMutableArray<NSString *> *javaList = [NSMutableArray new];
    NSDictionary *javaHomes = getPrefObject(@"java.java_homes");
    for (NSString *key in @[@"8", @"17", @"21", @"25"]) {
        if ([javaHomes[key] isKindOfClass:NSString.class] || [javaHomes[key] isKindOfClass:NSArray.class]) [javaList addObject:key];
    }
    [javaList insertObject:@"(default)" atIndex:0];
    NSArray *ramKeys = @[@"auto", @"512", @"768", @"1024", @"1280", @"1536", @"1792", @"2048", @"2304", @"2560"];
    NSArray *ramNames = @[@"Auto", @"512 MB", @"768 MB", @"1024 MB", @"1280 MB", @"1536 MB", @"1792 MB", @"2048 MB", @"2304 MB", @"2560 MB"];

    id typeVersionPicker = ^void(UITableViewCell *cell, NSString *section, NSString *key, NSDictionary *item){
        self.typeTextField(cell, section, key, item);
        PickTextField *textField = (id)cell.accessoryView;
        weakSelf.versionTextField = textField;
        textField.inputAccessoryView = nil;
        textField.inputView = nil;
        [textField addTarget:weakSelf action:@selector(openNEXAVersionPicker:) forControlEvents:UIControlEventEditingDidBegin];
    };

    self.prefContents = @[
        @[
            // General settings
            @{@"key": @"name",
              @"icon": @"tag",
              @"title": @"preference.profile.title.name",
              @"type": self.typeTextField,
              @"placeholder": self.oldName
            },
            @{@"key": @"lastVersionId",
              @"icon": @"archivebox",
              @"title": @"preference.profile.title.version",
              @"type": typeVersionPicker,
              @"placeholder": self.getPreference(nil, @"lastVersionId"),
              @"customClass": NEXAVersionTapTextField.class
            },
            @{@"key": @"gameDir",
              @"icon": @"folder",
              @"title": @"preference.title.game_directory",
              @"type": self.typeTextField,
              @"placeholder": [NSString stringWithFormat:@". -> /Documents/instances/%@", getPrefObject(@"general.game_directory")]
            },
            // Video and renderer settings
            @{@"key": @"renderer",
              @"icon": @"cpu",
              @"type": self.typePickField,
              @"pickKeys": rendererKeys,
              @"pickList": rendererList
            },
            // Control settings
            @{@"key": @"defaultTouchCtrl",
              @"icon": @"hand.tap",
              @"title": @"preference.profile.title.default_touch_control",
              @"type": self.typePickField,
              @"pickKeys": touchControlList,
              @"pickList": touchControlList
            },
            @{@"key": @"defaultGamepadCtrl",
              @"icon": @"gamecontroller",
              @"title": @"preference.profile.title.default_gamepad_control",
              @"type": self.typePickField,
              @"pickKeys": gamepadControlList,
              @"pickList": gamepadControlList
            },
            // Java tweaks
            @{@"key": @"javaVersion",
              @"icon": @"cube",
              @"title": @"preference.manage_runtime.header.default",
              @"type": self.typePickField,
              @"pickKeys": javaList,
              @"pickList": javaList
            },
            @{@"key": @"ramAllocation",
              @"icon": @"memorychip",
              @"title": @"RAM allocation",
              @"type": self.typePickField,
              @"pickKeys": ramKeys,
              @"pickList": ramNames
            },
            @{@"key": @"javaArgs",
              @"icon": @"slider.vertical.3",
              @"title": @"preference.title.java_args",
              @"type": self.typeTextField,
              @"placeholder": @"(default)"
            }
        ]
    ];

    [super viewDidLoad];
}

- (void)actionClose {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)actionDone {
    // We might be saving without ending editing, so make sure textFieldDidEndEditing is always called
    UITextField *currentTextField = [self performSelector:@selector(_firstResponder)];
    if ([currentTextField isKindOfClass:UITextField.class] && [currentTextField isDescendantOfView:self.tableView]) {
        [self textFieldDidEndEditing:currentTextField];
    }

    if ([self.profile[@"name"] length] == 0 && self.oldName.length > 0) {
        // Return to its old name
        self.profile[@"name"] = self.oldName;
    }

    if (self.initialAutoGameDir.length && [self.profile[@"gameDir"] isEqualToString:self.initialAutoGameDir]) {
        self.profile[@"gameDir"] = [PLProfiles defaultGameDirectoryForProfileName:self.profile[@"name"] versionID:self.profile[@"lastVersionId"]];
    }

    NSString *newName = [self.profile[@"name"] isKindOfClass:NSString.class] ? [self.profile[@"name"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
    if (!newName.length) newName = self.profile[@"lastVersionId"] ?: @"latest-release";
    self.profile[@"name"] = newName;
    NSString *existingName = self.oldName ?: @"";
    BOOL isExistingProfile = existingName.length > 0 && PLProfiles.current.profiles[existingName] != nil;
    if (isExistingProfile && ![existingName isEqualToString:newName] && PLProfiles.current.profiles[newName]) {
        showDialog(localize(@"Error", nil), localize(@"profile.error.name_exists", nil));
        return;
    }
    if (isExistingProfile && ![existingName isEqualToString:newName]) {
        [PLProfiles.current.profiles removeObjectForKey:existingName];
    }
    PLProfiles.current.profiles[newName] = self.profile;
    if (isExistingProfile && [PLProfiles.current.selectedProfileName isEqualToString:existingName]) {
        PLProfiles.current.selectedProfileName = newName;
    }

    [PLProfiles.current save];
    [self actionClose];

    // Call LauncherProfilesViewController's viewWillAppear
    UINavigationController *navVC = (id) ((UISplitViewController *)self.presentingViewController).viewControllers[1];
    [navVC.viewControllers[0] viewWillAppear:NO];
}

- (BOOL)isPickFieldAtSection:(NSString *)section key:(NSString *)key {
    NSDictionary *pref = [self.prefContents[0] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"(key == %@)", key]].firstObject;
    return pref[@"type"] == self.typePickField;
}

- (NSArray *)listFilesAtPath:(NSString *)path {
    NSMutableArray *files = [NSFileManager.defaultManager contentsOfDirectoryAtPath:path error:nil].mutableCopy;
    for (int i = 0; i < files.count;) {
        if ([files[i] hasSuffix:@".json"]) {
            i++;
        } else {
            [files removeObjectAtIndex:i];
        }
    }
    [files insertObject:@"(default)" atIndex:0];
    return files;
}

#pragma mark Version picker

- (void)refreshInstalledMinecraftVersions {
    NSString *versionsPath = [@(getenv("GAME_DIR")) stringByAppendingPathComponent:@"versions"];
    NSArray<NSString *> *entries = [NSFileManager.defaultManager contentsOfDirectoryAtPath:versionsPath error:nil] ?: @[];
    NSMutableArray *installed = [NSMutableArray arrayWithCapacity:entries.count];
    for (NSString *identifier in entries) {
        NSString *directory = [versionsPath stringByAppendingPathComponent:identifier];
        BOOL isDirectory = NO;
        if (![NSFileManager.defaultManager fileExistsAtPath:directory isDirectory:&isDirectory] || !isDirectory) continue;
        NSString *metadataPath = [[directory stringByAppendingPathComponent:identifier] stringByAppendingPathExtension:@"json"];
        if (![NSFileManager.defaultManager fileExistsAtPath:metadataPath]) continue;
        [installed addObject:@{@"id": identifier, @"type": @"custom"}];
    }
    localVersionList = installed;
}

- (void)openNEXAVersionPicker:(UITextField *)sender {
    [sender resignFirstResponder];
    [self refreshInstalledMinecraftVersions];
    NEXAMinecraftVersionPickerController *picker = [[NEXAMinecraftVersionPickerController alloc] initWithCurrentVersion:sender.text selectionHandler:^(NSString *version) {
        sender.text = version;
        [self textFieldDidEndEditing:sender];
        self.profile[@"name"] = version;
        self.profile[@"gameDir"] = [PLProfiles defaultGameDirectoryForProfileName:version versionID:version];
        self.initialAutoGameDir = self.profile[@"gameDir"];
        [self.tableView reloadData];
    }];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    navigation.preferredContentSize = CGSizeMake(620, 720);
    [self presentViewController:navigation animated:YES completion:nil];
}


@end
