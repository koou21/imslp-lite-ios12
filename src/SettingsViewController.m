#import "SettingsViewController.h"
#import "LibraryStore.h"
#import "IMSLPAPIClient.h"
#import "Theme.h"
#import "Localization.h"
#import <WebKit/WebKit.h>

@interface IMSLPLoginWebViewController : UIViewController
@end

@implementation IMSLPLoginWebViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = IMSLPLoc(@"set_account_title");
    self.view.backgroundColor = [IMSLPTheme backgroundColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:IMSLPLoc(@"common_done")
                                                                              style:UIBarButtonItemStyleDone
                                                                             target:self
                                                                             action:@selector(doneTapped)];
    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    cfg.websiteDataStore = [WKWebsiteDataStore defaultDataStore];
    WKWebView *wv = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:cfg];
    wv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:wv];
    [wv loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://imslp.org/index.php?title=Special:UserLogin"]]];
}

- (void)doneTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - SettingsViewController

@implementation SettingsViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = IMSLPLoc(@"set_title");
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTheme) name:kIMSLPThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyLanguage) name:kIMSLPLanguageDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadStats) name:kIMSLPLibraryDidChangeNotification object:nil];
    [self applyTheme];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)applyLanguage {
    self.title = IMSLPLoc(@"set_title");
    [self.tableView reloadData];
}

- (void)applyTheme {
    [IMSLPTheme applyToNavigationController:self.navigationController];
    self.tableView.backgroundColor = [IMSLPTheme backgroundColor];
    self.tableView.separatorColor = [IMSLPTheme separatorColor];
    [self.tableView reloadData];
}

- (void)reloadStats {
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return IMSLPLoc(@"set_sec_appearance");
        case 1: return IMSLPLoc(@"set_sec_reader");
        case 2: return IMSLPLoc(@"set_sec_account");
        case 3: return IMSLPLoc(@"set_sec_storage");
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 2) {
        return IMSLPLoc(@"set_footer_account");
    }
    if (section == 3) {
        return IMSLPLoc(@"set_footer_version");
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 2;
        case 1: return 4;
        case 2: return 1;
        case 3: return 3;
        default: return 0;
    }
}

- (UISwitch *)makeSwitchWithOn:(BOOL)on tag:(NSInteger)tag {
    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = on;
    sw.tag = tag;
    sw.onTintColor = [IMSLPTheme accentColor];
    [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    return sw;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.backgroundColor = [IMSLPTheme cardBackgroundColor];
    cell.textLabel.textColor = [IMSLPTheme primaryTextColor];
    cell.detailTextLabel.textColor = [IMSLPTheme secondaryTextColor];

    LibraryStore *store = [LibraryStore sharedStore];

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = IMSLPLoc(@"set_dark_mode");
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.accessoryView = [self makeSwitchWithOn:[IMSLPTheme isDarkMode] tag:100];
        } else {
            cell.textLabel.text = IMSLPLoc(@"set_language");
            cell.detailTextLabel.text = [IMSLPLocalization displayNameForLanguage:[IMSLPLocalization currentLanguage]];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    } else if (indexPath.section == 1) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        if (indexPath.row == 0) {
            cell.textLabel.text = IMSLPLoc(@"set_keep_awake");
            cell.accessoryView = [self makeSwitchWithOn:store.keepScreenAwake tag:200];
        } else if (indexPath.row == 1) {
            cell.textLabel.text = IMSLPLoc(@"set_continuous_scroll");
            cell.accessoryView = [self makeSwitchWithOn:store.continuousScrollDefault tag:201];
        } else if (indexPath.row == 2) {
            cell.textLabel.text = IMSLPLoc(@"set_two_up");
            cell.accessoryView = [self makeSwitchWithOn:store.twoUpLandscapeDefault tag:202];
        } else {
            cell.textLabel.text = IMSLPLoc(@"set_low_light");
            cell.accessoryView = [self makeSwitchWithOn:store.invertScoreColorsDefault tag:203];
        }
    } else if (indexPath.section == 2) {
        cell.textLabel.text = IMSLPLoc(@"set_login_imslp");
        cell.textLabel.textColor = [IMSLPTheme accentColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (indexPath.section == 3) {
        if (indexPath.row == 0) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = IMSLPLoc(@"set_offline_scores");
            double mb = (double)[store totalLibrarySizeBytes] / (1024.0 * 1024.0);
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu (%.1f MB)", (unsigned long)store.entries.count, mb];
        } else if (indexPath.row == 1) {
            cell.textLabel.text = IMSLPLoc(@"set_clear_recents");
            cell.textLabel.textColor = [IMSLPTheme accentColor];
        } else {
            cell.textLabel.text = IMSLPLoc(@"set_clear_cache");
            cell.textLabel.textColor = [IMSLPTheme accentColor];
        }
    }
    return cell;
}

- (void)switchChanged:(UISwitch *)sw {
    LibraryStore *store = [LibraryStore sharedStore];
    if (sw.tag == 100) {
        [IMSLPTheme setDarkMode:sw.isOn];
    } else if (sw.tag == 200) {
        store.keepScreenAwake = sw.isOn;
    } else if (sw.tag == 201) {
        store.continuousScrollDefault = sw.isOn;
    } else if (sw.tag == 202) {
        store.twoUpLandscapeDefault = sw.isOn;
    } else if (sw.tag == 203) {
        store.invertScoreColorsDefault = sw.isOn;
    }
}

- (void)presentLanguagePickerFromCell:(UITableViewCell *)cell {
    NSString *current = [IMSLPLocalization currentLanguage];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:IMSLPLoc(@"set_language_sheet_title")
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *code in [IMSLPLocalization supportedLanguages]) {
        NSString *name = [IMSLPLocalization displayNameForLanguage:code];
        NSString *label = [code isEqualToString:current] ? [NSString stringWithFormat:@"✓ %@", name] : name;
        [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [IMSLPLocalization setCurrentLanguage:code];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:IMSLPLoc(@"common_cancel") style:UIAlertActionStyleCancel handler:nil]];

    if (sheet.popoverPresentationController && cell) {
        sheet.popoverPresentationController.sourceView = cell;
        sheet.popoverPresentationController.sourceRect = cell.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 && indexPath.row == 1) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        [self presentLanguagePickerFromCell:cell];
    } else if (indexPath.section == 2 && indexPath.row == 0) {
        IMSLPLoginWebViewController *vc = [[IMSLPLoginWebViewController alloc] init];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        [IMSLPTheme applyToNavigationController:nav];
        nav.modalPresentationStyle = UIModalPresentationFormSheet;
        [self presentViewController:nav animated:YES completion:nil];
    } else if (indexPath.section == 3 && indexPath.row == 1) {
        [[LibraryStore sharedStore] clearRecentSearches];
        [self showToast:IMSLPLoc(@"set_toast_recents_cleared")];
    } else if (indexPath.section == 3 && indexPath.row == 2) {
        [[IMSLPAPIClient sharedClient] clearMemoryCache];
        [self showToast:IMSLPLoc(@"set_toast_cache_cleared")];
    }
}

- (void)showToast:(NSString *)msg {
    UIAlertController *al = [UIAlertController alertControllerWithTitle:nil message:msg preferredStyle:UIAlertControllerStyleAlert];
    [al addAction:[UIAlertAction actionWithTitle:IMSLPLoc(@"common_ok") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:al animated:YES completion:nil];
}

@end
