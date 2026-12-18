#import "WorkDetailViewController.h"
#import "IMSLPAPIClient.h"
#import "LibraryStore.h"
#import "Theme.h"
#import "Localization.h"
#import "ScoreDownloadViewController.h"
#import "ScoreReaderViewController.h"

@interface WorkDetailViewController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, strong) IMSLPWorkSummary *summary;
@property (nonatomic, strong, nullable) IMSLPWorkDetail *detail;
@property (nonatomic, strong) NSArray<IMSLPScoreSection *> *filteredSections;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UISegmentedControl *filterSegment;
@property (nonatomic, strong) UISearchBar *filterBar;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *loadTask;
@end

@implementation WorkDetailViewController

- (instancetype)initWithWorkSummary:(IMSLPWorkSummary *)summary {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _summary = summary;
        _filteredSections = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.summary.displayTitle;

    // Top filter container (segmented control + quick edition filter)
    UIView *controls = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 94)];
    controls.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    controls.tag = 901;

    self.filterSegment = [[UISegmentedControl alloc] initWithItems:@[IMSLPLoc(@"work_seg_all"), IMSLPLoc(@"work_seg_originals"), IMSLPLoc(@"work_seg_arrangements")]];
    self.filterSegment.frame = CGRectMake(14, 8, self.view.bounds.size.width - 28, 30);
    self.filterSegment.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.filterSegment.selectedSegmentIndex = 0;
    [self.filterSegment addTarget:self action:@selector(applyFilters) forControlEvents:UIControlEventValueChanged];
    [controls addSubview:self.filterSegment];

    self.filterBar = [[UISearchBar alloc] initWithFrame:CGRectMake(6, 44, self.view.bounds.size.width - 12, 44)];
    self.filterBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.filterBar.placeholder = IMSLPLoc(@"work_filter_placeholder");
    self.filterBar.searchBarStyle = UISearchBarStyleMinimal;
    self.filterBar.delegate = self;
    [controls addSubview:self.filterBar];
    [self.view addSubview:controls];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectMake(0, 94, self.view.bounds.size.width, self.view.bounds.size.height - 94)
                                                  style:UITableViewStyleGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.estimatedRowHeight = 76;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    [self.view addSubview:self.tableView];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.spinner.center = CGPointMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2);
    self.spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:self.spinner];

    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectInset(self.tableView.bounds, 24, 40)];
    self.emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.font = [UIFont systemFontOfSize:15];
    self.emptyLabel.hidden = YES;
    [self.tableView addSubview:self.emptyLabel];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTheme) name:kIMSLPThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyLanguage) name:kIMSLPLanguageDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(libraryDidChange) name:kIMSLPLibraryDidChangeNotification object:nil];

    [self applyTheme];
    [self loadWork];
}

- (void)dealloc {
    [self.loadTask cancel];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)applyTheme {
    self.view.backgroundColor = [IMSLPTheme backgroundColor];
    UIView *controls = [self.view viewWithTag:901];
    controls.backgroundColor = [IMSLPTheme secondaryBackgroundColor];
    self.filterSegment.tintColor = [IMSLPTheme accentColor];
    self.filterBar.barStyle = [IMSLPTheme barStyle];
    self.filterBar.tintColor = [IMSLPTheme accentColor];
    self.tableView.backgroundColor = [IMSLPTheme backgroundColor];
    self.tableView.separatorColor = [IMSLPTheme separatorColor];
    self.spinner.color = [IMSLPTheme accentColor];
    self.emptyLabel.textColor = [IMSLPTheme secondaryTextColor];
    [self updateHeaderCard];
    [self.tableView reloadData];
}

- (void)applyLanguage {
    [self.filterSegment setTitle:IMSLPLoc(@"work_seg_all") forSegmentAtIndex:0];
    [self.filterSegment setTitle:IMSLPLoc(@"work_seg_originals") forSegmentAtIndex:1];
    [self.filterSegment setTitle:IMSLPLoc(@"work_seg_arrangements") forSegmentAtIndex:2];
    self.filterBar.placeholder = IMSLPLoc(@"work_filter_placeholder");
    [self updateHeaderCard];
    [self applyFilters];
}

- (void)libraryDidChange {
    [self.tableView reloadData];
}

- (void)loadWork {
    [self.loadTask cancel];
    [self.spinner startAnimating];
    self.emptyLabel.hidden = YES;

    __weak typeof(self) weakSelf = self;
    self.loadTask = [[IMSLPAPIClient sharedClient] fetchWorkDetail:self.summary.wikiTitle completion:^(IMSLPWorkDetail *detail, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self.spinner stopAnimating];
        if (error || !detail) {
            self.emptyLabel.text = error.localizedDescription ?: IMSLPLoc(@"work_load_error");
            self.emptyLabel.hidden = NO;
            return;
        }
        self.detail = detail;
        self.title = detail.displayTitle;
        [self updateHeaderCard];
        [self applyFilters];
    }];
}

- (void)updateHeaderCard {
    if (!self.detail) {
        self.tableView.tableHeaderView = nil;
        return;
    }
    NSMutableArray<NSString *> *metaLines = [NSMutableArray array];
    if (self.detail.composerName.length > 0) [metaLines addObject:[NSString stringWithFormat:IMSLPLoc(@"work_meta_composer_fmt"), self.detail.composerName]];
    if (self.detail.keySignature.length > 0) [metaLines addObject:[NSString stringWithFormat:IMSLPLoc(@"work_meta_key_fmt"), self.detail.keySignature]];
    if (self.detail.compositionYear.length > 0) [metaLines addObject:[NSString stringWithFormat:IMSLPLoc(@"work_meta_year_fmt"), self.detail.compositionYear]];
    if (self.detail.instrumentation.length > 0) [metaLines addObject:[NSString stringWithFormat:IMSLPLoc(@"work_meta_instr_fmt"), self.detail.instrumentation]];
    if (metaLines.count == 0) {
        self.tableView.tableHeaderView = nil;
        return;
    }

    NSString *infoText = [metaLines componentsJoinedByString:@"\n"];
    CGFloat width = self.tableView.bounds.size.width > 0 ? self.tableView.bounds.size.width : 320;
    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 10)];
    wrap.backgroundColor = [UIColor clearColor];

    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, width - 32, 10)];
    lbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    lbl.numberOfLines = 0;
    lbl.font = [UIFont systemFontOfSize:13.5];
    lbl.textColor = [IMSLPTheme secondaryTextColor];
    lbl.text = infoText;
    [lbl sizeToFit];

    CGRect f = lbl.frame;
    f.size.width = width - 32;
    lbl.frame = f;
    wrap.frame = CGRectMake(0, 0, width, CGRectGetMaxY(f) + 12);
    [wrap addSubview:lbl];
    self.tableView.tableHeaderView = wrap;
}

- (void)applyFilters {
    if (!self.detail) return;
    NSInteger seg = self.filterSegment.selectedSegmentIndex;
    NSString *q = [self.filterBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;

    NSMutableArray<IMSLPScoreSection *> *out = [NSMutableArray array];
    NSInteger totalCount = 0;

    for (IMSLPScoreSection *sec in self.detail.sections) {
        if (seg == 1 && sec.isArrangement) continue;
        if (seg == 2 && !sec.isArrangement) continue;

        NSMutableArray<IMSLPScoreFile *> *matched = [NSMutableArray array];
        for (IMSLPScoreFile *sf in sec.files) {
            if (q.length > 0) {
                NSString *hay = [NSString stringWithFormat:@"%@ %@ %@ %@ %@",
                                 sf.fileDescription, sf.publisherInfo, sf.editor, sf.sectionName, sf.fileName].lowercaseString;
                if (![hay containsString:q]) continue;
            }
            [matched addObject:sf];
        }
        if (matched.count > 0) {
            IMSLPScoreSection *copySec = [IMSLPScoreSection new];
            copySec.title = sec.title;
            copySec.isArrangement = sec.isArrangement;
            copySec.files = matched;
            [out addObject:copySec];
            totalCount += matched.count;
        }
    }

    self.filteredSections = out;
    self.emptyLabel.hidden = (totalCount > 0);
    if (totalCount == 0) {
        self.emptyLabel.text = (self.detail.sections.count == 0)
            ? IMSLPLoc(@"work_empty_none")
            : IMSLPLoc(@"work_empty_filter");
    }
    [self.tableView reloadData];
}

#pragma mark - UISearchBarDelegate

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [self applyFilters];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)self.filteredSections.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.filteredSections[(NSUInteger)section].title;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.filteredSections[(NSUInteger)section].files.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"ScoreCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.textLabel.numberOfLines = 2;
        cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        cell.detailTextLabel.numberOfLines = 3;
        cell.detailTextLabel.font = [UIFont systemFontOfSize:12.5];

        UILabel *badge = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 62, 24)];
        badge.textAlignment = NSTextAlignmentCenter;
        badge.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
        badge.layer.cornerRadius = 6;
        badge.layer.masksToBounds = YES;
        badge.textColor = [UIColor whiteColor];
        cell.accessoryView = badge;
    }

    IMSLPScoreFile *sf = self.filteredSections[(NSUInteger)indexPath.section].files[(NSUInteger)indexPath.row];
    IMSLPLibraryEntry *saved = [[LibraryStore sharedStore] entryForOriginalFileName:sf.fileName];

    cell.backgroundColor = [IMSLPTheme cardBackgroundColor];
    cell.textLabel.textColor = [IMSLPTheme primaryTextColor];
    cell.detailTextLabel.textColor = [IMSLPTheme secondaryTextColor];
    cell.textLabel.text = sf.fileDescription;

    NSMutableArray<NSString *> *sub = [NSMutableArray array];
    if (sf.publisherInfo.length > 0) [sub addObject:sf.publisherInfo];
    if (sf.editor.length > 0) [sub addObject:[NSString stringWithFormat:IMSLPLoc(@"work_editor_fmt"), sf.editor]];
    if (sf.miscNotes.length > 0 && sub.count < 2) [sub addObject:sf.miscNotes];
    if (sub.count == 0) [sub addObject:sf.fileName];
    cell.detailTextLabel.text = [sub componentsJoinedByString:@" · "];

    UILabel *badge = (UILabel *)cell.accessoryView;
    if (saved) {
        badge.text = IMSLPLoc(@"work_badge_saved");
        badge.backgroundColor = [IMSLPTheme greenBadgeColor];
    } else if (sf.isPDF) {
        badge.text = IMSLPLoc(@"work_badge_download");
        badge.backgroundColor = [IMSLPTheme accentColor];
    } else {
        badge.text = sf.fileExtension.uppercaseString.length > 0 ? sf.fileExtension.uppercaseString : IMSLPLoc(@"work_badge_file");
        badge.backgroundColor = [UIColor grayColor];
    }

    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.filterBar resignFirstResponder];

    IMSLPScoreFile *sf = self.filteredSections[(NSUInteger)indexPath.section].files[(NSUInteger)indexPath.row];
    IMSLPLibraryEntry *saved = [[LibraryStore sharedStore] entryForOriginalFileName:sf.fileName];
    if (saved) {
        ScoreReaderViewController *reader = [[ScoreReaderViewController alloc] initWithLibraryEntry:saved];
        [self.navigationController pushViewController:reader animated:YES];
        return;
    }

    if (!sf.isPDF) {
        UIAlertController *al = [UIAlertController alertControllerWithTitle:IMSLPLoc(@"work_nonpdf_title")
                                                                    message:[NSString stringWithFormat:IMSLPLoc(@"work_nonpdf_msg_fmt"), sf.fileExtension]
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [al addAction:[UIAlertAction actionWithTitle:IMSLPLoc(@"common_ok") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:al animated:YES completion:nil];
        return;
    }

    ScoreDownloadViewController *dl = [[ScoreDownloadViewController alloc] initWithScoreFile:sf workDetail:self.detail];
    __weak typeof(self) weakSelf = self;
    dl.onDownloadComplete = ^(IMSLPLibraryEntry *entry) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self.tableView reloadData];
        ScoreReaderViewController *reader = [[ScoreReaderViewController alloc] initWithLibraryEntry:entry];
        [self.navigationController pushViewController:reader animated:YES];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:dl];
    [IMSLPTheme applyToNavigationController:nav];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:nav animated:YES completion:nil];
}

@end
