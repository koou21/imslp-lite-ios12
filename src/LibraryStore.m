#import "LibraryStore.h"
#import "Localization.h"

NSNotificationName const kIMSLPLibraryDidChangeNotification = @"IMSLPLibraryDidChangeNotification";

static NSString *const kRecentSearchesKey = @"IMSLPLite.RecentSearches";
static NSString *const kKeepAwakeKey = @"IMSLPLite.KeepAwake";
static NSString *const kInvertDefaultKey = @"IMSLPLite.InvertDefault";
static NSString *const kContinuousDefaultKey = @"IMSLPLite.ContinuousDefault";
static NSString *const kTwoUpDefaultKey = @"IMSLPLite.TwoUpDefault";

@interface LibraryStore ()
@property (nonatomic, strong) NSMutableArray<IMSLPLibraryEntry *> *mutableEntries;
@property (nonatomic, strong) NSURL *scoresDirURL;
@property (nonatomic, strong) NSURL *metadataURL;
@end

@implementation LibraryStore

+ (instancetype)sharedStore {
    static LibraryStore *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[LibraryStore alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURL *docs = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
        _scoresDirURL = [docs URLByAppendingPathComponent:@"Scores" isDirectory:YES];
        _metadataURL = [docs URLByAppendingPathComponent:@"library.json"];
        [[NSFileManager defaultManager] createDirectoryAtURL:_scoresDirURL withIntermediateDirectories:YES attributes:nil error:nil];
        _mutableEntries = [NSMutableArray array];
        [self loadMetadata];
    }
    return self;
}

- (NSArray<IMSLPLibraryEntry *> *)entries {
    return [self.mutableEntries copy];
}

- (NSURL *)fileURLForEntry:(IMSLPLibraryEntry *)entry {
    return [self.scoresDirURL URLByAppendingPathComponent:entry.localFileName];
}

- (void)loadMetadata {
    NSData *data = [NSData dataWithContentsOfURL:self.metadataURL];
    if (!data) return;
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![json isKindOfClass:[NSArray class]]) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSDictionary *d in (NSArray *)json) {
        IMSLPLibraryEntry *e = [IMSLPLibraryEntry fromDictionary:d];
        if (e && [fm fileExistsAtPath:[self fileURLForEntry:e].path]) {
            [self.mutableEntries addObject:e];
        }
    }
}

- (void)saveMetadata {
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:self.mutableEntries.count];
    for (IMSLPLibraryEntry *e in self.mutableEntries) {
        [arr addObject:[e toDictionary]];
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:arr options:0 error:nil];
    if (data) {
        [data writeToURL:self.metadataURL atomically:YES];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:kIMSLPLibraryDidChangeNotification object:nil];
}

- (nullable IMSLPLibraryEntry *)entryForOriginalFileName:(NSString *)originalFileName {
    if (originalFileName.length == 0) return nil;
    for (IMSLPLibraryEntry *e in self.mutableEntries) {
        if ([e.originalFileName isEqualToString:originalFileName]) {
            if ([[NSFileManager defaultManager] fileExistsAtPath:[self fileURLForEntry:e].path]) {
                return e;
            }
        }
    }
    return nil;
}

static BOOL verifyPDFHeader(NSURL *url) {
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingFromURL:url error:nil];
    if (!fh) return NO;
    NSData *head = [fh readDataOfLength:16];
    [fh closeFile];
    if (head.length < 4) return NO;
    const char *bytes = (const char *)head.bytes;
    for (NSUInteger i = 0; i + 4 <= head.length; i++) {
        if (memcmp(bytes + i, "%PDF", 4) == 0) return YES;
    }
    return NO;
}

- (nullable IMSLPLibraryEntry *)saveDownloadedPDFAtTempURL:(NSURL *)tempURL
                                                 workTitle:(NSString *)workTitle
                                              composerName:(NSString *)composerName
                                          scoreDescription:(NSString *)scoreDescription
                                             publisherInfo:(NSString *)publisherInfo
                                          originalFileName:(NSString *)originalFileName
                                                     error:(NSError **)error {
    if (!verifyPDFHeader(tempURL)) {
        if (error) {
            *error = [NSError errorWithDomain:@"LibraryStore"
                                         code:-2
                                     userInfo:@{NSLocalizedDescriptionKey: IMSLPLoc(@"lib_invalid_pdf")}];
        }
        return nil;
    }

    // Remove existing duplicate for same originalFileName if present
    IMSLPLibraryEntry *existing = [self entryForOriginalFileName:originalFileName];
    if (existing) {
        [self deleteEntry:existing];
    }

    NSString *uuid = [[NSUUID UUID] UUIDString];
    NSString *localName = [uuid stringByAppendingPathExtension:@"pdf"];
    NSURL *destURL = [self.scoresDirURL URLByAppendingPathComponent:localName];

    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtURL:destURL error:nil];
    if (![fm moveItemAtURL:tempURL toURL:destURL error:error]) {
        if (![fm copyItemAtURL:tempURL toURL:destURL error:error]) {
            return nil;
        }
    }

    IMSLPLibraryEntry *entry = [IMSLPLibraryEntry new];
    entry.entryID = uuid;
    entry.workTitle = workTitle.length > 0 ? workTitle : originalFileName;
    entry.composerName = composerName ?: @"";
    entry.scoreDescription = scoreDescription ?: IMSLPLoc(@"common_score");
    entry.publisherInfo = publisherInfo ?: @"";
    entry.originalFileName = originalFileName ?: @"";
    entry.localFileName = localName;
    entry.addedAt = [[NSDate date] timeIntervalSince1970];
    entry.lastPage = 0;
    entry.isFavorite = NO;

    [self.mutableEntries insertObject:entry atIndex:0];
    [self saveMetadata];
    return entry;
}

- (nullable IMSLPLibraryEntry *)importExternalPDFAtURL:(NSURL *)url error:(NSError **)error {
    BOOL accessing = [url startAccessingSecurityScopedResource];
    NSString *name = url.URLByDeletingPathExtension.lastPathComponent ?: IMSLPLoc(@"lib_imported_title");
    NSString *uuid = [[NSUUID UUID] UUIDString];
    NSString *localName = [uuid stringByAppendingPathExtension:@"pdf"];
    NSURL *destURL = [self.scoresDirURL URLByAppendingPathComponent:localName];

    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtURL:destURL error:nil];
    BOOL ok = [fm copyItemAtURL:url toURL:destURL error:error];
    if (accessing) [url stopAccessingSecurityScopedResource];
    if (!ok) return nil;

    if (!verifyPDFHeader(destURL)) {
        [fm removeItemAtURL:destURL error:nil];
        if (error) {
            *error = [NSError errorWithDomain:@"LibraryStore"
                                         code:-2
                                     userInfo:@{NSLocalizedDescriptionKey: IMSLPLoc(@"lib_invalid_imported_pdf")}];
        }
        return nil;
    }

    IMSLPLibraryEntry *entry = [IMSLPLibraryEntry new];
    entry.entryID = uuid;
    entry.workTitle = name;
    entry.composerName = IMSLPLoc(@"lib_imported_composer");
    entry.scoreDescription = IMSLPLoc(@"lib_imported_desc");
    entry.publisherInfo = @"";
    entry.originalFileName = url.lastPathComponent ?: @"";
    entry.localFileName = localName;
    entry.addedAt = [[NSDate date] timeIntervalSince1970];
    entry.lastPage = 0;
    entry.isFavorite = NO;

    [self.mutableEntries insertObject:entry atIndex:0];
    [self saveMetadata];
    return entry;
}

- (void)deleteEntry:(IMSLPLibraryEntry *)entry {
    if (!entry) return;
    [[NSFileManager defaultManager] removeItemAtURL:[self fileURLForEntry:entry] error:nil];
    [self.mutableEntries removeObject:entry];
    [self saveMetadata];
}

- (void)toggleFavoriteForEntry:(IMSLPLibraryEntry *)entry {
    if (!entry) return;
    entry.isFavorite = !entry.isFavorite;
    [self saveMetadata];
}

- (void)updateLastPage:(NSInteger)page forEntry:(IMSLPLibraryEntry *)entry {
    if (!entry) return;
    if (entry.lastPage == page) return;
    entry.lastPage = page;
    // Persist silently without reloading every table view
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:self.mutableEntries.count];
    for (IMSLPLibraryEntry *e in self.mutableEntries) {
        [arr addObject:[e toDictionary]];
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:arr options:0 error:nil];
    if (data) [data writeToURL:self.metadataURL atomically:YES];
}

- (unsigned long long)totalLibrarySizeBytes {
    unsigned long long total = 0;
    NSFileManager *fm = [NSFileManager defaultManager];
    for (IMSLPLibraryEntry *e in self.mutableEntries) {
        NSDictionary *attrs = [fm attributesOfItemAtPath:[self fileURLForEntry:e].path error:nil];
        total += [attrs fileSize];
    }
    return total;
}

#pragma mark - Recent Searches

- (NSArray<NSString *> *)recentSearches {
    NSArray *arr = [[NSUserDefaults standardUserDefaults] stringArrayForKey:kRecentSearchesKey];
    return arr ?: @[];
}

- (void)addRecentSearch:(NSString *)query {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length < 2) return;
    NSMutableArray<NSString *> *list = [[self recentSearches] mutableCopy];
    [list removeObject:trimmed];
    [list insertObject:trimmed atIndex:0];
    if (list.count > 12) {
        [list removeObjectsInRange:NSMakeRange(12, list.count - 12)];
    }
    [[NSUserDefaults standardUserDefaults] setObject:list forKey:kRecentSearchesKey];
}

- (void)clearRecentSearches {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kRecentSearchesKey];
}

#pragma mark - Reader Preferences

- (BOOL)keepScreenAwake {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    return ([ud objectForKey:kKeepAwakeKey] == nil) ? YES : [ud boolForKey:kKeepAwakeKey];
}

- (void)setKeepScreenAwake:(BOOL)keepScreenAwake {
    [[NSUserDefaults standardUserDefaults] setBool:keepScreenAwake forKey:kKeepAwakeKey];
}

- (BOOL)invertScoreColorsDefault {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kInvertDefaultKey];
}

- (void)setInvertScoreColorsDefault:(BOOL)invertScoreColorsDefault {
    [[NSUserDefaults standardUserDefaults] setBool:invertScoreColorsDefault forKey:kInvertDefaultKey];
}

- (BOOL)continuousScrollDefault {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kContinuousDefaultKey];
}

- (void)setContinuousScrollDefault:(BOOL)continuousScrollDefault {
    [[NSUserDefaults standardUserDefaults] setBool:continuousScrollDefault forKey:kContinuousDefaultKey];
}

- (BOOL)twoUpLandscapeDefault {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    return ([ud objectForKey:kTwoUpDefaultKey] == nil) ? NO : [ud boolForKey:kTwoUpDefaultKey];
}

- (void)setTwoUpLandscapeDefault:(BOOL)twoUpLandscapeDefault {
    [[NSUserDefaults standardUserDefaults] setBool:twoUpLandscapeDefault forKey:kTwoUpDefaultKey];
}

@end
