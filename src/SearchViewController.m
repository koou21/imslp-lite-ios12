#import "SearchViewController.h"
#import "IMSLPAPIClient.h"
#import "LibraryStore.h"
#import "Theme.h"
#import "Localization.h"
#import "ComposerWorksViewController.h"
#import "WorkDetailViewController.h"

@interface SearchViewController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UISegmentedControl *modeSegment;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) NSArray<NSString *> *popularComposers;
@property (nonatomic, strong) NSArray<IMSLPWorkSummary *> *workResults;
@property (nonatomic, strong) NSArray<NSString *> *composerResults;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *activeTask;
@property (nonatomic, strong, nullable) NSTimer *debounceTimer;
@end

@implementation SearchViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"IMSLP Lite";

    self.popularComposers = @[
        @"Bach, Johann Sebastian",
        @"Beethoven, Ludwig van",
        @"Chopin, Frédéric",
        @"Mozart, Wolfgang Amadeus",
        @"Debussy, Claude",
        @"Liszt, Franz",
        @"Rachmaninoff, Sergei",
        @"Tchaikovsky, Pyotr",
        @"Schubert, Franz",
        @"Schumann, Robert",
        @"Brahms, Johannes",
        @"Vivaldi, Antonio",
        @"Haydn, Joseph",
        @"Handel, George Frideric",
        @"Ravel, Maurice",
        @"Paganini, Niccolò",
        @"Mendelssohn, Felix",
        @"Satie, Erik",
        @"Prokofiev, Sergey",
        @"Shostakovich, Dmitry",
        @"Dvořák, Antonín",
        @"Grieg, Edvard",
        @"Scarlatti, Domenico",
        @"Villa-Lobos, Heitor",
        @"Nazareth, Ernesto",
        @"Gonzaga, Chiquinha",
    ];
    self.workResults = @[];
    self.composerResults = @[];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 94)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.tag = 801;

    self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(6, 4, self.view.bounds.size.width - 12, 46)];
    self.searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.searchBar.placeholder = IMSLPLoc(@"search_placeholder_default");
    self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchBar.delegate = self;
    [header addSubview:self.searchBar];

    self.modeSegment = [[UISegmentedControl alloc] initWithItems:@[IMSLPLoc(@"search_seg_works"), IMSLPLoc(@"search_seg_composers")]];
    self.modeSegment.frame = CGRectMake(14, 54, self.view.bounds.size.width - 28, 30);
    self.modeSegment.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.modeSegment.selectedSegmentIndex = 0;
    [self.modeSegment addTarget:self action:@selector(modeChanged) forControlEvents:UIControlEventValueChanged];
    [header addSubview:self.modeSegment];
    [self.view addSubview:header];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectMake(0, 94, self.view.bounds.size.width, self.view.bounds.size.height - 94)
                                                  style:UITableViewStyleGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.estimatedRowHeight = 56;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    [self.view addSubview:self.tableView];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.spinner.center = CGPointMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2);
    self.spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:self.spinner];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectInset(self.tableView.bounds, 24, 40)];
    self.statusLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.font = [UIFont systemFontOfSize:15];
    self.statusLabel.hidden = YES;
    [self.tableView addSubview:self.statusLabel];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTheme) name:kIMSLPThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyLanguage) name:kIMSLPLanguageDidChangeNotification object:nil];
    [self applyTheme];
    [self applyLanguage];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if ([self currentQuery].length == 0) {
        [self.tableView reloadData];
    }
}

- (void)dealloc {
    [self.debounceTimer invalidate];
    [self.activeTask cancel];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)applyTheme {
    [IMSLPTheme applyToNavigationController:self.navigationController];
    self.view.backgroundColor = [IMSLPTheme backgroundColor];
    UIView *header = [self.view viewWithTag:801];
    header.backgroundColor = [IMSLPTheme secondaryBackgroundColor];
    self.searchBar.barStyle = [IMSLPTheme barStyle];
    self.searchBar.tintColor = [IMSLPTheme accentColor];
    self.modeSegment.tintColor = [IMSLPTheme accentColor];
    self.tableView.backgroundColor = [IMSLPTheme backgroundColor];
    self.tableView.separatorColor = [IMSLPTheme separatorColor];
    self.spinner.color = [IMSLPTheme accentColor];
    self.statusLabel.textColor = [IMSLPTheme secondaryTextColor];
    [self.tableView reloadData];
}

- (NSString *)currentQuery {
    return [self.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}

- (void)applyLanguage {
    [self.modeSegment setTitle:IMSLPLoc(@"search_seg_works") forSegmentAtIndex:0];
    [self.modeSegment setTitle:IMSLPLoc(@"search_seg_composers") forSegmentAtIndex:1];
    self.searchBar.placeholder = (self.modeSegment.selectedSegmentIndex == 0)
        ? IMSLPLoc(@"search_placeholder_works")
        : IMSLPLoc(@"search_placeholder_composers");
    [self.tableView reloadData];
}

- (void)modeChanged {
    if (self.modeSegment.selectedSegmentIndex == 0) {
        self.searchBar.placeholder = IMSLPLoc(@"search_placeholder_works");
    } else {
        self.searchBar.placeholder = IMSLPLoc(@"search_placeholder_composers");
    }
    if ([self currentQuery].length >= 2) {
        [self performSearchNow];
    } else {
        self.statusLabel.hidden = YES;
        [self.tableView reloadData];
    }
}

- (void)scheduleSearch {
    [self.debounceTimer invalidate];
    NSString *q = [self currentQuery];
    if (q.length < 2) {
        [self.activeTask cancel];
        [self.spinner stopAnimating];
        self.workResults = @[];
        self.composerResults = @[];
        self.statusLabel.hidden = YES;
        [self.tableView reloadData];
        return;
    }
    self.debounceTimer = [NSTimer scheduledTimerWithTimeInterval:0.35 target:self selector:@selector(performSearchNow) userInfo:nil repeats:NO];
}

- (void)performSearchNow {
    [self.debounceTimer invalidate];
    [self.activeTask cancel];
    NSString *q = [self currentQuery];
    if (q.length < 2) return;

    [self.spinner startAnimating];
    self.statusLabel.hidden = YES;

    __weak typeof(self) weakSelf = self;
    if (self.modeSegment.selectedSegmentIndex == 0) {
        self.activeTask = [[IMSLPAPIClient sharedClient] searchWorks:q completion:^(NSArray<IMSLPWorkSummary *> *works, NSError *error) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self.spinner stopAnimating];
            if (error) {
                self.workResults = @[];
                self.statusLabel.text = error.localizedDescription ?: IMSLPLoc(@"search_error");
                self.statusLabel.hidden = NO;
            } else {
                self.workResults = works ?: @[];
                self.statusLabel.hidden = (self.workResults.count > 0);
                if (self.workResults.count == 0) {
                    self.statusLabel.text = IMSLPLoc(@"search_no_works");
                }
            }
            [self.tableView reloadData];
        }];
    } else {
        self.activeTask = [[IMSLPAPIClient sharedClient] searchComposers:q completion:^(NSArray<NSString *> *composers, NSError *error) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self.spinner stopAnimating];
            if (error) {
                self.composerResults = @[];
                self.statusLabel.text = error.localizedDescription ?: IMSLPLoc(@"search_error");
                self.statusLabel.hidden = NO;
            } else {
                self.composerResults = composers ?: @[];
                self.statusLabel.hidden = (self.composerResults.count > 0);
                if (self.composerResults.count == 0) {
                    self.statusLabel.text = IMSLPLoc(@"search_no_composers");
                }
            }
            [self.tableView reloadData];
        }];
    }
}

#pragma mark - UISearchBarDelegate

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [self scheduleSearch];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    NSString *q = [self currentQuery];
    if (q.length >= 2) {
        [[LibraryStore sharedStore] addRecentSearch:q];
        [self performSearchNow];
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (BOOL)isShowingIdleHome {
    return [self currentQuery].length < 2;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if ([self isShowingIdleHome]) {
        return ([LibraryStore sharedStore].recentSearches.count > 0) ? 2 : 1;
    }
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if ([self isShowingIdleHome]) {
        BOOL hasRecents = [LibraryStore sharedStore].recentSearches.count > 0;
        if (hasRecents && section == 0) return IMSLPLoc(@"search_header_recents");
        return IMSLPLoc(@"search_header_popular");
    }
    if (self.modeSegment.selectedSegmentIndex == 0) {
        return self.workResults.count > 0 ? [NSString stringWithFormat:IMSLPLoc(@"search_header_works_fmt"), (unsigned long)self.workResults.count] : nil;
    }
    return self.composerResults.count > 0 ? [NSString stringWithFormat:IMSLPLoc(@"search_header_composers_fmt"), (unsigned long)self.composerResults.count] : nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if ([self isShowingIdleHome]) {
        NSArray *recents = [LibraryStore sharedStore].recentSearches;
        if (recents.count > 0 && section == 0) return (NSInteger)recents.count;
        return (NSInteger)self.popularComposers.count;
    }
    if (self.modeSegment.selectedSegmentIndex == 0) {
        return (NSInteger)self.workResults.count;
    }
    return (NSInteger)self.composerResults.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"SearchCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.numberOfLines = 2;
        cell.textLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightMedium];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
    }
    cell.backgroundColor = [IMSLPTheme cardBackgroundColor];
    cell.textLabel.textColor = [IMSLPTheme primaryTextColor];
    cell.detailTextLabel.textColor = [IMSLPTheme secondaryTextColor];

    if ([self isShowingIdleHome]) {
        NSArray *recents = [LibraryStore sharedStore].recentSearches;
        if (recents.count > 0 && indexPath.section == 0) {
            cell.textLabel.text = recents[(NSUInteger)indexPath.row];
            cell.detailTextLabel.text = IMSLPLoc(@"search_recent_detail");
        } else {
            cell.textLabel.text = self.popularComposers[(NSUInteger)indexPath.row];
            cell.detailTextLabel.text = IMSLPLoc(@"search_view_all_works");
        }
        return cell;
    }

    if (self.modeSegment.selectedSegmentIndex == 0) {
        IMSLPWorkSummary *w = self.workResults[(NSUInteger)indexPath.row];
        cell.textLabel.text = w.displayTitle;
        cell.detailTextLabel.text = w.composerName;
    } else {
        cell.textLabel.text = self.composerResults[(NSUInteger)indexPath.row];
        cell.detailTextLabel.text = IMSLPLoc(@"search_composer_detail");
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.searchBar resignFirstResponder];

    if ([self isShowingIdleHome]) {
        NSArray *recents = [LibraryStore sharedStore].recentSearches;
        if (recents.count > 0 && indexPath.section == 0) {
            self.searchBar.text = recents[(NSUInteger)indexPath.row];
            [self performSearchNow];
        } else {
            NSString *comp = self.popularComposers[(NSUInteger)indexPath.row];
            ComposerWorksViewController *vc = [[ComposerWorksViewController alloc] initWithComposerName:comp];
            [self.navigationController pushViewController:vc animated:YES];
        }
        return;
    }

    [[LibraryStore sharedStore] addRecentSearch:[self currentQuery]];

    if (self.modeSegment.selectedSegmentIndex == 0) {
        IMSLPWorkSummary *w = self.workResults[(NSUInteger)indexPath.row];
        WorkDetailViewController *vc = [[WorkDetailViewController alloc] initWithWorkSummary:w];
        [self.navigationController pushViewController:vc animated:YES];
    } else {
        NSString *comp = self.composerResults[(NSUInteger)indexPath.row];
        ComposerWorksViewController *vc = [[ComposerWorksViewController alloc] initWithComposerName:comp];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

@end
