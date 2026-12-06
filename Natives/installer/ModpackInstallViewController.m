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
    if (!source) return;
    BOOL accessed = [source startAccessingSecurityScopedResource];
    NSString *extension = source.pathExtension.lowercaseString;
    if (![extension isEqual:@"mrpack"] && ![extension isEqual:@"zip"]) {
        if (accessed) [source stopAccessingSecurityScopedResource];
        showDialog(localize(@"Error", nil), @"Choose a Modrinth .mrpack or CurseForge .zip modpack.");
        return;
    }
    NSString *target = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", NSUUID.UUID.UUIDString, extension]];
    NSError *copyError;
    if (![NSFileManager.defaultManager copyItemAtURL:source toURL:[NSURL fileURLWithPath:target] error:&copyError]) {
        if (accessed) [source stopAccessingSecurityScopedResource];
        showDialog(localize(@"Error", nil), copyError.localizedDescription);
        return;
    }
    if (accessed) [source stopAccessingSecurityScopedResource];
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

- (void)showDetails:(NSDictionary *)details atIndexPath:(NSIndexPath *)indexPath {
    if (![details isKindOfClass:NSDictionary.class]) return;
    NSArray *versionNames = [details[@"versionNames"] isKindOfClass:NSArray.class] ? details[@"versionNames"] : @[];
    NSArray *mcVersionNames = [details[@"mcVersionNames"] isKindOfClass:NSArray.class] ? details[@"mcVersionNames"] : @[];
    if (!versionNames.count) {
        showDialog(localize(@"Error", nil), @"No installable modpack versions were returned.");
        return;
    }

    NEXAModpackResultCell *cell = (NEXAModpackResultCell *)[self.tableView cellForRowAtIndexPath:indexPath];
    NSDictionary *selectedPack = [details copy];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:details[@"title"] ?: @"Modpack Versions" message:@"Choose a version to install" preferredStyle:UIAlertControllerStyleActionSheet];

    for (NSUInteger i = 0; i < versionNames.count; i++) {
        id rawName = versionNames[i];
        if (![rawName isKindOfClass:NSString.class] || ![rawName length]) continue;
        NSString *name = rawName;
        id rawMinecraftVersion = i < mcVersionNames.count ? mcVersionNames[i] : nil;
        NSString *mcVersion = [rawMinecraftVersion isKindOfClass:NSString.class] ? rawMinecraftVersion : @"Unknown Minecraft version";
        NSString *title = [name containsString:mcVersion] ? name : [NSString stringWithFormat:@"%@ - %@", name, mcVersion];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            UIImage *icon = cell.packImageView.image ?: [UIImage imageNamed:@"DefaultProfile"];
            NSData *iconData = UIImagePNGRepresentation([icon _imageWithSize:CGSizeMake(40, 40)]);
            if (!iconData) iconData = UIImagePNGRepresentation(icon);
            if (iconData) {
                NSString *iconPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"icon.png"];
                [iconData writeToFile:iconPath options:NSDataWritingAtomic error:nil];
            }
            [self actionClose];
            [self.modpackAPI installModpackFromDetail:selectedPack atIndex:i];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *popover = sheet.popoverPresentationController;
    if (popover) {
        popover.sourceView = cell ?: self.tableView;
        popover.sourceRect = cell ? cell.bounds : CGRectMake(CGRectGetMidX(self.tableView.bounds), CGRectGetMidY(self.tableView.bounds), 1, 1);
        popover.permittedArrowDirections = UIPopoverArrowDirectionAny;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *item = self.list[indexPath.row];
    if ([item[@"versionDetailsLoaded"] boolValue]) {
        [self showDetails:item atIndexPath:indexPath];
        return;
    }
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    [self switchToLoadingState];
dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [self.modpackAPI loadDetailsOfMod:self.list[indexPath.row]];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self switchToReadyState];
            if ([item[@"versionDetailsLoaded"] boolValue]) {
                [self showDetails:item atIndexPath:indexPath];
            } else {
                showDialog(localize(@"Error", nil), self.modpackAPI.lastError.localizedDescription);
            }
        });
    });
}

@end
