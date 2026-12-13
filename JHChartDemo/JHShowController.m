//
//  JHShowController.m
//  JHChartDemo
//
//  Created by cjatech-Jian Hao on 16/4/12.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHShowController.h"
#import "JHChartHeader.h"
#if DEBUG
#import "JHChartDemo-Swift.h"
#endif

typedef NS_ENUM(NSUInteger, JHDemoCategory) {
    JHDemoComparison, JHDemoMarket, JHDemoTime, JHDemoDistribution, JHDemoOperations, JHDemoStructure
};

typedef struct {
    NSString * __unsafe_unretained slug;
    NSString * __unsafe_unretained title;
    NSString * __unsafe_unretained detail;
    JHDemoCategory category;
} JHDemoExample;

static const JHDemoExample JHDemoExamples[] = {
    {@"line-first", @"Revenue trend", @"Monthly subscriptions and target · $k", JHDemoTime},
    {@"line-first-second", @"Launch activity", @"Two cohorts · days from launch", JHDemoTime},
    {@"line-first-fourth", @"Cash flow", @"Operating and investing · $k", JHDemoTime},
    {@"line-all-quadrants", @"Before & after", @"Net change · days from rollout", JHDemoTime},
    {@"pie", @"Acquisition channels", @"Share of sessions by source", JHDemoComparison},
    {@"ring", @"Sales by region", @"Regional split · 100 orders", JHDemoComparison},
    {@"column-line", @"Orders & forecast", @"Online and retail orders with a forecast line", JHDemoComparison},
    {@"table", @"Inventory snapshot", @"Stock and reorder status by product", JHDemoOperations},
    {@"radar", @"Product scorecard", @"Two products · six criteria out of 100", JHDemoOperations},
    {@"scatter", @"Demand by price", @"Units sold versus price · three volume bands", JHDemoDistribution},
    {@"horizontal-bars", @"Monthly balance", @"Credits and returns · $k", JHDemoComparison},
    {@"bubble", @"Market opportunities", @"Margin vs. growth · area shows market size", JHDemoDistribution},
    {@"stacked-area", @"Traffic composition", @"Search, direct, and referral · thousands", JHDemoTime},
    {@"percent-stacked-area", @"Traffic share", @"Monthly mix of search, direct, and referral", JHDemoTime},
    {@"histogram", @"Delivery times", @"Shipments per delivery-time bin · hours", JHDemoDistribution},
    {@"matrix-heatmap", @"Hourly activity", @"Requests by weekday and hour", JHDemoDistribution},
    {@"calendar-heatmap", @"Daily activity", @"Request counts across ten weeks", JHDemoDistribution},
    {@"range-area", @"Demand outlook", @"Monthly low and high forecast", JHDemoDistribution},
    {@"range-column", @"Capacity range", @"Monthly lower and upper estimates", JHDemoDistribution},
    {@"error-bars", @"Measurement uncertainty", @"Monthly estimates with lower and upper bounds", JHDemoDistribution},
    {@"box-plot", @"Latency spread", @"Four cohorts · response time in ms", JHDemoDistribution},
    {@"candlestick", @"Candlesticks", @"Simulated daily prices and volume", JHDemoMarket},
    {@"ohlc", @"OHLC bars", @"Simulated daily open, high, low, and close", JHDemoMarket},
    {@"waterfall", @"Revenue to net", @"How costs and expenses change the total · $k", JHDemoOperations},
    {@"funnel", @"Purchase funnel", @"Visitors from first view to payment", JHDemoOperations},
    {@"gauge", @"Target attainment", @"76% of the monthly delivery target", JHDemoOperations},
    {@"gantt", @"Release schedule", @"Design, development, testing, and launch", JHDemoStructure},
    {@"treemap", @"Sales hierarchy", @"Product categories sized by sales", JHDemoStructure},
    {@"sunburst", @"Category breakdown", @"Product families and their subcategories", JHDemoStructure},
    {@"sankey", @"Visitor journeys", @"Traffic source to landing page to outcome", JHDemoStructure},
    {@"choropleth", @"Regional coverage", @"Four Corners · coverage score by state", JHDemoStructure},
    {@"column-single", @"Monthly orders", @"Order volume from January to May", JHDemoComparison},
    {@"column-grouped", @"Sales by channel", @"Online and retail orders by month", JHDemoComparison},
    {@"wave-positive", @"Signal envelope", @"Amplitude magnitude over ten seconds", JHDemoTime},
    {@"wave-signed", @"Bipolar waveform", @"Ten seconds of a modulated signal", JHDemoTime},
    {@"step-line", @"Inventory levels", @"Stock held until the next recorded change", JHDemoTime},
    {@"bullet", @"Store performance", @"Actual sales against each store’s target", JHDemoOperations},
    {@"violin", @"Latency distribution", @"Response-time density for three services", JHDemoDistribution},
    {@"volume-profile", @"Volume by price", @"Simulated trades grouped into price bands", JHDemoMarket},
    {@"network", @"Service topology", @"Directed links between application services", JHDemoStructure},
    {@"merged-table", @"Weekly service report", @"Grouped request totals and success rates", JHDemoOperations},
    {@"linked-trends", @"Linked service trends", @"Latency and request volume on one time axis", JHDemoTime},
    {@"pareto", @"Incident drivers", @"Ranked causes and cumulative share", JHDemoDistribution},
    {@"order-book-depth", @"Order book depth", @"Cumulative bid and ask liquidity", JHDemoMarket},
    {@"dumbbell", @"Regional change", @"Sales comparison across two months", JHDemoDistribution},
    {@"collapsible-tree", @"Product organization", @"Expand Engineering to reveal its teams", JHDemoStructure},
    {@"percent-columns", @"Revenue share", @"Channel mix by region · each column totals 100%", JHDemoComparison},
    {@"marimekko", @"Regional markets", @"Width shows market size · height shows product mix", JHDemoComparison},
    {@"variwide", @"Cost per shipment", @"Height shows cost in dollars · width shows volume", JHDemoComparison},
    {@"rose", @"Seasonal demand", @"Sector area shows monthly bookings", JHDemoComparison},
    {@"radial-bars", @"Quarterly targets", @"Completion by team · target of 100", JHDemoOperations},
    {@"pyramid", @"Customer tiers", @"Area represents the number of members in each tier", JHDemoOperations},
    {@"waffle", @"Delivery outcomes", @"Each square represents 1% of deliveries", JHDemoOperations},
    {@"packed-bubbles", @"Cloud spending", @"Monthly cost by service · $k", JHDemoDistribution},
    {@"word-cloud", @"Product feedback", @"Most frequent keywords in survey responses", JHDemoDistribution},
    {@"venn", @"Active customers", @"Customers by device · the overlap uses both", JHDemoDistribution},
    {@"parallel", @"Plan comparison", @"Each line traces one plan across four metrics", JHDemoDistribution},
    {@"ternary", @"Traffic mix", @"Each point splits visits across three sources", JHDemoDistribution},
    {@"chord", @"Team handoffs", @"Ribbon width shows tickets · color identifies sender", JHDemoStructure},
    {@"streamgraph", @"Service demand", @"Daily requests by product · thousands", JHDemoTime},
    {@"baseline", @"Daily change", @"Gains and losses relative to the opening price", JHDemoTime},
    {@"sparkline", @"Weekly signups", @"Daily values · a gap indicates missing data", JHDemoTime},
    {@"spark-area", @"Page views", @"Hourly visits from midnight to midnight", JHDemoTime},
    {@"spark-column", @"Daily balance", @"Net changes over four weeks", JHDemoTime},
    {@"win-loss", @"Win and loss record", @"One bar per match · flat marks indicate draws", JHDemoTime},
    {@"regression", @"Sales and visits", @"Least-squares fit · visits vs. orders", JHDemoDistribution},
    {@"correlation", @"Metric correlations", @"Pearson coefficients · revenue and traffic drivers", JHDemoDistribution},
    {@"heikin-ashi", @"Heikin-Ashi", @"Synthetic daily OHLC with original volume", JHDemoMarket},
    {@"renko", @"Renko", @"Close-based bricks · 1.5 points per box", JHDemoMarket},
    {@"overlay-line", @"Product revenue", @"Tap for details · pinch to follow the launch tag", JHDemoTime},
    {@"overlay-ring", @"Storage usage", @"A custom summary inside a ring · 78 of 100 GB", JHDemoOperations},
    {@"overlay-heatmap", @"Support requests", @"Tickets by weekday and hour · pinch to zoom", JHDemoDistribution},
    {@"combined-series", @"Weekly orders", @"Orders · forecast line · orange campaign days", JHDemoComparison},
    {@"progress-rings", @"Weekly activity", @"Move · exercise · stand, from the outside in", JHDemoOperations},
    {@"gradient-line", @"Trial conversion", @"Solid line for this week · dashed for last week", JHDemoTime},
    {@"signed-bars", @"Monthly net change", @"New subscriptions less cancellations", JHDemoComparison},
    {@"scatter-markers", @"Price experiments", @"Change in price versus change in retention", JHDemoDistribution},
    {@"pie-values", @"Fulfillment mix", @"Delivery · pickup · locker · in-store", JHDemoComparison}
};

/// Build demo colors from RGB values independently of system appearance and device palettes.
static UIColor *JHDemoColor(uint32_t rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0
                           green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1];
}

/// Pick a coordinated background and accent for each demo group.
static UIColor *JHDemoCategoryColor(JHDemoCategory category, BOOL canvas) {
    static const uint32_t accents[] = {0x4655C9, 0x00786F, 0x3D5DCD, 0x7450AE, 0xA45126, 0x0D726B};
    static const uint32_t backgrounds[] = {0xE8ECFD, 0xE2F2EF, 0xE6EFFD, 0xF0E9FA, 0xFAECE1, 0xE2F2EF};
    return JHDemoColor(canvas ? backgrounds[category] : accents[category]);
}

/// Use distinct blue, teal, purple, and warm colors on light backgrounds and keep series colors consistent.
static NSArray<UIColor *> *JHDemoPalette(void) {
    return @[JHDemoColor(0x4655C9), JHDemoColor(0x078479), JHDemoColor(0x9868D1),
             JHDemoColor(0xDD8050), JHDemoColor(0x79A6E9), JHDemoColor(0xB15271)];
}

static const CGFloat JHDemoCardMargin = 14;
static const CGFloat JHDemoCardInset = 16;
static const CGFloat JHDemoCardHeader = 72;

@interface JHShowController ()<JHColumnChartDelegate,JHTableChartDelegate,JHFinancialChartDelegate>
@property (nonatomic, strong) UIView *exampleCard;
@property (nonatomic, strong) UILabel *exampleHeading;
@property (nonatomic, strong) UILabel *exampleDetail;
@property (nonatomic, strong) UIView *exampleRule;
@property (nonatomic, strong) UIStackView *exampleLegend;
@property (nonatomic) JHDemoExample example;
@property (nonatomic, strong) NSMapTable<JHChart *, NSMutableOrderedSet<NSString *> *> *eventNames;
@property (nonatomic) BOOL capturesPreview;
@property (nonatomic) CGFloat previewFinancialHeight;
@property (nonatomic, weak) JHLineChart *trendOverview;
@property (nonatomic, weak) JHLineChart *trendDetail;
@property (nonatomic, strong) UIScrollView *exampleScrollView;
@property (nonatomic, strong) JHChart *exampleChart;
@property (nonatomic, strong) JHChartViewportView *exampleViewport;
@property (nonatomic) CGFloat exampleHeight;
@property (nonatomic, strong) JHFinancialChart *financialChart;
@property (nonatomic, strong) UISegmentedControl *financialPeriodControl;
@property (nonatomic, strong) UIButton *financialLatestButton;
@property (nonatomic, copy) NSArray<UIButton *> *financialMenuButtons;
@property (nonatomic, strong) UILabel *financialHint;
@property (nonatomic, strong) JHFinancialSample *financialLastSample;
@property (nonatomic, strong) NSTimer *financialTimer;
@property (nonatomic) NSTimeInterval financialInterval;
@property (nonatomic) NSUInteger financialTick;
@end

typedef NS_ENUM(NSInteger, JHDemoColumnStyle) {
    JHDemoColumnsSingle,
    JHDemoColumnsGrouped,
    JHDemoColumnsWithLine
};

@implementation JHShowController

/// Resolve search terms from the same metadata used for the in-app cards and the gallery.
+ (NSString *)searchTermsForExample:(NSUInteger)index {
    if (index >= sizeof(JHDemoExamples) / sizeof(JHDemoExamples[0])) return @"SwiftUI";
    JHDemoExample example = JHDemoExamples[index];
    return [NSString stringWithFormat:@"%@ %@ %@",example.title,example.slug,
        [example.slug stringByReplacingOccurrencesOfString:@"-" withString:@" "]];
}

/// Load the chart example at the catalog index.
- (void)viewDidLoad {
    [super viewDidLoad];
    if (self.index < 0 || self.index >= sizeof(JHDemoExamples) / sizeof(JHDemoExamples[0])) return;
    if (!self.example.slug) self.example = JHDemoExamples[self.index];
    if (@available(iOS 13, *)) self.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    self.view.backgroundColor = JHDemoCategoryColor(self.example.category, YES);
    self.view.tintColor = JHDemoCategoryColor(self.example.category, NO);
    if (!self.capturesPreview) {
        UIBarButtonItem *export = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction
                                                                               target:self action:@selector(showExportOptions:)];
        export.accessibilityIdentifier = @"chart-export";
        export.accessibilityLabel = @"图表操作";
        self.navigationItem.rightBarButtonItem = export;
    }
    switch (self.index) {
        case 0: [self showFirstQuardrant]; break;
        case 1: [self showFirstAndSecondQuardrant]; break;
        case 2: [self showFirstAndFouthQuardrant]; break;
        case 3: [self showAllQuardrant]; break;
        case 4: [self showPieChartUpView]; break;
        case 5: [self showRingChartView]; break;
        case 6: [self showVerticalColumns:JHDemoColumnsWithLine]; break;
        case 7: [self showTableView]; break;
        case 8: [self showRadarChartView]; break;
        case 9: [self showScatterChart]; break;
        case 10: [self showHorizontalBars]; break;
        case 11: [self showBubbleChart]; break;
        case 12: [self showStackedAreas:JHLineChartAreaStackingAbsolute]; break;
        case 13: [self showStackedAreas:JHLineChartAreaStackingPercent]; break;
        case 14: [self showHistogram]; break;
        case 15: [self showHeatmap:NO]; break;
        case 16: [self showHeatmap:YES]; break;
        case 17: [self showIntervals:JHIntervalChartStyleRangeArea]; break;
        case 18: [self showIntervals:JHIntervalChartStyleRangeColumn]; break;
        case 19: [self showIntervals:JHIntervalChartStyleErrorBar]; break;
        case 20: [self showIntervals:JHIntervalChartStyleBoxPlot]; break;
        case 21: [self showFinancialChart:JHFinancialChartStyleCandlestick]; break;
        case 22: [self showFinancialChart:JHFinancialChartStyleOHLC]; break;
        case 23: [self showWaterfall]; break;
        case 24: [self showFunnel]; break;
        case 25: [self showGauge]; break;
        case 26: [self showGantt]; break;
        case 27: [self showHierarchy:JHHierarchyChartStyleTreemap]; break;
        case 28: [self showHierarchy:JHHierarchyChartStyleSunburst]; break;
        case 29: [self showSankey]; break;
        case 30: [self showMapChart]; break;
        case 31: [self showVerticalColumns:JHDemoColumnsSingle]; break;
        case 32: [self showVerticalColumns:JHDemoColumnsGrouped]; break;
        case 33: [self showWave:JHWaveChartUpType]; break;
        case 34: [self showWave:JHWaveChartUpAndDownType]; break;
        case 35: [self showStepTimeSeries]; break;
        case 36: [self showBulletChart]; break;
        case 37: [self showViolinChart]; break;
        case 38: [self showVolumeProfile]; break;
        case 39: [self showNetworkChart]; break;
        case 40: [self showMergedTable]; break;
        case 41: [self showLinkedTrends]; break;
        case 42: [self showParetoChart]; break;
        case 43: [self showOrderBookDepth]; break;
        case 44: [self showDumbbellChart]; break;
        case 45: [self showTreeChart]; break;
        case 46: [self showMekko:JHMekkoStylePercent]; break;
        case 47: [self showMekko:JHMekkoStyleMarimekko]; break;
        case 48: [self showMekko:JHMekkoStyleVariwide]; break;
        case 49: [self showComposition:JHRoseChart.class]; break;
        case 50: [self showComposition:JHRadialBarChart.class]; break;
        case 51: [self showComposition:JHPyramidChart.class]; break;
        case 52: [self showComposition:JHWaffleChart.class]; break;
        case 53: [self showComposition:JHPackedBubbleChart.class]; break;
        case 54: [self showComposition:JHWordCloudChart.class]; break;
        case 55: [self showComposition:JHVennChart.class]; break;
        case 56: [self showParallel]; break;
        case 57: [self showTernary]; break;
        case 58: [self showChord]; break;
        case 59: [self showStreamgraph]; break;
        case 60: [self showSparkline:JHSparklineStyleBaseline]; break;
        case 61: [self showSparkline:JHSparklineStyleLine]; break;
        case 62: [self showSparkline:JHSparklineStyleArea]; break;
        case 63: [self showSparkline:JHSparklineStyleColumn]; break;
        case 64: [self showSparkline:JHSparklineStyleWinLoss]; break;
        case 65: [self showRegression]; break;
        case 66: [self showCorrelation]; break;
        case 67: [self showDerivedCandles:NO]; break;
        case 68: [self showDerivedCandles:YES]; break;
        case 69: [self showOverlayLine]; break;
        case 70: [self showOverlayRing]; break;
        case 71: [self showOverlayHeatmap]; break;
        case 72: [self showCombinedSeries]; break;
        case 73: [self showProgressRings]; break;
        case 74: [self showGradientLine]; break;
        case 75: [self showSignedColumns]; break;
        case 76: [self showScatterMarkers]; break;
        case 77: [self showSliceValues]; break;
        default: break;
    }
}

/// Use the same card for in-app interaction and documentation screenshots.
- (void)installExampleCardInView:(UIView *)parent {
    self.exampleCard = [UIView new];
    self.exampleCard.backgroundColor = UIColor.whiteColor;
    self.exampleCard.layer.cornerRadius = 18;
    self.exampleCard.layer.borderWidth = 1;
    self.exampleCard.layer.borderColor = [self.view.tintColor colorWithAlphaComponent:0.18].CGColor;
    [parent addSubview:self.exampleCard];

    self.exampleHeading = [UILabel new];
    self.exampleHeading.text = self.example.title;
    self.exampleHeading.font = [UIFont systemFontOfSize:23 weight:UIFontWeightBold];
    self.exampleHeading.textColor = JHDemoColor(0x18243A);
    self.exampleHeading.adjustsFontSizeToFitWidth = YES;
    self.exampleHeading.minimumScaleFactor = 0.72;
    self.exampleHeading.accessibilityTraits |= UIAccessibilityTraitHeader;
    [self.exampleCard addSubview:self.exampleHeading];

    self.exampleDetail = [UILabel new];
    self.exampleDetail.text = self.example.detail;
    self.exampleDetail.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.exampleDetail.textColor = JHDemoColor(0x475872);
    self.exampleDetail.numberOfLines = 2;
    [self.exampleCard addSubview:self.exampleDetail];

    self.exampleRule = [UIView new];
    self.exampleRule.backgroundColor = [self.view.tintColor colorWithAlphaComponent:0.18];
    [self.exampleCard addSubview:self.exampleRule];
}

/// Update spacing for the heading and plot, using the same width to measure table contents.
- (CGRect)layoutCardAt:(CGPoint)origin width:(CGFloat)width plotHeight:(CGFloat)height {
    CGFloat innerWidth = MAX(0, width - 2 * JHDemoCardInset);
    CGFloat legendHeight = self.exampleLegend ? 50 : 0;
    self.exampleCard.frame = CGRectMake(origin.x, origin.y, width, JHDemoCardHeader + height + legendHeight + JHDemoCardInset);
    self.exampleHeading.frame = CGRectMake(JHDemoCardInset, 12, innerWidth, 28);
    self.exampleDetail.frame = CGRectMake(JHDemoCardInset, 39, innerWidth, 30);
    self.exampleRule.frame = CGRectMake(JHDemoCardInset, 70, innerWidth, 1);
    self.exampleLegend.frame = CGRectMake(JHDemoCardInset + 6, JHDemoCardHeader + height,
                                         MAX(0, innerWidth - 12), legendHeight);
    return CGRectMake(JHDemoCardInset, JHDemoCardHeader, innerWidth, height);
}

/// Provide an initial chart size and take the final width from the container's safe area.
- (CGRect)exampleFrameWithHeight:(CGFloat)height {
    return CGRectMake(0, 0, MAX(0, CGRectGetWidth(self.view.bounds) - 2 * (JHDemoCardInset + JHDemoCardMargin)), height);
}

/// Mount a standalone example that scrolls on short or landscape screens.
- (void)showExampleChart:(JHChart *)chart {
    self.exampleChart = chart;
    chart.backgroundColor = UIColor.whiteColor;
    self.exampleHeight = CGRectGetHeight(chart.frame);
    self.exampleScrollView = [UIScrollView new];
    self.exampleScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:self.exampleScrollView];
    [self installExampleCardInView:self.exampleScrollView];
    if (self.exampleLegend) [self.exampleCard addSubview:self.exampleLegend];
    if ([chart isKindOfClass:JHScatterChart.class] || [chart isKindOfClass:JHHeatmapChart.class] ||
        [chart isKindOfClass:JHMapChart.class] || [chart isKindOfClass:JHGanttChart.class]) {
        self.exampleViewport = [[JHChartViewportView alloc] initWithChart:chart];
        self.exampleViewport.chartSize = CGSizeMake(0, self.exampleHeight);
        self.exampleViewport.accessibilityIdentifier = @"chart-viewport";
        [self.exampleCard addSubview:self.exampleViewport];
    } else {
        [self.exampleCard addSubview:chart];
    }
    [self layoutExampleChart];
    if (self.capturesPreview) chart.animationDuration = 0;
    [chart showAnimation];
}

/// Keep pie legends legible on narrow cards with short names and shares.
- (UIStackView *)pieLegendForChart:(JHPieChart *)chart {
    UIStackView *legend = [UIStackView new];
    legend.axis = UILayoutConstraintAxisVertical;
    legend.distribution = UIStackViewDistributionFillEqually;
    UIStackView *row;
    double total = [[chart.valueArr valueForKeyPath:@"@sum.self"] doubleValue];
    for (NSUInteger i = 0; i < chart.descArr.count; i++) {
        if (i % 3 == 0) {
            row = [UIStackView new];
            row.distribution = UIStackViewDistributionFillEqually;
            [legend addArrangedSubview:row];
        }
        double share = [chart.valueArr[i] doubleValue] / total;
        NSString *text = [NSString localizedStringWithFormat:@"%@ %.0f%%", chart.descArr[i], 100 * share];
        UILabel *label = [UILabel new];
        label.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
        label.textColor = JHDemoColor(0x475872);
        label.adjustsFontSizeToFitWidth = YES;
        NSMutableAttributedString *value = [[NSMutableAttributedString alloc] initWithString:@"●  "
            attributes:@{NSForegroundColorAttributeName:chart.colorArr[i]}];
        [value appendAttributedString:[[NSAttributedString alloc] initWithString:text]];
        label.attributedText = value;
        [row addArrangedSubview:label];
    }
    while (row.arrangedSubviews.count < 3) [row addArrangedSubview:[UIView new]];
    return legend;
}

/// Update the viewport width and remeasure wrapping table content when the table width changes.
- (void)layoutExampleChart {
    JHChart *chart = self.exampleChart;
    if (!chart) return;
    CGRect viewport = self.view.safeAreaLayoutGuide.layoutFrame;
    if (CGRectIsEmpty(viewport)) viewport = self.view.bounds;
    self.exampleScrollView.frame = viewport;
    CGFloat width = MAX(0, CGRectGetWidth(viewport) - 2 * JHDemoCardMargin);
    CGPoint origin = CGPointMake(JHDemoCardMargin, JHDemoCardMargin);
    CGRect frame = [self layoutCardAt:origin width:width plotHeight:self.exampleHeight];
    if ([chart isKindOfClass:JHTableChart.class] &&
        (self.exampleHeight == 0 || CGRectGetWidth(chart.frame) != CGRectGetWidth(frame))) {
        chart.frame = frame;
        self.exampleHeight = [(JHTableChart *)chart heightFromThisDataSource];
        frame = [self layoutCardAt:origin width:width plotHeight:self.exampleHeight];
    }
    if (self.exampleViewport) {
        self.exampleViewport.frame = frame;
        [self.exampleViewport layoutIfNeeded];
    } else {
        chart.frame = frame;
    }
    self.exampleScrollView.contentSize = CGSizeMake(CGRectGetWidth(viewport), CGRectGetMaxY(self.exampleCard.frame) + JHDemoCardMargin);
}

/// Use consistent grids, ticks, and series colors in line chart examples.
static void JHStyleDemoLine(JHLineChart *chart, NSArray<UIColor *> *colors) {
    chart.enablesViewportInteraction = YES;
    chart.contentInsets = UIEdgeInsetsMake(16, 34, 27, 16);
    chart.valueLineColorArr = colors;
    chart.pointColorArr = colors;
    NSMutableArray<UIColor *> *fills = [NSMutableArray arrayWithCapacity:colors.count];
    for (UIColor *color in colors) [fills addObject:[color colorWithAlphaComponent:0.20]];
    chart.contentFillColorArr = fills;
    chart.xAndYLineColor = JHDemoColor(0xCED7E6);
    chart.xAndYNumberColor = JHDemoColor(0x475872);
    chart.xDescTextFontSize = chart.yDescTextFontSize = 10;
    chart.animationPathWidth = 2.4;
    chart.showYLevelLine = YES;
    chart.showValueLeadingLine = NO;
    chart.showPointDescription = NO;
}

/// Build a compact badge that can be used for a data mark or a shared tooltip.
static UILabel *JHDemoBadge(CGFloat width, UIColor *color) {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0,0,width,26)];
    label.font = [UIFont boldSystemFontOfSize:12];
    label.textAlignment = NSTextAlignmentCenter;
    label.backgroundColor = color;
    label.textColor = UIColor.whiteColor;
    label.layer.cornerRadius = 7;
    label.clipsToBounds = YES;
    return label;
}

/// A fixed control, a badge that follows its sample and one reusable selection view.
- (void)showOverlayLine {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:228]];
    JHStyleDemoLine(chart, @[JHDemoPalette()[0]]);
    chart.xLineDataArr = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun", @"Jul"];
    chart.valueArr = @[@[@10, @15, @13, @26, @22, @31, @34]];
    chart.contentFill = YES;
    chart.accessibilityIdentifier = @"overlay-line";

    UILabel *badge = JHDemoBadge(64,JHDemoColor(0x087C70));
    badge.text = @"Launch";
    JHChartOverlay *tag = [chart addOverlayView:badge series:0 index:3];
    tag.identifier = @"launch";
    tag.offset = CGPointMake(0,-23);

    UIButton *toggle = [UIButton buttonWithType:UIButtonTypeSystem];
    toggle.bounds = CGRectMake(0,0,78,32);
    toggle.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    toggle.backgroundColor = JHDemoColor(0xEDF1FF);
    toggle.tintColor = JHDemoPalette()[0];
    toggle.layer.cornerRadius = 8;
    [toggle setTitle:@"Hide tag" forState:UIControlStateNormal];
    [toggle addTarget:self action:@selector(toggleLaunchTag:) forControlEvents:UIControlEventTouchUpInside];
    JHChartOverlay *control = [chart addOverlayView:toggle position:JHChartPositionTopLeft];
    control.offset = CGPointMake(40,4);
    control.interactionEnabled = YES;
    control.includedInExport = NO;

    chart.tooltipViewProvider = ^UIView *(JHChartElement *sample, UIView *reusable) {
        UILabel *label = (UILabel *)reusable ?: JHDemoBadge(96,JHDemoColor(0x192943));
        label.text = [NSString stringWithFormat:@"%@ · $%@k",sample.details[@"x"],sample.formattedValue];
        label.accessibilityIdentifier = @"overlay-tooltip";
        return label;
    };
    [self showExampleChart:chart];
}

/// Change one attachment without redrawing the data or retaining a second reference.
- (void)toggleLaunchTag:(UIButton *)sender {
    JHChartOverlay *tag = [self.exampleChart overlayForIdentifier:@"launch"];
    tag.hidden = !tag.hidden;
    [sender setTitle:tag.hidden ? @"Show tag" : @"Hide tag" forState:UIControlStateNormal];
}

/// A self-sizing view stack fits inside the ring without subclassing it.
- (void)showOverlayRing {
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:[self exampleFrameWithHeight:228]];
    ring.valueDataArr = @[@78,@22];
    ring.labelPosition = JHRingChartLabelPositionHidden;
    ring.ringWidth = 15;
    ring.segmentSpacingDegrees = 3;
    ring.fillColorArray = @[JHDemoColor(0x087C70),JHDemoColor(0xDCEFEA)];
    UILabel *value = [UILabel new];
    value.text = @"78%";
    value.font = [UIFont boldSystemFontOfSize:21];
    value.textColor = JHDemoColor(0x17233A);
    UILabel *caption = [UILabel new];
    caption.text = @"USED";
    caption.font = [UIFont boldSystemFontOfSize:10];
    caption.textColor = JHDemoColor(0x087C70);
    UIStackView *summary = [[UIStackView alloc] initWithArrangedSubviews:@[value,caption]];
    summary.axis = UILayoutConstraintAxisVertical;
    summary.alignment = UIStackViewAlignmentCenter;
    [ring addOverlayView:summary position:JHChartPositionCenter];
    [self showExampleChart:ring];
}

/// Supply labels only for visible cells and reuse them as the user pans.
- (void)showOverlayHeatmap {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:[self exampleFrameWithHeight:228]];
    chart.minimumColor = JHDemoColor(0xF2EEFF);
    chart.maximumColor = JHDemoColor(0x4B309E);
    chart.colorDomain = @[@0,@60];
    chart.xLabels = @[@"08:00", @"10:00", @"12:00", @"14:00", @"16:00", @"18:00"];
    chart.yLabels = @[@"Mon", @"Tue", @"Wed", @"Thu", @"Fri"];
    chart.values = @[@[@10,@28,@37,@53,@39,@12], @[@15,@33,@45,@57,@34,@16],
                     @[@9,@40,@51,@60,@44,@13], @[@12,@34,@39,@49,@37,@14],
                     @[@17,@29,@32,@42,@32,@21]];
    chart.dataInspectionEnabled = YES;
    chart.overlayViewProvider = ^UIView *(JHChartElement *cell, UIView *reusable) {
        UILabel *label = (UILabel *)reusable ?: [UILabel new];
        label.font = [UIFont boldSystemFontOfSize:13];
        label.textColor = cell.value >= 34 ? UIColor.whiteColor : JHDemoColor(0x211744);
        label.text = cell.formattedValue;
        return label;
    };
    [self showExampleChart:chart];
}

/// Show a smoothed monthly trend and its target line.
- (void)showFirstQuardrant {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:228]];
    JHStyleDemoLine(chart, @[JHDemoPalette()[0]]);
    chart.xLineDataArr = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun", @"Jul"];
    chart.valueArr = @[@[@12, @18, @15, @24, @22, @31, @35]];
    chart.referenceLineValue = @28;
    chart.referenceLineTitle = @"Target 28";
    chart.referenceLineColor = JHDemoColor(0x946236);
    chart.contentFill = YES;
    chart.pathCurve = YES;
    [self showExampleChart:chart];
}

/// Show two filled series before and after launch.
- (void)showFirstAndSecondQuardrant {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:228]];
    JHStyleDemoLine(chart, @[JHDemoPalette()[0], JHDemoPalette()[1]]);
    chart.xLineDataArr = @[@[@-3, @-2, @-1], @[@0, @1, @2, @3]];
    chart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndSecondQuardrant;
    chart.valueArr = @[@[@8, @11, @14, @26, @32, @26, @21], @[@5, @6, @9, @14, @17, @22, @26]];
    chart.contentFill = YES;
    chart.pathCurve = YES;
    [self showExampleChart:chart];
}

/// Show monthly cash flow with inflows and outflows.
- (void)showFirstAndFouthQuardrant {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:228]];
    JHStyleDemoLine(chart, @[JHDemoPalette()[0], JHDemoPalette()[3]]);
    chart.xLineDataArr = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun", @"Jul"];
    chart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndFouthQuardrant;
    chart.valueArr = @[@[@4, @-8, @6, @9, @15, @12, @21], @[@-3, @-12, @-5, @3, @-4, @-9, @7]];
    chart.contentFill = YES;
    [self showExampleChart:chart];
}

/// Compare two sets of changes across zero on both axes before and after rollout.
- (void)showAllQuardrant {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:228]];
    JHStyleDemoLine(chart, @[JHDemoPalette()[2], JHDemoPalette()[1]]);
    chart.xLineDataArr = @[@[@-3, @-2, @-1], @[@0, @1, @2, @3]];
    chart.lineChartQuadrantType = JHLineChartQuadrantTypeAllQuardrant;
    chart.valueArr = @[@[@-8, @-15, @-4, @5, @13, @10, @20], @[@7, @3, @10, @-2, @-13, @-5, @4]];
    [self showExampleChart:chart];
}

/// Show traffic source shares with a legend and selectable slices.
- (void)showPieChartUpView {
    JHPieChart *chart = [[JHPieChart alloc] initWithFrame:[self exampleFrameWithHeight:204]];
    chart.accessibilityIdentifier = @"pie-chart";
    chart.colorArr = [JHDemoPalette() subarrayWithRange:NSMakeRange(0, 5)];
    chart.backgroundColor = UIColor.whiteColor;
    chart.valueArr = @[@36, @24, @18, @13, @9];
    chart.descArr = @[@"Search", @"Referral", @"Direct", @"Social", @"Other"];
    chart.showDescripotion = NO;
    chart.didClickType = JHPieChartDidClickTranslateToBig;
    chart.positionChangeLengthWhenClick = 7;
    chart.animationType = JHPieChartAnimationByOrder;
    chart.animationDuration = 1.0;
    self.exampleLegend = [self pieLegendForChart:chart];
    [self showExampleChart:chart];
}


/// Compare regional order shares with spaced ring segments and a compact legend.
- (void)showRingChartView {
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:[self exampleFrameWithHeight:260]];
    ring.dataInspectionEnabled = YES;
    ring.valueDataArr = @[@34, @26, @18, @14, @8];
    ring.segmentTitles = @[@"East", @"West", @"North", @"South", @"Other"];
    ring.labelPosition = JHRingChartLabelPositionBelow;
    ring.centerText = @"100";
    ring.ringWidth = 28;
    ring.segmentSpacingDegrees = 2.5;
    ring.fillColorArray = JHDemoPalette();
    [self showExampleChart:ring];
}

/// Use one monthly dataset for single columns, grouped columns, and stacked columns with a trend.
- (void)showVerticalColumns:(JHDemoColumnStyle)style {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:[self exampleFrameWithHeight:246]];
    chart.enablesCategoryZoom = YES;
    chart.xShowInfoText = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May"];
    chart.columnWidth = style == JHDemoColumnsGrouped ? 22 : 32;
    chart.typeSpace = 14;
    chart.originSize = CGPointMake(36, 24);
    chart.gridLineCount = 4;
    chart.colorForXYLine = JHDemoColor(0xA3B2C9);
    chart.drawTextColorForX_Y = JHDemoColor(0x475872);
    chart.dashColor = JHDemoColor(0xDBE3EF);
    chart.delegate = self;

    UIColor *blue = JHDemoPalette()[0];
    UIColor *teal = JHDemoPalette()[1];
    NSArray<NSArray<NSNumber *> *> *monthlyValues = @[@[@12, @8], @[@18, @11], @[@14, @10], @[@20, @13], @[@23, @15]];
    if (style == JHDemoColumnsSingle) {
        chart.valueArr = @[@[@20], @[@29], @[@24], @[@33], @[@38]];
        chart.columnBGcolorsArr = @[blue];
    } else if (style == JHDemoColumnsGrouped) {
        chart.valueArr = monthlyValues;
        chart.columnBGcolorsArr = @[blue, teal];
    } else {
        chart.columnWidth = 36;
        NSArray<NSString *> *months = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun",
                                       @"Jul", @"Aug", @"Sep", @"Oct", @"Nov", @"Dec"];
        NSMutableArray *stacks = [NSMutableArray arrayWithCapacity:monthlyValues.count];
        for (NSArray<NSNumber *> *month in monthlyValues) [stacks addObject:@[month]];
        NSMutableArray *labels = [NSMutableArray array];
        NSMutableArray *trendValues = [NSMutableArray array];
        for (NSUInteger i = 0; i < 36; i++) {
            if (i >= stacks.count) [stacks addObject:@[@[@(10 + i % 13), @(7 + i % 11)]]];
            [labels addObject:[NSString stringWithFormat:@"%@ %02lu", months[i % 12], 24UL + i / 12]];
            [trendValues addObject:@(12 + i % 9 + 10 * sin(i / 7.0))];
        }
        chart.xShowInfoText = labels;
        chart.valueArr = stacks;
        chart.columnBGcolorsArr = @[@[blue, teal]];
        chart.isShowLineChart = YES;
        chart.lineValueArray = trendValues;
        chart.pinsValueAxis = YES;
        chart.enablesCategoryZoom = YES;
        chart.accessibilityIdentifier = @"mixed-column-chart";
        chart.chartTitle = @"销量与趋势";
        chart.chartAccessibilityXTitle = @"月份";
        chart.chartAccessibilityYTitle = @"数量";
        chart.chartAccessibilitySeriesNames = @[@"销量", @"趋势"];
        chart.chartAccessibilitySummary = @"三年每月销量及趋势，支持滚动、缩放和独立选中折线。";
        UIColor *trend = [UIColor colorWithRed:0.74 green:0.30 blue:0.12 alpha:1];
        chart.lineChartPathColor = trend;
        chart.lineChartValuePointColor = trend;
    }
    [self showExampleChart:chart];
}

/// Show horizontal grouped bars, signed stacks, and value-axis options.
- (void)showHorizontalBars {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:[self exampleFrameWithHeight:222]];
    chart.originSize = CGPointMake(35, 26);
    chart.colorForXYLine = JHDemoColor(0xA3B2C9);
    chart.drawTextColorForX_Y = JHDemoColor(0x475872);
    chart.enablesCategoryZoom = YES;
    chart.orientation = JHColumnChartOrientationHorizontal;
    chart.xShowInfoText = @[@"Jan", @"Feb", @"Mar"];
    chart.valueArr = @[@[@[@-2, @4, @3]], @[@[@-3, @6, @2]], @[@[@-1, @4, @2]]];
    NSArray *colors = @[JHDemoPalette()[3], JHDemoPalette()[0], JHDemoPalette()[1]];
    chart.columnBGcolorsArr = @[colors, colors, colors];
    chart.columnWidth = 28;
    chart.gridLineCount = 4;
    chart.delegate = self;
    [self showExampleChart:chart];
}

/// Set font weights, borders, and row spacing for both table examples.
static void JHStyleDemoTable(JHTableChart *table) {
    table.automaticallySizesRows = YES;
    table.minHeightItems = 38;
    table.colTitleHeight = 36;
    table.bodyTextFont = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    table.colTitleFont = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    table.tableTitleFont = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    table.bodyTextColor = JHDemoColor(0x18243A);
    table.tableTitleColor = table.colTitleColor = JHDemoColor(0x4655A7);
    table.lineColor = JHDemoColor(0xDDE5F1);
}

/// Present an inventory table with aligned counts and short status labels.
- (void)showTableView {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:[self exampleFrameWithHeight:0]];
    JHStyleDemoTable(table);
    table.colTitleArr = @[@"Product", @"Stock", @"Reorder", @"Status"];
    table.bodyTextColorArr = @[JHDemoColor(0x18243A), JHDemoColor(0x18243A), JHDemoColor(0x18243A), JHDemoColor(0x00786F)];
    table.dataArr = @[
        @[@"Studio", @"148", @"40", @"Ready"],
        @[@"Canvas", @"92", @"32", @"Ready"],
        @[@"Atlas", @"24", @"30", @"Order"],
        @[@"Orbit", @"62", @"25", @"Ready"]
    ];
    table.delegate = self;
    [self showExampleChart:table];
}

/// Compare six product ratings using two polygon outlines.
- (void)showRadarChartView {
    JHRadarChart *chart = [[JHRadarChart alloc] initWithFrame:[self exampleFrameWithHeight:246]];
    chart.valueDescArray = @[@"Speed", @"Design", @"Battery", @"Display", @"Audio", @"Value"];
    chart.layerCount = 4;
    chart.showsAxisValuesOnTap = YES;
    chart.valueDataArray = @[@[@82, @65, @92, @76, @64, @84], @[@62, @88, @56, @91, @82, @57]];
    chart.layerFillColor = JHDemoColor(0xF3F6FC);
    chart.layerBoardColor = chart.speraLineColor = JHDemoColor(0xD6DFED);
    chart.descTextColor = JHDemoColor(0x475872);
    chart.descTextFont = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    chart.valueBoardColorArray = @[JHDemoPalette()[0], JHDemoPalette()[1]];
    chart.valueDrawFillColorArray = @[[JHDemoPalette()[0] colorWithAlphaComponent:0.23],
                                      [JHDemoPalette()[1] colorWithAlphaComponent:0.23]];
    [self showExampleChart:chart];
}

/// Show proportional many-to-many flow across traffic sources, pages, and outcomes.
- (void)showSankey {
    JHSankeyChart *chart = [[JHSankeyChart alloc] initWithFrame:[self exampleFrameWithHeight:229]];
    chart.nodeColors = @[JHDemoPalette()[0], JHDemoPalette()[2], JHDemoPalette()[4], JHDemoPalette()[5], JHDemoPalette()[1], JHDemoPalette()[3]];
    chart.nodeTitles = @[@"Search", @"Social", @"Home", @"Offer", @"Order", @"Exit"];
    chart.links = @[[[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:2 value:80],
                    [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:2 value:28],
                    [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:3 value:50],
                    [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:4 value:28],
                    [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:5 value:80],
                    [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:4 value:22],
                    [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:5 value:28]];
    [self showExampleChart:chart];
}

/// Use simplified Four Corners state boundaries to demonstrate offline choropleth rendering and regions with missing data.
- (void)showMapChart {
    JHMapChart *chart = [[JHMapChart alloc] initWithFrame:[self exampleFrameWithHeight:244]];
    chart.minimumColor = JHDemoColor(0xD8F2EA);
    chart.maximumColor = JHDemoColor(0x007669);
    chart.missingColor = JHDemoColor(0xE5EBF4);
    chart.borderColor = UIColor.whiteColor;
    NSString *json = @"{\"type\":\"FeatureCollection\",\"features\":["
      "{\"type\":\"Feature\",\"id\":\"UT\",\"properties\":{\"name\":\"Utah\"},\"geometry\":{\"type\":\"Polygon\","
      "\"coordinates\":[[[-114.05,37],[-109.05,37],[-109.05,41],[-111.05,41],[-111.05,42],[-114.05,42],[-114.05,37]]]}},"
      "{\"type\":\"Feature\",\"id\":\"CO\",\"properties\":{\"name\":\"Colorado\"},\"geometry\":{\"type\":\"Polygon\","
      "\"coordinates\":[[[-109.05,37],[-102.05,37],[-102.05,41],[-109.05,41],[-109.05,37]]]}},"
      "{\"type\":\"Feature\",\"id\":\"AZ\",\"properties\":{\"name\":\"Arizona\"},\"geometry\":{\"type\":\"Polygon\","
      "\"coordinates\":[[[-114.05,37],[-109.05,37],[-109.05,31.33],[-111.08,31.33],[-114.73,32.72],[-114.05,37]]]}},"
      "{\"type\":\"Feature\",\"id\":\"NM\",\"properties\":{\"name\":\"New Mexico\"},\"geometry\":{\"type\":\"Polygon\","
      "\"coordinates\":[[[-109.05,37],[-103,37],[-103,32],[-106.62,32],[-106.62,31.33],[-109.05,31.33],[-109.05,37]]]}}]}";
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    chart.regions = [JHMapRegion regionsFromGeoJSONData:data identifierProperty:nil error:NULL];
    chart.valuesByRegion = @{@"UT": @42, @"CO": @78, @"AZ": @55};
    chart.colorDomain = @[@0, @100];
    [self showExampleChart:chart];
}

/// Compare the weights of the same categories and subcategories in a treemap and a sunburst chart.
- (void)showHierarchy:(JHHierarchyChartStyle)style {
    JHHierarchyChart *chart = [[JHHierarchyChart alloc] initWithFrame:[self exampleFrameWithHeight:249]];
    chart.groupColors = @[JHDemoPalette()[0], JHDemoPalette()[1], JHDemoPalette()[2]];
    chart.style = style;
    JHHierarchyNode *electronics = [[JHHierarchyNode alloc] initWithTitle:@"Electronics" children:@[
        [[JHHierarchyNode alloc] initWithTitle:@"Phones" weight:42],
        [[JHHierarchyNode alloc] initWithTitle:@"Tablets" weight:18],
        [[JHHierarchyNode alloc] initWithTitle:@"Gear" weight:10]]];
    JHHierarchyNode *home = [[JHHierarchyNode alloc] initWithTitle:@"Home" children:@[
        [[JHHierarchyNode alloc] initWithTitle:@"Lighting" weight:12],
        [[JHHierarchyNode alloc] initWithTitle:@"Textiles" weight:10]]];
    JHHierarchyNode *books = [[JHHierarchyNode alloc] initWithTitle:@"Books" children:@[
        [[JHHierarchyNode alloc] initWithTitle:@"Science" weight:4],
        [[JHHierarchyNode alloc] initWithTitle:@"Fiction" weight:4]]];
    chart.root = [[JHHierarchyNode alloc] initWithTitle:@"Sales" children:@[electronics, home, books]];
    [self showExampleChart:chart];
}

/// Place design, development, testing, and release milestones on one timeline.
- (void)showGantt {
    JHGanttChart *chart = [[JHGanttChart alloc] initWithFrame:[self exampleFrameWithHeight:215]];
    chart.taskColor = JHDemoColor(0xD9DFFA);
    chart.progressColor = JHDemoPalette()[0];
    chart.dependencyColor = JHDemoPalette()[1];
    NSDate *start = [NSDate dateWithTimeIntervalSince1970:1788220800];
    NSDate *designEnd = [start dateByAddingTimeInterval:4 * 86400];
    NSDate *developmentEnd = [start dateByAddingTimeInterval:10 * 86400];
    NSDate *release = [start dateByAddingTimeInterval:15 * 86400];
    chart.tasks = @[[[JHGanttTask alloc] initWithTitle:@"Design" startDate:start endDate:designEnd progress:1],
                    [[JHGanttTask alloc] initWithTitle:@"Build" startDate:designEnd endDate:developmentEnd progress:0.65],
                    [[JHGanttTask alloc] initWithTitle:@"Test" startDate:developmentEnd endDate:release progress:0.20],
                    [[JHGanttTask alloc] initWithTitle:@"Launch" startDate:release endDate:release progress:0]];
    chart.predecessorsByTaskIndex = @{@1: [NSIndexSet indexSetWithIndex:0], @2: [NSIndexSet indexSetWithIndex:1],
                                     @3: [NSIndexSet indexSetWithIndex:2]};
    [self showExampleChart:chart];
}

/// Show the running total as costs and expenses are subtracted from revenue.
- (void)showWaterfall {
    JHWaterfallChart *chart = [[JHWaterfallChart alloc] initWithFrame:[self exampleFrameWithHeight:228]];
    chart.increaseColor = JHDemoPalette()[1];
    chart.decreaseColor = JHDemoPalette()[3];
    chart.totalColor = JHDemoPalette()[0];
    chart.dataInspectionEnabled = YES;
    chart.xLabels = @[@"Sales", @"Cost", @"Gross", @"Fees", @"Other", @"Net"];
    chart.values = @[@150, @-58, NSNull.null, @-37, @12, NSNull.null];
    NSMutableIndexSet *totals = [NSMutableIndexSet indexSetWithIndex:2];
    [totals addIndex:5];
    chart.totalIndexes = totals;
    [self showExampleChart:chart];
}

/// Show each conversion stage's count and its share of total visitors.
- (void)showFunnel {
    JHFunnelChart *chart = [[JHFunnelChart alloc] initWithFrame:[self exampleFrameWithHeight:222]];
    chart.stageColors = @[JHDemoColor(0x3C4EBE), JHDemoColor(0x5563D0), JHDemoColor(0x6E72D6), JHDemoColor(0x886BCC), JHDemoColor(0xA06BC4)];
    chart.dataInspectionEnabled = YES;
    chart.stageLabels = @[@"Visitors", @"Viewed", @"Cart", @"Checkout", @"Paid"];
    chart.values = @[@1200, @870, @480, @350, @240];
    [self showExampleChart:chart];
}

/// Use three color bands to show where the current attainment rate falls.
- (void)showGauge {
    JHGaugeChart *chart = [[JHGaugeChart alloc] initWithFrame:[self exampleFrameWithHeight:196]];
    chart.trackColor = JHDemoColor(0xE9EEF6);
    chart.needleColor = JHDemoColor(0x18243A);
    chart.dataInspectionEnabled = YES;
    chart.value = 76;
    chart.unit = @"%";
    chart.bands = @[[[JHGaugeBand alloc] initWithUpperBound:45 color:[UIColor colorWithRed:0.78 green:0.29 blue:0.24 alpha:1]],
                    [[JHGaugeBand alloc] initWithUpperBound:70 color:[UIColor colorWithRed:0.82 green:0.53 blue:0.14 alpha:1]],
                    [[JHGaugeBand alloc] initWithUpperBound:100 color:[UIColor colorWithRed:0.14 green:0.55 blue:0.42 alpha:1]]];
    [self showExampleChart:chart];
}

static const NSTimeInterval JHFinancialDemoEpoch = 1788220800;

typedef NS_ENUM(NSUInteger, JHFinancialDemoExample) {
    JHFinancialDemoExampleIntraday,
    JHFinancialDemoExampleTrend,
    JHFinancialDemoExampleVolume
};

/// Generate initial, historical, and new samples from the same time index.
static JHFinancialSample *JHFinancialDemoSample(NSTimeInterval interval, NSUInteger index) {
    double open = 75 + index * 0.08 + sin(index * 0.24) * 4;
    double close = open + cos(index * 1.6) * 2.8;
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:JHFinancialDemoEpoch + index * interval];
    return [[JHFinancialSample alloc] initWithDate:date open:open high:MAX(open, close) + 1
                                             low:MIN(open, close) - 1 close:close volume:80 + (index * 37) % 280];
}

/// Generate the requested page in ascending order and store only that range.
static NSArray<JHFinancialSample *> *JHFinancialDemoPage(NSTimeInterval interval, NSUInteger start, NSUInteger end) {
    NSMutableArray<JHFinancialSample *> *page = [NSMutableArray arrayWithCapacity:end - start];
    for (NSUInteger index = start; index < end; index++) {
        [page addObject:JHFinancialDemoSample(interval, index)];
    }
    return page;
}

/// Offer interval switching, presets, and individual indicator settings in one market chart.
- (void)showFinancialChart:(JHFinancialChartStyle)style {
    UISegmentedControl *periods = [[UISegmentedControl alloc] initWithItems:@[@"1m", @"15m", @"1H", @"1D"]];
    periods.selectedSegmentIndex = 3;
    [periods addTarget:self action:@selector(changeFinancialInterval:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:periods];
    self.financialPeriodControl = periods;

    UIButton *latest = [UIButton buttonWithType:UIButtonTypeSystem];
    [latest setTitle:@"回到最新" forState:UIControlStateNormal];
    [latest addTarget:self action:@selector(scrollFinancialToLatest) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:latest];
    self.financialLatestButton = latest;

    UIButton *examples = [UIButton buttonWithType:UIButtonTypeSystem];
    [examples setTitle:@"组合示例" forState:UIControlStateNormal];
    [examples addTarget:self action:@selector(showFinancialExampleOptions:) forControlEvents:UIControlEventTouchUpInside];

    UIButton *indicators = [UIButton buttonWithType:UIButtonTypeSystem];
    [indicators setTitle:@"指标设置" forState:UIControlStateNormal];
    [indicators addTarget:self action:@selector(showFinancialIndicatorOptions:) forControlEvents:UIControlEventTouchUpInside];

    UIButton *scale = [UIButton buttonWithType:UIButtonTypeSystem];
    [scale setTitle:@"价格轴" forState:UIControlStateNormal];
    [scale addTarget:self action:@selector(showFinancialPriceAxisOptions:) forControlEvents:UIControlEventTouchUpInside];

    UIButton *dates = [UIButton buttonWithType:UIButtonTypeSystem];
    [dates setTitle:@"定位时间" forState:UIControlStateNormal];
    [dates addTarget:self action:@selector(showFinancialDateOptions:) forControlEvents:UIControlEventTouchUpInside];

    self.financialMenuButtons = @[examples, indicators, scale, dates];
    for (UIButton *button in self.financialMenuButtons) {
        [self.view addSubview:button];
    }
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectZero];
    chart.style = style;
    chart.risingColor = JHDemoColor(0x078479);
    chart.fallingColor = JHDemoColor(0xBE526E);
    chart.flatColor = JHDemoColor(0x63718C);
    chart.showsLatestPrice = YES;
    chart.showsCrosshairLabels = YES;
    chart.priceDecimalPlaces = 2;
    chart.priceMovingAveragePeriods = @[@7, @25, @99];
    chart.volumeMovingAveragePeriods = @[@5, @10];
    chart.delegate = self;
    self.financialChart = chart;
    [self installExampleCardInView:self.view];
    [self.exampleCard addSubview:chart];
    chart.indicators = 0;
    [self changeFinancialInterval:periods];

    UILabel *sourceLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    sourceLabel.text = @"模拟行情 · 拖动左侧价格轴缩放 · 双击复位";
    sourceLabel.font = [UIFont systemFontOfSize:12];
    sourceLabel.textColor = UIColor.darkGrayColor;
    [self.view addSubview:sourceLabel];
    self.financialHint = sourceLabel;
}

/// On rotation, reflow the toolbar and chart within the safe area and reserve space for the time axis and interaction hints.
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.financialChart) {
        [self layoutExampleChart];
        return;
    }
    CGRect safe = self.view.safeAreaLayoutGuide.layoutFrame;
    if (CGRectIsEmpty(safe)) safe = self.view.bounds;
    CGFloat left = CGRectGetMinX(safe) + JHDemoCardMargin;
    CGFloat width = MAX(0, CGRectGetWidth(safe) - 2 * JHDemoCardMargin);
    CGFloat top = CGRectGetMinY(safe) + 8;
    CGFloat latestWidth = MIN(80, width * 0.28);
    self.financialPeriodControl.frame = CGRectMake(left, top, MAX(0, width - latestWidth - 4), 30);
    self.financialLatestButton.frame = CGRectMake(left + width - latestWidth, top, latestWidth, 30);
    CGFloat menuWidth = MAX(0, width - 6) / self.financialMenuButtons.count;
    [self.financialMenuButtons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger index, BOOL *stop) {
        button.frame = CGRectMake(left + index * (menuWidth + 2), top + 36, menuWidth, 28);
    }];
    CGFloat cardTop = top + 70;
    CGFloat available = CGRectGetMaxY(safe) - cardTop - JHDemoCardInset - 29;
    // In short landscape layouts, reduce the card header height to give price and volume more room.
    BOOL compact = available < 256;
    CGFloat height = self.capturesPreview ? self.previewFinancialHeight
        : MIN(430, MAX(0, available - (compact ? 6 : JHDemoCardHeader)));
    self.financialChart.frame = [self layoutCardAt:CGPointMake(left, cardTop) width:width plotHeight:height];
    self.exampleHeading.hidden = self.exampleDetail.hidden = self.exampleRule.hidden = compact;
    if (compact) {
        CGRect chartFrame = self.financialChart.frame;
        chartFrame.origin.y = 6;
        self.financialChart.frame = chartFrame;
        CGRect cardFrame = self.exampleCard.frame;
        cardFrame.size.height -= JHDemoCardHeader - 6;
        self.exampleCard.frame = cardFrame;
    }
    self.financialHint.frame = CGRectMake(left, CGRectGetMaxY(self.exampleCard.frame) + 3, width, 24);
}

/// Use the demo menu to switch axis modes, restore autoscaling, or adjust right padding.
- (void)showFinancialPriceAxisOptions:(UIButton *)button {
    JHFinancialChart *chart = self.financialChart;
    NSArray<NSString *> *names = @[@"线性", @"对数", @"百分比"];
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"价格轴"
        message:@"上下拖动左侧价格轴可缩放，双击恢复自动。" preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSUInteger index = 0; index < names.count; index++) {
        NSString *title = chart.priceScaleMode == (NSInteger)index ? [names[index] stringByAppendingString:@" ✓"] : names[index];
        [menu addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            chart.priceScaleMode = (JHFinancialPriceScaleMode)index;
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"恢复自动缩放" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [chart resetPriceRange];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:chart.rightMargin > 0 ? @"取消右侧留白" : @"增加右侧留白"
                                            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        chart.rightMargin = chart.rightMargin > 0 ? 0 : 30;
    }]];
    __weak typeof(self) weakSelf = self;
    [menu addAction:[UIAlertAction actionWithTitle:chart.markers.count ? @"清除样例标注" : @"显示样例标注"
                                            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf toggleFinancialAnnotations];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.sourceView = button;
    menu.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}

/// Use the visible samples to demonstrate horizontal lines, trade markers, and event markers.
- (void)toggleFinancialAnnotations {
    JHFinancialChart *chart = self.financialChart;
    if (chart.markers.count || chart.priceLines.count) {
        chart.markers = @[];
        chart.priceLines = @[];
        return;
    }
    NSRange window = chart.visibleRange;
    if (window.length < 4) return;
    NSArray<JHFinancialSample *> *samples = chart.samples;
    JHFinancialSample *entry = samples[window.location + window.length / 4];
    JHFinancialSample *event = samples[window.location + window.length / 2];
    JHFinancialSample *exit = samples[window.location + window.length * 3 / 4];
    chart.priceLines = @[[[JHFinancialPriceLine alloc] initWithPrice:event.close title:@"Reference" color:JHDemoColor(0x586987)]];
    chart.markers = @[
        [[JHFinancialMarker alloc] initWithCandleDate:entry.date price:entry.close style:JHFinancialMarkerStyleBuy
            title:@"Entry" color:JHDemoPalette()[1]],
        [[JHFinancialMarker alloc] initWithCandleDate:event.date price:event.close style:JHFinancialMarkerStyleEvent
            title:@"Event" color:JHDemoPalette()[2]],
        [[JHFinancialMarker alloc] initWithCandleDate:exit.date price:exit.close style:JHFinancialMarkerStyleSell
            title:@"Exit" color:JHDemoPalette()[5]]
    ];
}

/// Browse preset ranges within loaded market data or jump to an entered date.
- (void)showFinancialDateOptions:(UIButton *)button {
    const struct { NSString * __unsafe_unretained title; NSTimeInterval duration; } ranges[] = {
        {@"最近 24 小时", 86400}, {@"最近 7 天", 7 * 86400}, {@"最近 30 天", 30 * 86400}
    };
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"定位时间"
        message:@"使用已加载的 K 线。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSUInteger index = 0; index < sizeof(ranges) / sizeof(ranges[0]); index++) {
        NSTimeInterval duration = ranges[index].duration;
        [menu addAction:[UIAlertAction actionWithTitle:ranges[index].title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSDate *end = weakSelf.financialLastSample.date;
            [weakSelf.financialChart showDateRangeFrom:[end dateByAddingTimeInterval:-duration] through:end];
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"跳到指定时间" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf promptForFinancialDate];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.sourceView = button;
    menu.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}

/// Parse the date in the demo market's time zone and preserve the zoom level when jumping.
- (void)promptForFinancialDate {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.timeZone = self.financialChart.dateFormatter.timeZone;
    formatter.dateFormat = @"yyyy-MM-dd HH:mm";
    UIAlertController *prompt = [UIAlertController alertControllerWithTitle:@"跳到指定时间"
        message:@"输入 UTC 时间，格式为 yyyy-MM-dd HH:mm。" preferredStyle:UIAlertControllerStyleAlert];
    [prompt addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = [formatter stringFromDate:self.financialLastSample.date];
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakPrompt = prompt;
    [prompt addAction:[UIAlertAction actionWithTitle:@"定位" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSDate *date = [formatter dateFromString:weakPrompt.textFields.firstObject.text ?: @""];
        if (!date || ![weakSelf.financialChart scrollToDate:date]) {
            weakSelf.financialHint.text = @"无法定位，请检查输入的 UTC 日期和时间";
            return;
        }
        weakSelf.financialHint.text = @"已定位 · 点击“回到最新”可恢复跟随";
    }]];
    [prompt addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:prompt animated:YES completion:nil];
}

/// Switch presets on the same chart and simulated feed while keeping indicator settings individually editable.
- (void)showFinancialExampleOptions:(UIButton *)button {
    NSArray<NSString *> *names = @[@"日内盯盘", @"趋势与波动", @"量价与动量"];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"K 线组合示例" message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak JHShowController *controller = self;
    for (NSUInteger i = 0; i < names.count; i++) {
        [sheet addAction:[UIAlertAction actionWithTitle:names[i] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [controller applyFinancialExample:(JHFinancialDemoExample)i];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = button;
    sheet.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

/// Each preset specifies indicators, an interval, and a viewport to demonstrate live following, historical browsing, or cross-panel inspection.
- (void)applyFinancialExample:(JHFinancialDemoExample)example {
    NSInteger period;
    NSRange range;
    JHFinancialIndicators indicators;
    NSString *hint;
    switch (example) {
        case JHFinancialDemoExampleIntraday:
            period = 1; // 15m
            range = NSMakeRange(NSNotFound, 60);
            indicators = JHFinancialIndicatorEMA | JHFinancialIndicatorVWAP | JHFinancialIndicatorMACD;
            hint = @"模拟行情 · 滑回右端继续跟盘";
            break;
        case JHFinancialDemoExampleTrend:
            period = 2; // 1H
            range = NSMakeRange(0, 72);
            indicators = JHFinancialIndicatorBollingerBands | JHFinancialIndicatorSupertrend |
                         JHFinancialIndicatorATR | JHFinancialIndicatorDMI;
            hint = @"模拟行情 · 向右拖动加载更早 K 线";
            break;
        case JHFinancialDemoExampleVolume:
            period = 3; // 1D
            range = NSMakeRange(NSNotFound, 48);
            indicators = JHFinancialIndicatorKDJ | JHFinancialIndicatorOBV | JHFinancialIndicatorRSI;
            hint = @"模拟行情 · 长按成交量或指标查值";
            break;
        default:
            return;
    }

    JHFinancialChart *chart = self.financialChart;
    chart.showsVolume = example != JHFinancialDemoExampleTrend;
    chart.priceMovingAveragePeriods = example == JHFinancialDemoExampleVolume ? @[@7, @25] : @[];
    chart.volumeMovingAveragePeriods = chart.showsVolume ? @[@5, @10] : @[];
    chart.indicators = indicators;
    if (self.financialPeriodControl.selectedSegmentIndex != period) {
        self.financialPeriodControl.selectedSegmentIndex = period;
        [self changeFinancialInterval:self.financialPeriodControl];
    }
    chart.visibleRange = range;
    NSRange visible = chart.visibleRange;
    NSUInteger selection = example == JHFinancialDemoExampleVolume && visible.length >= 12
        ? NSMaxRange(visible) - 12 : NSNotFound;
    [chart selectSampleAtIndex:selection];
    self.financialHint.text = hint;
}

/// Toggle one indicator at a time on narrow screens while preserving the interval and zoom position.
- (void)showFinancialIndicatorOptions:(UIButton *)button {
    NSArray<NSString *> *names = @[@"MACD", @"RSI", @"EMA", @"BOLL", @"KDJ", @"VWAP", @"ATR", @"OBV", @"DMI / ADX", @"Supertrend"];
    const JHFinancialIndicators flags[] = {JHFinancialIndicatorMACD, JHFinancialIndicatorRSI, JHFinancialIndicatorEMA,
        JHFinancialIndicatorBollingerBands, JHFinancialIndicatorKDJ, JHFinancialIndicatorVWAP, JHFinancialIndicatorATR,
        JHFinancialIndicatorOBV, JHFinancialIndicatorDMI, JHFinancialIndicatorSupertrend};
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"K 线指标" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak JHFinancialChart *chart = self.financialChart;
    JHFinancialIndicators all = JHFinancialIndicatorNone;
    for (NSUInteger i = 0; i < names.count; i++) {
        JHFinancialIndicators flag = flags[i];
        all |= flag;
        NSString *title = chart.indicators & flag ? [@"✓ " stringByAppendingString:names[i]] : names[i];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            chart.indicators ^= flag;
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"全部开启" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        chart.indicators = all;
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"全部关闭" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        chart.indicators = JHFinancialIndicatorNone;
    }]];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"编辑指标参数" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf editFinancialIndicatorParameters];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"恢复副图高度" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [chart resetIndicatorPanelHeights];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = button;
    sheet.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

/// Parse demo input as a list of numbers, accepting ASCII and full-width commas and whitespace around fields.
static NSArray<NSNumber *> *JHFinancialDemoNumbers(NSString *text) {
    NSString *normalized = [text stringByReplacingOccurrencesOfString:@"，" withString:@","];
    NSMutableArray<NSNumber *> *values = [NSMutableArray array];
    for (NSString *field in [normalized componentsSeparatedByString:@","]) {
        NSScanner *scanner = [NSScanner scannerWithString:[field stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]];
        scanner.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        double value = 0;
        if (![scanner scanDouble:&value] || !scanner.isAtEnd || !isfinite(value) || value <= 0) return nil;
        [values addObject:@(value)];
    }
    return values;
}

/// Validate all demo settings expressed as a candle count.
static BOOL JHFinancialDemoPeriodsAreValid(NSArray<NSNumber *> *values) {
    for (NSNumber *value in values) {
        double period = value.doubleValue;
        if (period < 1 || period >= (double)NSUIntegerMax || period != floor(period)) return NO;
    }
    return YES;
}

/// Configure four indicator groups in one form and validate the entire input before saving.
- (void)editFinancialIndicatorParameters {
    JHFinancialChart *chart = self.financialChart;
    NSMutableArray<NSString *> *ema = [NSMutableArray array];
    for (NSNumber *period in chart.emaPeriods) [ema addObject:period.stringValue];
    NSArray<NSString *> *labels = @[@"MACD 快线, 慢线, 信号", @"RSI 周期", @"EMA 周期，以逗号分隔", @"BOLL 周期, 倍数"];
    NSArray<NSString *> *defaults = @[
        [NSString stringWithFormat:@"%lu,%lu,%lu", (unsigned long)chart.macdFastPeriod,
            (unsigned long)chart.macdSlowPeriod, (unsigned long)chart.macdSignalPeriod],
        [NSString stringWithFormat:@"%lu", (unsigned long)chart.rsiPeriod],
        [ema componentsJoinedByString:@","],
        [NSString stringWithFormat:@"%lu,%g", (unsigned long)chart.bollingerPeriod, chart.bollingerDeviationMultiplier]
    ];
    UIAlertController *form = [UIAlertController alertControllerWithTitle:@"指标参数"
        message:@"依次填写 MACD、RSI、EMA 和布林带。EMA 最多六条。" preferredStyle:UIAlertControllerStyleAlert];
    for (NSUInteger i = 0; i < labels.count; i++) {
        [form addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.accessibilityLabel = labels[i];
            field.placeholder = labels[i];
            field.text = defaults[i];
        }];
    }
    __weak UIAlertController *weakForm = form;
    __weak typeof(self) weakSelf = self;
    [form addAction:[UIAlertAction actionWithTitle:@"应用" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSArray<UITextField *> *fields = weakForm.textFields;
        NSArray<NSNumber *> *macd = JHFinancialDemoNumbers(fields[0].text);
        NSArray<NSNumber *> *rsi = JHFinancialDemoNumbers(fields[1].text);
        NSString *emaInput = [fields[2].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSArray<NSNumber *> *emaPeriods = emaInput.length ? JHFinancialDemoNumbers(emaInput) : @[];
        NSArray<NSNumber *> *boll = JHFinancialDemoNumbers(fields[3].text);
        BOOL valid = macd.count == 3 && rsi.count == 1 && emaPeriods && emaPeriods.count <= 6 && boll.count == 2 &&
            JHFinancialDemoPeriodsAreValid(macd) && JHFinancialDemoPeriodsAreValid(rsi) &&
            JHFinancialDemoPeriodsAreValid(emaPeriods) && JHFinancialDemoPeriodsAreValid(@[boll[0]]) &&
            macd[0].unsignedIntegerValue < macd[1].unsignedIntegerValue;
        if (!valid || ![chart setBollingerPeriod:boll[0].unsignedIntegerValue deviationMultiplier:boll[1].doubleValue]) {
            weakSelf.financialHint.text = @"参数无效 · 请使用正整数周期及有效倍数";
            return;
        }
        [chart setMACDFastPeriod:macd[0].unsignedIntegerValue slowPeriod:macd[1].unsignedIntegerValue
                  signalPeriod:macd[2].unsignedIntegerValue];
        chart.rsiPeriod = rsi[0].unsignedIntegerValue;
        chart.emaPeriods = emaPeriods;
        weakSelf.financialHint.text = @"已更新参数 · 拖动副图右上短线调整高度";
    }]];
    [form addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:form animated:YES completion:nil];
}

/// Replace the initial page when the interval changes and reset gestures and history requests for the previous interval.
- (void)changeFinancialInterval:(UISegmentedControl *)control {
    const NSTimeInterval intervals[] = {60, 900, 3600, 86400};
    self.financialInterval = intervals[control.selectedSegmentIndex];
    self.financialTick = 0;
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = self.financialInterval < 86400 ? @"MM-dd HH:mm" : @"MM-dd";
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    self.financialChart.dateFormatter = formatter;
    self.financialChart.markers = @[];
    self.financialChart.priceLines = @[];
    NSArray<JHFinancialSample *> *samples = JHFinancialDemoPage(self.financialInterval, 480, 720);
    self.financialLastSample = samples.lastObject;
    [self.financialChart resetWithSamples:samples];
}

/// Use the public API to return to the live edge.
- (void)scrollFinancialToLatest {
    [self.financialChart scrollToLatest];
}

/// Run the simulated feed only while the market chart demo is visible.
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.financialChart && !self.financialTimer && !self.capturesPreview) {
        self.financialTimer = [NSTimer scheduledTimerWithTimeInterval:0.8 target:self
                                                            selector:@selector(advanceFinancialDemo:) userInfo:nil repeats:YES];
    }
}

/// Release the timer when leaving the demo to stop background drawing and break the retain cycle.
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.financialTimer invalidate];
    self.financialTimer = nil;
}

/// Simulate quote changes within the interval and append a new candle every fifth update.
- (void)advanceFinancialDemo:(NSTimer *)timer {
    JHFinancialSample *last = self.financialLastSample;
    NSTimeInterval interval = self.financialInterval;
    NSUInteger index = (NSUInteger)llround((last.date.timeIntervalSince1970 - JHFinancialDemoEpoch) / interval);
    self.financialTick++;
    JHFinancialSample *next;
    if (self.financialTick % 5 == 0) {
        next = JHFinancialDemoSample(interval, index + 1);
    } else {
        double close = last.close + 0.35 * sin(self.financialTick * 1.8);
        next = [[JHFinancialSample alloc] initWithDate:last.date open:last.open high:MAX(last.high, close)
                                                  low:MIN(last.low, close) close:close volume:last.volume + 12];
    }
    if ([self.financialChart upsertSample:next]) self.financialLastSample = next;
}

/// Simulate loading an earlier page by returning only samples that predate the first candle on the chart.
- (void)financialChart:(JHFinancialChart *)chart loadHistoryBeforeDate:(NSDate *)date
             completion:(JHFinancialHistoryCompletion)completion {
    NSTimeInterval interval = self.financialInterval;
    NSUInteger end = (NSUInteger)llround((date.timeIntervalSince1970 - JHFinancialDemoEpoch) / interval);
    NSUInteger start = end > 120 ? end - 120 : 0;
    completion(JHFinancialDemoPage(interval, start, end), start > 0);
}

/// Show grouped ranges, confidence intervals with estimates, or sample distributions.
- (void)showIntervals:(JHIntervalChartStyle)style {
    JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:[self exampleFrameWithHeight:222]];
    chart.lineColor = JHDemoPalette()[style == JHIntervalChartStyleErrorBar ? 1 : 2];
    chart.fillColor = [chart.lineColor colorWithAlphaComponent:0.26];
    chart.dataInspectionEnabled = YES;
    chart.style = style;
    if (style == JHIntervalChartStyleBoxPlot) {
        chart.xLabels = @[@"A", @"B", @"C", @"D"];
        chart.samples = @[[JHIntervalSample boxWithValues:@[@11, @14, @15, @16, @18, @18, @20, @37]],
                          [JHIntervalSample boxWithValues:@[@8, @13, @15, @19, @21, @23, @25]],
                          [JHIntervalSample boxWithValues:@[@11, @12, @16, @22, @25, @25, @29, @32]],
                          [JHIntervalSample boxWithValues:@[@2, @18, @20, @22, @23, @27, @28, @30]]];
    } else {
        chart.xLabels = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun"];
        chart.samples = @[[JHIntervalSample rangeFrom:8 to:19 estimate:12],
                          [JHIntervalSample rangeFrom:12 to:24 estimate:16],
                          [JHIntervalSample rangeFrom:13 to:26 estimate:19],
                          [JHIntervalSample rangeFrom:11 to:22 estimate:17],
                          [JHIntervalSample rangeFrom:16 to:33 estimate:26],
                          [JHIntervalSample rangeFrom:17 to:37 estimate:29]];
    }
    [self showExampleChart:chart];
}

/// Show a matrix heatmap of working hours or arrange daily data in calendar weeks.
- (void)showHeatmap:(BOOL)calendarStyle {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:[self exampleFrameWithHeight:230]];
    chart.minimumColor = JHDemoColor(0xEEEAFB);
    chart.maximumColor = JHDemoColor(0x54379E);
    chart.missingColor = JHDemoColor(0xF1F4F8);
    chart.dataInspectionEnabled = YES;
    chart.colorDomain = @[@0, @60];
    if (calendarStyle) {
        NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
        calendar.firstWeekday = 2;
        NSDateComponents *components = [NSDateComponents new];
        components.year = 2026;
        components.month = 9;
        components.day = 1;
        NSDate *start = [calendar dateFromComponents:components], *end = start;
        NSMutableDictionary *daily = [NSMutableDictionary dictionary];
        for (NSUInteger day = 0; day < 66; day++) {
            end = [calendar dateByAddingUnit:NSCalendarUnitDay value:day toDate:start options:0];
            if (day % 9) daily[end] = @((day * day + 11 * day + 5) % 61);
        }
        [chart setCalendarValues:daily fromDate:start throughDate:end calendar:calendar];
    } else {
        chart.xLabels = @[@"08:00", @"10:00", @"12:00", @"14:00", @"16:00", @"18:00"];
        chart.yLabels = @[@"Mon", @"Tue", @"Wed", @"Thu", @"Fri"];
        chart.values = @[@[@10, @28, @37, @53, @39, @12],
                         @[@15, @33, @45, @57, @34, @16],
                         @[@9, @40, NSNull.null, @60, @44, @13],
                         @[@12, @34, @39, @49, @37, @14],
                         @[@17, @29, @32, @42, @32, @21]];
    }
    [self showExampleChart:chart];
}

/// Bin raw measurements to show the frequency of adjacent intervals.
- (void)showHistogram {
    JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:[self exampleFrameWithHeight:222]];
    chart.barColor = JHDemoPalette()[2];
    chart.dataInspectionEnabled = YES;
    chart.samples = @[@36, @41, @42, @45, @48, @50, @50, @52, @53, @54, @56, @58,
                      @59, @60, @62, @64, @65, @66, @67, @71, @75, @81];
    chart.binEdges = @[@30, @40, @50, @60, @70, @80, @90];
    [self showExampleChart:chart];
}

/// Show cumulative values or percentage composition for the same time series.
- (void)showStackedAreas:(JHLineChartAreaStacking)stacking {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:230]];
    chart.xLineDataArr = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun"];
    chart.valueArr = @[@[@12, @18, @17, @25, @20, @29],
                       @[@15, @14, @19, @21, @26, @18],
                       @[@7, @12, @11, @15, @19, @22]];
    JHStyleDemoLine(chart, @[JHDemoPalette()[0], JHDemoPalette()[1], JHDemoPalette()[3]]);
    chart.contentFillColorArr = @[[JHDemoPalette()[0] colorWithAlphaComponent:0.34],
                                 [JHDemoPalette()[1] colorWithAlphaComponent:0.34],
                                 [JHDemoPalette()[3] colorWithAlphaComponent:0.34]];
    chart.contentFill = YES;
    chart.areaStacking = stacking;
    chart.hasPoint = NO;
    chart.showPointDescription = NO;
    chart.showValueLeadingLine = NO;
    chart.showYLevelLine = YES;
    [self showExampleChart:chart];
}

/// Demonstrate a bubble chart with two position coordinates and a separate area value.
- (void)showBubbleChart {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:[self exampleFrameWithHeight:229]];
    chart.dataInspectionEnabled = YES;
    chart.contentInsets = UIEdgeInsetsMake(24, 38, 28, 23);
    chart.maxRadius = 24;
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(-2, -1)],
                             [NSValue valueWithCGPoint:CGPointMake(0, 2)],
                             [NSValue valueWithCGPoint:CGPointMake(3, 2)],
                             [NSValue valueWithCGPoint:CGPointMake(7, 5)]];
    chart.bubbleSizeArray = @[@3, @4, @9, @16];
    chart.levelEnable = YES;
    chart.levelValueArray = @[@0, @3];
    chart.levelColorArray = @[[JHDemoPalette()[3] colorWithAlphaComponent:0.82],
                             [JHDemoPalette()[0] colorWithAlphaComponent:0.82],
                             [JHDemoPalette()[1] colorWithAlphaComponent:0.82]];
    [self showExampleChart:chart];
}

/// Show a scatter distribution with numeric positions and three color categories.
- (void)showScatterChart {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:[self exampleFrameWithHeight:229]];
    chart.dataInspectionEnabled = YES;
    chart.contentInsets = UIEdgeInsetsMake(18, 34, 26, 14);
    chart.xLineDataArray = @[@0, @2, @4, @6, @8, @10];
    chart.maxRadius = 5;
    chart.levelEnable = YES;
    chart.levelValueArray = @[@5, @10];
    chart.levelColorArray = @[
        JHDemoPalette()[0], JHDemoPalette()[1], JHDemoPalette()[3]
    ];
    const CGPoint samples[] = {
        {0.6, 2}, {1.0, 3.8}, {1.4, 2.9}, {1.7, 5.5}, {2.0, 4.4}, {2.6, 6.1},
        {2.9, 3.3}, {3.1, 7.6}, {3.7, 5.7}, {4.0, 8.6}, {4.3, 6.4}, {4.8, 7.4},
        {5.1, 10.5}, {5.5, 8.1}, {5.9, 9.7}, {6.1, 7.9}, {6.6, 10.9}, {6.8, 8.7},
        {7.3, 12.7}, {7.9, 10.1}, {8.3, 13.8}, {8.8, 11.5}, {9.3, 14}
    };
    NSMutableArray<NSValue *> *points = [NSMutableArray array];
    for (NSUInteger i = 0; i < sizeof(samples) / sizeof(samples[0]); i++) {
        [points addObject:[NSValue valueWithCGPoint:samples[i]]];
    }
    chart.valueDataArray = points;
    [self showExampleChart:chart];
}

/// Use the same samples for a positive waveform and a bidirectional waveform centered on zero.
- (void)showWave:(JHWaveChartType)type {
    JHWaveChart *chart = [[JHWaveChart alloc] initWithFrame:[self exampleFrameWithHeight:218] andType:type];
    chart.dataInspectionEnabled = YES;
    chart.contentInsets = UIEdgeInsetsMake(18, 16, 28, 16);
    chart.xAndYLineColor = type == JHWaveChartUpType ? JHDemoPalette()[1] : JHDemoPalette()[0];
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:41];
    NSMutableArray<NSNumber *> *values = [NSMutableArray arrayWithCapacity:41];
    for (NSUInteger i = 0; i <= 40; i++) {
        double amplitude = (1 + 0.35 * sin(i * 0.15)) * sin(i * 0.54);
        [values addObject:@(type == JHWaveChartUpType ? fabs(amplitude) : amplitude)];
        [labels addObject:i % 8 == 0 ? [NSString stringWithFormat:@"%lu s", (unsigned long)(i / 4)] : @""];
    }
    chart.xLineDataArr = labels;
    chart.valueDataArr = values;
    [self showExampleChart:chart];
}

-(void)columnChart:(JHColumnChart*)chart columnItem:(UIView *)item didClickAtIndexRow:(NSIndexPath *)indexPath{
    NSLog(@"%@",indexPath);
}

-(void)columnChart:(JHColumnChart*)chart columnItem:(JHColumnItem *)item didClickAtIndexPath:(JHIndexPath *)indexPath{
    self.navigationItem.title = [NSString stringWithFormat:@"柱 · 第 %lu 组", (unsigned long)indexPath.section + 1];
}

/// Show the selected line chart point's original group and value.
- (void)columnChart:(JHColumnChart *)chart didSelectLineValue:(double)value atGroup:(NSUInteger)group {
    self.navigationItem.title = [NSString stringWithFormat:@"线 · %@ · %.1f", chart.xShowInfoText[group], value];
}

/// Show the selected cell's original value in the navigation bar.
- (void)tableChart:(JHTableChart *)chart didSelectCellAtRow:(NSInteger)row column:(NSInteger)column
             subRow:(NSInteger)subRow value:(id)value {
    self.navigationItem.title = [value description];
}

/// Show the selected column title.
- (void)tableChart:(JHTableChart *)chart didSelectColumnTitleAtIndex:(NSInteger)column {
    self.navigationItem.title = chart.colTitleArr[column];
}

/// Show the table title when its header is tapped.
- (void)tableChartDidSelectTitle:(JHTableChart *)chart {
    self.navigationItem.title = chart.tableTitleString;
}












/// Plot steps at their actual event times and use nearly a year of dense data to test gestures.
- (void)showStepTimeSeries {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:250]];
    JHStyleDemoLine(chart, @[JHDemoPalette()[0]]);
    chart.contentInsets = UIEdgeInsetsMake(26, 38, 32, 14);
    chart.animationDuration = 0;
    chart.enablesViewportInteraction = YES;
    chart.stepMode = JHLineChartStepModeAfter;
    chart.hasPoint = NO;
    chart.showPointDescription = NO;
    chart.showValueLeadingLine = NO;
    chart.showYLevelLine = YES;
    chart.accessibilityIdentifier = @"step-time-series";
    chart.chartTitle = @"库存变动";
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    formatter.dateFormat = @"MMM d";
    chart.xDateFormatter = formatter;
    chart.chartAccessibilityXTitle = @"实际变动时间";
    chart.chartAccessibilityYTitle = @"库存";
    chart.chartAccessibilitySeriesNames = @[@"库存"];
    chart.chartAccessibilitySummary = @"不等间隔的库存变动，库存量维持不变直到下一次记录。";
    NSDate *origin = [NSDate dateWithTimeIntervalSince1970:1735689600];
    NSMutableArray *times = [NSMutableArray array], *stock = [NSMutableArray array];
    for (NSUInteger i = 0; i < 1200; i++) {
        [times addObject:[origin dateByAddingTimeInterval:i * 25000 + i * i % 20000]];
        [stock addObject:@(85 + 30 * cos(i / 22.0) - 2 * (i % 12))];
    }
    chart.xLineDataArr = @[];
    chart.xValues = times;
    chart.valueArr = @[stock];
    [chart setViewportFromFraction:0.87 toFraction:1];
    __weak typeof(self) weakSelf = self;
    chart.selectionHandler = ^(JHLineChart *sender, NSUInteger series, NSUInteger index, double value) {
        weakSelf.navigationItem.title = [NSString stringWithFormat:@"库存 %.0f · 第 %lu 次记录", value, (unsigned long)index + 1];
    };
    [self showExampleChart:chart];
}

/// Compare actual and target values for different business units side by side.
- (void)showBulletChart {
    JHBulletChart *chart = [[JHBulletChart alloc] initWithFrame:[self exampleFrameWithHeight:198]];
    chart.bandColors = @[JHDemoColor(0xEEF0FA), JHDemoColor(0xDFE5FC), JHDemoColor(0xCCD6F8)];
    chart.valueColor = JHDemoPalette()[0];
    chart.targetColor = JHDemoColor(0x172B55);
    chart.dataInspectionEnabled = YES;
    NSArray *ranges = @[@60, @85, @110];
    chart.items = @[
        [[JHBulletItem alloc] initWithTitle:@"Soho" value:81 target:85 rangeLimits:ranges],
        [[JHBulletItem alloc] initWithTitle:@"Union" value:96 target:90 rangeLimits:ranges],
        [[JHBulletItem alloc] initWithTitle:@"Market" value:58 target:75 rangeLimits:ranges],
        [[JHBulletItem alloc] initWithTitle:@"Harbor" value:106 target:100 rangeLimits:ranges],
    ];
    [self showExampleChart:chart];
}

/// Show latency datasets with similar medians and different distribution shapes.
- (void)showViolinChart {
    JHViolinChart *chart = [[JHViolinChart alloc] initWithFrame:[self exampleFrameWithHeight:223]];
    chart.dataInspectionEnabled = YES;
    NSMutableArray *first = [NSMutableArray array], *second = [NSMutableArray array], *third = [NSMutableArray array];
    for (NSUInteger i = 0; i < 240; i++) {
        double noise = sin(i * 2.13) * 6 + cos(i * 0.731) * 3;
        [first addObject:@(35 + noise)];
        [second addObject:@((i % 2 ? 22 : 48) + noise)];
        [third addObject:@(42 + noise * 2 + i % 8)];
    }
    chart.sampleGroups = @[first, second, third];
    chart.groupTitles = @[@"Service A", @"Service B", @"Service C"];
    chart.groupColors = @[JHDemoPalette()[0], JHDemoPalette()[2], JHDemoPalette()[1]];
    [self showExampleChart:chart];
}

/// Use simulated trades by price to show the peak-volume price and the value area.
- (void)showVolumeProfile {
    JHVolumeProfileChart *chart = [[JHVolumeProfileChart alloc] initWithFrame:[self exampleFrameWithHeight:242]];
    chart.valueAreaColor = JHDemoPalette()[1];
    chart.outsideValueAreaColor = JHDemoColor(0x9DCBC7);
    chart.pointOfControlColor = JHDemoPalette()[0];
    chart.dataInspectionEnabled = YES;
    NSMutableArray *trades = [NSMutableArray array];
    for (NSUInteger i = 0; i < 500; i++) {
        double price = 116 + 5 * sin(i * 0.132) + 1.4 * cos(i * 0.83);
        [trades addObject:[[JHPriceVolumeSample alloc] initWithPrice:price volume:6 + i % 19]];
    }
    chart.samples = trades;
    chart.minimumPrice = @109;
    chart.maximumPrice = @123;
    chart.binCount = 22;
    [self showExampleChart:chart];
}

/// Show a service topology with cycles, bidirectional links, and self-loops.
- (void)showNetworkChart {
    JHNetworkChart *chart = [[JHNetworkChart alloc] initWithFrame:[self exampleFrameWithHeight:255]];
    chart.nodeColor = JHDemoPalette()[1];
    chart.linkColor = JHDemoColor(0x8EA7BD);
    chart.contentInsets = UIEdgeInsetsMake(20, 18, 20, 42);
    chart.nodeTitles = @[@"Client", @"Gateway", @"Orders", @"Payments", @"Cache", @"Queue", @"Reports", @"Logs"];
    NSArray *pairs = @[@[@0,@1], @[@1,@2], @[@1,@3], @[@2,@4], @[@3,@5], @[@5,@2], @[@2,@3], @[@3,@2], @[@6,@6]];
    NSMutableArray *links = [NSMutableArray array];
    for (NSArray<NSNumber *> *pair in pairs) {
        [links addObject:[[JHNetworkLink alloc] initWithSourceIndex:pair[0].unsignedIntegerValue
                                                      targetIndex:pair[1].unsignedIntegerValue]];
    }
    chart.links = links;
    chart.directed = YES;
    __weak typeof(self) weakSelf = self;
    chart.selectionHandler = ^(JHNetworkChart *sender, NSUInteger index) {
        weakSelf.navigationItem.title = sender.nodeTitles[index];
    };
    [self showExampleChart:chart];
}

/// Show row-spanning groups and column-spanning headers. A tap anywhere in a merged region resolves to its top-left cell.
- (void)showMergedTable {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:[self exampleFrameWithHeight:0]];
    JHStyleDemoTable(table);
    table.dataArr = @[@[@"", @"Requests", @"", @"Period"], @[@"East", @"Total", @"Success", @"Control"],
                      @[@"", @"2200", @"98.7%", @"Prior"], @[@"West", @"3100", @"99.1%", @"Current"],
                      @[@"", @"2700", @"97.9%", @"Prior"]];
    table.cellSpans = @[
        [[JHTableCellSpan alloc] initWithRows:NSMakeRange(0, 1) columns:NSMakeRange(1, 2)],
        [[JHTableCellSpan alloc] initWithRows:NSMakeRange(1, 2) columns:NSMakeRange(0, 1)],
        [[JHTableCellSpan alloc] initWithRows:NSMakeRange(3, 2) columns:NSMakeRange(0, 1)],
    ];
    table.delegate = self;
    [self showExampleChart:table];
}

/// Share timestamps across two charts and switch between point selection, range selection, and live appends.
- (void)showLinkedTrends {
    JHChart *container = [[JHChart alloc] initWithFrame:[self exampleFrameWithHeight:430]];
    CGFloat width = CGRectGetWidth(container.bounds);
    UISegmentedControl *mode = [[UISegmentedControl alloc] initWithItems:self.capturesPreview ? @[@"Pan", @"Range"] : @[@"滑动", @"选区"]];
    mode.selectedSegmentIndex = 0;

    JHLineChart *overview = [[JHLineChart alloc] initWithFrame:CGRectMake(0, 85, width, 164)];
    JHLineChart *detail = [[JHLineChart alloc] initWithFrame:CGRectMake(0, 263, width, 161)];
    NSDate *origin = [NSDate dateWithTimeIntervalSince1970:1735689600];
    NSMutableArray *dates = [NSMutableArray array], *first = [NSMutableArray array], *second = [NSMutableArray array], *third = [NSMutableArray array];
    for (NSUInteger i = 0; i < 24; i++) {
        [dates addObject:[origin dateByAddingTimeInterval:i * 60]];
        [first addObject:@(24 + 6 * sin(i / 3.0))];
        [second addObject:@(18 + 4 * cos(i / 3.0))];
        [third addObject:@(90 + 30 * sin(i / 3.0))];
    }
    for (JHLineChart *chart in @[overview, detail]) {
        chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        chart.xValues = dates;
        JHStyleDemoLine(chart, @[JHDemoPalette()[0]]);
        chart.contentInsets = UIEdgeInsetsMake(25, 38, 26, 12);
        chart.enablesViewportInteraction = YES;
        chart.animationDuration = 0;
        chart.hasPoint = NO;
        chart.showPointDescription = NO;
        chart.showValueLeadingLine = NO;
        chart.showsAllSeriesInSelection = YES;
        chart.streamCapacity = 60;
        NSDateFormatter *formatter = [NSDateFormatter new];
        formatter.dateFormat = @"HH:mm";
        formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
        chart.xDateFormatter = formatter;
        [container addSubview:chart];
    }
    overview.accessibilityIdentifier = @"linked-overview";
    detail.accessibilityIdentifier = @"linked-detail";
    overview.topDescription = @"Service latency (ms)";
    overview.seriesNames = @[@"Service A", @"Service B"];
    overview.valueLineColorArr = @[JHDemoPalette()[0], JHDemoPalette()[1]];
    overview.valueArr = @[first, second];
    detail.topDescription = @"Request volume";
    detail.seriesNames = @[@"请求"];
    detail.valueLineColorArr = @[JHDemoPalette()[3]];
    detail.valueArr = @[third];
    UIScrollView *legend = overview.seriesLegendView;
    legend.frame = CGRectMake(12, 41, MAX(0, width - 24), 44);
    legend.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [container addSubview:legend];

    __weak JHLineChart *peer = detail;
    __weak typeof(self) owner = self;
    overview.domainSelectionHandler = ^(JHLineChart *chart, id x, NSDictionary *values) { [peer selectXValue:x]; };
    overview.rangeSelectionHandler = ^(JHLineChart *chart, id lower, id upper) {
        if ([peer selectXRangeFrom:lower to:upper]) {
            owner.navigationItem.title = [NSString stringWithFormat:@"已联动 %@–%@",
                [chart.xDateFormatter stringFromDate:lower], [chart.xDateFormatter stringFromDate:upper]];
        }
    };
    self.trendOverview = overview;
    self.trendDetail = detail;
    [mode addTarget:self action:@selector(changeTrendMode:) forControlEvents:UIControlEventValueChanged];
    UIButton *append = [UIButton buttonWithType:UIButtonTypeSystem];
    [append setTitle:self.capturesPreview ? @"Add minute" : @"追加一分钟" forState:UIControlStateNormal];
    [append addTarget:self action:@selector(appendTrendMinute:) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *controls = [[UIStackView alloc] initWithArrangedSubviews:@[mode, append]];
    controls.frame = CGRectMake(12, 4, MAX(0, width - 24), 32);
    controls.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    controls.distribution = UIStackViewDistributionFillEqually;
    controls.spacing = 10;
    [container addSubview:controls];
    [self showExampleChart:container];
    [overview showAnimation];
    [detail showAnimation];
}

/// Use one gesture handler for single-finger range selection and viewport panning.
- (void)changeTrendMode:(UISegmentedControl *)control {
    self.trendOverview.enablesRangeSelection = control.selectedSegmentIndex == 1;
    [self.trendOverview clearXRangeSelection];
    [self.trendDetail clearXRangeSelection];
}

/// Use the batch append API to add data at the same time to both charts.
- (void)appendTrendMinute:(UIButton *)button {
    NSDate *last = self.trendOverview.xValues.lastObject;
    NSDate *next = [last dateByAddingTimeInterval:60];
    double phase = next.timeIntervalSinceReferenceDate / 180;
    [self.trendOverview appendXValues:@[next] seriesValues:@[@[@(24 + 6 * sin(phase))], @[@(18 + 4 * cos(phase))]]];
    if ([self.trendDetail appendXValues:@[next] seriesValues:@[@[@(90 + 30 * sin(phase))]]]) {
        NSDateFormatter *formatter = self.trendOverview.xDateFormatter;
        self.navigationItem.title = [NSString stringWithFormat:@"已追加 %@", [formatter stringFromDate:next]];
    }
}

/// Show the cumulative contribution of fault categories while preserving original category indices.
- (void)showParetoChart {
    JHParetoChart *chart = [[JHParetoChart alloc] initWithFrame:[self exampleFrameWithHeight:222]];
    chart.barColor = JHDemoPalette()[2];
    chart.cumulativeColor = JHDemoPalette()[1];
    chart.categoryTitles = @[@"Timeout", @"Config", @"Network", @"Upstream", @"Other"];
    chart.categoryValues = @[@84, @24, @49, @11, @6];
    __weak typeof(self) owner = self;
    chart.categorySelectionHandler = ^(JHParetoChart *sender, NSUInteger index, double count, double percentage) {
        owner.navigationItem.title = [NSString stringWithFormat:@"%@ · %.0f · %.1f%%",
                                      sender.categoryTitles[index], count, percentage];
    };
    [self showExampleChart:chart];
}

/// Use simulated orders and accumulate each side outward from its own best price.
- (void)showOrderBookDepth {
    JHOrderBookDepthChart *chart = [[JHOrderBookDepthChart alloc] initWithFrame:[self exampleFrameWithHeight:229]];
    JHStyleDemoLine(chart, @[JHDemoPalette()[1], JHDemoPalette()[5]]);
    chart.contentInsets = UIEdgeInsetsMake(24, 36, 28, 14);
    chart.animationDuration = 0;
    chart.enablesViewportInteraction = YES;
    chart.showsAllSeriesInSelection = YES;
    chart.seriesNames = @[@"Bid", @"Ask"];
    NSMutableArray *bids = [NSMutableArray array], *asks = [NSMutableArray array];
    for (NSUInteger level = 0; level < 12; level++) {
        [bids addObject:[[JHOrderBookLevel alloc] initWithPrice:99.5 - level * 0.5 quantity:4 + level % 3]];
        [asks addObject:[[JHOrderBookLevel alloc] initWithPrice:100.5 + level * 0.5 quantity:3 + level % 5]];
    }
    chart.bids = bids;
    chart.asks = asks;
    chart.topDescription = @"Best bid 99.5  /  Best ask 100.5";
    [self showExampleChart:chart];
}

/// Keep each period's color fixed so the direction of change is visible for each region.
- (void)showDumbbellChart {
    JHDumbbellChart *chart = [[JHDumbbellChart alloc] initWithFrame:[self exampleFrameWithHeight:222]];
    chart.firstColor = JHDemoPalette()[2];
    chart.secondColor = JHDemoPalette()[1];
    chart.firstTitle = @"Prior";
    chart.secondTitle = @"Current";
    chart.items = @[
        [[JHDumbbellItem alloc] initWithTitle:@"East" firstValue:42 secondValue:65],
        [[JHDumbbellItem alloc] initWithTitle:@"South" firstValue:61 secondValue:48],
        [[JHDumbbellItem alloc] initWithTitle:@"North" firstValue:30 secondValue:51],
        [[JHDumbbellItem alloc] initWithTitle:@"West" firstValue:37 secondValue:37]
    ];
    [self showExampleChart:chart];
}

/// Expand a department to see its teams and preserve descendant state when reopening a branch.
- (void)showTreeChart {
    JHTreeChart *chart = [[JHTreeChart alloc] initWithFrame:[self exampleFrameWithHeight:228]];
    chart.contentInsets = UIEdgeInsetsZero;
    JHHierarchyNode *ios = [[JHHierarchyNode alloc] initWithTitle:@"iOS" weight:4];
    JHHierarchyNode *android = [[JHHierarchyNode alloc] initWithTitle:@"Android" weight:4];
    JHHierarchyNode *mobile = [[JHHierarchyNode alloc] initWithTitle:@"Mobile" children:@[ios, android]];
    JHHierarchyNode *web = [[JHHierarchyNode alloc] initWithTitle:@"Web" weight:3];
    JHHierarchyNode *engine = [[JHHierarchyNode alloc] initWithTitle:@"Engineering" children:@[mobile, web]];
    JHHierarchyNode *support = [[JHHierarchyNode alloc] initWithTitle:@"Support" weight:2];
    chart.root = [[JHHierarchyNode alloc] initWithTitle:@"Product" children:@[engine, support]];
    [self showExampleChart:chart];
}

/// The two linked plots have independent switches. Keep only distinct event names in the demo.
- (void)addDebugOptionForChart:(JHChart *)chart name:(NSString *)name toSheet:(UIAlertController *)sheet {
    NSString *title = [name stringByAppendingString:chart.debugEnabled ? @"关闭调试日志" : @"开启调试日志"];
    NSArray *names = [self.eventNames objectForKey:chart].array;
    if (names.count) {
        NSString *summary = [name stringByAppendingString:[names componentsJoinedByString:@" · "]];
        sheet.message = sheet.message ? [NSString stringWithFormat:@"%@\n%@", sheet.message, summary] : summary;
    }
    [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        if (chart.debugEnabled) {
            chart.eventHandler = nil;
            chart.debugEnabled = NO;
            [self.eventNames removeObjectForKey:chart];
            return;
        }
        if (!self.eventNames) self.eventNames = [NSMapTable weakToStrongObjectsMapTable];
        NSMutableOrderedSet *observed = [NSMutableOrderedSet orderedSet];
        [self.eventNames setObject:observed forKey:chart];
        chart.eventHandler = ^(JHChart *sender, JHChartEvent *event) { [observed addObject:event.type]; };
        chart.debugEnabled = YES;
        [chart setNeedsDisplay];
    }]];
}

/// Keep the original chart data intact while sharing a user-selected local file.
- (void)showExportOptions:(UIBarButtonItem *)sender {
    JHChart *chart = self.exampleChart ?: self.financialChart;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"图表操作" message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    if (self.trendOverview) {
        [self addDebugOptionForChart:self.trendOverview name:@"概览 · " toSheet:sheet];
        [self addDebugOptionForChart:self.trendDetail name:@"详情 · " toSheet:sheet];
    } else {
        [self addDebugOptionForChart:chart name:@"" toSheet:sheet];
        [self addExportOptionsForChart:chart sender:sender toSheet:sheet];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.barButtonItem = sender;
    [self presentViewController:sheet animated:YES completion:nil];
}

/// Offer only the file formats supported by this chart.
- (void)addExportOptionsForChart:(JHChart *)chart sender:(UIBarButtonItem *)sender toSheet:(UIAlertController *)sheet {
    NSArray *formats = [chart isKindOfClass:JHPlotChart.class] ? @[@"PNG",@"JPEG",@"PDF",@"CSV"] : @[@"PNG",@"JPEG",@"PDF"];
    __weak typeof(self) owner = self;
    for (NSString *format in formats) {
        [sheet addAction:[UIAlertAction actionWithTitle:format style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSData *data;
            if ([format isEqualToString:@"PDF"]) data = [chart chartPDFData];
            else if ([format isEqualToString:@"CSV"]) data = [JHChart CSVDataForRows:((JHPlotChart *)chart).submittedRows];
            else if ([format isEqualToString:@"JPEG"]) data = [chart chartJPEGDataWithScale:2 quality:0.92];
            else data = [chart chartPNGDataWithScale:2];
            NSString *file = [NSString stringWithFormat:@"chart-%@.%@",NSUUID.UUID.UUIDString,format.lowercaseString];
            NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:file]];
            NSError *error = nil;
            if (!data || ![data writeToURL:url options:NSDataWritingAtomic error:&error]) {
                NSLog(@"JHChart demo export failed for %@: %@", format, error);
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"导出失败"
                    message:error.localizedDescription ?: @"请检查图表尺寸后重试" preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
                [owner presentViewController:alert animated:YES completion:nil];
                return;
            }
            UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
            share.popoverPresentationController.barButtonItem = sender;
            share.completionWithItemsHandler = ^(UIActivityType type, BOOL done, NSArray *items, NSError *failure) {
                [NSFileManager.defaultManager removeItemAtURL:url error:nil];
            };
            [owner presentViewController:share animated:YES completion:nil];
        }]];
    }
}

/// Compare actual orders, a plan and campaign events without matching the scales of several views.
- (void)showCombinedSeries {
    JHCombinedChart *chart = [[JHCombinedChart alloc] initWithFrame:[self exampleFrameWithHeight:252]];
    chart.categoryLabels = @[@"Mon",@"Tue",@"Wed",@"Thu",@"Fri",@"Sat",@"Sun"];
    chart.series = @[
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBar title:@"Orders"
                                  values:@[@26,@38,@32,@55,@43,@62,@49]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeLine title:@"Forecast"
                                  values:@[@34,@36,@44,@45,@51,@53,@60]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeScatter title:@"Campaign"
                                  values:@[NSNull.null,@48,NSNull.null,@65,NSNull.null,@76,NSNull.null]]
    ];
    chart.contentInsets = UIEdgeInsetsMake(10,2,8,4);
    chart.palette = @[JHDemoColor(0xB6C3F7), JHDemoColor(0x3045A8), JHDemoColor(0xD5591D)];
    chart.dataInspectionEnabled = YES;
    chart.accessibilityIdentifier = self.example.slug;
    [self showExampleChart:chart];
}

/// Display independent goals using the same category readouts as the radial bar example.
- (void)showProgressRings {
    JHRadialBarChart *chart = [[JHRadialBarChart alloc] initWithFrame:[self exampleFrameWithHeight:258]];
    chart.labels = @[@"Move",@"Exercise",@"Stand"];
    chart.values = @[@435,@22,@7];
    chart.targetValues = @[@500,@30,@12];
    chart.fullCircle = YES;
    chart.roundedEnds = YES;
    chart.ringWidth = 17;
    chart.ringSpacing = 6;
    chart.dataReadoutFormatter = ^NSString *(JHChartDataSelection *hit) {
        return [NSString stringWithFormat:@"%@  %@ / %@",hit.title,hit.readings[@"Value"],hit.readings[@"Target"]];
    };
    UILabel *center = JHDemoBadge(92,UIColor.clearColor);
    center.textColor = JHDemoColor(0x334568);
    center.text = @"Today";
    [chart addOverlayView:center position:JHChartPositionCenter];
    [self showPlot:chart];
}

/// Use a gradient and hollow markers for the current series and dashes for the previous week.
- (void)showGradientLine {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:238]];
    UIColor *blue = JHDemoPalette()[0], *teal = JHDemoPalette()[1];
    JHStyleDemoLine(chart, @[blue,JHDemoColor(0x929FBA)]);
    chart.xLineDataArr = @[@"Mon",@"Tue",@"Wed",@"Thu",@"Fri",@"Sat",@"Sun"];
    chart.yLineDataArr = @[@0,@5,@10,@15,@20,@25];
    chart.valueArr = @[@[@7,@13,@11,@16,@15,@21,@19],@[@4,@6,@8,@8,@10,@11,@14]];
    chart.yAxisLabelFormatter = ^NSString *(double value, BOOL right) {
        return [NSString stringWithFormat:@"%.0f%%",value];
    };
    chart.showXLevelLine = YES;
    chart.markerRadius = 4;
    chart.markerHoleRatio = 0.5;
    chart.contentFill = YES;
    chart.contentFillColorArr = @[UIColor.clearColor, UIColor.clearColor];
    chart.areaGradientColors = @[@[[blue colorWithAlphaComponent:0.35], [teal colorWithAlphaComponent:0.03]]];
    chart.lineGradientColors = @[@[blue,teal]];
    chart.lineDashPatterns = @[@[],@[@5,@4]];
    [self showExampleChart:chart];
}

/// Demonstrate the signed baseline and per-bar styling with a custom total label.
- (void)showSignedColumns {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:[self exampleFrameWithHeight:238]];
    chart.animationDuration = 0;
    chart.usesSignedVerticalScale = YES;
    chart.xShowInfoText = @[@"Jan",@"Feb",@"Mar",@"Apr",@"May",@"Jun"];
    chart.valueArr = @[@[@18],@[@(-8)],@[@23],@[@15],@[@(-4)],@[@32]];
    chart.columnWidth = 30;
    chart.typeSpace = 17;
    chart.gridLineCount = 4;
    chart.originSize = CGPointMake(32,24);
    chart.xDescTextFontSize = chart.yDescTextFontSize = 10;
    chart.colorForXYLine = JHDemoColor(0x8998AE);
    chart.dashColor = JHDemoColor(0xD4DDEA);
    chart.drawTextColorForX_Y = JHDemoColor(0x475872);
    chart.barCornerRadius = 5;
    chart.barGradientColors = @[JHDemoColor(0x3A4BB1),JHDemoColor(0x8594EA)];
    chart.valueLabelFormatter = ^NSString *(double value) { return [NSString stringWithFormat:@"%+.0f",value]; };
    [self showExampleChart:chart];
}

/// Use true fixed-size markers, including observations below zero, without a synthetic bubble-size series.
- (void)showScatterMarkers {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:[self exampleFrameWithHeight:232]];
    chart.markerShape = JHChartMarkerShapeDiamond;
    chart.markerRadius = 7;
    chart.markerHoleRatio = 0.52;
    chart.markerColor = JHDemoPalette()[0];
    chart.trendlineColor = JHDemoPalette()[1];
    chart.xLineDataArray = @[@(-10),@(-5),@0,@5,@10];
    chart.xAndYLineColor = JHDemoColor(0x76869F);
    chart.contentInsets = UIEdgeInsetsMake(10,34,24,14);
    NSMutableArray *points = [NSMutableArray array];
    for (NSInteger i = -9; i <= 9; i++) {
        double y = -0.52 * i + 2.9 * sin(2.7*i) + 0.9 * cos(i);
        [points addObject:[NSValue valueWithCGPoint:CGPointMake(i,y)]];
    }
    chart.valueDataArray = points;
    chart.dataInspectionEnabled = YES;
    [self showExampleChart:chart];
}

/// Rotate the first slice to twelve o'clock and display only percentages that fit inside the sectors.
- (void)showSliceValues {
    JHPieChart *chart = [[JHPieChart alloc] initWithFrame:[self exampleFrameWithHeight:252]];
    chart.valueArr = @[@44,@26,@18,@12];
    chart.descArr = @[@"Delivery",@"Pickup",@"Locker",@"In-store"];
    chart.colorArr = @[JHDemoColor(0x4354BD),JHDemoColor(0x067A72),JHDemoColor(0x8B53B7),JHDemoColor(0xC45A24)];
    chart.startAngleDegrees = -90;
    chart.sliceSpacingDegrees = 2;
    chart.showsSliceValues = YES;
    chart.sliceValueFont = [UIFont boldSystemFontOfSize:13];
    chart.showDescripotion = NO;
    chart.positionChangeLengthWhenClick = 5;
    [self showExampleChart:chart];
}

/// Use a consistent readable palette, tap inspection, and margins across the additional demos.
- (void)showPlot:(JHPlotChart *)chart {
    chart.palette = JHDemoPalette();
    chart.contentInsets = UIEdgeInsetsMake(14, 6, 8, 6);
    chart.dataInspectionEnabled = YES;
    chart.accessibilityIdentifier = self.example.slug;
    [self showExampleChart:chart];
}

/// Compare the same channel mix with equal and market-weighted widths.
- (void)showMekko:(JHMekkoStyle)style {
    JHMekkoChart *chart = [[JHMekkoChart alloc] initWithFrame:[self exampleFrameWithHeight:248]];
    chart.style = style;
    chart.rowTitles = @[@"North", @"West", @"East", @"South"];
    chart.columnTitles = @[@"Direct", @"Retail", @"Partner"];
    chart.rows = @[@[@38,@30,@12], @[@12,@27,@21], @[@23,@10,@7], @[@13,@19,@18]];
    if (style == JHMekkoStyleVariwide) {
        chart.columnTitles = @[@"Cost", @"Volume"];
        chart.rows = @[@[@18,@25], @[@27,@14], @[@14,@42], @[@23,@19]];
    }
    [self showPlot:chart];
}

/// Supply each composition chart with the labels and magnitudes needed for its encoding.
- (void)showComposition:(Class)type {
    JHValuePlot *chart = [[type alloc] initWithFrame:[self exampleFrameWithHeight:254]];
    if (type == JHRoseChart.class) {
        chart.labels = @[@"Jan",@"Feb",@"Mar",@"Apr",@"May",@"Jun",@"Jul",@"Aug",@"Sep",@"Oct",@"Nov",@"Dec"];
        chart.values = @[@15,@23,@32,@28,@42,@68,@90,@75,@52,@38,@29,@18];
    } else if (type == JHRadialBarChart.class) {
        chart.labels = @[@"Design",@"Sales",@"Support",@"Ops"];
        chart.values = @[@92,@76,@64,@48];
        chart.dataReadoutFormatter = ^NSString *(JHChartDataSelection *hit) {
            return [NSString stringWithFormat:@"%@ · %@%%",hit.title,hit.readings[@"Value"]];
        };
    } else if (type == JHPyramidChart.class) {
        chart.labels = @[@"Elite",@"Gold",@"Silver",@"Basic"];
        chart.values = @[@12,@38,@65,@125];
    } else if (type == JHWaffleChart.class) {
        chart.labels = @[@"On time",@"Early",@"Delayed",@"Returned"];
        chart.values = @[@62,@18,@14,@6];
    } else if (type == JHPackedBubbleChart.class) {
        chart.labels = @[@"Compute",@"Storage",@"Network",@"Search",@"Logs",@"Queue",@"DNS",@"Mail"];
        chart.values = @[@74,@45,@38,@25,@14,@11,@7,@4];
    } else if (type == JHWordCloudChart.class) {
        chart.labels = @[@"Speed",@"Design",@"Search",@"Support",@"Reports",@"Data",@"Offline",@"Privacy",
                         @"Sync",@"Mobile",@"Tags",@"Teams",@"Export",@"Maps",@"Notes",@"Themes",@"Alerts",@"Logs"];
        chart.values = @[@92,@67,@56,@38,@27,@24,@20,@17,@16,@15,@13,@12,@11,@10,@9,@8,@7,@6];
    } else if (type == JHVennChart.class) {
        chart.labels = @[@"Desktop",@"Mobile",@"Both"];
        chart.values = @[@78,@104,@32];
    }
    [self showPlot:chart];
}

/// Offer an inclusive price filter without changing the source matrix.
- (void)showParallel {
    JHParallelChart *chart = [[JHParallelChart alloc] initWithFrame:[self exampleFrameWithHeight:240]];
    chart.columnTitles = @[@"Price", @"Seats", @"Storage", @"Uptime"];
    chart.rowTitles = @[@"Solo",@"Basic",@"Plus",@"Pro",@"Studio"];
    chart.rows = @[@[@10,@4,@28,@96], @[@20,@12,@40,@93], @[@26,@8,@95,@98],
                   @[@40,@24,@74,@97], @[@55,@18,@120,@99]];
    [self showPlot:chart];
    UIBarButtonItem *toggle = [[UIBarButtonItem alloc] initWithTitle:@"筛选" style:UIBarButtonItemStylePlain
                                                               target:self action:@selector(filterPlans:)];
    if (!self.capturesPreview) self.navigationItem.rightBarButtonItems = @[self.navigationItem.rightBarButtonItem, toggle];
}

/// Alternate between plans priced at most 30 and the complete set.
- (void)filterPlans:(UIBarButtonItem *)sender {
    JHParallelChart *chart = (JHParallelChart *)self.exampleChart;
    if (sender.tag) [chart clearFilter];
    else [chart filterColumn:0 minimum:0 maximum:30];
    sender.tag = !sender.tag;
    sender.title = sender.tag ? @"清除" : @"筛选";
}

/// Normalize traffic sources separately for each cohort.
- (void)showTernary {
    JHTernaryChart *chart = [[JHTernaryChart alloc] initWithFrame:[self exampleFrameWithHeight:262]];
    chart.columnTitles = @[@"Search",@"Direct",@"Social"];
    chart.rowTitles = @[@"Jan",@"Feb",@"Mar",@"Apr",@"May",@"Jun",@"Jul",@"Aug",@"Sep",@"Oct",@"Nov",@"Dec"];
    chart.rows = @[@[@65,@20,@15],@[@54,@14,@32],@[@28,@51,@21],@[@43,@44,@13],@[@26,@33,@41],@[@8,@19,@73],
                   @[@70,@8,@22],@[@30,@17,@53],@[@16,@61,@23],@[@41,@27,@32],@[@15,@76,@9],@[@52,@32,@16]];
    [self showPlot:chart];
}

/// The matrix maps each originating team to its receiving teams.
- (void)showChord {
    JHChordChart *chart = [[JHChordChart alloc] initWithFrame:[self exampleFrameWithHeight:280]];
    chart.rowTitles = @[@"Sales",@"Ops",@"Care",@"Dev",@"QA"];
    chart.columnTitles = chart.rowTitles;
    chart.rows = @[@[@0,@14,@8,@0,@0],@[@4,@0,@0,@8,@9],@[@8,@0,@0,@19,@4],
                   @[@0,@12,@0,@0,@14],@[@0,@2,@7,@10,@0]];
    [self showPlot:chart];
}

/// Show a time-varying mix using a centered baseline.
- (void)showStreamgraph {
    JHStreamgraphChart *chart = [[JHStreamgraphChart alloc] initWithFrame:[self exampleFrameWithHeight:225]];
    chart.columnTitles = @[@"Web",@"API",@"Files",@"Chat"];
    chart.rowTitles = @[@"M",@"T",@"W",@"T",@"F",@"S",@"S",@"M",@"T"];
    chart.rows = @[@[@3,@8,@2,@1],@[@9,@12,@4,@7],@[@7,@9,@14,@3],@[@4,@3,@10,@9],
                   @[@8,@6,@7,@5],@[@5,@9,@3,@2],@[@2,@6,@4,@1],@[@9,@12,@8,@7],@[@11,@7,@9,@4]];
    [self showPlot:chart];
}

/// Let one submission drive compact lines, columns, and sign-aware baseline views.
- (void)showSparkline:(JHSparklineStyle)style {
    JHSparklineChart *chart = [[JHSparklineChart alloc] initWithFrame:[self exampleFrameWithHeight:style == JHSparklineStyleBaseline ? 186 : 116]];
    chart.style = style;
    chart.values = @[@4,@8,@5,@2,@(-1),@(-4),@0,@2,@(-2),@(-6),@(-4),@(-8),@(-2),@1,
                     @4,@2,@8,@6,@0,@(-4),@(-2),@4,@1,@6,@9,@7,@11,@14];
    if (style == JHSparklineStyleLine) chart.values = @[@12,@15,@10,@17,@21,@18,NSNull.null,@15,@21,@18,@24,@29,@27,@34];
    if (style == JHSparklineStyleArea) chart.values = @[@1,@2,@3,@2,@1,@5,@12,@10,@18,@15,@22,@24,@11,@16,@24,@12,@14,@18,@21,@10,@8,@5,@3,@1];
    [self showPlot:chart];
}

/// Fit the submitted sales samples and use the shared viewport for navigation.
- (void)showRegression {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:[self exampleFrameWithHeight:230]];
    chart.dataInspectionEnabled = YES;
    chart.trendlineColor = JHDemoPalette()[3];
    chart.xLineDataArray = @[@0,@20,@40,@60,@80,@100];
    chart.maxRadius = 6;
    chart.levelEnable = YES;
    chart.levelColorArray = @[JHDemoPalette()[0]];
    chart.contentInsets = UIEdgeInsetsMake(14,40,22,8);
    chart.xDescTextFontSize = chart.yDescTextFontSize = 10;
    NSMutableArray *points = [NSMutableArray array];
    for (NSUInteger i = 1; i <= 30; i++) {
        CGFloat x = 3*i+2, y = 7+0.48*x+sin(i*0.9)*8+cos(i*2.1)*4;
        [points addObject:[NSValue valueWithCGPoint:CGPointMake(x,y)]];
    }
    chart.valueDataArray = points;
    [self showExampleChart:chart];
}

/// Compare variables over the same six observations, retaining the fixed [-1, 1] color domain.
- (void)showCorrelation {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:[self exampleFrameWithHeight:276]];
    chart.dataInspectionEnabled = YES;
    chart.minimumColor = JHDemoColor(0xF6D8C7);
    chart.maximumColor = JHDemoPalette()[0];
    chart.xDescTextFontSize = chart.yDescTextFontSize = 10;
    chart.contentInsets = UIEdgeInsetsMake(12,46,20,8);
    [chart setCorrelationSeries:@[@[@3,@5,@4,@7,@8,@9],@[@4,@3,@2,@5,@7,@8],@[@6,@8,@3,@4,@2,@1],
                                  @[@8,@4,@7,@9,@5,@6],@[@1,@4,@6,@2,@3,@8]]
                         labels:@[@"Sales",@"Visits",@"Churn",@"Spend",@"Leads"]];
    [self showExampleChart:chart];
}

/// Use the standard crosshair and viewport with transformed prices and no synthetic trading volume.
- (void)showDerivedCandles:(BOOL)renko {
    NSArray *samples = JHFinancialDemoPage(86400, 600, 660);
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:[self exampleFrameWithHeight:255]];
    chart.samples = renko ? [JHFinancialSample renkoFromSamples:samples boxSize:1.5] :
                            [JHFinancialSample heikinAshiFromSamples:samples];
    chart.showsVolume = !renko;
    chart.showsCrosshairLabels = YES;
    chart.priceMovingAveragePeriods = @[];
    chart.volumeMovingAveragePeriods = @[];
    chart.visibleRange = NSMakeRange(NSNotFound, 42);
    [self showExampleChart:chart];
}

#if DEBUG && TARGET_OS_SIMULATOR
typedef NS_ENUM(NSUInteger, JHDemoMarketPreview) {
    JHDemoMarketMomentum, JHDemoMarketIndicators, JHDemoMarketAnnotations,
    JHDemoMarketIntraday, JHDemoMarketTrend, JHDemoMarketVolume
};

static const JHDemoExample JHDemoMarketPreviews[] = {
    {@"kline-indicators", @"Momentum panels", @"MACD and RSI below price and volume", JHDemoMarket},
    {@"kline-all-indicators", @"Technical indicators", @"Volatility, trend, volume, and momentum", JHDemoMarket},
    {@"kline-annotations", @"Trading annotations", @"Entry, exit, event, and a price reference", JHDemoMarket},
    {@"kline-example-intraday", @"Intraday market", @"15-minute candles with EMA, VWAP, and MACD", JHDemoMarket},
    {@"kline-example-trend", @"Trend & volatility", @"Hourly candles with Bollinger Bands and ATR", JHDemoMarket},
    {@"kline-example-volume", @"Volume & momentum", @"Daily candles with KDJ, OBV, and RSI", JHDemoMarket}
};

/// Use the same indicators, annotations, and presets as the live demo with fixed data for screenshots.
- (void)applyMarketPreview:(JHDemoMarketPreview)preview {
    switch (preview) {
        case JHDemoMarketMomentum:
            self.financialChart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI;
            break;
        case JHDemoMarketIndicators:
            self.financialChart.indicators = JHFinancialIndicatorEMA | JHFinancialIndicatorBollingerBands |
                JHFinancialIndicatorSupertrend | JHFinancialIndicatorVWAP | JHFinancialIndicatorMACD |
                JHFinancialIndicatorRSI | JHFinancialIndicatorKDJ | JHFinancialIndicatorATR |
                JHFinancialIndicatorDMI | JHFinancialIndicatorOBV;
            break;
        case JHDemoMarketAnnotations: [self toggleFinancialAnnotations]; break;
        case JHDemoMarketIntraday: [self applyFinancialExample:JHFinancialDemoExampleIntraday]; break;
        case JHDemoMarketTrend: [self applyFinancialExample:JHFinancialDemoExampleTrend]; break;
        case JHDemoMarketVolume: [self applyFinancialExample:JHFinancialDemoExampleVolume]; break;
    }
}

/// Export demo titles, charts, and colors at 2× for scaling in the README.
static BOOL JHWriteGalleryImage(UIView *view, CGRect crop, UIColor *canvas, NSString *name, NSURL *directory, NSError **error) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 2;
    format.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:crop.size format:format];
    NSData *png = [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context) {
        [canvas setFill];
        [context fillRect:(CGRect){CGPointZero, crop.size}];
        CGContextTranslateCTM(context.CGContext, -crop.origin.x, -crop.origin.y);
        [view.layer renderInContext:context.CGContext];
    }];
    return [png writeToURL:[directory URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"png"]]
                      options:NSDataWritingAtomic error:error];
}

/// Use a fixed export width and preserve the full height of each in-app chart card.
+ (BOOL)exportExample:(JHDemoExample)example index:(NSInteger)index marketPreview:(NSInteger)marketPreview
               inHost:(UIViewController *)host directory:(NSURL *)directory error:(NSError **)error {
    JHShowController *demo = [JHShowController new];
    demo.example = example;
    demo.index = index;
    demo.capturesPreview = YES;
    demo.previewFinancialHeight = marketPreview == JHDemoMarketIndicators ? 550 : (marketPreview >= 0 ? 320 : 255);
    [host addChildViewController:demo];
    demo.view.frame = CGRectMake(0, 0, 400, 680);
    [host.view addSubview:demo.view];
    [demo didMoveToParentViewController:host];
    [demo.view layoutIfNeeded];
    if (marketPreview >= 0) [demo applyMarketPreview:marketPreview];
    if ([demo.exampleChart isKindOfClass:JHTreeChart.class]) {
        JHTreeChart *tree = (JHTreeChart *)demo.exampleChart;
        [tree setNode:tree.root.children.firstObject expanded:YES];
    }
    [demo.view layoutIfNeeded];
    [CATransaction flush];
    CGRect crop = CGRectInset(demo.exampleCard.bounds, -JHDemoCardMargin, -JHDemoCardMargin);
    BOOL saved = JHWriteGalleryImage(demo.exampleCard, crop, demo.view.backgroundColor, example.slug, directory, error);
    [demo willMoveToParentViewController:nil];
    [demo.view removeFromSuperview];
    [demo removeFromParentViewController];
    return saved;
}

/// Capture the actual demos and write a completion marker. Replace documentation images only after the full capture succeeds.
+ (void)exportGalleryFromController:(UIViewController *)host {
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *documents = [files URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *directory = [documents URLByAppendingPathComponent:@"gallery" isDirectory:YES];
    NSError *error = nil;
    if (![files createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:&error]) {
        NSLog(@"JHChart gallery: %@", error);
        return;
    }
    for (NSUInteger index = 0; index < sizeof(JHDemoExamples) / sizeof(JHDemoExamples[0]); index++) {
        if (![self exportExample:JHDemoExamples[index] index:index marketPreview:-1 inHost:host directory:directory error:&error]) {
            NSLog(@"JHChart gallery: %@", error);
            return;
        }
    }
    for (NSUInteger index = 0; index < sizeof(JHDemoMarketPreviews) / sizeof(JHDemoMarketPreviews[0]); index++) {
        if (![self exportExample:JHDemoMarketPreviews[index] index:21 marketPreview:index inHost:host directory:directory error:&error]) {
            NSLog(@"JHChart gallery: %@", error);
            return;
        }
    }
    if (@available(iOS 13, *)) {
        UIViewController *swiftUI = [JHSwiftUIExample makeController];
        if (@available(iOS 16.4, *)) [JHSwiftUIExample ignoreSafeAreaForExport:swiftUI];
        [host addChildViewController:swiftUI];
        swiftUI.view.frame = CGRectMake(0, 0, 400, 411);
        [host.view addSubview:swiftUI.view];
        [swiftUI didMoveToParentViewController:host];
        [swiftUI.view layoutIfNeeded];
        [CATransaction flush];
        if (!JHWriteGalleryImage(swiftUI.view, swiftUI.view.bounds, JHDemoColor(0xE6EFFD), @"swiftui-trend", directory, &error)) {
            NSLog(@"JHChart gallery: %@", error);
            return;
        }
    }
    NSURL *marker = [directory URLByAppendingPathComponent:@"complete"];
    if (![@"complete" writeToURL:marker atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
        NSLog(@"JHChart gallery: %@", error);
    }
}
#endif

@end
