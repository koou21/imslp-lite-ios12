#import "ScoreReaderViewController.h"
#import "LibraryStore.h"
#import "Theme.h"
#import <PDFKit/PDFKit.h>

@interface ScoreReaderViewController () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) IMSLPLibraryEntry *entry;
@property (nonatomic, strong) PDFView *pdfView;
@property (nonatomic, strong) PDFDocument *pdfDoc;
@property (nonatomic, strong) UIView *glareOverlay;
@property (nonatomic, strong) UIView *bottomBar;
@property (nonatomic, strong) UILabel *pageLabel;
@property (nonatomic, strong) UISlider *pageSlider;
@property (nonatomic, strong) PDFThumbnailView *thumbnailView;
@property (nonatomic, strong) UIBarButtonItem *favButton;
@property (nonatomic, strong) UIBarButtonItem *modeButton;
@property (nonatomic, strong) UIBarButtonItem *dimButton;
@property (nonatomic, strong) UIBarButtonItem *shareButton;
@property (nonatomic, assign) BOOL chromeHidden;
@property (nonatomic, assign) BOOL thumbsVisible;
@property (nonatomic, assign) NSInteger displayModeIndex; // 0=Single, 1=Continuous, 2=TwoUp
@property (nonatomic, assign) NSInteger glareMode; // 0=Normal, 1=Warm Paper, 2=Dimmed Night
@end

@implementation ScoreReaderViewController

- (instancetype)initWithLibraryEntry:(IMSLPLibraryEntry *)entry {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _entry = entry;
        self.hidesBottomBarWhenPushed = YES;
        LibraryStore *store = [LibraryStore sharedStore];
        if (store.twoUpLandscapeDefault) {
            _displayModeIndex = 2;
        } else if (store.continuousScrollDefault) {
            _displayModeIndex = 1;
        } else {
            _displayModeIndex = 0;
        }
        _glareMode = store.invertScoreColorsDefault ? 2 : 0;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.entry.workTitle;
    self.view.backgroundColor = [IMSLPTheme backgroundColor];

    // Load PDFDocument
    NSURL *pdfURL = [[LibraryStore sharedStore] fileURLForEntry:self.entry];
    self.pdfDoc = [[PDFDocument alloc] initWithURL:pdfURL];

    // PDFView
    self.pdfView = [[PDFView alloc] initWithFrame:self.view.bounds];
    self.pdfView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.pdfView.autoScales = YES;
    self.pdfView.displayDirection = kPDFDisplayDirectionHorizontal;
    self.pdfView.backgroundColor = [IMSLPTheme backgroundColor];
    self.pdfView.document = self.pdfDoc;
    [self.view addSubview:self.pdfView];

    // Comfortable low-glare / sepia / dim reading overlay (0 GPU/RAM cost on Apple A7)
    self.glareOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
    self.glareOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.glareOverlay.userInteractionEnabled = NO;
    [self.view addSubview:self.glareOverlay];

    // Tap gesture for edge page-turning & center HUD toggle
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    tap.numberOfTapsRequired = 1;
    tap.delegate = self;
    [self.pdfView addGestureRecognizer:tap];

    // Require double-tap zoom not to fight single tap
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
    doubleTap.numberOfTapsRequired = 2;
    [self.pdfView addGestureRecognizer:doubleTap];
    [tap requireGestureRecognizerToFail:doubleTap];

    [self setupNavigationButtons];
    [self setupBottomBar];
    [self applyDisplayMode];
    [self applyGlareMode];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pdfPageDidChange:)
                                                 name:PDFViewPageChangedNotification
                                               object:self.pdfView];

    if (self.pdfDoc && self.pdfDoc.pageCount > 0) {
        NSInteger targetPage = self.entry.lastPage;
        if (targetPage >= 0 && targetPage < (NSInteger)self.pdfDoc.pageCount) {
            PDFPage *p = [self.pdfDoc pageAtIndex:(NSUInteger)targetPage];
            if (p) [self.pdfView goToPage:p];
        }
        [self updatePageIndicator];
    } else {
        UILabel *err = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 24, 24)];
        err.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        err.textAlignment = NSTextAlignmentCenter;
        err.numberOfLines = 0;
        err.textColor = [IMSLPTheme secondaryTextColor];
        err.text = @"Não foi possível abrir este PDF.\nTente baixar novamente.";
        [self.view addSubview:err];
    }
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

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [UIApplication sharedApplication].idleTimerDisabled = NO;
}

- (BOOL)prefersStatusBarHidden {
    return self.chromeHidden;
}

- (void)setupNavigationButtons {
    self.favButton = [[UIBarButtonItem alloc] initWithTitle:(self.entry.isFavorite ? @"★" : @"☆")
                                                      style:UIBarButtonItemStylePlain
                                                     target:self
                                                     action:@selector(toggleFavorite)];
    self.modeButton = [[UIBarButtonItem alloc] initWithTitle:@"1 Pág"
                                                       style:UIBarButtonItemStylePlain
                                                      target:self
                                                      action:@selector(cycleDisplayMode)];
    self.dimButton = [[UIBarButtonItem alloc] initWithTitle:@"Luz"
                                                      style:UIBarButtonItemStylePlain
                                                     target:self
                                                     action:@selector(cycleGlareMode)];
    self.shareButton = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction
                                                                     target:self
                                                                     action:@selector(sharePDF)];
    self.navigationItem.rightBarButtonItems = @[self.shareButton, self.favButton, self.dimButton, self.modeButton];
}

- (void)setupBottomBar {
    CGFloat barH = 56.0;
    self.bottomBar = [[UIView alloc] initWithFrame:CGRectMake(0, self.view.bounds.size.height - barH, self.view.bounds.size.width, barH)];
    self.bottomBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.bottomBar.backgroundColor = [[IMSLPTheme secondaryBackgroundColor] colorWithAlphaComponent:0.94];

    UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.bottomBar.bounds.size.width, 0.5)];
    sep.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    sep.backgroundColor = [IMSLPTheme separatorColor];
    [self.bottomBar addSubview:sep];

    UIButton *thumbBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    thumbBtn.frame = CGRectMake(12, 10, 68, 36);
    [thumbBtn setTitle:@"Páginas" forState:UIControlStateNormal];
    thumbBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [thumbBtn setTitleColor:[IMSLPTheme accentColor] forState:UIControlStateNormal];
    [thumbBtn addTarget:self action:@selector(toggleThumbnails) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:thumbBtn];

    self.pageLabel = [[UILabel alloc] initWithFrame:CGRectMake(self.bottomBar.bounds.size.width - 104, 10, 92, 36)];
    self.pageLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.pageLabel.textAlignment = NSTextAlignmentRight;
    self.pageLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    self.pageLabel.textColor = [IMSLPTheme primaryTextColor];
    [self.bottomBar addSubview:self.pageLabel];

    self.pageSlider = [[UISlider alloc] initWithFrame:CGRectMake(88, 12, self.bottomBar.bounds.size.width - 200, 32)];
    self.pageSlider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.pageSlider.minimumValue = 0;
    self.pageSlider.maximumValue = MAX(0, (float)self.pdfDoc.pageCount - 1);
    self.pageSlider.minimumTrackTintColor = [IMSLPTheme accentColor];
    [self.pageSlider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.bottomBar addSubview:self.pageSlider];

    [self.view addSubview:self.bottomBar];

    // Collapsible PDFThumbnailView above bottomBar
    CGFloat thumbH = 74.0;
    self.thumbnailView = [[PDFThumbnailView alloc] initWithFrame:CGRectMake(0, self.view.bounds.size.height - barH - thumbH, self.view.bounds.size.width, thumbH)];
    self.thumbnailView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.thumbnailView.backgroundColor = [[IMSLPTheme secondaryBackgroundColor] colorWithAlphaComponent:0.95];
    self.thumbnailView.layoutMode = PDFThumbnailLayoutModeHorizontal;
    self.thumbnailView.thumbnailSize = CGSizeMake(44, 58);
    self.thumbnailView.PDFView = self.pdfView;
    self.thumbnailView.hidden = YES;
    [self.view addSubview:self.thumbnailView];
}

- (void)applyDisplayMode {
    PDFPage *current = self.pdfView.currentPage;
    if (self.displayModeIndex == 0) {
        self.pdfView.displayMode = kPDFDisplaySinglePage;
        self.pdfView.displayDirection = kPDFDisplayDirectionHorizontal;
        [self.pdfView usePageViewController:YES withViewOptions:nil];
        self.modeButton.title = @"1 Pág";
    } else if (self.displayModeIndex == 1) {
        [self.pdfView usePageViewController:NO withViewOptions:nil];
        self.pdfView.displayMode = kPDFDisplaySinglePageContinuous;
        self.pdfView.displayDirection = kPDFDisplayDirectionVertical;
        self.modeButton.title = @"Rolar";
    } else {
        [self.pdfView usePageViewController:NO withViewOptions:nil];
        self.pdfView.displayMode = kPDFDisplayTwoUp;
        self.pdfView.displayDirection = kPDFDisplayDirectionHorizontal;
        self.modeButton.title = @"2 Págs";
    }
    self.pdfView.autoScales = YES;
    if (current) {
        [self.pdfView goToPage:current];
    }
}

- (void)applyGlareMode {
    if (self.glareMode == 0) {
        self.glareOverlay.backgroundColor = [UIColor clearColor];
        self.dimButton.title = @"Luz: Normal";
    } else if (self.glareMode == 1) {
        // Warm parchment tint reduces eye strain on bright white scans
        self.glareOverlay.backgroundColor = [UIColor colorWithRed:0.92 green:0.84 blue:0.65 alpha:0.22];
        self.dimButton.title = @"Luz: Sépia";
    } else {
        // Low-glare dimmed overlay for dim rooms
        self.glareOverlay.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.32];
        self.dimButton.title = @"Luz: Baixa";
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

- (void)toggleThumbnails {
    self.thumbsVisible = !self.thumbsVisible;
    self.thumbnailView.hidden = !self.thumbsVisible;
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

- (void)sliderChanged:(UISlider *)slider {
    if (!self.pdfDoc || self.pdfDoc.pageCount == 0) return;
    NSUInteger idx = (NSUInteger)roundf(slider.value);
    if (idx < self.pdfDoc.pageCount) {
        PDFPage *p = [self.pdfDoc pageAtIndex:idx];
        if (p) [self.pdfView goToPage:p];
    }
}

- (void)pdfPageDidChange:(NSNotification *)note {
    [self updatePageIndicator];
}

- (void)updatePageIndicator {
    if (!self.pdfDoc || self.pdfDoc.pageCount == 0) {
        self.pageLabel.text = @"";
        return;
    }
    PDFPage *p = self.pdfView.currentPage;
    NSUInteger idx = p ? [self.pdfDoc indexForPage:p] : 0;
    if (idx == NSNotFound) idx = 0;
    self.pageLabel.text = [NSString stringWithFormat:@"%lu / %lu", (unsigned long)(idx + 1), (unsigned long)self.pdfDoc.pageCount];
    self.pageSlider.value = (float)idx;
    [[LibraryStore sharedStore] updateLastPage:(NSInteger)idx forEntry:self.entry];
}

- (void)handleTap:(UITapGestureRecognizer *)gr {
    CGPoint pt = [gr locationInView:self.pdfView];
    CGFloat w = self.pdfView.bounds.size.width;
    if (self.displayModeIndex != 1 && pt.x < w * 0.20) {
        if ([self.pdfView canGoToPreviousPage]) {
            [self.pdfView goToPreviousPage:nil];
            return;
        }
    } else if (self.displayModeIndex != 1 && pt.x > w * 0.80) {
        if ([self.pdfView canGoToNextPage]) {
            [self.pdfView goToNextPage:nil];
            return;
        }
    }
    self.chromeHidden = !self.chromeHidden;
    [self.navigationController setNavigationBarHidden:self.chromeHidden animated:YES];
    [self setNeedsStatusBarAppearanceUpdate];
    [UIView animateWithDuration:0.2 animations:^{
        self.bottomBar.alpha = self.chromeHidden ? 0.0 : 1.0;
        if (self.chromeHidden) {
            self.thumbnailView.alpha = 0.0;
        } else {
            self.thumbnailView.alpha = 1.0;
        }
    }];
}

- (void)handleDoubleTap:(UITapGestureRecognizer *)gr {
    if (fabs(self.pdfView.scaleFactor - self.pdfView.scaleFactorForSizeToFit) < 0.05) {
        self.pdfView.scaleFactor = self.pdfView.scaleFactorForSizeToFit * 1.65;
    } else {
        self.pdfView.scaleFactor = self.pdfView.scaleFactorForSizeToFit;
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

@end
