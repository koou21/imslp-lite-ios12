#import "LibraryViewController.h"
#import "LibraryStore.h"
#import "Theme.h"
#import "Localization.h"
#import "ScoreReaderViewController.h"

@interface LibraryViewController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, strong) UISegmentedControl *filterSegment;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) NSArray<IMSLPLibraryEntry *> *filteredEntries;
@end

@implementation LibraryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = IMSLPLoc(@"lib_title");
    self.filteredEntries = @[];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 94)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.tag = 701;

    self.filterSegment = [[UISegmentedControl alloc] initWithItems:@[IMSLPLoc(@"lib_seg_all"), IMSLPLoc(@"lib_seg_fav")]];
    self.filterSegment.frame = CGRectMake(14, 8, self.view.bounds.size.width - 28, 30);
    self.filterSegment.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.filterSegment.selectedSegmentIndex = 0;
    [self.filterSegment addTarget:self action:@selector(reloadLibrary) forControlEvents:UIControlEventValueChanged];
    [header addSubview:self.filterSegment];

    self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(6, 44, self.view.bounds.size.width - 12, 44)];
    self.searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.searchBar.placeholder = IMSLPLoc(@"lib_filter_placeholder");
    self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchBar.delegate = self;
    [header addSubview:self.searchBar];
    [self.view addSubview:header];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectMake(0, 94, self.view.bounds.size.width, self.view.bounds.size.height - 94)
                                                  style:UITableViewStylePlain];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.tableFooterView = [UIView new];
    self.tableView.estimatedRowHeight = 68;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    [self.view addSubview:self.tableView];

    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectInset(self.tableView.bounds, 32, 40)];
    self.emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.font = [UIFont systemFontOfSize:15];
    [self.tableView addSubview:self.emptyLabel];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTheme) name:kIMSLPThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyLanguage) name:kIMSLPLanguageDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadLibrary) name:kIMSLPLibraryDidChangeNotification object:nil];

    [self applyTheme];
    [self reloadLibrary];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadLibrary];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)applyLanguage {
    self.title = IMSLPLoc(@"lib_title");
    [self.filterSegment setTitle:IMSLPLoc(@"lib_seg_all") forSegmentAtIndex:0];
    [self.filterSegment setTitle:IMSLPLoc(@"lib_seg_fav") forSegmentAtIndex:1];
    self.searchBar.placeholder = IMSLPLoc(@"lib_filter_placeholder");
    [self reloadLibrary];
}

- (void)applyTheme {
    [IMSLPTheme applyToNavigationController:self.navigationController];
    self.view.backgroundColor = [IMSLPTheme backgroundColor];
    UIView *header = [self.view viewWithTag:701];
    header.backgroundColor = [IMSLPTheme secondaryBackgroundColor];
    self.filterSegment.tintColor = [IMSLPTheme accentColor];
    self.searchBar.barStyle = [IMSLPTheme barStyle];
    self.searchBar.tintColor = [IMSLPTheme accentColor];
    self.tableView.backgroundColor = [IMSLPTheme backgroundColor];
    self.tableView.separatorColor = [IMSLPTheme separatorColor];
    self.emptyLabel.textColor = [IMSLPTheme secondaryTextColor];
    [self.tableView reloadData];
}

- (void)reloadLibrary {
    NSArray<IMSLPLibraryEntry *> *all = [LibraryStore sharedStore].entries;
    BOOL favOnly = (self.filterSegment.selectedSegmentIndex == 1);
    NSString *q = [self.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;

    NSMutableArray *res = [NSMutableArray array];
    for (IMSLPLibraryEntry *e in all) {
        if (favOnly && !e.isFavorite) continue;
        if (q.length > 0) {
            NSString *hay = [NSString stringWithFormat:@"%@ %@ %@ %@", e.workTitle, e.composerName, e.scoreDescription, e.publisherInfo].lowercaseString;
            if (![hay containsString:q]) continue;
        }
        [res addObject:e];
    }
    self.filteredEntries = res;
    self.emptyLabel.hidden = (res.count > 0);
    if (res.count == 0) {
        if (all.count == 0) {
            self.emptyLabel.text = IMSLPLoc(@"lib_empty_none");
        } else if (favOnly) {
            self.emptyLabel.text = IMSLPLoc(@"lib_empty_fav");
        } else {
            self.emptyLabel.text = IMSLPLoc(@"lib_empty_filter");
        }
    }
    [self.tableView reloadData];
}

#pragma mark - UISearchBarDelegate

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [self reloadLibrary];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.filteredEntries.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"LibCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.numberOfLines = 2;
        cell.textLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
        cell.detailTextLabel.numberOfLines = 2;
        cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
    }
    IMSLPLibraryEntry *e = self.filteredEntries[(NSUInteger)indexPath.row];
    cell.backgroundColor = [IMSLPTheme cardBackgroundColor];
    cell.textLabel.textColor = [IMSLPTheme primaryTextColor];
    cell.detailTextLabel.textColor = [IMSLPTheme secondaryTextColor];

    cell.textLabel.text = e.isFavorite ? [NSString stringWithFormat:@"★ %@", e.workTitle] : e.workTitle;
    NSMutableArray *parts = [NSMutableArray array];
    if (e.composerName.length > 0) [parts addObject:e.composerName];
    if (e.scoreDescription.length > 0) [parts addObject:e.scoreDescription];
    if (e.lastPage > 0) [parts addObject:[NSString stringWithFormat:IMSLPLoc(@"lib_page_fmt"), (long)(e.lastPage + 1)]];
    cell.detailTextLabel.text = [parts componentsJoinedByString:@" · "];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.searchBar resignFirstResponder];
    IMSLPLibraryEntry *e = self.filteredEntries[(NSUInteger)indexPath.row];
    ScoreReaderViewController *reader = [[ScoreReaderViewController alloc] initWithLibraryEntry:e];
    [self.navigationController pushViewController:reader animated:YES];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)tableView editActionsForRowAtIndexPath:(NSIndexPath *)indexPath {
    IMSLPLibraryEntry *e = self.filteredEntries[(NSUInteger)indexPath.row];
    UITableViewRowAction *del = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleDestructive title:IMSLPLoc(@"common_delete") handler:^(UITableViewRowAction *action, NSIndexPath *ip) {
        [[LibraryStore sharedStore] deleteEntry:e];
    }];
    UITableViewRowAction *fav = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:(e.isFavorite ? IMSLPLoc(@"lib_action_unfav") : IMSLPLoc(@"lib_action_fav")) handler:^(UITableViewRowAction *action, NSIndexPath *ip) {
        [[LibraryStore sharedStore] toggleFavoriteForEntry:e];
    }];
    fav.backgroundColor = [UIColor colorWithRed:0.85 green:0.62 blue:0.12 alpha:1.0];
    return @[del, fav];
}

@end
