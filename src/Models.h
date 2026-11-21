#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface IMSLPWorkSummary : NSObject
@property (nonatomic, copy) NSString *wikiTitle;
@property (nonatomic, copy) NSString *displayTitle;
@property (nonatomic, copy) NSString *composerName;
+ (instancetype)workWithWikiTitle:(NSString *)wikiTitle;
@end

@interface IMSLPScoreFile : NSObject
@property (nonatomic, copy) NSString *fileName;
@property (nonatomic, copy) NSString *fileDescription;
@property (nonatomic, copy) NSString *publisherInfo;
@property (nonatomic, copy) NSString *editor;
@property (nonatomic, copy) NSString *copyright;
@property (nonatomic, copy) NSString *dateSubmitted;
@property (nonatomic, copy) NSString *miscNotes;
@property (nonatomic, copy) NSString *sectionName;
@property (nonatomic, assign) BOOL isArrangement;
@property (nonatomic, readonly) BOOL isPDF;
@property (nonatomic, readonly) NSString *fileExtension;
@end

@interface IMSLPScoreSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) BOOL isArrangement;
@property (nonatomic, strong) NSMutableArray<IMSLPScoreFile *> *files;
@end

@interface IMSLPWorkDetail : NSObject
@property (nonatomic, copy) NSString *wikiTitle;
@property (nonatomic, copy) NSString *displayTitle;
@property (nonatomic, copy) NSString *composerName;
@property (nonatomic, copy) NSString *compositionYear;
@property (nonatomic, copy) NSString *keySignature;
@property (nonatomic, copy) NSString *instrumentation;
@property (nonatomic, copy) NSString *movements;
@property (nonatomic, strong) NSArray<IMSLPScoreSection *> *sections;
@end

@interface IMSLPLibraryEntry : NSObject
@property (nonatomic, copy) NSString *entryID;
@property (nonatomic, copy) NSString *workTitle;
@property (nonatomic, copy) NSString *composerName;
@property (nonatomic, copy) NSString *scoreDescription;
@property (nonatomic, copy) NSString *publisherInfo;
@property (nonatomic, copy) NSString *originalFileName;
@property (nonatomic, copy) NSString *localFileName;
@property (nonatomic, assign) NSTimeInterval addedAt;
@property (nonatomic, assign) NSInteger lastPage;
@property (nonatomic, assign) BOOL isFavorite;
- (NSDictionary *)toDictionary;
+ (nullable instancetype)fromDictionary:(NSDictionary *)dict;
@end

@interface IMSLPWikiParser : NSObject
+ (IMSLPWorkDetail *)parseWikitext:(NSString *)wikitext wikiTitle:(NSString *)wikiTitle;
+ (NSString *)cleanWikiMarkup:(NSString *)raw;
@end

NS_ASSUME_NONNULL_END
