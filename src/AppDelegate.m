#import "AppDelegate.h"
#import "Theme.h"
#import "Localization.h"
#import "IMSLPAPIClient.h"
#import "LibraryStore.h"
#import "SearchViewController.h"
#import "LibraryViewController.h"
#import "SettingsViewController.h"
#import "ScoreReaderViewController.h"

@interface AppDelegate ()
@property (nonatomic, strong) UITabBarController *tabController;
@property (nonatomic, strong) UINavigationController *searchNav;
@property (nonatomic, strong) UINavigationController *libraryNav;
@property (nonatomic, strong) UINavigationController *settingsNav;
@end

@implementation AppDelegate

static UIImage *drawTabIcon(void (^drawBlock)(CGContextRef ctx)) {
    CGSize sz = CGSizeMake(25, 25);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor blackColor] setStroke];
    [[UIColor blackColor] setFill];
    CGContextSetLineWidth(ctx, 2.0);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    drawBlock(ctx);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static UIImage *searchTabIcon(void) {
    return drawTabIcon(^(CGContextRef ctx) {
        CGContextStrokeEllipseInRect(ctx, CGRectMake(3.5, 3.5, 13, 13));
        CGContextMoveToPoint(ctx, 14.8, 14.8);
        CGContextAddLineToPoint(ctx, 21.5, 21.5);
        CGContextStrokePath(ctx);
    });
}

static UIImage *libraryTabIcon(void) {
    return drawTabIcon(^(CGContextRef ctx) {
        // Music sheet page + eighth note
        UIBezierPath *page = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3.5, 2.5, 18, 20) cornerRadius:2.5];
        page.lineWidth = 1.8;
        [page stroke];
        // Note stem & flag
        CGContextMoveToPoint(ctx, 13.5, 16.5);
        CGContextAddLineToPoint(ctx, 13.5, 7.5);
        CGContextAddLineToPoint(ctx, 17.5, 9.0);
        CGContextStrokePath(ctx);
        CGContextFillEllipseInRect(ctx, CGRectMake(8.5, 14.5, 5.5, 4.2));
    });
}

static UIImage *settingsTabIcon(void) {
    return drawTabIcon(^(CGContextRef ctx) {
        // 3 horizontal slider lines with knobs
        CGFloat ys[3] = {6.5, 12.5, 18.5};
        CGFloat ks[3] = {9.0, 16.5, 11.5};
        for (int i = 0; i < 3; i++) {
            CGContextMoveToPoint(ctx, 3.0, ys[i]);
            CGContextAddLineToPoint(ctx, 22.0, ys[i]);
            CGContextStrokePath(ctx);
            CGContextFillEllipseInRect(ctx, CGRectMake(ks[i] - 2.4, ys[i] - 2.4, 4.8, 4.8));
        }
    });
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];

    SearchViewController *searchVC = [[SearchViewController alloc] init];
    self.searchNav = [[UINavigationController alloc] initWithRootViewController:searchVC];
    self.searchNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:IMSLPLoc(@"tab_search") image:searchTabIcon() tag:0];

    LibraryViewController *libVC = [[LibraryViewController alloc] init];
    self.libraryNav = [[UINavigationController alloc] initWithRootViewController:libVC];
    self.libraryNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:IMSLPLoc(@"tab_library") image:libraryTabIcon() tag:1];

    SettingsViewController *setVC = [[SettingsViewController alloc] init];
    self.settingsNav = [[UINavigationController alloc] initWithRootViewController:setVC];
    self.settingsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:IMSLPLoc(@"tab_settings") image:settingsTabIcon() tag:2];

    self.tabController = [[UITabBarController alloc] init];
    self.tabController.viewControllers = @[self.searchNav, self.libraryNav, self.settingsNav];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTheme) name:kIMSLPThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyLanguage) name:kIMSLPLanguageDidChangeNotification object:nil];
    [self applyTheme];
    [self applyLanguage];

    self.window.rootViewController = self.tabController;
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applyLanguage {
    self.searchNav.tabBarItem.title = IMSLPLoc(@"tab_search");
    self.libraryNav.tabBarItem.title = IMSLPLoc(@"tab_library");
    self.settingsNav.tabBarItem.title = IMSLPLoc(@"tab_settings");
}

- (void)applyTheme {
    self.window.backgroundColor = [IMSLPTheme backgroundColor];
    self.tabController.tabBar.barStyle = [IMSLPTheme barStyle];
    self.tabController.tabBar.barTintColor = [IMSLPTheme secondaryBackgroundColor];
    self.tabController.tabBar.tintColor = [IMSLPTheme accentColor];
    self.tabController.tabBar.translucent = NO;
    for (UINavigationController *nav in self.tabController.viewControllers) {
        [IMSLPTheme applyToNavigationController:nav];
    }
}

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary<UIApplicationOpenURLOptionsKey, id> *)options {
    if (!url.isFileURL) return NO;
    NSError *err = nil;
    IMSLPLibraryEntry *entry = [[LibraryStore sharedStore] importExternalPDFAtURL:url error:&err];
    if (entry) {
        self.tabController.selectedIndex = 1;
        ScoreReaderViewController *reader = [[ScoreReaderViewController alloc] initWithLibraryEntry:entry];
        [self.libraryNav pushViewController:reader animated:YES];
        return YES;
    }
    return NO;
}

- (void)applicationDidReceiveMemoryWarning:(UIApplication *)application {
    [[IMSLPAPIClient sharedClient] clearMemoryCache];
}

@end
