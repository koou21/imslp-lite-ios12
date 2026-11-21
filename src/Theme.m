#import "Theme.h"

NSNotificationName const kIMSLPThemeDidChangeNotification = @"IMSLPThemeDidChangeNotification";
static NSString *const kDarkModeKey = @"IMSLPLite.DarkMode";

@implementation IMSLPTheme

+ (BOOL)isDarkMode {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:kDarkModeKey] == nil) {
        return YES; // Default to sleek dark mode (matches user's Eclipse/Dune iOS 12 setup!)
    }
    return [ud boolForKey:kDarkModeKey];
}

+ (void)setDarkMode:(BOOL)dark {
    [[NSUserDefaults standardUserDefaults] setBool:dark forKey:kDarkModeKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:kIMSLPThemeDidChangeNotification object:nil];
}

+ (UIColor *)backgroundColor {
    return [self isDarkMode]
        ? [UIColor colorWithRed:0.08 green:0.09 blue:0.11 alpha:1.0]
        : [UIColor colorWithRed:0.96 green:0.96 blue:0.97 alpha:1.0];
}

+ (UIColor *)secondaryBackgroundColor {
    return [self isDarkMode]
        ? [UIColor colorWithRed:0.12 green:0.13 blue:0.16 alpha:1.0]
        : [UIColor whiteColor];
}

+ (UIColor *)cardBackgroundColor {
    return [self isDarkMode]
        ? [UIColor colorWithRed:0.14 green:0.16 blue:0.20 alpha:1.0]
        : [UIColor whiteColor];
}

+ (UIColor *)primaryTextColor {
    return [self isDarkMode]
        ? [UIColor colorWithRed:0.94 green:0.95 blue:0.97 alpha:1.0]
        : [UIColor colorWithRed:0.10 green:0.11 blue:0.14 alpha:1.0];
}

+ (UIColor *)secondaryTextColor {
    return [self isDarkMode]
        ? [UIColor colorWithRed:0.62 green:0.66 blue:0.73 alpha:1.0]
        : [UIColor colorWithRed:0.42 green:0.45 blue:0.50 alpha:1.0];
}

+ (UIColor *)accentColor {
    return [self isDarkMode]
        ? [UIColor colorWithRed:0.35 green:0.63 blue:1.00 alpha:1.0]
        : [UIColor colorWithRed:0.13 green:0.38 blue:0.80 alpha:1.0];
}

+ (UIColor *)greenBadgeColor {
    return [UIColor colorWithRed:0.20 green:0.72 blue:0.44 alpha:1.0];
}

+ (UIColor *)separatorColor {
    return [self isDarkMode]
        ? [UIColor colorWithRed:0.22 green:0.24 blue:0.29 alpha:1.0]
        : [UIColor colorWithRed:0.84 green:0.85 blue:0.88 alpha:1.0];
}

+ (UIBarStyle)barStyle {
    return [self isDarkMode] ? UIBarStyleBlack : UIBarStyleDefault;
}

+ (void)applyToNavigationController:(nullable UINavigationController *)nav {
    if (!nav) return;
    nav.navigationBar.barStyle = [self barStyle];
    nav.navigationBar.barTintColor = [self secondaryBackgroundColor];
    nav.navigationBar.tintColor = [self accentColor];
    nav.navigationBar.titleTextAttributes = @{NSForegroundColorAttributeName: [self primaryTextColor]};
    nav.navigationBar.translucent = NO;
}

@end
