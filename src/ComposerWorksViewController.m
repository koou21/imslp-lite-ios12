#import "ComposerWorksViewController.h"
#import "IMSLPAPIClient.h"
#import "Theme.h"
#import "Localization.h"
#import "WorkDetailViewController.h"

@interface ComposerWorksViewController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, copy) NSString *composerName;
@property (nonatomic, strong) NSMutableArray<IMSLPWorkSummary *> *allWorks;
@property (nonatomic, strong) NSArray<IMSLPWorkSummary *> *filteredWorks;
@property (nonatomic, copy, nullable) NSString *nextContinue;
@property (nonatomic, assign) BOOL isLoading;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *loadTask;
@end

@implementation ComposerWorksViewController

- (instancetype)initWithComposerName:(NSString *)composerName {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _composerName = [composerName copy];
        _allWorks = [NSMutableArray array];
        _filteredWorks = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.composerName;

    self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 48)];
    self.searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.searchBar.placeholder = [NSString stringWithFormat:IMSLPLoc(@"composer_filter_fmt"), self.composerName];
    self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchBar.delegate = self;
    [self.view addSubview:self.searchBar];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectMake(0, 48, self.view.bounds.size.width, self.view.bounds.size.height - 48)
                                                  style:UITableViewStylePlain];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.tableFooterView = [UIView new];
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
    [self applyTheme];
    [self fetchNextPage];
}

- (void)applyLanguage {
    self.searchBar.placeholder = [NSString stringWithFormat:IMSLPLoc(@"composer_filter_fmt"), self.composerName];
    [self applyFilter];
}

- (void)dealloc {
    [self.loadTask cancel];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)applyTheme {
    self.view.backgroundColor = [IMSLPTheme backgroundColor];
    self.searchBar.backgroundColor = [IMSLPTheme secondaryBackgroundColor];
    self.searchBar.barStyle = [IMSLPTheme barStyle];
    self.searchBar.tintColor = [IMSLPTheme accentColor];
    self.tableView.backgroundColor = [IMSLPTheme backgroundColor];
    self.tableView.separatorColor = [IMSLPTheme separatorColor];
    self.spinner.color = [IMSLPTheme accentColor];
    self.emptyLabel.textColor = [IMSLPTheme secondaryTextColor];
    [self.tableView reloadData];
}

- (void)fetchNextPage {
    if (self.isLoading) return;
    self.isLoading = YES;
    if (self.allWorks.count == 0) {
        [self.spinner startAnimating];
    }
    self.emptyLabel.hidden = YES;

    __weak typeof(self) weakSelf = self;
    self.loadTask = [[IMSLPAPIClient sharedClient] fetchWorksForComposer:self.composerName
                                                           continueToken:self.nextContinue
                                                              completion:^(NSArray<IMSLPWorkSummary *> *works, NSString *nextCont, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.isLoading = NO;
        [self.spinner stopAnimating];
        if (error) {
            if (self.allWorks.count == 0) {
                self.emptyLabel.text = error.localizedDescription ?: IMSLPLoc(@"composer_load_error");
                self.emptyLabel.hidden = NO;
            }
            return;
        }
        [self.allWorks addObjectsFromArray:works ?: @[]];
        self.nextContinue = nextCont;
        [self applyFilter];
    }];
}

- (void)applyFilter {
    NSString *q = [self.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    if (q.length == 0) {
        self.filteredWorks = [self.allWorks copy];
    } else {
        NSMutableArray *res = [NSMutableArray array];
        for (IMSLPWorkSummary *w in self.allWorks) {
            if ([w.displayTitle.lowercaseString containsString:q]) {
                [res addObject:w];
            }
        }
        self.filteredWorks = res;
    }
    self.emptyLabel.hidden = (self.filteredWorks.count > 0);
    if (self.filteredWorks.count == 0) {
        self.emptyLabel.text = (self.allWorks.count == 0)
            ? IMSLPLoc(@"composer_empty_none")
            : IMSLPLoc(@"composer_empty_filter");
    }
    [self.tableView reloadData];
}

#pragma mark - UISearchBarDelegate

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [self applyFilter];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.filteredWorks.count + (self.nextContinue.length > 0 ? 1 : 0);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row >= (NSInteger)self.filteredWorks.count) {
        static NSString *moreID = @"LoadMoreCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:moreID];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:moreID];
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
            cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        }
        cell.backgroundColor = [IMSLPTheme secondaryBackgroundColor];
        cell.textLabel.textColor = [IMSLPTheme accentColor];
        cell.textLabel.text = self.isLoading ? IMSLPLoc(@"composer_loading_more") : IMSLPLoc(@"composer_load_more");
        return cell;
    }

    static NSString *cid = @"WorkCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.numberOfLines = 2;
        cell.textLabel.font = [UIFont systemFontOfSize:15];
    }
    IMSLPWorkSummary *w = self.filteredWorks[(NSUInteger)indexPath.row];
    cell.backgroundColor = [IMSLPTheme cardBackgroundColor];
    cell.textLabel.textColor = [IMSLPTheme primaryTextColor];
    cell.textLabel.text = w.displayTitle;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.searchBar resignFirstResponder];

    if (indexPath.row >= (NSInteger)self.filteredWorks.count) {
        [self fetchNextPage];
        [self.tableView reloadData];
        return;
    }

    IMSLPWorkSummary *w = self.filteredWorks[(NSUInteger)indexPath.row];
    WorkDetailViewController *vc = [[WorkDetailViewController alloc] initWithWorkSummary:w];
    [self.navigationController pushViewController:vc animated:YES];
}

@end
