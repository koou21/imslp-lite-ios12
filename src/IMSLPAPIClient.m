#import "IMSLPAPIClient.h"

static NSString *const kIMSLPUserAgent = @"IMSLPLite/1.0 (iOS 12; Native Client)";

@interface IMSLPAPIClient ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSCache<NSString *, IMSLPWorkDetail *> *workCache;
@end

@implementation IMSLPAPIClient

+ (instancetype)sharedClient {
    static IMSLPAPIClient *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[IMSLPAPIClient alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.timeoutIntervalForRequest = 20.0;
        cfg.timeoutIntervalForResource = 35.0;
        cfg.HTTPAdditionalHeaders = @{
            @"User-Agent": kIMSLPUserAgent,
            @"Accept": @"application/json",
        };
        // Keep URL cache lightweight for 1 GB RAM iPad mini 3
        cfg.URLCache = [[NSURLCache alloc] initWithMemoryCapacity:4 * 1024 * 1024
                                                     diskCapacity:16 * 1024 * 1024
                                                         diskPath:@"imslp_api_cache"];
        _session = [NSURLSession sessionWithConfiguration:cfg];

        _workCache = [[NSCache alloc] init];
        _workCache.countLimit = 25;
    }
    return self;
}

- (void)clearMemoryCache {
    [self.workCache removeAllObjects];
    [self.session.configuration.URLCache removeAllCachedResponses];
}

static NSString *urlEncode(NSString *s) {
    static NSCharacterSet *allowed = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *cs = [[NSCharacterSet URLQueryAllowedCharacterSet] mutableCopy];
        [cs removeCharactersInString:@"!*'();:@&=+$,/?#[]"];
        allowed = [cs copy];
    });
    return [s stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
}

static NSString *urlEncodePathSegment(NSString *s) {
    static NSCharacterSet *allowed = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *cs = [[NSCharacterSet URLPathAllowedCharacterSet] mutableCopy];
        [cs removeCharactersInString:@"/?#&+=%"];
        allowed = [cs copy];
    });
    return [s stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
}

static NSError *makeAPIError(NSString *msg) {
    return [NSError errorWithDomain:@"IMSLPAPIClient"
                               code:-1
                           userInfo:@{NSLocalizedDescriptionKey: msg ?: @"Erro na comunicação com o IMSLP."}];
}

static NSArray<IMSLPWorkSummary *> *parseSearchPagesJSON(id json) {
    if (![json isKindOfClass:[NSDictionary class]]) return @[];
    NSDictionary *pages = ((NSDictionary *)json)[@"query"][@"pages"];
    NSMutableArray<IMSLPWorkSummary *> *results = [NSMutableArray array];
    if ([pages isKindOfClass:[NSDictionary class]]) {
        for (NSDictionary *p in pages.allValues) {
            NSString *title = p[@"title"];
            if ([title isKindOfClass:[NSString class]] && title.length > 0) {
                if ([title hasPrefix:@"List of works by "]) continue;
                [results addObject:[IMSLPWorkSummary workWithWikiTitle:title]];
            }
        }
    }
    [results sortUsingComparator:^NSComparisonResult(IMSLPWorkSummary *a, IMSLPWorkSummary *b) {
        return [a.displayTitle localizedCaseInsensitiveCompare:b.displayTitle];
    }];
    return results;
}

- (NSURLSessionDataTask *)searchWorks:(NSString *)query
                           completion:(void (^)(NSArray<IMSLPWorkSummary *> * _Nullable, NSError * _Nullable))completion {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(@[], nil); });
        return nil;
    }
    NSString *urlStr = [NSString stringWithFormat:
                        @"https://imslp.org/api.php?action=query&generator=search&gsrsearch=%@&gsrnamespace=0&gsrlimit=40&redirects=1&format=json",
                        urlEncode(trimmed)];
    NSURL *url = [NSURL URLWithString:urlStr];
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err) {
            if (err.code == NSURLErrorCancelled) return;
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, err); });
            return;
        }
        NSError *jsonErr = nil;
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonErr];
        if (!json) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, jsonErr ?: makeAPIError(@"Resposta inválida do IMSLP.")); });
            return;
        }
        NSArray<IMSLPWorkSummary *> *results = parseSearchPagesJSON(json);
        if (results.count >= 3) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(results, nil); });
            return;
        }
        // Fallback: full-text search (finds nicknames like "Moonlight Sonata", "Raindrop", "Heroic", etc.)
        NSString *fbStr = [NSString stringWithFormat:
                           @"https://imslp.org/api.php?action=query&generator=search&gsrsearch=%@&gsrwhat=text&gsrnamespace=0&gsrlimit=35&redirects=1&format=json",
                           urlEncode(trimmed)];
        NSURLSessionDataTask *fbTask = [self.session dataTaskWithURL:[NSURL URLWithString:fbStr] completionHandler:^(NSData *d2, NSURLResponse *r2, NSError *e2) {
            if (e2) {
                if (e2.code == NSURLErrorCancelled) return;
                dispatch_async(dispatch_get_main_queue(), ^{ completion(results, nil); });
                return;
            }
            id j2 = [NSJSONSerialization JSONObjectWithData:d2 options:0 error:nil];
            NSArray<IMSLPWorkSummary *> *fbResults = parseSearchPagesJSON(j2);
            // Merge without duplicates, keeping title matches first
            NSMutableArray<IMSLPWorkSummary *> *merged = [results mutableCopy];
            NSMutableSet<NSString *> *seen = [NSMutableSet set];
            for (IMSLPWorkSummary *w in results) [seen addObject:w.wikiTitle];
            for (IMSLPWorkSummary *w in fbResults) {
                if (![seen containsObject:w.wikiTitle]) {
                    [seen addObject:w.wikiTitle];
                    [merged addObject:w];
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{ completion(merged, nil); });
        }];
        [fbTask resume];
    }];
    [task resume];
    return task;
}

- (NSURLSessionDataTask *)searchComposers:(NSString *)query
                               completion:(void (^)(NSArray<NSString *> * _Nullable, NSError * _Nullable))completion {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(@[], nil); });
        return nil;
    }
    // Capitalize first letter for IMSLP Category:Composers sortkey prefix (e.g. "chopin" -> "Chopin")
    NSString *first = [[trimmed substringToIndex:1] uppercaseString];
    NSString *prefix = (trimmed.length > 1) ? [first stringByAppendingString:[trimmed substringFromIndex:1]] : first;

    NSString *urlStr = [NSString stringWithFormat:
                        @"https://imslp.org/api.php?action=query&list=categorymembers&cmtitle=Category:Composers&cmstartsortkeyprefix=%@&cmlimit=40&format=json",
                        urlEncode(prefix)];
    NSURL *url = [NSURL URLWithString:urlStr];
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err) {
            if (err.code == NSURLErrorCancelled) return;
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, err); });
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *members = [json isKindOfClass:[NSDictionary class]] ? json[@"query"][@"categorymembers"] : nil;
        NSMutableArray<NSString *> *matches = [NSMutableArray array];
        NSString *lowerQuery = trimmed.lowercaseString;
        if ([members isKindOfClass:[NSArray class]]) {
            for (NSDictionary *m in members) {
                NSString *t = m[@"title"];
                if (![t isKindOfClass:[NSString class]]) continue;
                NSString *display = [t hasPrefix:@"Category:"] ? [t substringFromIndex:9] : t;
                if ([display.lowercaseString hasPrefix:lowerQuery] || [display.lowercaseString containsString:lowerQuery]) {
                    [matches addObject:display];
                }
            }
        }
        if (matches.count > 0) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(matches, nil); });
            return;
        }
        // Fallback: fulltext search in Category namespace (handles searching by first name like "Ludwig" or "Frederic")
        NSString *fbStr = [NSString stringWithFormat:
                           @"https://imslp.org/api.php?action=query&list=search&srsearch=%@&srnamespace=14&srlimit=30&format=json",
                           urlEncode(trimmed)];
        NSURLSessionDataTask *fbTask = [self.session dataTaskWithURL:[NSURL URLWithString:fbStr] completionHandler:^(NSData *d2, NSURLResponse *r2, NSError *e2) {
            if (e2) {
                if (e2.code == NSURLErrorCancelled) return;
                dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, e2); });
                return;
            }
            NSDictionary *j2 = [NSJSONSerialization JSONObjectWithData:d2 options:0 error:nil];
            NSArray *sr = [j2 isKindOfClass:[NSDictionary class]] ? j2[@"query"][@"search"] : nil;
            NSMutableArray<NSString *> *fbMatches = [NSMutableArray array];
            if ([sr isKindOfClass:[NSArray class]]) {
                for (NSDictionary *item in sr) {
                    NSString *t = item[@"title"];
                    if (![t isKindOfClass:[NSString class]]) continue;
                    NSString *display = [t hasPrefix:@"Category:"] ? [t substringFromIndex:9] : t;
                    // Composer categories follow "Last, First" and exclude generic collection categories
                    if ([display containsString:@","] &&
                        ![display.lowercaseString hasPrefix:@"scores "] &&
                        ![display.lowercaseString hasPrefix:@"works "] &&
                        ![display.lowercaseString hasPrefix:@"pieces "] &&
                        ![display.lowercaseString hasPrefix:@"recordings "]) {
                        [fbMatches addObject:display];
                    }
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{ completion(fbMatches, nil); });
        }];
        [fbTask resume];
    }];
    [task resume];
    return task;
}

- (NSURLSessionDataTask *)fetchWorksForComposer:(NSString *)composerName
                                  continueToken:(nullable NSString *)cmcontinue
                                     completion:(void (^)(NSArray<IMSLPWorkSummary *> * _Nullable, NSString * _Nullable, NSError * _Nullable))completion {
    NSString *cat = [composerName hasPrefix:@"Category:"] ? composerName : [@"Category:" stringByAppendingString:composerName];
    NSMutableString *urlStr = [NSMutableString stringWithFormat:
                               @"https://imslp.org/api.php?action=query&list=categorymembers&cmtitle=%@&cmnamespace=0&cmlimit=250&format=json",
                               urlEncode(cat)];
    if (cmcontinue.length > 0) {
        [urlStr appendFormat:@"&cmcontinue=%@", urlEncode(cmcontinue)];
    }
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:[NSURL URLWithString:urlStr] completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err) {
            if (err.code == NSURLErrorCancelled) return;
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, err); });
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![json isKindOfClass:[NSDictionary class]]) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, makeAPIError(@"Resposta inválida do IMSLP.")); });
            return;
        }
        NSArray *members = json[@"query"][@"categorymembers"];
        NSMutableArray<IMSLPWorkSummary *> *works = [NSMutableArray array];
        if ([members isKindOfClass:[NSArray class]]) {
            for (NSDictionary *m in members) {
                NSString *t = m[@"title"];
                if ([t isKindOfClass:[NSString class]] && t.length > 0) {
                    [works addObject:[IMSLPWorkSummary workWithWikiTitle:t]];
                }
            }
        }
        NSString *next = nil;
        NSDictionary *qc = json[@"query-continue"][@"categorymembers"];
        if ([qc isKindOfClass:[NSDictionary class]] && [qc[@"cmcontinue"] isKindOfClass:[NSString class]]) {
            next = qc[@"cmcontinue"];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(works, next, nil); });
    }];
    [task resume];
    return task;
}

- (NSURLSessionDataTask *)fetchWorkDetail:(NSString *)wikiTitle
                               completion:(void (^)(IMSLPWorkDetail * _Nullable, NSError * _Nullable))completion {
    IMSLPWorkDetail *cached = [self.workCache objectForKey:wikiTitle];
    if (cached) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(cached, nil); });
        return nil;
    }
    NSString *urlStr = [NSString stringWithFormat:
                        @"https://imslp.org/api.php?action=query&titles=%@&redirects=1&prop=revisions&rvprop=content&format=json",
                        urlEncode(wikiTitle)];
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:[NSURL URLWithString:urlStr] completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err) {
            if (err.code == NSURLErrorCancelled) return;
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, err); });
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSDictionary *pages = [json isKindOfClass:[NSDictionary class]] ? json[@"query"][@"pages"] : nil;
        if (![pages isKindOfClass:[NSDictionary class]] || pages.count == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, makeAPIError(@"Obra não encontrada no IMSLP.")); });
            return;
        }
        NSDictionary *page = pages.allValues.firstObject;
        NSString *resolvedTitle = [page[@"title"] isKindOfClass:[NSString class]] ? page[@"title"] : wikiTitle;
        NSArray *revs = page[@"revisions"];
        NSString *wikitext = ([revs isKindOfClass:[NSArray class]] && revs.count > 0) ? revs[0][@"*"] : nil;
        if (![wikitext isKindOfClass:[NSString class]]) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, makeAPIError(@"Esta página não possui partituras listadas.")); });
            return;
        }
        IMSLPWorkDetail *detail = [IMSLPWikiParser parseWikitext:wikitext wikiTitle:resolvedTitle];
        [self.workCache setObject:detail forKey:wikiTitle];
        if (![resolvedTitle isEqualToString:wikiTitle]) {
            [self.workCache setObject:detail forKey:resolvedTitle];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(detail, nil); });
    }];
    [task resume];
    return task;
}

- (NSURLSessionDataTask *)lookupFileIndex:(NSString *)fileName
                               completion:(void (^)(NSInteger, BOOL, NSError * _Nullable))completion {
    // MediaWiki normalizes spaces to underscores in filenames
    NSString *norm = [fileName stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    NSString *urlStr = [NSString stringWithFormat:@"https://imslp.org/wiki/Special:IMSLPAPI/json/lookup/%@",
                        urlEncodePathSegment(norm)];
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:[NSURL URLWithString:urlStr] completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err) {
            if (err.code == NSURLErrorCancelled) return;
            dispatch_async(dispatch_get_main_queue(), ^{ completion(0, NO, err); });
            return;
        }
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([json isKindOfClass:[NSArray class]] && ((NSArray *)json).count > 0) {
            NSDictionary *item = json[0];
            if ([item isKindOfClass:[NSDictionary class]]) {
                id idxObj = item[@"index"];
                NSInteger idx = ([idxObj isKindOfClass:[NSNumber class]]) ? [idxObj integerValue] : 0;
                id cr = item[@"crblock"];
                BOOL blocked = ([cr isKindOfClass:[NSString class]] && ((NSString *)cr).length > 0) ||
                               ([cr isKindOfClass:[NSNumber class]] && [cr boolValue]);
                if (idx > 0) {
                    dispatch_async(dispatch_get_main_queue(), ^{ completion(idx, blocked, nil); });
                    return;
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(0, NO, makeAPIError(@"Não foi possível localizar o ID deste arquivo no IMSLP."));
        });
    }];
    [task resume];
    return task;
}

@end
