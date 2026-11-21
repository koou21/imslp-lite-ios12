#import "ScoreDownloadViewController.h"
#import "IMSLPAPIClient.h"
#import "LibraryStore.h"
#import "Theme.h"
#import <WebKit/WebKit.h>

@interface ScoreDownloadViewController () <WKNavigationDelegate, WKUIDelegate, NSURLSessionDownloadDelegate>
@property (nonatomic, strong) IMSLPScoreFile *scoreFile;
@property (nonatomic, strong) IMSLPWorkDetail *workDetail;
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) UIView *statusBanner;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIProgressView *progressView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *lookupTask;
@property (nonatomic, strong, nullable) NSURLSession *downloadSession;
@property (nonatomic, strong, nullable) NSURLSessionDownloadTask *downloadTask;
@property (nonatomic, assign) BOOL isDownloadingPDF;
@property (nonatomic, copy, nullable) NSString *lastPageURL;
@end

@implementation ScoreDownloadViewController

- (instancetype)initWithScoreFile:(IMSLPScoreFile *)scoreFile
                       workDetail:(IMSLPWorkDetail *)workDetail {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _scoreFile = scoreFile;
        _workDetail = workDetail;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Download IMSLP";
    self.view.backgroundColor = [IMSLPTheme backgroundColor];

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Cancelar"
                                                                             style:UIBarButtonItemStylePlain
                                                                            target:self
                                                                            action:@selector(cancelTapped)];

    // Top status banner
    CGFloat bannerH = 54.0;
    self.statusBanner = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, bannerH)];
    self.statusBanner.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.statusBanner.backgroundColor = [IMSLPTheme secondaryBackgroundColor];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:[IMSLPTheme isDarkMode] ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray];
    self.spinner.frame = CGRectMake(14, 15, 22, 22);
    [self.spinner startAnimating];
    [self.statusBanner addSubview:self.spinner];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(44, 6, self.view.bounds.size.width - 58, 36)];
    self.statusLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.statusLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    self.statusLabel.textColor = [IMSLPTheme primaryTextColor];
    self.statusLabel.numberOfLines = 2;
    self.statusLabel.text = @"Localizando partitura no IMSLP...";
    [self.statusBanner addSubview:self.statusLabel];

    self.progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.progressView.frame = CGRectMake(0, bannerH - 3, self.view.bounds.size.width, 3);
    self.progressView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.progressView.progressTintColor = [IMSLPTheme accentColor];
    self.progressView.hidden = YES;
    [self.statusBanner addSubview:self.progressView];

    [self.view addSubview:self.statusBanner];

    // Lightweight WKWebView (loads ONLY IMSLP's official disclaimer/download page, never the heavy wiki pages!)
    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    cfg.websiteDataStore = [WKWebsiteDataStore defaultDataStore];
    cfg.allowsInlineMediaPlayback = NO;

    self.webView = [[WKWebView alloc] initWithFrame:CGRectMake(0, bannerH, self.view.bounds.size.width, self.view.bounds.size.height - bannerH)
                                      configuration:cfg];
    self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    [self.view addSubview:self.webView];

    [self startLookup];
}

- (void)dealloc {
    [self.lookupTask cancel];
    [self.downloadTask cancel];
    [self.downloadSession invalidateAndCancel];
    self.webView.navigationDelegate = nil;
    self.webView.UIDelegate = nil;
}

- (void)cancelTapped {
    [self.lookupTask cancel];
    [self.downloadTask cancel];
    [self.downloadSession invalidateAndCancel];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)startLookup {
    __weak typeof(self) weakSelf = self;
    self.lookupTask = [[IMSLPAPIClient sharedClient] lookupFileIndex:self.scoreFile.fileName completion:^(NSInteger fileIndex, BOOL blocked, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (error || fileIndex <= 0) {
            [self.spinner stopAnimating];
            self.statusLabel.text = error.localizedDescription ?: @"Arquivo não encontrado no IMSLP.";
            return;
        }
        if (blocked) {
            self.statusLabel.text = @"Aviso: este arquivo pode ter restrição de direitos autorais na sua região.";
        } else {
            self.statusLabel.text = @"Aguarde a página oficial de download do IMSLP (toque no link quando aparecer)...";
        }
        NSString *urlStr = [NSString stringWithFormat:@"https://imslp.org/wiki/Special:ImagefromIndex/%ld", (long)fileIndex];
        NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
        [self.webView loadRequest:req];
    }];
}

- (BOOL)isDirectPDFMirrorURL:(NSURL *)url {
    if (!url) return NO;
    NSString *ext = url.pathExtension.lowercaseString;
    NSString *path = url.path.lowercaseString ?: @"";
    if ([ext isEqualToString:@"pdf"] && ([path containsString:@"/files/"] || [path containsString:@"imglnks"])) {
        return YES;
    }
    return NO;
}

#pragma mark - WKUIDelegate

- (nullable WKWebView *)webView:(WKWebView *)webView
 createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
            forNavigationAction:(WKNavigationAction *)navigationAction
                 windowFeatures:(WKWindowFeatures *)windowFeatures {
    // Handle target="_blank" download links inside the same webView
    if (navigationAction.request.URL) {
        [webView loadRequest:navigationAction.request];
    }
    return nil;
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
    if (!self.isDownloadingPDF) {
        [self.spinner startAnimating];
    }
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    self.lastPageURL = webView.URL.absoluteString;
    if (!self.isDownloadingPDF) {
        [self.spinner stopAnimating];
        if ([self.lastPageURL containsString:@"IMSLPDisclaimerAccept"] || [self.lastPageURL containsString:@"ImagefromIndex"]) {
            self.statusLabel.text = @"Siga a contagem/aviso do IMSLP abaixo — o PDF abrirá automaticamente no leitor!";
        }
    }
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *url = navigationAction.request.URL;
    if (!self.isDownloadingPDF && [self isDirectPDFMirrorURL:url]) {
        decisionHandler(WKNavigationActionPolicyCancel);
        [self beginNativePDFDownloadFromURL:url referer:webView.URL.absoluteString];
        return;
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationResponse:(WKNavigationResponse *)navigationResponse decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler {
    NSURLResponse *resp = navigationResponse.response;
    NSString *mime = resp.MIMEType.lowercaseString ?: @"";
    NSString *ext = resp.URL.pathExtension.lowercaseString ?: @"";
    NSString *disp = @"";
    if ([resp isKindOfClass:[NSHTTPURLResponse class]]) {
        NSDictionary *hdrs = ((NSHTTPURLResponse *)resp).allHeaderFields;
        for (NSString *k in hdrs) {
            if ([k.lowercaseString isEqualToString:@"content-disposition"]) {
                disp = [hdrs[k] description].lowercaseString;
                break;
            }
        }
    }

    BOOL looksLikePDF = [mime containsString:@"pdf"] ||
                        ([mime containsString:@"octet-stream"] && ([ext isEqualToString:@"pdf"] || [disp containsString:@".pdf"])) ||
                        [disp containsString:@".pdf"];

    if (!self.isDownloadingPDF && looksLikePDF && resp.URL) {
        decisionHandler(WKNavigationResponsePolicyCancel);
        [self beginNativePDFDownloadFromURL:resp.URL referer:self.lastPageURL ?: webView.URL.absoluteString];
        return;
    }
    decisionHandler(WKNavigationResponsePolicyAllow);
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (error.code == NSURLErrorCancelled || error.code == 102 /* Frame load interrupted by policy cancel */) {
        return;
    }
    if (!self.isDownloadingPDF) {
        [self.spinner stopAnimating];
        self.statusLabel.text = [NSString stringWithFormat:@"Erro ao carregar página: %@", error.localizedDescription];
    }
}

#pragma mark - Native PDF Download with Progress

- (void)beginNativePDFDownloadFromURL:(NSURL *)pdfURL referer:(nullable NSString *)referer {
    self.isDownloadingPDF = YES;
    [self.spinner startAnimating];
    self.progressView.hidden = NO;
    self.progressView.progress = 0.0;
    self.statusLabel.text = @"Baixando PDF para sua biblioteca offline...";

    // Grab current WKWebView cookies so IMSLP mirror / member auth works seamlessly
    WKHTTPCookieStore *cookieStore = self.webView.configuration.websiteDataStore.httpCookieStore;
    [cookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:pdfURL];
        req.timeoutInterval = 45.0;
        if (referer.length > 0) {
            [req setValue:referer forHTTPHeaderField:@"Referer"];
        }
        NSDictionary<NSString *, NSString *> *cookieHeaders = [NSHTTPCookie requestHeaderFieldsWithCookies:cookies];
        for (NSString *k in cookieHeaders) {
            [req setValue:cookieHeaders[k] forHTTPHeaderField:k];
        }

        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 45.0;
        self.downloadSession = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:[NSOperationQueue mainQueue]];
        self.downloadTask = [self.downloadSession downloadTaskWithRequest:req];
        [self.downloadTask resume];
    }];
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    double mb = (double)totalBytesWritten / (1024.0 * 1024.0);
    if (totalBytesExpectedToWrite > 0) {
        float pct = (float)totalBytesWritten / (float)totalBytesExpectedToWrite;
        double totalMB = (double)totalBytesExpectedToWrite / (1024.0 * 1024.0);
        self.progressView.progress = pct;
        self.statusLabel.text = [NSString stringWithFormat:@"Baixando PDF... %.1f MB / %.1f MB", mb, totalMB];
    } else {
        self.statusLabel.text = [NSString stringWithFormat:@"Baixando PDF... %.1f MB", mb];
    }
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    NSError *saveErr = nil;
    IMSLPLibraryEntry *entry = [[LibraryStore sharedStore] saveDownloadedPDFAtTempURL:location
                                                                            workTitle:self.workDetail.displayTitle
                                                                         composerName:self.workDetail.composerName
                                                                     scoreDescription:self.scoreFile.fileDescription
                                                                        publisherInfo:self.scoreFile.publisherInfo
                                                                     originalFileName:self.scoreFile.fileName
                                                                                error:&saveErr];
    [self.downloadSession finishTasksAndInvalidate];
    self.downloadSession = nil;

    if (entry) {
        [self.spinner stopAnimating];
        self.progressView.progress = 1.0;
        self.statusLabel.text = @"Partitura salva! Abrindo leitor...";
        void (^cb)(IMSLPLibraryEntry *) = self.onDownloadComplete;
        [self dismissViewControllerAnimated:YES completion:^{
            if (cb) cb(entry);
        }];
    } else {
        // Not a valid PDF (e.g. mirror returned an HTML confirmation page) -> show user the message
        self.isDownloadingPDF = NO;
        [self.spinner stopAnimating];
        self.progressView.hidden = YES;
        self.statusLabel.text = saveErr.localizedDescription ?: @"Falha ao salvar o PDF. Tente tocar no link novamente.";
    }
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(nullable NSError *)error {
    if (!error || error.code == NSURLErrorCancelled) return;
    self.isDownloadingPDF = NO;
    [self.spinner stopAnimating];
    self.progressView.hidden = YES;
    self.statusLabel.text = [NSString stringWithFormat:@"Erro no download: %@", error.localizedDescription];
    [self.downloadSession finishTasksAndInvalidate];
    self.downloadSession = nil;
}

@end
