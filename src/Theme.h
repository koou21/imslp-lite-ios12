#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSNotificationName const kIMSLPThemeDidChangeNotification;

@interface IMSLPTheme : NSObject
+ (BOOL)isDarkMode;
+ (void)setDarkMode:(BOOL)dark;

+ (UIColor *)backgroundColor;
+ (UIColor *)secondaryBackgroundColor;
+ (UIColor *)cardBackgroundColor;
+ (UIColor *)primaryTextColor;
+ (UIColor *)secondaryTextColor;
+ (UIColor *)accentColor;
+ (UIColor *)greenBadgeColor;
+ (UIColor *)separatorColor;
+ (UIBarStyle)barStyle;
+ (void)applyToNavigationController:(nullable UINavigationController *)nav;
@end

NS_ASSUME_NONNULL_END
