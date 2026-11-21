#import <Foundation/Foundation.h>
#import "Models.h"

NS_ASSUME_NONNULL_BEGIN

extern NSNotificationName const kIMSLPLibraryDidChangeNotification;

@interface LibraryStore : NSObject

+ (instancetype)sharedStore;

@property (nonatomic, readonly) NSArray<IMSLPLibraryEntry *> *entries;

- (NSURL *)fileURLForEntry:(IMSLPLibraryEntry *)entry;
- (nullable IMSLPLibraryEntry *)entryForOriginalFileName:(NSString *)originalFileName;

- (nullable IMSLPLibraryEntry *)saveDownloadedPDFAtTempURL:(NSURL *)tempURL
                                                 workTitle:(NSString *)workTitle
                                              composerName:(NSString *)composerName
                                          scoreDescription:(NSString *)scoreDescription
                                             publisherInfo:(NSString *)publisherInfo
                                          originalFileName:(NSString *)originalFileName
                                                     error:(NSError **)error;

- (nullable IMSLPLibraryEntry *)importExternalPDFAtURL:(NSURL *)url error:(NSError **)error;

- (void)deleteEntry:(IMSLPLibraryEntry *)entry;
- (void)toggleFavoriteForEntry:(IMSLPLibraryEntry *)entry;
- (void)updateLastPage:(NSInteger)page forEntry:(IMSLPLibraryEntry *)entry;

- (unsigned long long)totalLibrarySizeBytes;

// Recent Searches
- (NSArray<NSString *> *)recentSearches;
- (void)addRecentSearch:(NSString *)query;
- (void)clearRecentSearches;

// Reader Settings
@property (nonatomic, assign) BOOL keepScreenAwake;
@property (nonatomic, assign) BOOL invertScoreColorsDefault;
@property (nonatomic, assign) BOOL continuousScrollDefault;
@property (nonatomic, assign) BOOL twoUpLandscapeDefault;

@end

NS_ASSUME_NONNULL_END
