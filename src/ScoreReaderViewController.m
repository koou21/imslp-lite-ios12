#import "ScoreReaderViewController.h"
#import "LibraryStore.h"
#import "Theme.h"
#import "Localization.h"
#import <CoreGraphics/CoreGraphics.h>

@interface ScoreReaderViewController () <UIScrollViewDelegate, UITableViewDataSource, UITableViewDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) IMSLPLibraryEntry *entry;

// CoreGraphics PDF engine (dedicated serial render queue, 0 main-thread blocking!)
@property (nonatomic, assign) CGPDFDocumentRef pdfDoc;
@property (nonatomic, assign) NSInteger pageCount;
@property (nonatomic, strong) dispatch_queue_t renderQueue;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, UIImage *> *pageCache;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *inFlightPages;
@property (nonatomic, assign) NSInteger renderGeneration;
@property (nonatomic, assign) CGSize lastRenderBounds;

// Current page & mode
@property (nonatomic, assign) NSInteger currentPage; // 0-based
@property (nonatomic, assign) NSInteger displayModeIndex; // 0=1 Pág, 1=2 Págs, 2=Rolar
@property (nonatomic, assign) NSInteger glareMode; // 0=Normal, 1=Sépia, 2=Baixa
@property (nonatomic, assign) BOOL chromeHidden;

// Single / Two-Up instant reader views
@property (nonatomic, strong) UIScrollView *zoomScrollView;
@property (nonatomic, strong) UIView *pageContainerView;
@property (nonatomic, strong) UIImageView *leftImageView;
@property (nonatomic, strong) UIImageView *rightImageView;
@property (nonatomic, strong) UIActivityIndicatorView *pageSpinner;

// Continuous vertical scroll table view (uses the exact same pre-render cache)
@property (nonatomic, strong) UITableView *continuousTableView;

// Overlays & HUD
@property (nonatomic, strong) UIView *glareOverlay;
@property (nonatomic, strong) UIView *bottomBar;
@property (nonatomic, strong) UILabel *pageLabel;
@property (nonatomic, strong) UISlider *pageSlider;
@property (nonatomic, strong) UIBarButtonItem *favButton;
@property (nonatomic, strong) UIBarButtonItem *modeButton;
@property (nonatomic, strong) UIBarButtonItem *dimButton;
@property (nonatomic, strong) UIBarButtonItem *shareButton;
@end

@implementation ScoreReaderViewController

- (instancetype)initWithLibraryEntry:(IMSLPLibraryEntry *)entry {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _entry = entry;
        self.hidesBottomBarWhenPushed = YES;
        _renderQueue = dispatch_queue_create("com.petrucci.imslplite.pdfrender", DISPATCH_QUEUE_SERIAL);
        _pageCache = [NSMutableDictionary dictionary];
        _inFlightPages = [NSMutableSet set];
        _renderGeneration = 1;

        LibraryStore *store = [LibraryStore sharedStore];
        if (store.twoUpLandscapeDefault) {
            _displayModeIndex = 1;
        } else if (store.continuousScrollDefault) {
            _displayModeIndex = 2;
        } else {
            _displayModeIndex = 0;
        }
        _glareMode = store.invertScoreColorsDefault ? 2 : 0;
    }
    return self;
}

- (void)dealloc {
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    CGPDFDocumentRef doc = _pdfDoc;
    _pdfDoc = NULL;
    if (doc) {
        // Release document safely on the serial renderQueue after any active draw completes
        dispatch_queue_t q = _renderQueue;
        dispatch_async(q, ^{
            CGPDFDocumentRelease(doc);
        });
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.entry.workTitle;
    self.view.backgroundColor = [IMSLPTheme backgroundColor];

    NSURL *pdfURL = [[LibraryStore sharedStore] fileURLForEntry:self.entry];
    self.pdfDoc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)pdfURL);
    self.pageCount = self.pdfDoc ? (NSInteger)CGPDFDocumentGetNumberOfPages(self.pdfDoc) : 0;

    if (self.pageCount <= 0) {
        UILabel *err = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 24, 24)];
        err.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        err.textAlignment = NSTextAlignmentCenter;
        err.numberOfLines = 0;
        err.textColor = [IMSLPTheme secondaryTextColor];
        err.text = IMSLPLoc(@"reader_open_error");
        [self.view addSubview:err];
        [self setupNavigationButtons];
        return;
    }

    self.currentPage = MAX(0, MIN(self.entry.lastPage, self.pageCount - 1));

    [self setupSingleTwoUpViews];
    [self setupContinuousView];

    // Zero-cost reading glare / sepia / dim overlay
    self.glareOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
    self.glareOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.glareOverlay.userInteractionEnabled = NO;
    [self.view addSubview:self.glareOverlay];

    [self setupNavigationButtons];
    [self setupBottomBar];
    [self applyGlareMode];
    [self syncModeUIWithoutRefresh];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if ([LibraryStore sharedStore].keepScreenAwake) {
        [UIApplication sharedApplication].idleTimerDisabled = YES;
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    [self.navigationController setNavigationBarHidden:NO animated:animated];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.pageCount <= 0) return;

    CGSize cur = self.view.bounds.size;
    if (cur.width <= 0 || cur.height <= 0) return;

    // Only invalidate pre-render cache if screen size/orientation genuinely changed significantly (> 40pt)
    if (fabs(cur.width - self.lastRenderBounds.width) > 40.0 ||
        fabs(cur.height - self.lastRenderBounds.height) > 40.0) {
        self.lastRenderBounds = cur;
        [self layoutPageContainer];
        [self invalidateCacheAndRefresh];
    } else {
        [self layoutPageContainer];
    }
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    // Keep only current page(s) in RAM under memory pressure
    [self pruneCacheAroundPage:self.currentPage radius:1];
}

- (BOOL)prefersStatusBarHidden {
    return self.chromeHidden;
}

#pragma mark - UI Setup

- (void)setupSingleTwoUpViews {
    self.zoomScrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.zoomScrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.zoomScrollView.backgroundColor = [IMSLPTheme backgroundColor];
    self.zoomScrollView.delegate = self;
    self.zoomScrollView.minimumZoomScale = 1.0;
    self.zoomScrollView.maximumZoomScale = 3.5;
    self.zoomScrollView.bouncesZoom = YES;
    self.zoomScrollView.showsHorizontalScrollIndicator = NO;
    self.zoomScrollView.showsVerticalScrollIndicator = NO;

    self.pageContainerView = [[UIView alloc] initWithFrame:self.zoomScrollView.bounds];
    self.pageContainerView.backgroundColor = [UIColor clearColor];

    self.leftImageView = [[UIImageView alloc] initWithFrame:self.pageContainerView.bounds];
    self.leftImageView.contentMode = UIViewContentModeScaleAspectFit;
    self.leftImageView.backgroundColor = [UIColor clearColor];

    self.rightImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.rightImageView.contentMode = UIViewContentModeScaleAspectFit;
    self.rightImageView.backgroundColor = [UIColor clearColor];
    self.rightImageView.hidden = YES;

    [self.pageContainerView addSubview:self.leftImageView];
    [self.pageContainerView addSubview:self.rightImageView];
    [self.zoomScrollView addSubview:self.pageContainerView];

    self.pageSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:[IMSLPTheme isDarkMode] ? UIActivityIndicatorViewStyleWhiteLarge : UIActivityIndicatorViewStyleGray];
    self.pageSpinner.hidesWhenStopped = YES;
    self.pageSpinner.center = CGPointMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2);
    self.pageSpinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.zoomScrollView addSubview:self.pageSpinner];

    // INSTANT single tap (NO requireGestureRecognizerToFail delay on left/right page turn edges!)
    UITapGestureRecognizer *instantTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleInstantTap:)];
    instantTap.numberOfTapsRequired = 1;
    instantTap.delegate = self;
    [self.zoomScrollView addGestureRecognizer:instantTap];

    // Double-tap in center to zoom
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
    doubleTap.numberOfTapsRequired = 2;
    doubleTap.delegate = self;
    [self.zoomScrollView addGestureRecognizer:doubleTap];

    // Fast horizontal swipes (only active when not zoomed in)
    UISwipeGestureRecognizer *swipeLeft = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(goNextPage)];
    swipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
    swipeLeft.delegate = self;
    [self.zoomScrollView addGestureRecognizer:swipeLeft];

    UISwipeGestureRecognizer *swipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(goPrevPage)];
    swipeRight.direction = UISwipeGestureRecognizerDirectionRight;
    swipeRight.delegate = self;
    [self.zoomScrollView addGestureRecognizer:swipeRight];

    [self.view addSubview:self.zoomScrollView];
}

- (void)setupContinuousView {
    self.continuousTableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    self.continuousTableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.continuousTableView.backgroundColor = [IMSLPTheme backgroundColor];
    self.continuousTableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.continuousTableView.dataSource = self;
    self.continuousTableView.delegate = self;
    self.continuousTableView.hidden = YES;

    UITapGestureRecognizer *contTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleChrome)];
    contTap.numberOfTapsRequired = 1;
    [self.continuousTableView addGestureRecognizer:contTap];

    [self.view addSubview:self.continuousTableView];
}

- (void)setupNavigationButtons {
    self.favButton = [[UIBarButtonItem alloc] initWithTitle:(self.entry.isFavorite ? @"★" : @"☆")
                                                      style:UIBarButtonItemStylePlain
                                                     target:self
                                                     action:@selector(toggleFavorite)];
    self.modeButton = [[UIBarButtonItem alloc] initWithTitle:IMSLPLoc(@"reader_mode_1p")
                                                       style:UIBarButtonItemStylePlain
                                                      target:self
                                                      action:@selector(cycleDisplayMode)];
    self.dimButton = [[UIBarButtonItem alloc] initWithTitle:IMSLPLoc(@"reader_light_normal")
                                                      style:UIBarButtonItemStylePlain
                                                     target:self
                                                     action:@selector(cycleGlareMode)];
    self.shareButton = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction
                                                                     target:self
                                                                     action:@selector(sharePDF)];
    self.navigationItem.rightBarButtonItems = @[self.shareButton, self.favButton, self.dimButton, self.modeButton];
}

- (void)setupBottomBar {
    CGFloat barH = 54.0;
    self.bottomBar = [[UIView alloc] initWithFrame:CGRectMake(0, self.view.bounds.size.height - barH, self.view.bounds.size.width, barH)];
    self.bottomBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.bottomBar.backgroundColor = [[IMSLPTheme secondaryBackgroundColor] colorWithAlphaComponent:0.94];

    UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.bottomBar.bounds.size.width, 0.5)];
    sep.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    sep.backgroundColor = [IMSLPTheme separatorColor];
    [self.bottomBar addSubview:sep];

    UIButton *jumpBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    jumpBtn.frame = CGRectMake(10, 9, 76, 36);
    [jumpBtn setTitle:IMSLPLoc(@"reader_jump_btn") forState:UIControlStateNormal];
    jumpBtn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    [jumpBtn setTitleColor:[IMSLPTheme accentColor] forState:UIControlStateNormal];
    [jumpBtn addTarget:self action:@selector(promptJumpToPage) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:jumpBtn];

    self.pageLabel = [[UILabel alloc] initWithFrame:CGRectMake(self.bottomBar.bounds.size.width - 102, 9, 90, 36)];
    self.pageLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.pageLabel.textAlignment = NSTextAlignmentRight;
    self.pageLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.5 weight:UIFontWeightSemibold];
    self.pageLabel.textColor = [IMSLPTheme primaryTextColor];
    [self.bottomBar addSubview:self.pageLabel];

    self.pageSlider = [[UISlider alloc] initWithFrame:CGRectMake(92, 11, self.bottomBar.bounds.size.width - 200, 32)];
    self.pageSlider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.pageSlider.minimumValue = 0;
    self.pageSlider.maximumValue = MAX(0, (float)(self.pageCount - 1));
    self.pageSlider.minimumTrackTintColor = [IMSLPTheme accentColor];
    self.pageSlider.continuous = YES;
    [self.pageSlider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.bottomBar addSubview:self.pageSlider];

    [self.view addSubview:self.bottomBar];
}

- (void)layoutPageContainer {
    CGSize sz = self.zoomScrollView.bounds.size;
    if (sz.width <= 0 || sz.height <= 0) return;
    if (self.zoomScrollView.zoomScale != 1.0) return;

    self.pageContainerView.frame = CGRectMake(0, 0, sz.width, sz.height);
    self.zoomScrollView.contentSize = sz;

    if (self.displayModeIndex == 1 && self.pageCount > 1) {
        // Two-up side-by-side spread
        CGFloat gap = 6.0;
        CGFloat halfW = floor((sz.width - gap) / 2.0);
        self.leftImageView.frame = CGRectMake(0, 0, halfW, sz.height);
        self.rightImageView.frame = CGRectMake(halfW + gap, 0, halfW, sz.height);
        self.rightImageView.hidden = NO;
    } else {
        self.leftImageView.frame = CGRectMake(0, 0, sz.width, sz.height);
        self.rightImageView.frame = CGRectZero;
        self.rightImageView.hidden = YES;
    }
}

#pragma mark - Fast CoreGraphics Pre-Render Engine

- (CGSize)targetPixelSizeForSinglePage {
    CGSize bounds = self.view.bounds.size;
    if (bounds.width <= 0 || bounds.height <= 0) {
        bounds = [UIScreen mainScreen].bounds.size;
    }
    CGFloat scale = [UIScreen mainScreen].scale;
    CGFloat ptW = (self.displayModeIndex == 1) ? (bounds.width * 0.5) : bounds.width;
    CGFloat ptH = bounds.height;
    CGFloat pxW = MIN(ptW * scale, 1536.0);
    CGFloat pxH = MIN(ptH * scale, 2048.0);
    return CGSizeMake(MAX(pxW, 400.0), MAX(pxH, 500.0));
}

static UIImage *renderPDFPageBitmap(CGPDFDocumentRef doc, NSInteger pageIndex0, CGSize maxPixels, CGFloat screenScale) {
    if (!doc) return nil;
    CGPDFPageRef page = CGPDFDocumentGetPage(doc, (size_t)(pageIndex0 + 1));
    if (!page) return nil;

    CGRect cropBox = CGPDFPageGetBoxRect(page, kCGPDFCropBox);
    if (cropBox.size.width <= 0 || cropBox.size.height <= 0) {
        cropBox = CGPDFPageGetBoxRect(page, kCGPDFMediaBox);
    }
    if (cropBox.size.width <= 0 || cropBox.size.height <= 0) return nil;

    int rot = CGPDFPageGetRotationAngle(page);
    rot = ((rot % 360) + 360) % 360;
    BOOL swapped = (rot == 90 || rot == 270);
    CGFloat pdfW = swapped ? cropBox.size.height : cropBox.size.width;
    CGFloat pdfH = swapped ? cropBox.size.width : cropBox.size.height;

    CGFloat fitScale = MIN(maxPixels.width / pdfW, maxPixels.height / pdfH);
    size_t pixW = (size_t)MAX(1, round(pdfW * fitScale));
    size_t pixH = (size_t)MAX(1, round(pdfH * fitScale));

    // Native Apple GPU BGRA (no alpha) -> 0ms main-thread display!
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGBitmapInfo info = kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst;
    CGContextRef ctx = CGBitmapContextCreate(NULL, pixW, pixH, 8, 0, cs, info);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;

    // White sheet-music paper background
    CGContextSetRGBFillColor(ctx, 1.0, 1.0, 1.0, 1.0);
    CGContextFillRect(ctx, CGRectMake(0, 0, (CGFloat)pixW, (CGFloat)pixH));

    // High-clarity interpolation for sharp staff lines & noteheads
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextSetRenderingIntent(ctx, kCGRenderingIntentDefault);

    // Center, scale up/down to exact Retina pixel size, apply PDF rotation & cropBox
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, (CGFloat)pixW * 0.5, (CGFloat)pixH * 0.5);
    CGContextScaleCTM(ctx, fitScale, fitScale);
    if (rot != 0) {
        CGContextRotateCTM(ctx, -(CGFloat)rot * (CGFloat)M_PI / 180.0);
    }
    CGContextTranslateCTM(ctx, -CGRectGetMidX(cropBox), -CGRectGetMidY(cropBox));
    CGContextClipToRect(ctx, cropBox);
    CGContextDrawPDFPage(ctx, page);
    CGContextRestoreGState(ctx);

    CGImageRef cgImg = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    if (!cgImg) return nil;

    UIImage *img = [UIImage imageWithCGImage:cgImg scale:screenScale orientation:UIImageOrientationUp];
    CGImageRelease(cgImg);
    return img;
}

- (void)requestPageRender:(NSInteger)pageIndex {
    if (pageIndex < 0 || pageIndex >= self.pageCount) return;
    NSNumber *key = @(pageIndex);
    if (self.pageCache[key] != nil || [self.inFlightPages containsObject:key]) {
        return;
    }
    [self.inFlightPages addObject:key];

    NSInteger gen = self.renderGeneration;
    CGSize targetPx = [self targetPixelSizeForSinglePage];
    CGFloat screenScale = [UIScreen mainScreen].scale;
    CGPDFDocumentRef doc = self.pdfDoc;

    __weak typeof(self) weakSelf = self;
    dispatch_async(self.renderQueue, ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || gen != self.renderGeneration) return;
        UIImage *img = renderPDFPageBitmap(doc, pageIndex, targetPx, screenScale);
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) s = weakSelf;
            if (!s) return;
            [s.inFlightPages removeObject:key];
            if (gen != s.renderGeneration || !img) return;
            s.pageCache[key] = img;
            [s onPageImageReady:pageIndex image:img];
        });
    });
}

- (void)onPageImageReady:(NSInteger)pageIndex image:(UIImage *)img {
    if (self.displayModeIndex == 2) {
        NSIndexPath *ip = [NSIndexPath indexPathForRow:pageIndex inSection:0];
        UITableViewCell *cell = [self.continuousTableView cellForRowAtIndexPath:ip];
        if (cell) {
            UIImageView *iv = (UIImageView *)[cell.contentView viewWithTag:501];
            iv.image = img;
        }
        return;
    }

    if (pageIndex == self.currentPage) {
        self.leftImageView.image = img;
        [self.pageSpinner stopAnimating];
    } else if (self.displayModeIndex == 1 && pageIndex == self.currentPage + 1) {
        self.rightImageView.image = img;
    }
}

- (void)pruneCacheAroundPage:(NSInteger)centerPage radius:(NSInteger)radius {
    NSInteger minKeep = centerPage - radius;
    NSInteger maxKeep = centerPage + radius + 1;
    NSArray<NSNumber *> *keys = [self.pageCache.allKeys copy];
    for (NSNumber *k in keys) {
        NSInteger p = k.integerValue;
        if (p < minKeep || p > maxKeep) {
            [self.pageCache removeObjectForKey:k];
        }
    }
}

- (void)invalidateCacheAndRefresh {
    self.renderGeneration++;
    [self.pageCache removeAllObjects];
    [self.inFlightPages removeAllObjects];
    if (self.displayModeIndex == 2) {
        [self.continuousTableView reloadData];
        [self scrollContinuousToCurrentPageAnimated:NO];
    } else {
        [self displayCurrentPageInstant];
    }
}

#pragma mark - Instant Page Display & Pre-Render Window

- (void)displayCurrentPageInstant {
    if (self.pageCount <= 0) return;
    if (self.currentPage < 0) self.currentPage = 0;
    if (self.currentPage >= self.pageCount) self.currentPage = self.pageCount - 1;

    // Reset zoom smoothly on page turn
    if (self.zoomScrollView.zoomScale != 1.0) {
        self.zoomScrollView.zoomScale = 1.0;
        [self layoutPageContainer];
    }

    // Current page (instant if pre-rendered!)
    UIImage *leftImg = self.pageCache[@(self.currentPage)];
    if (leftImg) {
        self.leftImageView.image = leftImg;
        [self.pageSpinner stopAnimating];
    } else {
        self.leftImageView.image = nil;
        [self.pageSpinner startAnimating];
        [self requestPageRender:self.currentPage];
    }

    // Second page if in 2-Page Spread mode
    if (self.displayModeIndex == 1) {
        NSInteger rightPage = self.currentPage + 1;
        if (rightPage < self.pageCount) {
            UIImage *rightImg = self.pageCache[@(rightPage)];
            self.rightImageView.image = rightImg;
            if (!rightImg) [self requestPageRender:rightPage];
        } else {
            self.rightImageView.image = nil;
        }
    }

    // PRIORITY PRE-RENDER WINDOW for musicians:
    // Forward pages FIRST (N+1, N+2, N+3) so turning pages while playing is ALWAYS 0ms!
    // Then backward pages (N-1, N-2) so going back is also 0ms!
    NSInteger step = (self.displayModeIndex == 1) ? 2 : 1;
    [self requestPageRender:self.currentPage + step];
    if (step == 2) [self requestPageRender:self.currentPage + step + 1];
    [self requestPageRender:self.currentPage + step * 2];
    [self requestPageRender:self.currentPage - step];
    if (step == 2) [self requestPageRender:self.currentPage - step + 1];

    // Keep sliding window compact (~6 pages max -> safe on 1 GB RAM iPad mini 3)
    [self pruneCacheAroundPage:self.currentPage radius:(step == 2 ? 4 : 2)];

    [self updatePageIndicator];
}

- (void)goNextPage {
    if (self.displayModeIndex == 2) return;
    NSInteger step = (self.displayModeIndex == 1) ? 2 : 1;
    NSInteger target = self.currentPage + step;
    if (target >= self.pageCount) return;
    self.currentPage = target;
    [self displayCurrentPageInstant];
}

- (void)goPrevPage {
    if (self.displayModeIndex == 2) return;
    NSInteger step = (self.displayModeIndex == 1) ? 2 : 1;
    NSInteger target = MAX(0, self.currentPage - step);
    if (target == self.currentPage) return;
    self.currentPage = target;
    [self displayCurrentPageInstant];
}

- (void)updatePageIndicator {
    if (self.displayModeIndex == 1 && self.currentPage + 1 < self.pageCount) {
        self.pageLabel.text = [NSString stringWithFormat:@"%ld–%ld / %ld",
                               (long)(self.currentPage + 1),
                               (long)(self.currentPage + 2),
                               (long)self.pageCount];
    } else {
        self.pageLabel.text = [NSString stringWithFormat:@"%ld / %ld",
                               (long)(self.currentPage + 1),
                               (long)self.pageCount];
    }
    self.pageSlider.value = (float)self.currentPage;
    [[LibraryStore sharedStore] updateLastPage:self.currentPage forEntry:self.entry];
}

#pragma mark - Modes & Controls

- (void)syncModeUIWithoutRefresh {
    if (self.displayModeIndex == 0) {
        self.modeButton.title = IMSLPLoc(@"reader_mode_1p");
        self.zoomScrollView.hidden = NO;
        self.continuousTableView.hidden = YES;
    } else if (self.displayModeIndex == 1) {
        self.modeButton.title = IMSLPLoc(@"reader_mode_2p");
        self.zoomScrollView.hidden = NO;
        self.continuousTableView.hidden = YES;
    } else {
        self.modeButton.title = IMSLPLoc(@"reader_mode_scroll");
        self.zoomScrollView.hidden = YES;
        self.continuousTableView.hidden = NO;
    }
    [self updatePageIndicator];
}

- (void)applyDisplayMode {
    [self syncModeUIWithoutRefresh];
    [self layoutPageContainer];
    [self invalidateCacheAndRefresh];
}

- (void)applyGlareMode {
    if (self.glareMode == 0) {
        self.glareOverlay.backgroundColor = [UIColor clearColor];
        self.dimButton.title = IMSLPLoc(@"reader_light_normal");
    } else if (self.glareMode == 1) {
        self.glareOverlay.backgroundColor = [UIColor colorWithRed:0.92 green:0.84 blue:0.65 alpha:0.22];
        self.dimButton.title = IMSLPLoc(@"reader_light_sepia");
    } else {
        self.glareOverlay.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.32];
        self.dimButton.title = IMSLPLoc(@"reader_light_dim");
    }
}

- (void)cycleDisplayMode {
    self.displayModeIndex = (self.displayModeIndex + 1) % 3;
    [self applyDisplayMode];
}

- (void)cycleGlareMode {
    self.glareMode = (self.glareMode + 1) % 3;
    [self applyGlareMode];
}

- (void)toggleFavorite {
    [[LibraryStore sharedStore] toggleFavoriteForEntry:self.entry];
    self.favButton.title = self.entry.isFavorite ? @"★" : @"☆";
}

- (void)sharePDF {
    NSURL *pdfURL = [[LibraryStore sharedStore] fileURLForEntry:self.entry];
    UIActivityViewController *act = [[UIActivityViewController alloc] initWithActivityItems:@[pdfURL] applicationActivities:nil];
    if (act.popoverPresentationController) {
        act.popoverPresentationController.barButtonItem = self.shareButton;
    }
    [self presentViewController:act animated:YES completion:nil];
}

- (void)promptJumpToPage {
    UIAlertController *al = [UIAlertController alertControllerWithTitle:IMSLPLoc(@"reader_jump_title")
                                                                message:[NSString stringWithFormat:IMSLPLoc(@"reader_jump_msg_fmt"), (long)self.pageCount]
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [al addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.keyboardType = UIKeyboardTypeNumberPad;
        tf.placeholder = [NSString stringWithFormat:@"%ld", (long)(self.currentPage + 1)];
    }];
    [al addAction:[UIAlertAction actionWithTitle:IMSLPLoc(@"common_cancel") style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [al addAction:[UIAlertAction actionWithTitle:IMSLPLoc(@"common_go") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        NSInteger p = [al.textFields.firstObject.text integerValue] - 1;
        if (p >= 0 && p < self.pageCount) {
            self.currentPage = p;
            if (self.displayModeIndex == 2) {
                [self scrollContinuousToCurrentPageAnimated:NO];
                [self updatePageIndicator];
            } else {
                [self displayCurrentPageInstant];
            }
        }
    }]];
    [self presentViewController:al animated:YES completion:nil];
}

- (void)sliderChanged:(UISlider *)slider {
    NSInteger idx = (NSInteger)roundf(slider.value);
    if (idx < 0 || idx >= self.pageCount || idx == self.currentPage) return;
    self.currentPage = idx;
    if (self.displayModeIndex == 2) {
        [self scrollContinuousToCurrentPageAnimated:NO];
        [self updatePageIndicator];
    } else {
        // Bump generation if jumping far so stale background renders yield immediately
        if (!self.pageCache[@(idx)]) {
            self.renderGeneration++;
            [self.inFlightPages removeAllObjects];
        }
        [self displayCurrentPageInstant];
    }
}

#pragma mark - Instant Touch / Gestures

- (void)handleInstantTap:(UITapGestureRecognizer *)gr {
    CGPoint pt = [gr locationInView:self.zoomScrollView];
    CGFloat w = self.zoomScrollView.bounds.size.width;
    // Left 25% / Right 25% -> 0ms instant page turn with ZERO double-tap delay!
    if (self.zoomScrollView.zoomScale <= 1.02) {
        if (pt.x < w * 0.25) {
            [self goPrevPage];
            return;
        }
        if (pt.x > w * 0.75) {
            [self goNextPage];
            return;
        }
    }
    [self toggleChrome];
}

- (void)handleDoubleTap:(UITapGestureRecognizer *)gr {
    CGPoint pt = [gr locationInView:self.zoomScrollView];
    CGFloat w = self.zoomScrollView.bounds.size.width;
    // Ignore double-tap on page-turn edges so rapid page turns never accidentally zoom!
    if (pt.x < w * 0.25 || pt.x > w * 0.75) return;

    if (self.zoomScrollView.zoomScale > 1.05) {
        [self.zoomScrollView setZoomScale:1.0 animated:YES];
    } else {
        CGPoint p = [gr locationInView:self.pageContainerView];
        CGFloat z = 2.0;
        CGFloat zw = self.zoomScrollView.bounds.size.width / z;
        CGFloat zh = self.zoomScrollView.bounds.size.height / z;
        [self.zoomScrollView zoomToRect:CGRectMake(p.x - zw / 2.0, p.y - zh / 2.0, zw, zh) animated:YES];
    }
}

- (void)toggleChrome {
    self.chromeHidden = !self.chromeHidden;
    [self.navigationController setNavigationBarHidden:self.chromeHidden animated:YES];
    [self setNeedsStatusBarAppearanceUpdate];
    [UIView animateWithDuration:0.18 animations:^{
        self.bottomBar.alpha = self.chromeHidden ? 0.0 : 1.0;
    }];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if ([gestureRecognizer isKindOfClass:[UISwipeGestureRecognizer class]]) {
        return self.zoomScrollView.zoomScale <= 1.02;
    }
    return YES;
}

#pragma mark - UIScrollViewDelegate (Zoom)

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return (scrollView == self.zoomScrollView) ? self.pageContainerView : nil;
}

#pragma mark - Continuous Vertical Scroll (UITableView)

- (void)scrollContinuousToCurrentPageAnimated:(BOOL)animated {
    if (self.currentPage >= 0 && self.currentPage < self.pageCount) {
        NSIndexPath *ip = [NSIndexPath indexPathForRow:self.currentPage inSection:0];
        [self.continuousTableView scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionTop animated:animated];
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.pageCount;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat w = tableView.bounds.size.width > 0 ? tableView.bounds.size.width : 768.0;
    // Standard sheet music aspect ratio ~1.36 (A4/Letter portrait), clamped nicely
    return floor(w * 1.35) + 8.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"PDFPageCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectInset(cell.contentView.bounds, 0, 4)];
        iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.tag = 501;
        [cell.contentView addSubview:iv];
    }
    NSInteger p = indexPath.row;
    UIImageView *iv = (UIImageView *)[cell.contentView viewWithTag:501];
    UIImage *img = self.pageCache[@(p)];
    iv.image = img;
    if (!img) [self requestPageRender:p];
    // Pre-render next 2 pages ahead of scroll
    [self requestPageRender:p + 1];
    [self requestPageRender:p + 2];
    [self pruneCacheAroundPage:p radius:3];
    return cell;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView != self.continuousTableView) return;
    NSArray<NSIndexPath *> *vis = self.continuousTableView.indexPathsForVisibleRows;
    if (vis.count > 0) {
        NSInteger topPage = vis.firstObject.row;
        if (topPage != self.currentPage) {
            self.currentPage = topPage;
            [self updatePageIndicator];
        }
    }
}

@end
