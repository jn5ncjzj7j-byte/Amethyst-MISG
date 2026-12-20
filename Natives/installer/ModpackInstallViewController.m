#import "AFNetworking.h"
#import "LauncherNavigationController.h"
#import "ModpackInstallViewController.h"
#import "UIKit+AFNetworking.h"
#import "UIKit+hook.h"
#import "WFWorkflowProgressView.h"
#import "modpack/ModrinthAPI.h"
#import "modpack/CurseForgeAPI.h"
#import "config.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "ios_uikit_bridge.h"
#import "utils.h"
#include <dlfcn.h>

#define kCurseForgeGameIDMinecraft 432
#define kCurseForgeClassIDModpack 4471
#define kCurseForgeClassIDMod 6

@interface NEXAModpackResultCell : UITableViewCell
@property(nonatomic) UIImageView *packImageView;
@property(nonatomic) UILabel *packTitleLabel;
@property(nonatomic) UILabel *packDescriptionLabel;
@end

@implementation NEXAModpackResultCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;
        self.selectionStyle = UITableViewCellSelectionStyleDefault;

        UIView *card = [UIView new];
        card.translatesAutoresizingMaskIntoConstraints = NO;
        card.backgroundColor = [UIColor colorWithRed:17.0/255.0 green:16.0/255.0 blue:34.0/255.0 alpha:1.0];
        card.layer.cornerRadius = 14;
        card.layer.borderWidth = 1;
        card.layer.borderColor = [UIColor colorWithRed:55.0/255.0 green:44.0/255.0 blue:86.0/255.0 alpha:1.0].CGColor;
        [self.contentView addSubview:card];

        self.packImageView = [UIImageView new];
        self.packImageView.translatesAutoresizingMaskIntoConstraints = NO;
        self.packImageView.contentMode = UIViewContentModeScaleAspectFit;
        self.packImageView.clipsToBounds = YES;
        self.packImageView.backgroundColor = [UIColor colorWithRed:10.0/255.0 green:9.0/255.0 blue:23.0/255.0 alpha:1.0];
        self.packImageView.layer.cornerRadius = 10;
        self.packImageView.layer.borderWidth = 1;
        self.packImageView.layer.borderColor = [UIColor colorWithRed:48.0/255.0 green:39.0/255.0 blue:72.0/255.0 alpha:1.0].CGColor;

        self.packTitleLabel = [UILabel new];
        self.packTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.packTitleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        self.packTitleLabel.textColor = UIColor.whiteColor;
        self.packTitleLabel.numberOfLines = 2;
        self.packTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        self.packDescriptionLabel = [UILabel new];
        self.packDescriptionLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.packDescriptionLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
        self.packDescriptionLabel.textColor = [UIColor colorWithWhite:0.68 alpha:1.0];
        self.packDescriptionLabel.numberOfLines = 3;
        self.packDescriptionLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        [card addSubview:self.packImageView];
        [card addSubview:self.packTitleLabel];
        [card addSubview:self.packDescriptionLabel];

        [NSLayoutConstraint activateConstraints:@[
            [card.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:12],
            [card.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12],
            [card.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:5],
            [card.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-5],
            [self.packImageView.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:10],
            [self.packImageView.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
            [self.packImageView.widthAnchor constraintEqualToConstant:72],
            [self.packImageView.heightAnchor constraintEqualToConstant:72],
            [self.packTitleLabel.leadingAnchor constraintEqualToAnchor:self.packImageView.trailingAnchor constant:12],
            [self.packTitleLabel.topAnchor constraintEqualToAnchor:card.topAnchor constant:12],
            [self.packTitleLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12],
            [self.packDescriptionLabel.leadingAnchor constraintEqualToAnchor:self.packTitleLabel.leadingAnchor],
            [self.packDescriptionLabel.topAnchor constraintEqualToAnchor:self.packTitleLabel.bottomAnchor constant:5],
            [self.packDescriptionLabel.trailingAnchor constraintEqualToAnchor:self.packTitleLabel.trailingAnchor],
            [self.packDescriptionLabel.bottomAnchor constraintLessThanOrEqualToAnchor:card.bottomAnchor constant:-10]
        ]];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.packImageView.image = nil;
    self.packTitleLabel.text = nil;
    self.packDescriptionLabel.text = nil;
}

@end

@interface NEXAModpackVersionPickerController : UIViewController <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property(nonatomic) NSArray<NSString *> *versionNames;
@property(nonatomic) NSArray<NSString *> *minecraftVersions;
@property(nonatomic) NSMutableArray<NSNumber *> *visibleIndexes;
@property(nonatomic) UITextField *searchField;
@property(nonatomic) UITableView *tableView;
@property(nonatomic) UIActivityIndicatorView *spinner;
@property(nonatomic) UILabel *emptyLabel;
@property(nonatomic) NSString *packTitle;
@property(nonatomic, copy) void (^selectionHandler)(NSUInteger);
@end

@implementation NEXAModpackVersionPickerController

- (UIColor *)nexaColor:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue {
    return [UIColor colorWithRed:red / 255.0 green:green / 255.0 blue:blue / 255.0 alpha:1.0];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.packTitle ?: @"Choose modpack version";
    self.view.backgroundColor = [self nexaColor:7 green:8 blue:19];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Cancel" style:UIBarButtonItemStylePlain target:self action:@selector(cancelPicker)];
    self.navigationController.navigationBar.tintColor = [self nexaColor:194 green:151 blue:255];

    self.searchField = [UITextField new];
    self.searchField.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Search modpack or Minecraft version..." attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.90 alpha:1.0]}];
    self.searchField.textColor = UIColor.whiteColor;
    self.searchField.tintColor = [self nexaColor:194 green:151 blue:255];
    self.searchField.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.searchField.delegate = self;
    [self.searchField addTarget:self action:@selector(searchChanged:) forControlEvents:UIControlEventEditingChanged];
    self.searchField.backgroundColor = [self nexaColor:19 green:17 blue:38];
    self.searchField.layer.cornerRadius = 12;
    self.searchField.layer.borderWidth = 1;
    self.searchField.layer.borderColor = [self nexaColor:65 green:51 blue:102].CGColor;
    UIView *inset = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 40, 44)];
    UIImageView *searchIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    searchIcon.tintColor = [self nexaColor:174 green:137 blue:235];
    searchIcon.frame = CGRectMake(13, 13, 18, 18);
    [inset addSubview:searchIcon];
    self.searchField.leftView = inset;
    self.searchField.leftViewMode = UITextFieldViewModeAlways;
    [self.view addSubview:self.searchField];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.spinner.color = [self nexaColor:194 green:151 blue:255];
    [self.spinner startAnimating];
    [self.view addSubview:self.spinner];

    self.emptyLabel = [UILabel new];
    self.emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.emptyLabel.textColor = [self nexaColor:160 green:151 blue:180];
    self.emptyLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 2;
    self.emptyLabel.text = @"Loading available versions...";
    [self.view addSubview:self.emptyLabel];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 72;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:self.tableView];

    [NSLayoutConstraint activateConstraints:@[
        [self.searchField.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:14],
        [self.searchField.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [self.searchField.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18],
        [self.searchField.heightAnchor constraintEqualToConstant:48],
        [self.tableView.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:10],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.spinner.centerXAnchor constraintEqualToAnchor:self.tableView.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.tableView.centerYAnchor],
        [self.emptyLabel.centerXAnchor constraintEqualToAnchor:self.tableView.centerXAnchor],
        [self.emptyLabel.topAnchor constraintEqualToAnchor:self.spinner.bottomAnchor constant:12],
        [self.emptyLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [self.emptyLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24]
    ]];
    [self updateVisibleVersions];
}

- (void)cancelPicker {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)setVersions:(NSArray<NSString *> *)names minecraftVersions:(NSArray<NSString *> *)minecraftVersions {
    self.versionNames = names ?: @[];
    self.minecraftVersions = minecraftVersions ?: @[];
    [self.spinner stopAnimating];
    self.emptyLabel.hidden = self.versionNames.count > 0;
    self.emptyLabel.text = self.versionNames.count ? @"" : @"No installable versions were found.";
    [self updateVisibleVersions];
}

- (void)showLoadingError:(NSString *)message {
    [self.spinner stopAnimating];
    self.emptyLabel.hidden = NO;
    self.emptyLabel.text = message.length ? message : @"Unable to load modpack versions.";
}

- (void)searchChanged:(UITextField *)sender {
    [self updateVisibleVersions];
}

- (void)updateVisibleVersions {
    self.visibleIndexes = [NSMutableArray new];
    NSString *query = self.searchField.text.lowercaseString ?: @"";
    for (NSUInteger index = 0; index < self.versionNames.count; index++) {
        NSString *name = self.versionNames[index] ?: @"";
        NSString *minecraft = index < self.minecraftVersions.count ? self.minecraftVersions[index] : @"";
        if (!query.length || [name.lowercaseString containsString:query] || [minecraft.lowercaseString containsString:query]) {
            [self.visibleIndexes addObject:@(index)];
        }
    }
    self.tableView.hidden = self.spinner.isAnimating;
    if (!self.spinner.isAnimating && self.versionNames.count) {
        self.emptyLabel.hidden = self.visibleIndexes.count > 0;
        self.emptyLabel.text = @"No versions match your search.";
    }
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.visibleIndexes.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"nexa.modpack.version"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"nexa.modpack.version"];
    NSUInteger sourceIndex = self.visibleIndexes[indexPath.row].unsignedIntegerValue;
    NSString *name = self.versionNames[sourceIndex];
    NSString *minecraft = sourceIndex < self.minecraftVersions.count ? self.minecraftVersions[sourceIndex] : @"Unknown Minecraft version";
    cell.backgroundColor = UIColor.clearColor;
    cell.contentView.backgroundColor = UIColor.clearColor;
    cell.textLabel.text = name;
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"Minecraft %@", minecraft];
    cell.detailTextLabel.textColor = [self nexaColor:155 green:146 blue:178];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    UIView *card = [[UIView alloc] initWithFrame:CGRectInset(cell.bounds, 12, 4)];
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    card.backgroundColor = [self nexaColor:17 green:16 blue:34];
    card.layer.cornerRadius = 12;
    card.layer.borderWidth = 1;
    card.layer.borderColor = [self nexaColor:55 green:45 blue:82].CGColor;
    cell.backgroundView = card;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSUInteger sourceIndex = self.visibleIndexes[indexPath.row].unsignedIntegerValue;
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.selectionHandler) self.selectionHandler(sourceIndex);
}

@end

@interface ModpackInstallViewController()<UIContextMenuInteractionDelegate, UIDocumentPickerDelegate>
@property(nonatomic) UISearchController *searchController;
@property(nonatomic) UIMenu *currentMenu;
@property(nonatomic) NSMutableArray *list;
@property(nonatomic) NSMutableDictionary *filters;
@property(nonatomic) ModpackAPI *modpackAPI;
@property(nonatomic) BOOL curseForgeSelected;
@property(nonatomic) UISegmentedControl *providerControl;
@end

@implementation ModpackInstallViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"Modpacks";
    self.view.backgroundColor = [UIColor colorWithRed:7.0/255.0 green:8.0/255.0 blue:19.0/255.0 alpha:1.0];
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.rowHeight = 112;
    self.tableView.estimatedRowHeight = 112;
    self.tableView.contentInset = UIEdgeInsetsMake(8, 0, 20, 0);
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Import" style:UIBarButtonItemStylePlain target:self action:@selector(importModpack)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(actionClose)];
    self.providerControl = [[UISegmentedControl alloc] initWithItems:@[@"Modrinth"]];
    self.providerControl.selectedSegmentIndex = 0;
    [self.providerControl addTarget:self action:@selector(toggleProvider) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = self.providerControl;
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.searchTextField.textColor = UIColor.whiteColor;
    self.searchController.searchBar.searchTextField.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    self.searchController.searchBar.searchTextField.tintColor = [UIColor colorWithRed:194.0/255.0 green:151.0/255.0 blue:255.0/255.0 alpha:1.0];
    self.searchController.searchBar.searchTextField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Search modpacks" attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.90 alpha:1.0]}];
    self.navigationItem.searchController = self.searchController;
    self.modpackAPI = [ModrinthAPI new];
    self.filters = @{
        @"isModpack": @(YES),
        @"name": @" "
        // mcVersion
    }.mutableCopy;
    [self updateSearchResults];
    [self refreshCurseForgeAvailability];
}

- (void)refreshCurseForgeAvailability {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        BOOL available = [CurseForgeAPI isAvailable];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!self.isViewLoaded) return;
            if (available && self.providerControl.numberOfSegments == 1) [self.providerControl insertSegmentWithTitle:@"CurseForge" atIndex:1 animated:YES];
            if (!available && self.providerControl.numberOfSegments > 1) {
                self.curseForgeSelected = NO;
                self.providerControl.selectedSegmentIndex = 0;
                [self.providerControl removeSegmentAtIndex:1 animated:YES];
                self.modpackAPI = [ModrinthAPI new];
                self.list = nil;
                [self loadSearchResultsWithPrevList:NO];
            }
        });
    });
}

- (void)toggleProvider {
    self.curseForgeSelected = self.providerControl.selectedSegmentIndex == 1;
    self.providerControl.selectedSegmentIndex = self.curseForgeSelected ? 1 : 0;
    self.list = nil;
    self.filters[@"name"] = nil;
    [self loadSearchResultsWithPrevList:NO];
}

- (void)importModpack {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[[UTType typeWithIdentifier:@"public.data"]] asCopy:NO];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *source = urls.firstObject;
    if (!source.isFileURL) return;

    NSString *extension = source.pathExtension.lowercaseString;
    if (![extension isEqual:@"mrpack"] && ![extension isEqual:@"zip"]) {
        showDialog(localize(@"Error", nil), @"Choose a Modrinth .mrpack or CurseForge .zip modpack.");
        return;
    }

    BOOL accessed = [source startAccessingSecurityScopedResource];
    NSString *target = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", NSUUID.UUID.UUIDString, extension]];
    NSURL *targetURL = [NSURL fileURLWithPath:target];
    NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    __block NSError *copyError = nil;
    [coordinator coordinateReadingItemAtURL:source options:0 error:&copyError byAccessor:^(NSURL *readURL) {
        if (![NSFileManager.defaultManager copyItemAtURL:readURL toURL:targetURL error:&copyError]) {
            [NSFileManager.defaultManager removeItemAtURL:targetURL error:nil];
        }
    }];
    if (accessed) [source stopAccessingSecurityScopedResource];

    if (copyError) {
        showDialog(localize(@"Error", nil), copyError.localizedDescription ?: @"Unable to copy the selected modpack.");
        return;
    }

    [self actionClose];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"ImportModpackArchive" object:target];
}
- (void)loadSearchResultsWithPrevList:(BOOL)prevList {
    NSString *name = self.searchController.searchBar.text;
    if (!prevList && [self.filters[@"name"] isEqualToString:name]) {
        return;
    }

    [self switchToLoadingState];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        self.filters[@"name"] = name;
        self.list = [self.modpackAPI searchModWithFilters:self.filters previousPageResult:prevList ? self.list : nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.list) {
                [self switchToReadyState];
                [self.tableView reloadData];
            } else if (self.curseForgeSelected) {
                self.curseForgeSelected = NO;
                self.providerControl.selectedSegmentIndex = 0;
                if (self.providerControl.numberOfSegments > 1) [self.providerControl removeSegmentAtIndex:1 animated:YES];
                self.modpackAPI = [ModrinthAPI new];
                self.list = nil;
                [self loadSearchResultsWithPrevList:NO];
            } else {
                showDialog(localize(@"Error", nil), self.modpackAPI.lastError.localizedDescription);
                [self switchToReadyState];
            }
        });
    });
}

- (void)updateSearchResults {
    [self loadSearchResultsWithPrevList:NO];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updateSearchResults) object:nil];
    [self performSelector:@selector(updateSearchResults) withObject:nil afterDelay:0.5];
}

- (void)actionClose {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)switchToLoadingState {
    UIActivityIndicatorView *indicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:indicator];
    [indicator startAnimating];
    self.navigationController.modalInPresentation = YES;
    self.tableView.allowsSelection = NO;
}

- (void)switchToReadyState {
    UIActivityIndicatorView *indicator = (id)self.navigationItem.rightBarButtonItem.customView;
    [indicator stopAnimating];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(actionClose)];
    self.navigationController.modalInPresentation = NO;
    self.tableView.allowsSelection = YES;
}

#pragma mark UIContextMenu

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configurationForMenuAtLocation:(CGPoint)location
{
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> * _Nonnull suggestedActions) {
        return self.currentMenu;
    }];
}

- (_UIContextMenuStyle *)_contextMenuInteraction:(UIContextMenuInteraction *)interaction styleForMenuWithConfiguration:(UIContextMenuConfiguration *)configuration
{
    _UIContextMenuStyle *style = [_UIContextMenuStyle defaultStyle];
    style.preferredLayout = 3; // _UIContextMenuLayoutCompactMenu
    return style;
}

#pragma mark UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.list.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NEXAModpackResultCell *cell = (NEXAModpackResultCell *)[tableView dequeueReusableCellWithIdentifier:@"nexa.modpack.result"];
    if (!cell) cell = [[NEXAModpackResultCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"nexa.modpack.result"];

    NSDictionary *item = self.list[indexPath.row];
    cell.packTitleLabel.text = item[@"title"];
    cell.packDescriptionLabel.text = item[@"description"];
    UIImage *fallbackImage = [UIImage imageNamed:@"DefaultProfile"];
    [cell.packImageView setImageWithURL:[NSURL URLWithString:item[@"imageUrl"]] placeholderImage:fallbackImage];

    if (!self.modpackAPI.reachedLastPage && indexPath.row == self.list.count-1) {
        [self loadSearchResultsWithPrevList:YES];
    }

    return cell;
}

- (void)presentVersionPickerForPack:(NSDictionary *)pack icon:(UIImage *)icon {
    NEXAModpackVersionPickerController *picker = [NEXAModpackVersionPickerController new];
    picker.packTitle = pack[@"title"] ?: @"Modpack versions";
    __weak typeof(self) weakSelf = self;
    __weak NEXAModpackVersionPickerController *weakPicker = picker;
    picker.selectionHandler = ^(NSUInteger selectedIndex) {
        NSData *iconData = UIImagePNGRepresentation([icon _imageWithSize:CGSizeMake(40, 40)]);
        if (!iconData) iconData = UIImagePNGRepresentation(icon);
        if (iconData) {
            NSString *iconPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"icon.png"];
            [iconData writeToFile:iconPath options:NSDataWritingAtomic error:nil];
        }
        __strong typeof(weakSelf) strongSelf = weakSelf;
        __strong NEXAModpackVersionPickerController *strongPicker = weakPicker;
        if (!strongSelf || !strongPicker) return;
        [strongPicker dismissViewControllerAnimated:YES completion:^{
            [strongSelf actionClose];
            [strongSelf.modpackAPI installModpackFromDetail:pack atIndex:selectedIndex];
        }];
    };
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    navigation.preferredContentSize = CGSizeMake(620, 680);
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)showDetails:(NSDictionary *)details atIndexPath:(NSIndexPath *)indexPath {
    if (![details isKindOfClass:NSDictionary.class]) return;
    NSArray *versionNames = [details[@"versionNames"] isKindOfClass:NSArray.class] ? details[@"versionNames"] : @[];
    NSArray *mcVersionNames = [details[@"mcVersionNames"] isKindOfClass:NSArray.class] ? details[@"mcVersionNames"] : @[];
    if (!versionNames.count) {
        showDialog(localize(@"Error", nil), @"No installable modpack versions were returned.");
        return;
    }
    NEXAModpackResultCell *cell = (NEXAModpackResultCell *)[self.tableView cellForRowAtIndexPath:indexPath];
    UIImage *icon = cell.packImageView.image ?: [UIImage imageNamed:@"DefaultProfile"];
    [self presentVersionPickerForPack:[details mutableCopy] icon:icon];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *item = self.list[indexPath.row];
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    if ([item[@"versionDetailsLoaded"] boolValue]) {
        [self showDetails:item atIndexPath:indexPath];
        return;
    }

    UIImage *icon = ((NEXAModpackResultCell *)[tableView cellForRowAtIndexPath:indexPath]).packImageView.image ?: [UIImage imageNamed:@"DefaultProfile"];
    NSDictionary *selectedPack = item;
    NEXAModpackVersionPickerController *picker = [NEXAModpackVersionPickerController new];
    picker.packTitle = selectedPack[@"title"] ?: @"Modpack versions";
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    navigation.preferredContentSize = CGSizeMake(620, 680);
    [self presentViewController:navigation animated:YES completion:nil];

    ModpackAPI *api = self.modpackAPI;
    __weak typeof(self) weakSelf = self;
    __weak NEXAModpackVersionPickerController *weakPicker = picker;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [api loadDetailsOfMod:(NSMutableDictionary *)selectedPack];
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([selectedPack[@"versionDetailsLoaded"] boolValue]) {
                NSArray *names = selectedPack[@"versionNames"];
                NSArray *minecraft = selectedPack[@"mcVersionNames"];
                picker.selectionHandler = ^(NSUInteger selectedIndex) {
                    NSData *iconData = UIImagePNGRepresentation([icon _imageWithSize:CGSizeMake(40, 40)]);
                    if (!iconData) iconData = UIImagePNGRepresentation(icon);
                    if (iconData) {
                        NSString *iconPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"icon.png"];
                        [iconData writeToFile:iconPath options:NSDataWritingAtomic error:nil];
                    }
                    __strong typeof(weakSelf) strongSelf = weakSelf;
                    __strong NEXAModpackVersionPickerController *strongPicker = weakPicker;
                    if (!strongSelf || !strongPicker) return;
                    [strongPicker dismissViewControllerAnimated:YES completion:^{
                        [strongSelf actionClose];
                        [api installModpackFromDetail:(NSDictionary *)selectedPack atIndex:selectedIndex];
                    }];
                };
                [picker setVersions:names minecraftVersions:minecraft];
                NSMutableArray *mutableList = [self.list mutableCopy] ?: [NSMutableArray new];
                NSUInteger currentIndex = [mutableList indexOfObjectIdenticalTo:item];
                if (currentIndex != NSNotFound) mutableList[currentIndex] = selectedPack;
                self.list = mutableList;
            } else {
                [picker showLoadingError:api.lastError.localizedDescription ?: @"Could not load modpack versions."];
            }
        });
    });
}

@end
