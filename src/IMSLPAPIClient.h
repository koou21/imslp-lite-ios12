#import <Foundation/Foundation.h>
#import "Models.h"

NS_ASSUME_NONNULL_BEGIN

@interface IMSLPAPIClient : NSObject

+ (instancetype)sharedClient;

- (NSURLSessionDataTask *)searchWorks:(NSString *)query
                           completion:(void (^)(NSArray<IMSLPWorkSummary *> * _Nullable works, NSError * _Nullable error))completion;

- (NSURLSessionDataTask *)searchComposers:(NSString *)query
                               completion:(void (^)(NSArray<NSString *> * _Nullable composerCategories, NSError * _Nullable error))completion;

- (NSURLSessionDataTask *)fetchWorksForComposer:(NSString *)categoryTitle
                                  continueToken:(nullable NSString *)cmcontinue
                                     completion:(void (^)(NSArray<IMSLPWorkSummary *> * _Nullable works, NSString * _Nullable nextContinue, NSError * _Nullable error))completion;

- (NSURLSessionDataTask *)fetchWorkDetail:(NSString *)wikiTitle
                               completion:(void (^)(IMSLPWorkDetail * _Nullable detail, NSError * _Nullable error))completion;

- (NSURLSessionDataTask *)lookupFileIndex:(NSString *)fileName
                               completion:(void (^)(NSInteger fileIndex, BOOL blocked, NSError * _Nullable error))completion;

- (void)clearMemoryCache;

@end

NS_ASSUME_NONNULL_END
