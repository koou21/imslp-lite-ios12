#import "SettingsViewController.h"
#import "LibraryStore.h"
#import "IMSLPAPIClient.h"
#import "Theme.h"
#import <WebKit/WebKit.h>

@interface IMSLPLoginWebViewController : UIViewController
@end

@implementation IMSLPLoginWebViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Conta IMSLP";
    self.view.backgroundColor = [IMSLPTheme backgroundColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Concluir"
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
    self.title = @"Ajustes";
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTheme) name:kIMSLPThemeDidChangeNotification object:nil];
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
        case 0: return @"Aparência";
        case 1: return @"Leitor de Partituras";
        case 2: return @"Conta IMSLP (Opcional)";
        case 3: return @"Armazenamento e Cache";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 2) {
        return @"Se você tiver assinatura IMSLP, entrar aqui evita a contagem de 15 segundos ao baixar partituras.";
    }
    if (section == 3) {
        return @"IMSLP Lite v1.0 · Nativo para iOS 12 (UIKit + PDFKit)";
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 1;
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
        cell.textLabel.text = @"Modo Escuro";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryView = [self makeSwitchWithOn:[IMSLPTheme isDarkMode] tag:100];
    } else if (indexPath.section == 1) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Manter tela acesa ao ler";
            cell.accessoryView = [self makeSwitchWithOn:store.keepScreenAwake tag:200];
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Abrir em rolagem contínua";
            cell.accessoryView = [self makeSwitchWithOn:store.continuousScrollDefault tag:201];
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"Abrir em 2 páginas (lado a lado)";
            cell.accessoryView = [self makeSwitchWithOn:store.twoUpLandscapeDefault tag:202];
        } else {
            cell.textLabel.text = @"Abrir com luz baixa (modo noturno)";
            cell.accessoryView = [self makeSwitchWithOn:store.invertScoreColorsDefault tag:203];
        }
    } else if (indexPath.section == 2) {
        cell.textLabel.text = @"Entrar na conta IMSLP";
        cell.textLabel.textColor = [IMSLPTheme accentColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (indexPath.section == 3) {
        if (indexPath.row == 0) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"Partituras offline";
            double mb = (double)[store totalLibrarySizeBytes] / (1024.0 * 1024.0);
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu (%.1f MB)", (unsigned long)store.entries.count, mb];
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Limpar buscas recentes";
            cell.textLabel.textColor = [IMSLPTheme accentColor];
        } else {
            cell.textLabel.text = @"Limpar cache de rede";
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

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 2 && indexPath.row == 0) {
        IMSLPLoginWebViewController *vc = [[IMSLPLoginWebViewController alloc] init];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        [IMSLPTheme applyToNavigationController:nav];
        nav.modalPresentationStyle = UIModalPresentationFormSheet;
        [self presentViewController:nav animated:YES completion:nil];
    } else if (indexPath.section == 3 && indexPath.row == 1) {
        [[LibraryStore sharedStore] clearRecentSearches];
        [self showToast:@"Buscas recentes apagadas."];
    } else if (indexPath.section == 3 && indexPath.row == 2) {
        [[IMSLPAPIClient sharedClient] clearMemoryCache];
        [self showToast:@"Cache de rede limpo."];
    }
}

- (void)showToast:(NSString *)msg {
    UIAlertController *al = [UIAlertController alertControllerWithTitle:nil message:msg preferredStyle:UIAlertControllerStyleAlert];
    [al addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:al animated:YES completion:nil];
}

@end
