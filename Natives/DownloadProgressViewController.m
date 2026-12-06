#import <dlfcn.h>
#import <objc/runtime.h>
#import "DownloadProgressViewController.h"
#import "WFWorkflowProgressView.h"

static void *CellProgressObserverContext = &CellProgressObserverContext;
static void *TotalProgressObserverContext = &TotalProgressObserverContext;

@interface NEXADownloadFileCell : UITableViewCell
@property(nonatomic) UILabel *fileNameLabel;
@property(nonatomic) UILabel *detailLabel;
@property(nonatomic) UIProgressView *fileProgressView;
@end

@implementation NEXADownloadFileCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;
        UIView *card = [UIView new];
        card.translatesAutoresizingMaskIntoConstraints = NO;
        card.backgroundColor = [UIColor colorWithRed:17.0/255.0 green:16.0/255.0 blue:34.0/255.0 alpha:1.0];
        card.layer.cornerRadius = 13;
        card.layer.borderWidth = 1;
        card.layer.borderColor = [UIColor colorWithRed:49.0/255.0 green:42.0/255.0 blue:73.0/255.0 alpha:1.0].CGColor;
        [self.contentView addSubview:card];
        self.fileNameLabel = [UILabel new];
        self.fileNameLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.fileNameLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        self.fileNameLabel.textColor = UIColor.whiteColor;
        self.fileNameLabel.numberOfLines = 1;
        self.detailLabel = [UILabel new];
        self.detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.detailLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
        self.detailLabel.textColor = [UIColor colorWithWhite:0.68 alpha:1.0];
        self.fileProgressView = [UIProgressView new];
        self.fileProgressView.translatesAutoresizingMaskIntoConstraints = NO;
        self.fileProgressView.trackTintColor = [UIColor colorWithRed:43.0/255.0 green:37.0/255.0 blue:61.0/255.0 alpha:1.0];
        self.fileProgressView.progressTintColor = [UIColor colorWithRed:174.0/255.0 green:119.0/255.0 blue:255.0/255.0 alpha:1.0];
        [card addSubview:self.fileNameLabel];
        [card addSubview:self.detailLabel];
        [card addSubview:self.fileProgressView];
        [NSLayoutConstraint activateConstraints:@[
            [card.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:14],
            [card.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-14],
            [card.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:4],
            [card.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-4],
            [self.fileNameLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
            [self.fileNameLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
            [self.fileNameLabel.topAnchor constraintEqualToAnchor:card.topAnchor constant:11],
            [self.detailLabel.leadingAnchor constraintEqualToAnchor:self.fileNameLabel.leadingAnchor],
            [self.detailLabel.trailingAnchor constraintEqualToAnchor:self.fileNameLabel.trailingAnchor],
            [self.detailLabel.topAnchor constraintEqualToAnchor:self.fileNameLabel.bottomAnchor constant:4],
            [self.fileProgressView.leadingAnchor constraintEqualToAnchor:self.fileNameLabel.leadingAnchor],
            [self.fileProgressView.trailingAnchor constraintEqualToAnchor:self.fileNameLabel.trailingAnchor],
            [self.fileProgressView.topAnchor constraintEqualToAnchor:self.detailLabel.bottomAnchor constant:8],
            [self.fileProgressView.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12]
        ]];
    }
    return self;
}
@end

@interface DownloadProgressViewController ()
@property NSInteger fileListCount;
@property(nonatomic) UIProgressView *overallProgressView;
@property(nonatomic) UILabel *overallDetailLabel;
@end

@implementation DownloadProgressViewController

- (instancetype)initWithTask:(MinecraftResourceDownloadTask *)task {
    self = [super init];
    self.task = task;
    return self;
}

- (void)loadView {
    [super loadView];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(actionClose)];
    self.tableView.allowsSelection = NO;
    self.view.backgroundColor = [UIColor colorWithRed:7.0/255.0 green:8.0/255.0 blue:19.0/255.0 alpha:1.0];
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.rowHeight = 88;
    self.tableView.contentInset = UIEdgeInsetsMake(8, 0, 24, 0);
    self.navigationController.navigationBar.tintColor = [UIColor colorWithRed:194.0/255.0 green:151.0/255.0 blue:255.0/255.0 alpha:1.0];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 132)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UILabel *heading = [[UILabel alloc] initWithFrame:CGRectMake(18, 12, CGRectGetWidth(header.bounds) - 36, 25)];
    heading.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    heading.text = @"Downloading Minecraft";
    heading.font = [UIFont systemFontOfSize:19 weight:UIFontWeightBold];
    heading.textColor = UIColor.whiteColor;
    [header addSubview:heading];
    self.overallDetailLabel = [[UILabel alloc] initWithFrame:CGRectMake(18, 43, CGRectGetWidth(header.bounds) - 36, 18)];
    self.overallDetailLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.overallDetailLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.overallDetailLabel.textColor = [UIColor colorWithWhite:0.70 alpha:1.0];
    [header addSubview:self.overallDetailLabel];
    self.overallProgressView = [[UIProgressView alloc] initWithFrame:CGRectMake(18, 76, CGRectGetWidth(header.bounds) - 36, 5)];
    self.overallProgressView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.overallProgressView.trackTintColor = [UIColor colorWithRed:43.0/255.0 green:37.0/255.0 blue:61.0/255.0 alpha:1.0];
    self.overallProgressView.progressTintColor = [UIColor colorWithRed:174.0/255.0 green:119.0/255.0 blue:255.0/255.0 alpha:1.0];
    [header addSubview:self.overallProgressView];
    UILabel *filesHeading = [[UILabel alloc] initWithFrame:CGRectMake(18, 94, CGRectGetWidth(header.bounds) - 36, 24)];
    filesHeading.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    filesHeading.text = @"FILES";
    filesHeading.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
    filesHeading.textColor = [UIColor colorWithWhite:0.58 alpha:1.0];
    [header addSubview:filesHeading];
    self.tableView.tableHeaderView = header;

    dlopen("/System/Library/PrivateFrameworks/WorkflowUIServices.framework/WorkflowUIServices", RTLD_GLOBAL);
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    
[self.task.textProgress addObserver:self
        forKeyPath:@"fractionCompleted"
        options:NSKeyValueObservingOptionInitial
        context:TotalProgressObserverContext];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    
[self.task.textProgress removeObserver:self forKeyPath:@"fractionCompleted"];
}

- (void)actionClose {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    NSProgress *progress = object;
    if (context == CellProgressObserverContext) {
        UITableViewCell *cell = objc_getAssociatedObject(progress, @"cell");
        if (!cell) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            cell.detailTextLabel.text = progress.localizedAdditionalDescription;
            WFWorkflowProgressView *progressView = (id)cell.accessoryView;
            progressView.fractionCompleted = progress.fractionCompleted;
            if (progress.finished) {
                [progressView transitionCompletedLayerToVisible:YES animated:NO haptic:NO];
            }
        });
    } else if (context == TotalProgressObserverContext) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.title = @"Download";
            self.overallProgressView.progress = progress.fractionCompleted;
            self.overallDetailLabel.text = progress.localizedAdditionalDescription ?: [NSString stringWithFormat:@"%.0f%% complete", progress.fractionCompleted * 100.0];
            if (self.fileListCount != self.task.fileList.count) {
                [self.tableView reloadData];
            }
            self.fileListCount = self.task.fileList.count;
        });
    } else {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return self.task.fileList.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    NEXADownloadFileCell *cell = (NEXADownloadFileCell *)[tableView dequeueReusableCellWithIdentifier:@"nexa.download.file"];
    if (cell == nil) cell = [[NEXADownloadFileCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"nexa.download.file"];

    // Unset the last cell displaying the progress
    NSProgress *lastProgress = objc_getAssociatedObject(cell, @"progress");
    if (lastProgress) {
        objc_setAssociatedObject(lastProgress, @"cell", nil, OBJC_ASSOCIATION_ASSIGN);
        @try {
            [lastProgress removeObserver:self forKeyPath:@"fractionCompleted"];
        } @catch(id anException) {}
    }

    NSProgress *progress = self.task.progressList[indexPath.row];
    objc_setAssociatedObject(cell, @"progress", progress, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(progress, @"cell", cell, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [progress addObserver:self
        forKeyPath:@"fractionCompleted"
        options:NSKeyValueObservingOptionInitial
        context:CellProgressObserverContext];

    cell.fileNameLabel.text = self.task.fileList[indexPath.row];
    cell.detailLabel.text = progress.localizedAdditionalDescription ?: [NSString stringWithFormat:@"%.0f%%", progress.fractionCompleted * 100.0];
    cell.fileProgressView.progress = progress.fractionCompleted;
    return cell;
}

@end
