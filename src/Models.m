#import "Models.h"
#import "Localization.h"

@implementation IMSLPWorkSummary

+ (instancetype)workWithWikiTitle:(NSString *)wikiTitle {
    IMSLPWorkSummary *w = [IMSLPWorkSummary new];
    w.wikiTitle = wikiTitle ?: @"";
    // IMSLP titles follow "Piece Name (Composer, First)"
    NSRange openParen = [w.wikiTitle rangeOfString:@" (" options:NSBackwardsSearch];
    if (openParen.location != NSNotFound && [w.wikiTitle hasSuffix:@")"]) {
        w.displayTitle = [w.wikiTitle substringToIndex:openParen.location];
        NSRange compRange = NSMakeRange(openParen.location + 2, w.wikiTitle.length - openParen.location - 3);
        w.composerName = [w.wikiTitle substringWithRange:compRange];
    } else {
        w.displayTitle = w.wikiTitle;
        w.composerName = @"";
    }
    return w;
}

@end

@implementation IMSLPScoreFile

- (NSString *)fileExtension {
    return self.fileName.pathExtension.lowercaseString ?: @"";
}

- (BOOL)isPDF {
    return [self.fileExtension isEqualToString:@"pdf"];
}

@end

@implementation IMSLPScoreSection

- (instancetype)init {
    self = [super init];
    if (self) {
        _files = [NSMutableArray array];
    }
    return self;
}

@end

@implementation IMSLPWorkDetail
@end

@implementation IMSLPLibraryEntry

- (NSDictionary *)toDictionary {
    return @{
        @"entryID": self.entryID ?: @"",
        @"workTitle": self.workTitle ?: @"",
        @"composerName": self.composerName ?: @"",
        @"scoreDescription": self.scoreDescription ?: @"",
        @"publisherInfo": self.publisherInfo ?: @"",
        @"originalFileName": self.originalFileName ?: @"",
        @"localFileName": self.localFileName ?: @"",
        @"addedAt": @(self.addedAt),
        @"lastPage": @(self.lastPage),
        @"isFavorite": @(self.isFavorite),
    };
}

+ (nullable instancetype)fromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    NSString *local = dict[@"localFileName"];
    if (![local isKindOfClass:[NSString class]] || local.length == 0) return nil;
    IMSLPLibraryEntry *e = [IMSLPLibraryEntry new];
    e.entryID = [dict[@"entryID"] isKindOfClass:[NSString class]] ? dict[@"entryID"] : [[NSUUID UUID] UUIDString];
    e.workTitle = [dict[@"workTitle"] isKindOfClass:[NSString class]] ? dict[@"workTitle"] : local;
    e.composerName = [dict[@"composerName"] isKindOfClass:[NSString class]] ? dict[@"composerName"] : @"";
    e.scoreDescription = [dict[@"scoreDescription"] isKindOfClass:[NSString class]] ? dict[@"scoreDescription"] : @"";
    e.publisherInfo = [dict[@"publisherInfo"] isKindOfClass:[NSString class]] ? dict[@"publisherInfo"] : @"";
    e.originalFileName = [dict[@"originalFileName"] isKindOfClass:[NSString class]] ? dict[@"originalFileName"] : @"";
    e.localFileName = local;
    e.addedAt = [dict[@"addedAt"] doubleValue];
    e.lastPage = [dict[@"lastPage"] integerValue];
    e.isFavorite = [dict[@"isFavorite"] boolValue];
    return e;
}

@end

#pragma mark - IMSLPWikiParser

@implementation IMSLPWikiParser

static NSString *trimStr(NSString *s) {
    if (!s) return @"";
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *replaceSimpleTemplate(NSString *tplContent) {
    NSArray<NSString *> *parts = [tplContent componentsSeparatedByString:@"|"];
    if (parts.count == 0) return @"";
    NSString *name = trimStr(parts[0]);
    NSString *lower = name.lowercaseString;

    if ([lower isEqualToString:@"flat"] || [lower isEqualToString:@"b"]) return @"♭";
    if ([lower isEqualToString:@"sharp"] || [lower isEqualToString:@"#"]) return @"♯";
    if ([lower isEqualToString:@"natural"]) return @"♮";
    if ([lower isEqualToString:@"fe"]) return @"First Edition";
    if ([lower isEqualToString:@"mssau"]) {
        NSString *yr = (parts.count > 1 && trimStr(parts[1]).length > 0) ? trimStr(parts[1]) : @"";
        return yr.length > 0 ? [NSString stringWithFormat:@"Autograph Manuscript (%@)", yr] : @"Autograph Manuscript";
    }
    if ([lower isEqualToString:@"hmb"]) {
        return parts.count > 1 ? trimStr(parts[1]) : @"";
    }
    if ([lower isEqualToString:@"linked"] || [lower isEqualToString:@"linkarr"] || [lower isEqualToString:@"linkcomp"] || [lower isEqualToString:@"linkname"]) {
        // {{LinkEd|First|Last|...}} or {{LinkEd|Last|First}}
        NSMutableArray *segs = [NSMutableArray array];
        for (NSUInteger i = 1; i < MIN(parts.count, (NSUInteger)3); i++) {
            NSString *p = trimStr(parts[i]);
            if (p.length > 0 && ![p containsString:@"="]) [segs addObject:p];
        }
        return [segs componentsJoinedByString:@" "];
    }
    if ([lower isEqualToString:@"p"]) {
        // {{P|ShortPub|FullPub|City|Year|Year2|Cat|Plate}}
        NSString *pub = (parts.count > 2 && trimStr(parts[2]).length > 0) ? trimStr(parts[2]) : (parts.count > 1 ? trimStr(parts[1]) : @"");
        NSString *city = (parts.count > 3) ? trimStr(parts[3]) : @"";
        NSString *year = (parts.count > 4) ? trimStr(parts[4]) : @"";
        if (year.length == 0 && parts.count > 5) year = trimStr(parts[5]);
        NSMutableArray *out = [NSMutableArray array];
        if (pub.length > 0) [out addObject:pub];
        if (city.length > 0) [out addObject:city];
        if (year.length > 0) [out addObject:year];
        return [out componentsJoinedByString:@", "];
    }
    if ([lower isEqualToString:@"rc"]) {
        // {{RC||Label|City||Year}}
        NSMutableArray *out = [NSMutableArray array];
        for (NSUInteger i = 1; i < parts.count; i++) {
            NSString *p = trimStr(parts[i]);
            if (p.length > 0) [out addObject:p];
        }
        return [out componentsJoinedByString:@", "];
    }
    // Generic fallback: join non-empty arguments after template name, or name itself if none
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger i = 1; i < parts.count; i++) {
        NSString *p = trimStr(parts[i]);
        if (p.length > 0 && ![p containsString:@"="]) [out addObject:p];
    }
    if (out.count > 0) {
        return [out componentsJoinedByString:@" "];
    }
    return @"";
}

+ (NSString *)cleanWikiMarkup:(NSString *)raw {
    if (!raw || raw.length == 0) return @"";
    NSMutableString *s = [raw mutableCopy];

    // Replace <br>, <br/>, <br /> with " · "
    NSRegularExpression *brRe = [NSRegularExpression regularExpressionWithPattern:@"<br\\s*/?>" options:NSRegularExpressionCaseInsensitive error:nil];
    [brRe replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" · "];

    // Strip HTML comments <!-- ... -->
    NSRegularExpression *cmtRe = [NSRegularExpression regularExpressionWithPattern:@"<!--.*?-->" options:NSRegularExpressionDotMatchesLineSeparators error:nil];
    [cmtRe replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@""];

    // Iteratively resolve innermost {{ ... }} templates (max 6 passes)
    for (int pass = 0; pass < 6; pass++) {
        NSRange open = [s rangeOfString:@"{{" options:NSBackwardsSearch];
        if (open.location == NSNotFound) break;
        BOOL changed = NO;
        NSUInteger searchEnd = s.length;
        while (searchEnd > 0) {
            NSRange o = [s rangeOfString:@"{{" options:NSBackwardsSearch range:NSMakeRange(0, searchEnd)];
            if (o.location == NSNotFound) break;
            NSRange c = [s rangeOfString:@"}}" options:0 range:NSMakeRange(o.location + 2, s.length - (o.location + 2))];
            if (c.location != NSNotFound) {
                NSString *inner = [s substringWithRange:NSMakeRange(o.location + 2, c.location - (o.location + 2))];
                if ([inner rangeOfString:@"{{"].location == NSNotFound) {
                    NSString *rep = replaceSimpleTemplate(inner);
                    [s replaceCharactersInRange:NSMakeRange(o.location, (c.location + 2) - o.location) withString:rep];
                    changed = YES;
                }
            }
            searchEnd = o.location;
        }
        if (!changed) break;
    }

    // Resolve [[Target|Display]] -> Display, [[Target]] -> Target
    NSRegularExpression *linkPipe = [NSRegularExpression regularExpressionWithPattern:@"\\[\\[[^\\]|]+\\|([^\\]]+)\\]\\]" options:0 error:nil];
    [linkPipe replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"$1"];
    NSRegularExpression *linkPlain = [NSRegularExpression regularExpressionWithPattern:@"\\[\\[([^\\]]+)\\]\\]" options:0 error:nil];
    [linkPlain replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"$1"];

    // Strip remaining HTML tags
    NSRegularExpression *tagRe = [NSRegularExpression regularExpressionWithPattern:@"<[^>]+>" options:0 error:nil];
    [tagRe replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@""];

    // Strip wiki bold/italic quotes '' and '''
    [s replaceOccurrencesOfString:@"'''" withString:@"" options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"''" withString:@"" options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"&nbsp;" withString:@" " options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"&amp;" withString:@"&" options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"&ndash;" withString:@"–" options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"&mdash;" withString:@"—" options:0 range:NSMakeRange(0, s.length)];

    // Collapse multiple spaces
    NSRegularExpression *wsRe = [NSRegularExpression regularExpressionWithPattern:@"\\s+" options:0 error:nil];
    [wsRe replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];

    return trimStr(s);
}

// Parse top-level |Key=Value pairs inside an {{#fte:imslpfile ...}} body (respecting nested {{}} and [[]])
static void commitFieldSegment(NSString *body, NSUInteger startIdx, NSUInteger endIdx, NSMutableDictionary<NSString *, NSString *> *fields) {
    if (startIdx == NSNotFound || endIdx <= startIdx) return;
    NSString *seg = [body substringWithRange:NSMakeRange(startIdx, endIdx - startIdx)];
    NSRange eq = [seg rangeOfString:@"="];
    if (eq.location != NSNotFound) {
        NSString *k = trimStr([seg substringToIndex:eq.location]);
        NSString *v = trimStr([seg substringFromIndex:eq.location + 1]);
        if (k.length > 0) {
            fields[k] = v;
        }
    }
}

static NSDictionary<NSString *, NSString *> *parseTemplateFields(NSString *body) {
    NSMutableDictionary<NSString *, NSString *> *fields = [NSMutableDictionary dictionary];
    NSUInteger len = body.length;
    int braceDepth = 0;
    int bracketDepth = 0;
    NSUInteger segStart = NSNotFound;

    for (NSUInteger i = 0; i < len; i++) {
        unichar c = [body characterAtIndex:i];
        unichar next = (i + 1 < len) ? [body characterAtIndex:i + 1] : 0;
        if (c == '{' && next == '{') { braceDepth++; i++; continue; }
        if (c == '}' && next == '}') { if (braceDepth > 0) braceDepth--; i++; continue; }
        if (c == '[' && next == '[') { bracketDepth++; i++; continue; }
        if (c == ']' && next == ']') { if (bracketDepth > 0) bracketDepth--; i++; continue; }
        if (c == '|' && braceDepth == 0 && bracketDepth == 0) {
            commitFieldSegment(body, segStart, i, fields);
            segStart = i + 1;
        }
    }
    commitFieldSegment(body, segStart, len, fields);
    return fields;
}

+ (IMSLPWorkDetail *)parseWikitext:(NSString *)wikitext wikiTitle:(NSString *)wikiTitle {
    IMSLPWorkSummary *sum = [IMSLPWorkSummary workWithWikiTitle:wikiTitle];
    IMSLPWorkDetail *detail = [IMSLPWorkDetail new];
    detail.wikiTitle = sum.wikiTitle;
    detail.displayTitle = sum.displayTitle;
    detail.composerName = sum.composerName;
    detail.compositionYear = @"";
    detail.keySignature = @"";
    detail.instrumentation = @"";
    detail.movements = @"";

    if (!wikitext || wikitext.length == 0) {
        detail.sections = @[];
        return detail;
    }

    // Extract basic work info fields from *****WORK INFO***** if present
    NSRange infoStart = [wikitext rangeOfString:@"*****WORK INFO*****"];
    if (infoStart.location != NSNotFound) {
        NSString *infoSub = [wikitext substringFromIndex:infoStart.location];
        NSDictionary<NSString *, NSString *> *infoFields = parseTemplateFields(infoSub);
        NSString *yr = infoFields[@"Year/Date of Composition"] ?: infoFields[@"Year of First Publication"] ?: @"";
        NSString *key = infoFields[@"Key"] ?: @"";
        NSString *instr = infoFields[@"Instrumentation"] ?: @"";
        NSString *movs = infoFields[@"Movements/Sections"] ?: @"";
        detail.compositionYear = [self cleanWikiMarkup:yr];
        detail.keySignature = [self cleanWikiMarkup:key];
        detail.instrumentation = [self cleanWikiMarkup:instr];
        detail.movements = [self cleanWikiMarkup:movs];
    }

    // Walk through wikitext tracking section headers (===...===) and {{#fte:imslpfile ...}} blocks
    NSMutableArray<IMSLPScoreSection *> *sections = [NSMutableArray array];
    NSMutableDictionary<NSString *, IMSLPScoreSection *> *sectionMap = [NSMutableDictionary dictionary];

    NSString *currentH3 = IMSLPLoc(@"common_scores");
    NSString *currentH4 = @"";
    NSString *currentH5 = @"";
    BOOL inArrangements = NO;

    NSUInteger len = wikitext.length;
    NSUInteger i = 0;

    while (i < len) {
        // Reset section labels when entering *****FILES***** / *****SCORES*****
        if ([wikitext characterAtIndex:i] == '*' && i + 15 < len) {
            NSString *starCheck = [wikitext substringWithRange:NSMakeRange(i, 15)];
            if ([starCheck isEqualToString:@"*****FILES*****"] || [starCheck isEqualToString:@"*****SCORES****"]) {
                currentH3 = IMSLPLoc(@"common_scores");
                currentH4 = @"";
                currentH5 = @"";
                inArrangements = NO;
                i += 15;
                continue;
            }
        }
        // Check for section header at start of line
        BOOL atLineStart = (i == 0 || [wikitext characterAtIndex:i - 1] == '\n');
        if (atLineStart && [wikitext characterAtIndex:i] == '=') {
            NSRange nl = [wikitext rangeOfString:@"\n" options:0 range:NSMakeRange(i, len - i)];
            NSUInteger lineEnd = (nl.location == NSNotFound) ? len : nl.location;
            NSString *line = trimStr([wikitext substringWithRange:NSMakeRange(i, lineEnd - i)]);
            if ([line hasPrefix:@"====="] && [line hasSuffix:@"====="] && line.length > 10) {
                currentH5 = [self cleanWikiMarkup:trimStr([line substringWithRange:NSMakeRange(5, line.length - 10)])];
                if ([currentH5 hasPrefix:@"*"]) currentH5 = trimStr([currentH5 substringFromIndex:1]);
            } else if ([line hasPrefix:@"===="] && [line hasSuffix:@"===="] && line.length > 8) {
                currentH4 = [self cleanWikiMarkup:trimStr([line substringWithRange:NSMakeRange(4, line.length - 8)])];
                currentH5 = @"";
            } else if ([line hasPrefix:@"==="] && [line hasSuffix:@"==="] && line.length > 6) {
                currentH3 = [self cleanWikiMarkup:trimStr([line substringWithRange:NSMakeRange(3, line.length - 6)])];
                currentH4 = @"";
                currentH5 = @"";
                NSString *l3 = currentH3.lowercaseString;
                inArrangements = ([l3 containsString:@"arrangement"] || [l3 containsString:@"transcription"]);
            }
            i = (nl.location == NSNotFound) ? len : (nl.location + 1);
            continue;
        }

        // Check for {{#fte:imslpfile
        if ([wikitext characterAtIndex:i] == '{' && i + 16 < len) {
            NSString *prefix = [wikitext substringWithRange:NSMakeRange(i, 16)].lowercaseString;
            if ([prefix isEqualToString:@"{{#fte:imslpfile"]) {
                // Find balanced closing }}
                int depth = 1;
                NSUInteger j = i + 2;
                while (j + 1 < len && depth > 0) {
                    unichar c1 = [wikitext characterAtIndex:j];
                    unichar c2 = [wikitext characterAtIndex:j + 1];
                    if (c1 == '{' && c2 == '{') { depth++; j += 2; continue; }
                    if (c1 == '}' && c2 == '}') { depth--; j += 2; continue; }
                    j++;
                }
                if (depth == 0) {
                    NSString *blockBody = [wikitext substringWithRange:NSMakeRange(i + 16, (j - 2) - (i + 16))];
                    NSDictionary<NSString *, NSString *> *fields = parseTemplateFields(blockBody);

                    NSString *pub = [self cleanWikiMarkup:fields[@"Publisher Information"] ?: @""];
                    NSString *editor = [self cleanWikiMarkup:fields[@"Editor"] ?: @""];
                    NSString *copyr = [self cleanWikiMarkup:fields[@"Copyright"] ?: @""];
                    NSString *dateSub = trimStr(fields[@"Date Submitted"] ?: @"");
                    NSString *notes = [self cleanWikiMarkup:fields[@"Misc. Notes"] ?: @""];

                    // Build section label
                    NSMutableArray *secParts = [NSMutableArray array];
                    if (currentH3.length > 0) [secParts addObject:currentH3];
                    if (currentH4.length > 0) [secParts addObject:currentH4];
                    if (currentH5.length > 0) [secParts addObject:currentH5];
                    NSString *secTitle = secParts.count > 0 ? [secParts componentsJoinedByString:@" › "] : IMSLPLoc(@"common_scores");
                    BOOL isArr = inArrangements || [secTitle.lowercaseString containsString:@"arrangement"] || [secTitle.lowercaseString containsString:@"transcription"];

                    // Extract File Name 1..40
                    for (int idx = 1; idx <= 40; idx++) {
                        NSString *fnKey = [NSString stringWithFormat:@"File Name %d", idx];
                        NSString *fn = trimStr(fields[fnKey] ?: @"");
                        if (fn.length == 0) {
                            if (idx > 1) break;
                            continue;
                        }
                        NSString *descKey = [NSString stringWithFormat:@"File Description %d", idx];
                        NSString *desc = [self cleanWikiMarkup:fields[descKey] ?: @""];
                        if (desc.length == 0) desc = IMSLPLoc(@"common_score");

                        IMSLPScoreFile *sf = [IMSLPScoreFile new];
                        sf.fileName = fn;
                        sf.fileDescription = desc;
                        sf.publisherInfo = pub;
                        sf.editor = editor;
                        sf.copyright = copyr;
                        sf.dateSubmitted = dateSub;
                        sf.miscNotes = notes;
                        sf.sectionName = secTitle;
                        sf.isArrangement = isArr;

                        IMSLPScoreSection *sec = sectionMap[secTitle];
                        if (!sec) {
                            sec = [IMSLPScoreSection new];
                            sec.title = secTitle;
                            sec.isArrangement = isArr;
                            sectionMap[secTitle] = sec;
                            [sections addObject:sec];
                        }
                        [sec.files addObject:sf];
                    }
                }
                i = j;
                continue;
            }
        }
        i++;
    }

    detail.sections = sections;
    return detail;
}

@end
