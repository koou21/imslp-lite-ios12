#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSNotificationName const kIMSLPLanguageDidChangeNotification;

extern NSString *const kIMSLPLangEnglish;
extern NSString *const kIMSLPLangPortugueseBR;

@interface IMSLPLocalization : NSObject

+ (NSString *)currentLanguage;
+ (void)setCurrentLanguage:(NSString *)langCode;
+ (NSString *)displayNameForLanguage:(NSString *)langCode;
+ (NSArray<NSString *> *)supportedLanguages;
+ (NSString *)stringForKey:(NSString *)key;
+ (NSDictionary<NSString *, NSString *> *)tableForLanguage:(NSString *)langCode;

@end

static inline NSString *IMSLPLoc(NSString *key) {
    return [IMSLPLocalization stringForKey:key];
}

NS_ASSUME_NONNULL_END
