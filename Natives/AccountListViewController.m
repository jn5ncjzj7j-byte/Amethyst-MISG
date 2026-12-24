#import <AuthenticationServices/AuthenticationServices.h>

#import "authenticator/BaseAuthenticator.h"
#import "AccountListViewController.h"
#import "AFNetworking.h"
#import "LauncherPreferences.h"
#import "UIImageView+AFNetworking.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface NEXAAccountAddController : UIViewController
@property(nonatomic, copy) void (^microsoftHandler)(void);
@property(nonatomic, copy) void (^localHandler)(void);
@end

@implementation NEXAAccountAddController
- (UIColor *)nexaColor:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue {
    return [UIColor colorWithRed:red / 255.0 green:green / 255.0 blue:blue / 255.0 alpha:1.0];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [self nexaColor:7 green:8 blue:19];
    self.title = @"Add account";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Cancel" style:UIBarButtonItemStylePlain target:self action:@selector(close)];
    UILabel *title = [UILabel new];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"Connect an account";
    title.font = [UIFont systemFontOfSize:23 weight:UIFontWeightBold];
    title.textColor = UIColor.whiteColor;
    UILabel *subtitle = [UILabel new];
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.text = @"Choose how you want to sign in to MISG Amethyst.";
    subtitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    subtitle.textColor = [self nexaColor:157 green:149 blue:177];
    UIStackView *stack = [UIStackView new];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14;
    NSArray *titles = @[@"Microsoft account", @"Local account"];
    NSArray *details = @[@"Sign in with your Minecraft account", @"Use an offline username"];
    NSArray *icons = @[@"person.crop.circle.badge.checkmark", @"person.crop.circle"];
    for (NSUInteger index = 0; index < titles.count; index++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        button.tag = index;
        button.backgroundColor = [self nexaColor:19 green:17 blue:38];
        button.layer.cornerRadius = 16;
        button.layer.borderWidth = 1;
        button.layer.borderColor = [self nexaColor:68 green:53 blue:105].CGColor;
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        button.titleLabel.numberOfLines = 2;
        button.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        [button setTitle:[NSString stringWithFormat:@"  %@\n  %@", titles[index], details[index]] forState:UIControlStateNormal];
        [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        [button setImage:[UIImage systemImageNamed:icons[index]] forState:UIControlStateNormal];
        button.tintColor = [self nexaColor:190 green:145 blue:255];
        button.imageEdgeInsets = UIEdgeInsetsMake(0, 15, 0, 12);
        button.titleEdgeInsets = UIEdgeInsetsMake(0, 25, 0, 0);
        [button addTarget:self action:@selector(selectAccountType:) forControlEvents:UIControlEventTouchUpInside];
        [button.heightAnchor constraintEqualToConstant:76].active = YES;
        [stack addArrangedSubview:button];
    }
    [self.view addSubview:title];
    [self.view addSubview:subtitle];
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:28],
        [title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:22],
        [title.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-22],
        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8],
        [subtitle.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [subtitle.trailingAnchor constraintEqualToAnchor:title.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:subtitle.bottomAnchor constant:24],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18]
    ]];
}
- (void)selectAccountType:(UIButton *)sender {
    [self dismissViewControllerAnimated:YES completion:^{
        if (sender.tag == 0) { if (self.microsoftHandler) self.microsoftHandler(); }
        else { if (self.localHandler) self.localHandler(); }
    }];
}
- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

@interface AccountListViewController()<ASWebAuthenticationPresentationContextProviding>

@property(nonatomic, strong) NSMutableArray *accountList;
@property(nonatomic, strong) NSArray *visibleAccountList;
@property(nonatomic) UITextField *nexaSearchField;
@property(nonatomic) ASWebAuthenticationSession *authVC;

@end

@implementation AccountListViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    UIColor *background = [UIColor colorWithRed:7.0/255.0 green:8.0/255.0 blue:19.0/255.0 alpha:1.0];
    self.tableView.backgroundColor = background;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.separatorColor = UIColor.clearColor;
    self.view.backgroundColor = background;
    self.tableView.rowHeight = 82;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;

    if (self.accountList == nil) {
        self.accountList = [NSMutableArray array];
    } else {
        [self.accountList removeAllObjects];
    }

    // List accounts
    NSString *listPath = [NSString stringWithFormat:@"%s/accounts", getenv("AME_HOME")];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *files = [fm contentsOfDirectoryAtPath:listPath error:nil] ?: @[];
    NSArray *sortedFiles = [files sortedArrayUsingComparator:^NSComparisonResult(NSString *left, NSString *right) {
        NSString *leftPath = [listPath stringByAppendingPathComponent:left];
        NSString *rightPath = [listPath stringByAppendingPathComponent:right];
        NSDictionary *leftAttributes = [fm attributesOfItemAtPath:leftPath error:nil];
        NSDictionary *rightAttributes = [fm attributesOfItemAtPath:rightPath error:nil];
        NSDate *leftDate = leftAttributes[NSFileModificationDate] ?: NSDate.distantPast;
        NSDate *rightDate = rightAttributes[NSFileModificationDate] ?: NSDate.distantPast;
        return [rightDate compare:leftDate];
    }];
    NSMutableSet<NSString *> *seenAccountIDs = [NSMutableSet set];
    for (NSString *file in sortedFiles) {
        if (![file hasSuffix:@".json"]) continue;
        NSString *accountPath = [listPath stringByAppendingPathComponent:file];
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:accountPath isDirectory:&isDir] && isDir) continue;
        NSDictionary *account = parseJSONFromFile(accountPath);
        if (![account isKindOfClass:NSDictionary.class] || ![account[@"username"] isKindOfClass:NSString.class]) continue;
        NSString *profileID = [account[@"profileId"] isKindOfClass:NSString.class] ? [account[@"profileId"] lowercaseString] : nil;
        NSString *xuid = [account[@"xuid"] isKindOfClass:NSString.class] ? account[@"xuid"] : nil;
        NSString *identity = nil;
        if (profileID.length && ![profileID isEqualToString:@"00000000-0000-0000-0000-000000000000"]) {
            identity = [@"profile:" stringByAppendingString:profileID];
        } else if (xuid.length) {
            identity = [@"xuid:" stringByAppendingString:xuid];
        } else {
            identity = [NSString stringWithFormat:@"username:%@", [account[@"username"] lowercaseString]];
        }
        if ([seenAccountIDs containsObject:identity]) {
            [fm removeItemAtPath:accountPath error:nil];
            continue;
        }
        [seenAccountIDs addObject:identity];
        [self.accountList addObject:account];
    }

    self.visibleAccountList = self.accountList.copy;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 78)];
    self.nexaSearchField = [[UITextField alloc] initWithFrame:CGRectMake(16, 14, MAX(0, CGRectGetWidth(header.bounds) - 32), 48)];
    self.nexaSearchField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.nexaSearchField.placeholder = @"Search accounts...";
    self.nexaSearchField.textColor = UIColor.whiteColor;
    self.nexaSearchField.tintColor = [UIColor colorWithRed:190.0/255.0 green:145.0/255.0 blue:255.0/255.0 alpha:1.0];
    self.nexaSearchField.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.nexaSearchField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.nexaSearchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.nexaSearchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.nexaSearchField.backgroundColor = [UIColor colorWithRed:19.0/255.0 green:17.0/255.0 blue:38.0/255.0 alpha:1.0];
    self.nexaSearchField.layer.cornerRadius = 12;
    self.nexaSearchField.layer.borderWidth = 1;
    self.nexaSearchField.layer.borderColor = [UIColor colorWithRed:65.0/255.0 green:51.0/255.0 blue:102.0/255.0 alpha:1.0].CGColor;
    UIView *searchInset = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 42, 48)];
    UIImageView *searchIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    searchIcon.tintColor = [UIColor colorWithRed:174.0/255.0 green:137.0/255.0 blue:235.0/255.0 alpha:1.0];
    searchIcon.frame = CGRectMake(14, 15, 18, 18);
    [searchInset addSubview:searchIcon];
    self.nexaSearchField.leftView = searchInset;
    self.nexaSearchField.leftViewMode = UITextFieldViewModeAlways;
    [self.nexaSearchField addTarget:self action:@selector(filterAccounts:) forControlEvents:UIControlEventEditingChanged];
    [header addSubview:self.nexaSearchField];
    self.tableView.tableHeaderView = header;
}

- (void)filterAccounts:(UITextField *)sender {
    NSString *query = sender.text.lowercaseString ?: @"";
    if (!query.length) {
        self.visibleAccountList = self.accountList.copy;
    } else {
        NSPredicate *predicate = [NSPredicate predicateWithBlock:^BOOL(NSDictionary *account, NSDictionary *bindings) {
            NSString *username = [account[@"username"] isKindOfClass:NSString.class] ? account[@"username"] : @"";
            NSString *gamertag = [account[@"xboxGamertag"] isKindOfClass:NSString.class] ? account[@"xboxGamertag"] : @"";
            return [username.lowercaseString containsString:query] || [gamertag.lowercaseString containsString:query];
        }];
        self.visibleAccountList = [self.accountList filteredArrayUsingPredicate:predicate];
    }
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return self.visibleAccountList.count + 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];

    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
    }

    if (indexPath.row == self.visibleAccountList.count) {
        cell.imageView.image = [UIImage systemImageNamed:@"plus.circle.fill"];
        cell.imageView.tintColor = [UIColor colorWithRed:191.0/255.0 green:145.0/255.0 blue:255.0/255.0 alpha:1.0];
        cell.textLabel.text = localize(@"login.option.add", nil);
        cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
        cell.detailTextLabel.text = @"Microsoft or local account";
        cell.textLabel.textColor = UIColor.labelColor;
        cell.backgroundColor = UIColor.clearColor;
        cell.contentView.backgroundColor = UIColor.clearColor;
        UIView *addCard = [[UIView alloc] initWithFrame:CGRectInset(cell.bounds, 14, 5)];
        addCard.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        addCard.backgroundColor = [UIColor colorWithRed:23.0/255.0 green:19.0/255.0 blue:43.0/255.0 alpha:1.0];
        addCard.layer.cornerRadius = 14;
        addCard.layer.borderWidth = 1;
        addCard.layer.borderColor = [UIColor colorWithRed:102.0/255.0 green:73.0/255.0 blue:151.0/255.0 alpha:1.0].CGColor;
        cell.backgroundView = addCard;
        cell.textLabel.textColor = UIColor.whiteColor;
        cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    NSDictionary *selected = self.visibleAccountList[indexPath.row];
    // By default, display the saved username
    cell.textLabel.text = selected[@"username"];
    if ([selected[@"username"] hasPrefix:@"Demo."]) {
        // Remove the prefix "Demo."
        cell.textLabel.text = [selected[@"username"] substringFromIndex:5];
        cell.detailTextLabel.text = localize(@"login.option.demo", nil);
    } else if ([selected[@"accountType"] isEqualToString:@"local"] || [selected[@"xboxGamertag"] == nil]) {
        NSString *gamertag = [selected[@"xboxGamertag"] isKindOfClass:NSString.class] ? selected[@"xboxGamertag"] : nil;
        cell.detailTextLabel.text = gamertag.length ? [NSString stringWithFormat:@"Local account · %@", gamertag] : localize(@"login.option.local", nil);
    } else {
        cell.detailTextLabel.text = selected[@"xboxGamertag"];
    }

    cell.backgroundColor = UIColor.clearColor;
    cell.contentView.backgroundColor = UIColor.clearColor;
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.70 alpha:1.0];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    UIView *accountCard = [[UIView alloc] initWithFrame:CGRectInset(cell.bounds, 14, 5)];
    accountCard.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    accountCard.backgroundColor = [UIColor colorWithRed:17.0/255.0 green:16.0/255.0 blue:34.0/255.0 alpha:1.0];
    accountCard.layer.cornerRadius = 14;
    accountCard.layer.borderWidth = 1;
    accountCard.layer.borderColor = [UIColor colorWithRed:49.0/255.0 green:42.0/255.0 blue:73.0/255.0 alpha:1.0].CGColor;
    cell.backgroundView = accountCard;
    cell.tintColor = [UIColor colorWithRed:191.0/255.0 green:145.0/255.0 blue:255.0/255.0 alpha:1.0];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.imageView.contentMode = UIViewContentModeCenter;
    [cell.imageView setImageWithURL:[NSURL URLWithString:[selected[@"profilePicURL"] stringByReplacingOccurrencesOfString:@"\\/" withString:@"/"]] placeholderImage:[UIImage imageNamed:@"DefaultAccount"]];

    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];

    if (indexPath.row == self.visibleAccountList.count) {
        [self actionAddAccount:cell];
        return;
    }

    self.modalInPresentation = YES;
    self.tableView.userInteractionEnabled = NO;
    [self addActivityIndicatorTo:cell];

    id callback = ^(id status, BOOL success) {
        dispatch_async(dispatch_get_main_queue(), ^(){
            [self callbackMicrosoftAuth:status success:success forCell:cell];
        });
    };
    [[BaseAuthenticator loadSavedName:self.visibleAccountList[indexPath.row][@"username"]] refreshTokenWithCallback:callback];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        // TODO: invalidate token

        NSString *str = self.visibleAccountList[indexPath.row][@"username"];
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *path = [NSString stringWithFormat:@"%s/accounts/%@.json", getenv("AME_HOME"), str];
        if (self.whenDelete != nil) {
            self.whenDelete(str);
        }
        NSString *xuid = self.visibleAccountList[indexPath.row][@"xuid"];
        if (xuid) {
            [MicrosoftAuthenticator clearTokenDataOfProfile:xuid];
        }
        [fm removeItemAtPath:path error:nil];
        NSIndexSet *matchingIndexes = [self.accountList indexesOfObjectsPassingTest:^BOOL(NSDictionary *account, NSUInteger idx, BOOL *stop) {
            return [account[@"username"] isEqualToString:str];
        }];
        [self.accountList removeObjectsAtIndexes:matchingIndexes];
        [self filterAccounts:self.nexaSearchField];
        [tableView reloadData];
    }
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.row == self.visibleAccountList.count) {
        return UITableViewCellEditingStyleNone;
    } else {
        return UITableViewCellEditingStyleDelete;
    }
}

- (NSDictionary *)parseQueryItems:(NSString *)url {
    NSMutableDictionary *result = [NSMutableDictionary new];
    NSArray<NSURLQueryItem *> *queryItems = [NSURLComponents componentsWithString:url].queryItems;
    for (NSURLQueryItem *item in queryItems) {
        result[item.name] = item.value;
    }
    return result;
}

- (void)actionAddAccount:(UITableViewCell *)sender {
    NEXAAccountAddController *picker = [NEXAAccountAddController new];
    __weak typeof(self) weakSelf = self;
    picker.microsoftHandler = ^{ [weakSelf actionLoginMicrosoft:sender]; };
    picker.localHandler = ^{ [weakSelf actionLoginLocal:sender]; };
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:picker];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    navigation.preferredContentSize = CGSizeMake(480, 360);
    navigation.navigationBar.tintColor = [UIColor colorWithRed:190.0/255.0 green:145.0/255.0 blue:255.0/255.0 alpha:1.0];
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)actionLoginLocal:(UIView *)sender {
    if (getPrefBool(@"warnings.local_warn")) {
        setPrefBool(@"warnings.local_warn", NO);
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:localize(@"login.warn.title.localmode", nil) message:localize(@"login.warn.message.localmode", nil) preferredStyle:UIAlertControllerStyleActionSheet];
        alert.popoverPresentationController.sourceView = sender;
        alert.popoverPresentationController.sourceRect = sender.bounds;
        UIAlertAction *ok = [UIAlertAction actionWithTitle:localize(@"OK", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {[self actionLoginLocal:sender];}];
        [alert addAction:ok];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    UIAlertController *controller = [UIAlertController alertControllerWithTitle:@"Create local account" message:@"Enter the Minecraft username and the gamertag shown in the account list." preferredStyle:UIAlertControllerStyleAlert];
    [controller addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"Minecraft username (3–16 characters)";
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        textField.borderStyle = UITextBorderStyleRoundedRect;
        textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [controller addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"Xbox gamertag";
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        textField.borderStyle = UITextBorderStyleRoundedRect;
        textField.text = controller.textFields.firstObject.text;
    }];
    [controller addAction:[UIAlertAction actionWithTitle:@"Create" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *username = [controller.textFields[0].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *gamertag = [controller.textFields[1].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSRegularExpression *usernamePattern = [NSRegularExpression regularExpressionWithPattern:@"^[A-Za-z0-9_]{3,16}$" options:0 error:nil];
        if ([usernamePattern numberOfMatchesInString:username options:0 range:NSMakeRange(0, username.length)] != 1 || gamertag.length == 0 || gamertag.length > 32) {
            showDialog(@"Invalid local account", @"Use a Minecraft username with 3–16 letters, numbers, or underscores, and enter a gamertag of 1–32 characters.");
            [self actionLoginLocal:sender];
            return;
        }
        LocalAuthenticator *authenticator = [[LocalAuthenticator alloc] initWithInput:username];
        authenticator.authData[@"xboxGamertag"] = gamertag;
        id callback = ^(id status, BOOL success) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (success) {
                    self.whenItemSelected();
                    [self dismissViewControllerAnimated:YES completion:nil];
                } else {
                    showDialog(@"Unable to create local account", [status isKindOfClass:NSError.class] ? [status localizedDescription] : @"The account could not be saved.");
                }
            });
        };
        [authenticator loginWithCallback:callback];
    }]];
    [controller addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:controller animated:YES completion:nil];
}

- (void)actionLoginMicrosoft:(UITableViewCell *)sender {
    NSURL *url = [NSURL URLWithString:@"https://login.live.com/oauth20_authorize.srf?client_id=00000000402b5328&response_type=code&scope=service%3A%3Auser.auth.xboxlive.com%3A%3AMBI_SSL&redirect_url=https%3A%2F%2Flogin.live.com%2Foauth20_desktop.srf"];

    self.authVC =
        [[ASWebAuthenticationSession alloc] initWithURL:url
        callbackURLScheme:@"ms-xal-00000000402b5328"
        completionHandler:^(NSURL * _Nullable callbackURL, NSError * _Nullable error)
    {
        if (callbackURL == nil) {
            if (error.code != ASWebAuthenticationSessionErrorCodeCanceledLogin) {
                showDialog(localize(@"Error", nil), error.localizedDescription);
            }
            return;
        }
        // NSLog(@"URL returned = %@", [callbackURL absoluteString]);

        NSDictionary *queryItems = [self parseQueryItems:callbackURL.absoluteString];
        if (queryItems[@"code"]) {
            dispatch_async(dispatch_get_main_queue(), ^(){
                self.modalInPresentation = YES;
                self.tableView.userInteractionEnabled = NO;
                [self addActivityIndicatorTo:sender];
            });
            id callback = ^(id status, BOOL success) {
                if ([status isKindOfClass:NSString.class] && [status isEqualToString:@"DEMO"] && success) {
                    showDialog(localize(@"login.warn.title.demomode", nil), localize(@"login.warn.message.demomode", nil));
                }
                dispatch_async(dispatch_get_main_queue(), ^(){
                    [self callbackMicrosoftAuth:status success:success forCell:sender];
                });
            };
            [[[MicrosoftAuthenticator alloc] initWithInput:queryItems[@"code"]] loginWithCallback:callback];
        } else {
            if ([queryItems[@"error"] hasPrefix:@"access_denied"]) {
                // Ignore access denial responses
                return;
            }
            showDialog(localize(@"Error", nil), queryItems[@"error_description"]);
        }
    }];

    self.authVC.prefersEphemeralWebBrowserSession = YES;
    self.authVC.presentationContextProvider = self;

    if ([self.authVC start] == NO) {
        showDialog(localize(@"Error", nil), @"Unable to open Safari");
    }
}

- (void)addActivityIndicatorTo:(UITableViewCell *)cell {
    UIActivityIndicatorViewStyle indicatorStyle = UIActivityIndicatorViewStyleMedium;
    UIActivityIndicatorView *indicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:indicatorStyle];
    cell.accessoryView = indicator;
    [indicator sizeToFit];
    [indicator startAnimating];
}

- (void)removeActivityIndicatorFrom:(UITableViewCell *)cell {
    UIActivityIndicatorView *indicator = (id)cell.accessoryView;
    [indicator stopAnimating];
    cell.accessoryView = nil;
}

- (void)callbackMicrosoftAuth:(id)status success:(BOOL)success forCell:(UITableViewCell *)cell {
    if (status != nil) {
        if (success) {
            cell.detailTextLabel.text = status;
        } else {
            self.modalInPresentation = NO;
            self.tableView.userInteractionEnabled = YES;
            [self removeActivityIndicatorFrom:cell];
            cell.detailTextLabel.text = [status localizedDescription];
            NSData *errorData = ((NSError *)status).userInfo[AFNetworkingOperationFailingURLResponseDataErrorKey];
            NSString *errorStr = [[NSString alloc] initWithData:errorData encoding:NSUTF8StringEncoding];
            NSLog(@"[MSA] Error: %@", errorStr);
            showDialog(localize(@"Error", nil), errorStr);
        }
    } else if (success) {
        self.whenItemSelected();
        [self removeActivityIndicatorFrom:cell];
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

#pragma mark - UIPopoverPresentationControllerDelegate
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller traitCollection:(UITraitCollection *)traitCollection {
    return UIModalPresentationNone;
}

#pragma mark - ASWebAuthenticationPresentationContextProviding
- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session {
    return UIApplication.sharedApplication.windows.firstObject;
}

@end
