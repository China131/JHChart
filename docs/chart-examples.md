# Chart examples

[README](../README.md) · [Installation](../README.md#installation) · [Chart parameters](chart-parameters.md) · [Runnable UIKit examples](../JHChartDemo/JHShowController.m)

See [custom overlays](chart-overlays.md) for fixed controls, data labels and reusable tooltips. See [extended charts](extended-charts.md) for compact trends, percentage columns, composition and multivariate charts, statistical overlays, derived candles and file export.

## Swift line chart

```swift
import JHChart
import UIKit

final class LineExampleViewController: UIViewController {
    private let chart = JHLineChart(frame: .zero)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white

        let indigo = UIColor(red: 70.0 / 255, green: 85.0 / 255, blue: 201.0 / 255, alpha: 1)
        chart.xLineDataArr = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul"]
        chart.valueArr = [[12, 18, 15, 24, 22, 31, 35]]
        chart.contentInsets = UIEdgeInsets(top: 16, left: 34, bottom: 27, right: 16)
        chart.valueLineColorArr = [indigo]
        chart.pointColorArr = [indigo]
        chart.contentFill = true
        chart.contentFillColorArr = [indigo.withAlphaComponent(0.20)]
        chart.animationPathWidth = 2.4
        chart.showPointDescription = false
        chart.showValueLeadingLine = false
        chart.showYLevelLine = true
        chart.pathCurve = true
        chart.referenceLineValue = 28
        chart.referenceLineTitle = "Target 28"
        chart.referenceLineColor = UIColor(red: 148.0 / 255, green: 98.0 / 255, blue: 54.0 / 255, alpha: 1)
        chart.xAndYLineColor = UIColor(red: 206.0 / 255, green: 215.0 / 255, blue: 230.0 / 255, alpha: 1)
        chart.xAndYNumberColor = UIColor(red: 71.0 / 255, green: 88.0 / 255, blue: 114.0 / 255, alpha: 1)
        chart.xDescTextFontSize = 10
        chart.yDescTextFontSize = 10
        chart.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chart)

        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            chart.topAnchor.constraint(equalTo: area.topAnchor, constant: 16),
            chart.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 16),
            chart.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -16),
            chart.heightAnchor.constraint(equalToConstant: 228)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        chart.showAnimation()
    }
}
```

[JHLineChart parameters](chart-parameters.md#jhlinechart)

## New chart types in 2.0.0

Import JHChart with `@import JHChart;` for Swift Package Manager, `#import <JHChart/JHChartHeader.h>` for CocoaPods, or `#import "JHChartHeader.h"` for copied sources. Place the file-scope helpers below above your view controller's implementation. Run a chart snippet after layout. The demo puts the plot on a white card with 14 points of outer margin, 16 points of inner padding and a 72-point header. The code below uses the same horizontal spacing and sets a plot height suited to each chart.

```objc
static UIColor *JHDemoColor(uint32_t rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0
                           green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1];
}

static NSArray<UIColor *> *JHDemoPalette(void) {
    return @[JHDemoColor(0x4655C9), JHDemoColor(0x078479), JHDemoColor(0x9868D1),
             JHDemoColor(0xDD8050), JHDemoColor(0x79A6E9), JHDemoColor(0xB15271)];
}

static CGRect JHDemoPlotFrame(CGRect frame, CGFloat height) {
    frame.size.height = height;
    return frame;
}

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
```

Start with this frame in your controller method.

```objc
CGRect safeArea = self.view.safeAreaLayoutGuide.layoutFrame;
CGRect frame = CGRectMake(CGRectGetMinX(safeArea) + 30, CGRectGetMinY(safeArea) + 86,
                          MAX(0, CGRectGetWidth(safeArea) - 60), 228);
```

### Bubble chart

<img src="previews/en/bubble.png" width="366" alt="Bubble chart with four circles sized by their values">

```objc
JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:JHDemoPlotFrame(frame, 229)];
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
[self.view addSubview:chart];
[chart showAnimation];
```

Bubble area encodes the corresponding entry in `bubbleSizeArray`. Use `maxRadius` to cap the largest bubble. Omit `xLineDataArray` for automatic X ticks and assign `nil` to `bubbleSizeArray` to return to scatter points.

[JHScatterChart parameters](chart-parameters.md#jhscatterchart)

### Stacked area and 100% stacked area

| Stacked area | 100% stacked area |
| --- | --- |
| <img src="previews/en/stacked-area.png" width="366" alt="Three series stacked by their absolute values"> | <img src="previews/en/percent-stacked-area.png" width="366" alt="The same three series normalized to percentages"> |

```objc
JHLineChart *chart = [[JHLineChart alloc] initWithFrame:JHDemoPlotFrame(frame, 230)];
chart.xLineDataArr = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun"];
chart.valueArr = @[@[@12, @18, @17, @25, @20, @29],
                   @[@15, @14, @19, @21, @26, @18],
                   @[@7, @12, @11, @15, @19, @22]];
JHStyleDemoLine(chart, @[JHDemoPalette()[0], JHDemoPalette()[1], JHDemoPalette()[3]]);
chart.contentFillColorArr = @[[JHDemoPalette()[0] colorWithAlphaComponent:0.34],
                             [JHDemoPalette()[1] colorWithAlphaComponent:0.34],
                             [JHDemoPalette()[3] colorWithAlphaComponent:0.34]];
chart.contentFill = YES;
chart.areaStacking = JHLineChartAreaStackingAbsolute;
// Use JHLineChartAreaStackingPercent for the normalized view.
chart.hasPoint = NO;
chart.showPointDescription = NO;
chart.showValueLeadingLine = NO;
chart.showYLevelLine = YES;
[self.view addSubview:chart];
[chart showAnimation];
```

Percent mode normalizes positive and negative totals separately. Choose a quadrant that includes negative Y values to draw negative bands. Explicit Y ticks and reference lines use percentage points in percent mode.

[JHLineChart parameters](chart-parameters.md#jhlinechart)

### Histogram

<img src="previews/en/histogram.png" width="366" alt="Histogram of sample counts across six numeric bins">

```objc
JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:JHDemoPlotFrame(frame, 222)];
chart.barColor = JHDemoPalette()[2];
chart.samples = @[@36, @41, @42, @45, @48, @50, @50, @52, @53, @54, @56, @58,
                  @59, @60, @62, @64, @65, @66, @67, @71, @75, @81];
chart.binEdges = @[@30, @40, @50, @60, @70, @80, @90];
[self.view addSubview:chart];
[chart showAnimation];
```

Omit `binEdges` for automatic equal-width bins. Intervals include the left edge, and the last interval also includes its right edge. Read `resolvedBinEdges` and `binCounts` after drawing. For unequal bin widths, `showsProbabilityDensity` makes each bar’s area proportional to its sample share.

[JHHistogramChart parameters](chart-parameters.md#jhhistogramchart)

### Matrix heatmap

<img src="previews/en/matrix-heatmap.png" width="366" alt="Matrix heatmap of activity by weekday and hour, with one missing cell">

```objc
JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:JHDemoPlotFrame(frame, 230)];
chart.minimumColor = JHDemoColor(0xEEEAFB);
chart.maximumColor = JHDemoColor(0x54379E);
chart.missingColor = JHDemoColor(0xF1F4F8);
chart.xLabels = @[@"08:00", @"10:00", @"12:00", @"14:00", @"16:00", @"18:00"];
chart.yLabels = @[@"Mon", @"Tue", @"Wed", @"Thu", @"Fri"];
chart.values = @[@[@10, @28, @37, @53, @39, @12],
                 @[@15, @33, @45, @57, @34, @16],
                 @[@9, @40, NSNull.null, @60, @44, @13],
                 @[@12, @34, @39, @49, @37, @14],
                 @[@17, @29, @32, @42, @32, @21]];
chart.colorDomain = @[@0, @60];
[self.view addSubview:chart];
[chart showAnimation];
```

Use the same `colorDomain` to compare heatmaps on a common scale. Use `NSNull` for missing cells.

[JHHeatmapChart parameters](chart-parameters.md#jhheatmapchart)

### Calendar heatmap

<img src="previews/en/calendar-heatmap.png" width="366" alt="Calendar heatmap arranged in week columns starting on Monday">

```objc
JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:JHDemoPlotFrame(frame, 230)];
chart.minimumColor = JHDemoColor(0xEEEAFB);
chart.maximumColor = JHDemoColor(0x54379E);
chart.missingColor = JHDemoColor(0xF1F4F8);
NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
calendar.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
calendar.firstWeekday = 2;

NSDateComponents *components = [NSDateComponents new];
components.year = 2026;
components.month = 9;
components.day = 1;
NSDate *start = [calendar dateFromComponents:components];
NSDate *end = [calendar dateByAddingUnit:NSCalendarUnitDay value:65 toDate:start options:0];
NSMutableDictionary<NSDate *, NSNumber *> *daily = [NSMutableDictionary dictionary];
for (NSInteger day = 0; day < 66; day++) {
    if (day % 9 == 0) continue;
    NSDate *date = [calendar dateByAddingUnit:NSCalendarUnitDay value:day toDate:start options:0];
    daily[date] = @((day * day + 11 * day + 5) % 61);
}
chart.colorDomain = @[@0, @60];
[chart setCalendarValues:daily fromDate:start throughDate:end calendar:calendar];
[self.view addSubview:chart];
[chart showAnimation];
```

Each column represents a week in the supplied calendar and time zone. Call `dateForRow:column:` to look up the date for a grid position.

[JHHeatmapChart parameters](chart-parameters.md#jhheatmapchart)

### Range area, range column and error bars

| Range area | Range column | Error bars |
| --- | --- | --- |
| <img src="previews/en/range-area.png" width="280" alt="Filled band showing monthly lower and upper bounds"> | <img src="previews/en/range-column.png" width="280" alt="Vertical columns spanning the same monthly intervals"> | <img src="previews/en/error-bars.png" width="280" alt="Error bars with estimates for the same monthly intervals"> |

```objc
JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:JHDemoPlotFrame(frame, 222)];
chart.style = JHIntervalChartStyleRangeArea;
// For range columns, use JHIntervalChartStyleRangeColumn.
// For error bars, use JHIntervalChartStyleErrorBar.
chart.lineColor = JHDemoPalette()[chart.style == JHIntervalChartStyleErrorBar ? 1 : 2];
chart.fillColor = [chart.lineColor colorWithAlphaComponent:0.26];
chart.xLabels = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun"];
chart.samples = @[
    [JHIntervalSample rangeFrom:8 to:19 estimate:12],
    [JHIntervalSample rangeFrom:12 to:24 estimate:16],
    [JHIntervalSample rangeFrom:13 to:26 estimate:19],
    [JHIntervalSample rangeFrom:11 to:22 estimate:17],
    [JHIntervalSample rangeFrom:16 to:33 estimate:26],
    [JHIntervalSample rangeFrom:17 to:37 estimate:29]
];
[self.view addSubview:chart];
[chart showAnimation];
```

An estimate is optional. An `NSNull` sample preserves its category position and breaks a range area into separate bands.

[JHIntervalChart parameters](chart-parameters.md#jhintervalchart)

### Box plot

<img src="previews/en/box-plot.png" width="366" alt="Box plots for four sample groups with outliers above and below the whiskers">

```objc
JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:JHDemoPlotFrame(frame, 222)];
chart.style = JHIntervalChartStyleBoxPlot;
chart.lineColor = JHDemoPalette()[2];
chart.fillColor = [chart.lineColor colorWithAlphaComponent:0.26];
chart.xLabels = @[@"A", @"B", @"C", @"D"];
chart.samples = @[
    [JHIntervalSample boxWithValues:@[@11, @14, @15, @16, @18, @18, @20, @37]],
    [JHIntervalSample boxWithValues:@[@8, @13, @15, @19, @21, @23, @25]],
    [JHIntervalSample boxWithValues:@[@11, @12, @16, @22, @25, @25, @29, @32]],
    [JHIntervalSample boxWithValues:@[@2, @18, @20, @22, @23, @27, @28, @30]]
];
[self.view addSubview:chart];
[chart showAnimation];
```

`boxWithValues:` calculates quartiles and 1.5×IQR whiskers. Pass precomputed statistics with `boxFrom:lowerQuartile:median:upperQuartile:to:outliers:`.

[JHIntervalChart parameters](chart-parameters.md#jhintervalchart)

### Candlestick and OHLC

| Candlestick | OHLC |
| --- | --- |
| <img src="previews/en/candlestick.png" width="366" alt="Candlestick price chart with a volume panel"> | <img src="previews/en/ohlc.png" width="366" alt="Open, high, low and close bars with the same volume panel"> |

```objc
JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:JHDemoPlotFrame(frame, 255)];
chart.style = JHFinancialChartStyleCandlestick;
// For OHLC bars, use JHFinancialChartStyleOHLC.
chart.risingColor = JHDemoColor(0x078479);
chart.fallingColor = JHDemoColor(0xBE526E);
chart.flatColor = JHDemoColor(0x63718C);
NSDateFormatter *formatter = [NSDateFormatter new];
formatter.dateFormat = @"MM-dd";
formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
chart.dateFormatter = formatter;

NSDate *start = [NSDate dateWithTimeIntervalSince1970:1788220800]; // Sep 1, 2026 UTC
NSMutableArray<JHFinancialSample *> *samples = [NSMutableArray arrayWithCapacity:240];
for (NSUInteger index = 480; index < 720; index++) {
    double open = 75 + index * 0.08 + sin(index * 0.24) * 4;
    double close = open + cos(index * 1.6) * 2.8;
    NSDate *date = [start dateByAddingTimeInterval:index * 86400];
    [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:open
                                                         high:MAX(open, close) + 1
                                                          low:MIN(open, close) - 1
                                                        close:close volume:80 + (index * 37) % 280]];
}
chart.samples = samples;
chart.priceMovingAveragePeriods = @[@7, @25, @99];
chart.volumeMovingAveragePeriods = @[@5, @10];
chart.showsLatestPrice = YES;
chart.showsVolume = YES;
[self.view addSubview:chart];
[chart showAnimation];
```

Supply samples in chronological order. By default the visible range follows the last 60 samples. Drag to browse, pinch to zoom, and tap either panel for a crosshair and OHLCV values. Set `visibleRange` to control the window programmatically.

[JHFinancialChart parameters](chart-parameters.md#jhfinancialchart)

#### Live updates, history and moving averages

Use the same chart instance when updating its candles, loading history or switching intervals.

```objc
chart.showsLatestPrice = YES;
chart.priceMovingAveragePeriods = @[@7, @25, @99];  // Closing price
chart.volumeMovingAveragePeriods = @[@5, @10];     // Volume per candle

// After loading the first page for the selected symbol and interval.
[chart resetWithSamples:samples];

// In the active feed callback, on the main thread.
[chart upsertSample:sample];  // Replace the same open time or append a newer candle.

// For a “Back to latest” button.
[chart scrollToLatest];
```

Set `chart.delegate` and implement `financialChart:loadHistoryBeforeDate:completion:` to load more when a drag reaches the left edge. Pass the older page in ascending order to `completion(page, hasMore)`. A `nil` page allows a retry on the next drag, and an empty page ends pagination. You can also call `prependSamples:` on the main thread for an app-initiated load. Prepending preserves the visible candles and selected candle.

Use `resetWithSamples:` when the interval or symbol changes. It returns to the latest 60 candles and invalidates pending history callbacks from the chart. Keep the feed subscription tied to the active symbol and interval in the calling app. Moving averages use only full windows in the loaded data. At very wide zoom levels, neighboring candles are drawn together with their high, low and peak per-candle volume preserved. The crosshair still selects an original sample. The Demo uses simulated updates and provides a period selector and a button to return to the latest candle.

[JHFinancialChart parameters](chart-parameters.md#jhfinancialchart)

#### Price scale and date navigation

Drag up or down on the price labels at the left of the main plot to zoom the price axis. Double-tap the same area to restore automatic scaling. The demo exposes the same controls through **价格轴** and **定位时间**.

```objc
chart.priceScaleMode = JHFinancialPriceScaleModeLogarithmic;
chart.rightMargin = 24;

// Jump to a candle in the loaded history without changing the zoom level.
[chart scrollToDate:targetDate];

// Show the loaded candles whose open times are inside this date range.
[chart showDateRangeFrom:startDate through:endDate];

// Use a fixed price range, then restore automatic scaling when needed.
[chart setPriceRangeFrom:100 to:160];
[chart resetPriceRange];
```

Use `JHFinancialPriceScaleModePercentage` to display change from the first visible close on the price axis. The OHLC readout still shows actual prices. Date navigation uses the loaded data, and `scrollToLatest` resumes following new candles.

#### Indicator panels and scrubbing

<img src="previews/en/kline-indicators.png" width="390" alt="Candlestick, volume, MACD and RSI panels with a shared crosshair and price and date labels">

```objc
chart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI;
chart.showsCrosshairLabels = YES;
chart.priceDecimalPlaces = 2;
```

MACD (12, 26, 9) uses SMA-seeded exponential averages and a histogram of the MACD line minus the signal line. Wilder RSI (14) uses a fixed 0–100 scale with guides at 30 and 70. Both start once their first full windows are available. The indicator panels share the price chart’s time axis, viewport and crosshair.

Long-press any panel, then slide to read adjacent candles. Release to keep the last selection. Use `showsCrosshairLabels` to add price and time badges, percentage change from open to close, and the high–low range as a percentage of the opening price. Set `priceDecimalPlaces` to `-1` for automatic formatting.

[JHFinancialChart parameters](chart-parameters.md#jhfinancialchart)

#### Additional trading indicators

<img src="previews/en/kline-all-indicators.png" width="390" alt="K-line chart with EMA, Bollinger Bands, VWAP and Supertrend overlays and six indicator panels">

Enable indicators individually or in combination. The example below enables every addition.

```objc
chart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI |
                   JHFinancialIndicatorEMA | JHFinancialIndicatorBollingerBands |
                   JHFinancialIndicatorVWAP | JHFinancialIndicatorSupertrend |
                   JHFinancialIndicatorKDJ | JHFinancialIndicatorATR |
                   JHFinancialIndicatorOBV | JHFinancialIndicatorDMI;
chart.vwapTimeZone = [NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
```

| Indicator | Placement | Calculation |
| --- | --- | --- |
| EMA | Price overlay | 20- and 50-period averages of closing prices, seeded by the corresponding SMA. |
| BOLL | Price overlay | 20-period mean with a band of ±2 population standard deviations. |
| VWAP | Price overlay | Base volume weights the candle price `(high + low + close) / 3`. It starts from the first loaded sample of each calendar day in `vwapTimeZone`, which defaults to UTC. |
| Supertrend | Price overlay | Wilder ATR(10) × 3, with different colors and a line break at a direction change. |
| KDJ | Indicator panel | Nine-candle high/low window, three-period smoothing, K and D seeded at 50. J can exceed 0–100. |
| ATR | Indicator panel | 14-period Wilder smoothing of true range. |
| OBV | Indicator panel | Adds or subtracts volume by the direction of the close, starting at zero in the loaded history. |
| DMI / ADX | Indicator panel | 14-period Wilder +DI, −DI and ADX. |

The Demo’s indicator menu includes MACD and RSI alongside these additions. Replacing an open candle updates its indicator values without replaying historical candles. When switching indicators or loading a long history, candles remain available while the chart recalculates the indicators in the background. The indicator lines appear when recalculation completes. At dense zoom levels the renderer reuses candle and indicator groups as the viewport moves, and the crosshair can still read individual samples.

[JHFinancialChart parameters](chart-parameters.md#jhfinancialchart)

#### Indicator parameters and panel layout

Keep the selected indicators and the current time range while editing their settings. Drag the short handle at the upper right of a study panel to resize it. Double-tap the handle to collapse the panel. In the demo, use **指标设置** to edit parameters or restore panel heights.

```objc
chart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI |
                   JHFinancialIndicatorEMA | JHFinancialIndicatorBollingerBands;
[chart setMACDFastPeriod:8 slowPeriod:21 signalPeriod:5];
chart.rsiPeriod = 9;
chart.emaPeriods = @[@7, @21, @55, @120];
[chart setBollingerPeriod:30 deviationMultiplier:2.5];
[chart setPanelHeight:70 forIndicator:JHFinancialIndicatorMACD];
[chart setPanelHeight:0 forIndicator:JHFinancialIndicatorRSI];
```

For long histories, the affected indicators rebuild in the background while the existing output continues to receive live updates. The new series replaces the old one when ready. Use `resetIndicatorPanelHeights` to restore the default layout.

#### Price lines and markers

<img src="previews/en/kline-annotations.png" width="390" alt="Candlestick chart with a reference price line, buy and sell markers, and an event label">

Add a labeled horizontal price line or place a buy, sell or event marker at a candle's opening time and a raw price. In the demo, choose **价格轴 → 显示样例标注**.

```objc
NSRange window = chart.visibleRange;
if (window.length >= 4) {
    NSArray<JHFinancialSample *> *samples = chart.samples;
    JHFinancialSample *entry = samples[window.location + window.length / 4];
    JHFinancialSample *event = samples[window.location + window.length / 2];
    JHFinancialSample *exit = samples[window.location + window.length * 3 / 4];
    chart.priceLines = @[
        [[JHFinancialPriceLine alloc] initWithPrice:event.close title:@"Reference" color:JHDemoColor(0x586987)]
    ];
    chart.markers = @[
        [[JHFinancialMarker alloc] initWithCandleDate:entry.date price:entry.close
            style:JHFinancialMarkerStyleBuy title:@"Entry" color:JHDemoPalette()[1]],
        [[JHFinancialMarker alloc] initWithCandleDate:event.date price:event.close
            style:JHFinancialMarkerStyleEvent title:@"Event" color:JHDemoPalette()[2]],
        [[JHFinancialMarker alloc] initWithCandleDate:exit.date price:exit.close
            style:JHFinancialMarkerStyleSell title:@"Exit" color:JHDemoPalette()[5]]
    ];
}
```

Annotations use a separate drawing layer. Marker timestamps stay attached to the same candles when an earlier page is inserted. Dense windows draw at most one marker of each style per candle group. Set either array to `@[]` to remove its annotations.

#### K-line examples

Open **K 线图 → 组合示例** in the Demo. All three examples use simulated candles and support the same live updates, history loader and gestures. Add the shared Objective-C helpers below to a controller’s `.m` file and run one example inside a controller method. The previews show the chart cards. The app places the period selector and chart controls above them.

```objc
static const NSTimeInterval KlineExampleEpoch = 1788220800;

/// Generates a page of ascending synthetic candles for the examples.
static NSArray<JHFinancialSample *> *KlinePage(NSTimeInterval interval, NSUInteger first, NSUInteger end) {
    NSMutableArray<JHFinancialSample *> *page = [NSMutableArray arrayWithCapacity:end - first];
    for (NSUInteger index = first; index < end; index++) {
        double open = 75 + index * 0.08 + sin(index * 0.24) * 4;
        double close = open + cos(index * 1.6) * 2.8;
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:KlineExampleEpoch + index * interval];
        [page addObject:[[JHFinancialSample alloc] initWithDate:date open:open high:MAX(open, close) + 1
                                                          low:MIN(open, close) - 1 close:close volume:80 + (index * 37) % 280]];
    }
    return page;
}

/// Creates a chart with the same starting data and presentation as the Demo.
static JHFinancialChart *KlineExample(CGRect frame, NSTimeInterval interval) {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:frame];
    chart.style = JHFinancialChartStyleCandlestick;
    chart.showsLatestPrice = YES;
    chart.showsCrosshairLabels = YES;
    chart.priceDecimalPlaces = 2;
    chart.risingColor = JHDemoColor(0x078479);
    chart.fallingColor = JHDemoColor(0xBE526E);
    chart.flatColor = JHDemoColor(0x63718C);
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = interval < 86400 ? @"MM-dd HH:mm" : @"MM-dd";
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    chart.dateFormatter = formatter;
    [chart resetWithSamples:KlinePage(interval, 480, 720)];
    return chart;
}
```

[JHFinancialChart parameters](chart-parameters.md#jhfinancialchart)

##### Intraday live view

<img src="previews/en/kline-example-intraday.png" width="390" alt="15-minute K-line example with latest price, EMA, VWAP, volume averages and MACD">

The 15-minute view follows the latest 60 candles. Use EMA and VWAP on the main chart, moving averages in the volume panel, and MACD on its own panel. The latest-price tag moves as the active candle is updated.

```objc
JHFinancialChart *chart = KlineExample(JHDemoPlotFrame(frame, 320), 15 * 60);
chart.indicators = JHFinancialIndicatorEMA | JHFinancialIndicatorVWAP | JHFinancialIndicatorMACD;
chart.vwapTimeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
chart.volumeMovingAveragePeriods = @[@5, @10];
chart.visibleRange = NSMakeRange(NSNotFound, 60);
[self.view addSubview:chart];
```

Call `upsertSample:` on the main thread for each update from the active feed. Send the original candle opening time to replace it, or a later opening time to append a new candle. A **Back to latest** button can call `scrollToLatest` after the user browses history.

[JHFinancialChart parameters](chart-parameters.md#jhfinancialchart)

##### Trend and volatility review

<img src="previews/en/kline-example-trend.png" width="390" alt="Hourly K-line example with Bollinger Bands, Supertrend, ATR, and DMI">

Bollinger Bands and Supertrend share the price panel. ATR and DMI / ADX have separate panels. The example starts at the oldest loaded candle so a rightward drag requests the previous page. The preview captures the starting window.

```objc
JHFinancialChart *chart = KlineExample(JHDemoPlotFrame(frame, 320), 60 * 60);
chart.showsVolume = NO;
chart.indicators = JHFinancialIndicatorBollingerBands | JHFinancialIndicatorSupertrend |
                   JHFinancialIndicatorATR | JHFinancialIndicatorDMI;
chart.delegate = self; // The controller conforms to JHFinancialChartDelegate.
chart.visibleRange = NSMakeRange(0, 72);
[self.view addSubview:chart];
```

Add the loader to the same controller. This sample loader generates at most 120 candles strictly before the provided date and preserves the visible window as JHChart inserts the page.

```objc
/// Loads the preceding page of hourly demo candles.
- (void)financialChart:(JHFinancialChart *)chart loadHistoryBeforeDate:(NSDate *)date
             completion:(JHFinancialHistoryCompletion)completion {
    NSUInteger end = (NSUInteger)MAX(0, (date.timeIntervalSince1970 - KlineExampleEpoch) / 3600);
    NSUInteger first = end > 120 ? end - 120 : 0;
    completion(KlinePage(3600, first, end), first > 0);
}
```

[JHFinancialChart parameters](chart-parameters.md#jhfinancialchart)

##### Volume and momentum inspection

<img src="previews/en/kline-example-volume.png" width="390" alt="Daily candlestick, volume, RSI, KDJ and OBV panels with a shared crosshair and selected-candle readout">

The daily view combines price and volume averages with RSI, KDJ and OBV. The example selects a candle at startup. Long-press the volume or an indicator panel and slide to inspect the same candle’s price, volume and indicator values.

```objc
JHFinancialChart *chart = KlineExample(JHDemoPlotFrame(frame, 320), 86400);
chart.priceMovingAveragePeriods = @[@7, @25];
chart.volumeMovingAveragePeriods = @[@5, @10];
chart.indicators = JHFinancialIndicatorRSI | JHFinancialIndicatorKDJ | JHFinancialIndicatorOBV;
chart.visibleRange = NSMakeRange(NSNotFound, 48);
NSRange visible = chart.visibleRange;
if (visible.length >= 12) [chart selectSampleAtIndex:NSMaxRange(visible) - 12];
[self.view addSubview:chart];
```

[JHFinancialChart parameters](chart-parameters.md#jhfinancialchart)

### Waterfall chart

<img src="previews/en/waterfall.png" width="366" alt="Waterfall showing revenue, costs, subtotals and net balance">

```objc
JHWaterfallChart *chart = [[JHWaterfallChart alloc] initWithFrame:JHDemoPlotFrame(frame, 228)];
chart.increaseColor = JHDemoPalette()[1];
chart.decreaseColor = JHDemoPalette()[3];
chart.totalColor = JHDemoPalette()[0];
chart.xLabels = @[@"Sales", @"Cost", @"Gross", @"Fees", @"Other", @"Net"];
chart.values = @[@150, @-58, NSNull.null, @-37, @12, NSNull.null];
NSMutableIndexSet *totals = [NSMutableIndexSet indexSetWithIndex:2];
[totals addIndex:5];
chart.totalIndexes = totals;
[self.view addSubview:chart];
[chart showAnimation];
```

A marked subtotal is drawn from zero and leaves the running balance available for subsequent changes.

[JHWaterfallChart parameters](chart-parameters.md#jhwaterfallchart)

### Funnel chart

<img src="previews/en/funnel.png" width="366" alt="A five-stage funnel from visitors to paid orders">

```objc
JHFunnelChart *chart = [[JHFunnelChart alloc] initWithFrame:JHDemoPlotFrame(frame, 222)];
chart.stageColors = @[JHDemoColor(0x3C4EBE), JHDemoColor(0x5563D0), JHDemoColor(0x6E72D6), JHDemoColor(0x886BCC), JHDemoColor(0xA06BC4)];
chart.stageLabels = @[@"Visitors", @"Viewed", @"Cart", @"Checkout", @"Paid"];
chart.values = @[@1200, @870, @480, @350, @240];
[self.view addSubview:chart];
[chart showAnimation];
```

Stages appear in the supplied order. Percentages show each stage’s value relative to the first stage.

[JHFunnelChart parameters](chart-parameters.md#jhfunnelchart)

### Gauge

<img src="previews/en/gauge.png" width="366" alt="Three-band gauge showing 76 percent">

```objc
JHGaugeChart *chart = [[JHGaugeChart alloc] initWithFrame:JHDemoPlotFrame(frame, 196)];
chart.trackColor = JHDemoColor(0xE9EEF6);
chart.needleColor = JHDemoColor(0x18243A);
chart.value = 76;
chart.unit = @"%";
chart.bands = @[[[JHGaugeBand alloc] initWithUpperBound:45 color:[UIColor colorWithRed:0.78 green:0.29 blue:0.24 alpha:1]],
                [[JHGaugeBand alloc] initWithUpperBound:70 color:[UIColor colorWithRed:0.82 green:0.53 blue:0.14 alpha:1]],
                [[JHGaugeBand alloc] initWithUpperBound:100 color:[UIColor colorWithRed:0.14 green:0.55 blue:0.42 alpha:1]]];
[self.view addSubview:chart];
[chart showAnimation];
```

Each band begins at the preceding band’s upper bound or at the gauge minimum. The default scale is 0 to 100.

[JHGaugeChart parameters](chart-parameters.md#jhgaugechart)

### Gantt chart

<img src="previews/en/gantt.png" width="366" alt="Gantt timeline with task progress, dependencies and a launch milestone">

```objc
JHGanttChart *chart = [[JHGanttChart alloc] initWithFrame:JHDemoPlotFrame(frame, 215)];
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
[self.view addSubview:chart];
[chart showAnimation];
```

Equal start and end dates draw a milestone. Dependencies use zero-based indexes and run from the predecessor’s finish to the successor’s start.

[JHGanttChart parameters](chart-parameters.md#jhganttchart)

### Treemap and sunburst

| Treemap | Sunburst |
| --- | --- |
| <img src="previews/en/treemap.png" width="366" alt="Sales categories as weighted nested rectangles"> | <img src="previews/en/sunburst.png" width="366" alt="The same sales categories as weighted sectors in concentric rings"> |

```objc
JHHierarchyChart *chart = [[JHHierarchyChart alloc] initWithFrame:JHDemoPlotFrame(frame, 249)];
chart.groupColors = @[JHDemoPalette()[0], JHDemoPalette()[1], JHDemoPalette()[2]];
chart.style = JHHierarchyChartStyleTreemap;
// For the radial view, use JHHierarchyChartStyleSunburst.
JHHierarchyNode *electronics = [[JHHierarchyNode alloc] initWithTitle:@"Electronics" children:@[
    [[JHHierarchyNode alloc] initWithTitle:@"Phones" weight:42],
    [[JHHierarchyNode alloc] initWithTitle:@"Tablets" weight:18],
    [[JHHierarchyNode alloc] initWithTitle:@"Audio" weight:10]
]];
JHHierarchyNode *home = [[JHHierarchyNode alloc] initWithTitle:@"Home" children:@[
    [[JHHierarchyNode alloc] initWithTitle:@"Lighting" weight:12],
    [[JHHierarchyNode alloc] initWithTitle:@"Textiles" weight:10]
]];
JHHierarchyNode *books = [[JHHierarchyNode alloc] initWithTitle:@"Books" children:@[
    [[JHHierarchyNode alloc] initWithTitle:@"Fiction" weight:5],
    [[JHHierarchyNode alloc] initWithTitle:@"History" weight:3]
]];
chart.root = [[JHHierarchyNode alloc] initWithTitle:@"Sales" children:@[electronics, home, books]];
[self.view addSubview:chart];
[chart showAnimation];
```

Only leaves need weights. Branches sum their children’s weights. Treemap rectangles encode weights by area, and sunburst sectors encode them by angle. Use `maximumDepth` to limit visible levels, and `nodeAtPoint:` or the selection delegate to identify a node.

[JHHierarchyChart parameters](chart-parameters.md#jhhierarchychart)

### Sankey diagram

<img src="previews/en/sankey.png" width="366" alt="Sankey diagram showing visitors flowing from source to page to order or exit">

```objc
JHSankeyChart *chart = [[JHSankeyChart alloc] initWithFrame:JHDemoPlotFrame(frame, 229)];
chart.nodeColors = @[JHDemoPalette()[0], JHDemoPalette()[2], JHDemoPalette()[4], JHDemoPalette()[5], JHDemoPalette()[1], JHDemoPalette()[3]];
chart.nodeTitles = @[@"Search", @"Social", @"Home", @"Offer", @"Order", @"Exit"];
chart.links = @[[[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:2 value:80],
                [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:2 value:28],
                [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:3 value:50],
                [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:4 value:28],
                [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:5 value:80],
                [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:4 value:22],
                [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:5 value:28]];
[self.view addSubview:chart];
[chart showAnimation];
```

Node indexes are zero-based. Link widths use a common scale across columns, and selections retain the original input indexes. The directed graph must be acyclic. Read `layoutError` after drawing to detect a cycle or an out-of-range endpoint.

[JHSankeyChart parameters](chart-parameters.md#jhsankeychart)

### Geographic map chart

<img src="previews/en/choropleth.png" width="366" alt="Four Corners choropleth with a color scale and one missing region">

Add the example GeoJSON to your application target’s bundle resources. [four-corners.geojson](examples/four-corners.geojson)

```objc
NSURL *url = [[NSBundle mainBundle] URLForResource:@"four-corners" withExtension:@"geojson"];
NSData *data = url ? [NSData dataWithContentsOfURL:url] : nil;
if (!data) {
    NSLog(@"Could not load four-corners.geojson from app resources.");
    return;
}

NSError *error = nil;
NSArray<JHMapRegion *> *regions = [JHMapRegion regionsFromGeoJSONData:data
                                                 identifierProperty:nil error:&error];
if (!regions) {
    NSLog(@"Could not parse map regions: %@", error.localizedDescription);
    return;
}

JHMapChart *chart = [[JHMapChart alloc] initWithFrame:JHDemoPlotFrame(frame, 244)];
chart.regions = regions;
chart.valuesByRegion = @{@"UT": @42, @"CO": @78, @"AZ": @55};
chart.minimumColor = JHDemoColor(0xD8F2EA);
chart.maximumColor = JHDemoColor(0x007669);
chart.missingColor = JHDemoColor(0xE5EBF4);
chart.borderColor = UIColor.whiteColor;
chart.colorDomain = @[@0, @100];
[self.view addSubview:chart];
[chart showAnimation];
```

A `nil` identifier property uses `feature.id`. The chart renders WGS84 Polygon and MultiPolygon features offline, including holes. Mercator is the default projection, and equirectangular projection is also available. Split features that cross the antimeridian in the GeoJSON.

[JHMapChart parameters](chart-parameters.md#jhmapchart)

## Community-requested options in 1.3.0

Set these options before calling `showAnimation` to draw or refresh the chart.

**Line charts.** Enable `showYLevelLine` to show grid lines. Set `yGridLineCount` to choose the number of automatic levels and `yGridLinesDashed` to choose dashed or solid lines. Set `minimumYValue` to raise the baseline of an automatically scaled, positive-only Y axis. If you set `yLineDataArr`, the explicit ticks take precedence. The reference line uses the left Y axis. Use `xDescTextFontSize` and `yDescTextFontSize` to size axis labels independently. [#38](https://github.com/China131/JHChart/issues/38) · [#42](https://github.com/China131/JHChart/issues/42) · [#51](https://github.com/China131/JHChart/issues/51) · [#72](https://github.com/China131/JHChart/issues/72) · [PR #64](https://github.com/China131/JHChart/pull/64)

```objc
line.contentInsets = UIEdgeInsetsMake(24, 30, 20, 10);
line.showYLevelLine = YES;
line.yGridLineCount = 4;
line.yGridLinesDashed = NO;
line.minimumYValue = 40;
line.topDescription = @"Heart rate";
line.referenceLineValue = @60;
line.referenceLineTitle = @"Resting rate";
[line showAnimation];
```

[JHLineChart parameters](chart-parameters.md#jhlinechart)

**Bar charts.** Set `orientation` to `JHColumnChartOrientationHorizontal` to place categories on the left and values on the horizontal axis. Each outer array is a group and each nested array inside a group is a stacked bar. Positive and negative segments extend from the same zero axis; the existing delegate still reports group, bar and segment indexes. `gridLineCount` configures the value-axis guides in either orientation. [#33](https://github.com/China131/JHChart/issues/33) · [#36](https://github.com/China131/JHChart/issues/36) · [PR #52](https://github.com/China131/JHChart/pull/52)

```objc
column.orientation = JHColumnChartOrientationHorizontal;
column.xShowInfoText = @[@"Jan", @"Feb", @"Mar"];
column.columnWidth = 28;
column.originSize = CGPointMake(35, 26);
NSArray *colors = @[JHDemoPalette()[3], JHDemoPalette()[0], JHDemoPalette()[1]];
column.columnBGcolorsArr = @[colors, colors, colors];
column.valueArr = @[@[@[@-2, @4, @3]], @[@[@-3, @6, @2]], @[@[@-1, @4, @2]]];
column.gridLineCount = 4;
[column showAnimation];
```

[JHColumnChart parameters](chart-parameters.md#jhcolumnchart)

**Tables.** Set `automaticallySizesRows = YES` to wrap text and grow body rows. Call `heightFromThisDataSource` after setting the table width and data. Implement one or more methods on `JHTableChartDelegate`: `tableChartDidSelectTitle:`, `tableChart:didSelectColumnTitleAtIndex:`, or `tableChart:didSelectCellAtRow:column:subRow:value:`. The latter returns zero-based indexes and the original cell value. [#56](https://github.com/China131/JHChart/issues/56) · [PR #46](https://github.com/China131/JHChart/pull/46)

[JHTableChart parameters](chart-parameters.md#jhtablechart)

**Ring charts.** Supply `segmentTitles` in data order. Choose `JHRingChartLabelPositionBelow` for a legend below the ring or `JHRingChartLabelPositionHidden` for just the ring. Set `segmentSpacingDegrees = 0` for a continuous ring and use `centerText` for a caption in the hole. [#55](https://github.com/China131/JHChart/issues/55) · [PR #64](https://github.com/China131/JHChart/pull/64)

[JHRingChart parameters](chart-parameters.md#jhringchart)

**Radar charts.** Set `showsAxisValuesOnTap = YES` to show all series values when a dimension label is tapped. [#43](https://github.com/China131/JHChart/issues/43)

[JHRadarChart parameters](chart-parameters.md#jhradarchart)

## Classic chart examples

### JHLineChart

| First quadrant | First and second quadrants |
| --- | --- |
| <img src="previews/en/line-first.png" width="366" alt="Monthly revenue area and a reference line"> | <img src="previews/en/line-first-second.png" width="366" alt="Two filled curves across negative and positive X values"> |
| **First and fourth quadrants** | **All four quadrants** |
| <img src="previews/en/line-first-fourth.png" width="366" alt="Curves above and below the horizontal axis"> | <img src="previews/en/line-all-quadrants.png" width="366" alt="Line series across all four quadrants"> |

```objc
JHLineChart *chart = [[JHLineChart alloc] initWithFrame:JHDemoPlotFrame(frame, 228)];
JHStyleDemoLine(chart, @[JHDemoPalette()[0]]);
chart.xLineDataArr = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun", @"Jul"];
chart.valueArr = @[@[@12, @18, @15, @24, @22, @31, @35]];
chart.referenceLineValue = @28;
chart.referenceLineTitle = @"Target 28";
chart.referenceLineColor = JHDemoColor(0x946236);
chart.contentFill = YES;
chart.pathCurve = YES;
[self.view addSubview:chart];
[chart showAnimation];
```

For quadrants with negative X values, supply the negative labels and the zero-to-positive labels as two arrays inside `xLineDataArr`. Each value series stays in display order. [JHLineChart parameters](chart-parameters.md#jhlinechart)

### JHScatterChart

<img src="previews/en/scatter.png" width="366" alt="Scatter plot with three colors assigned by Y-value thresholds">

```objc
JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:JHDemoPlotFrame(frame, 229)];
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
[self.view addSubview:chart];
[chart showAnimation];
```

[JHScatterChart parameters](chart-parameters.md#jhscatterchart) · [Bubble chart](#bubble-chart)

### JHColumnChart

| Single columns | Grouped columns |
| --- | --- |
| <img src="previews/en/column-single.png" width="366" alt="One column for each month"> | <img src="previews/en/column-grouped.png" width="366" alt="Two columns side by side for each month"> |
| **Stacked columns with a line** | **Horizontal bars** |
| <img src="previews/en/column-line.png" width="366" alt="Stacked monthly columns with a trend line overlay"> | <img src="previews/en/horizontal-bars.png" width="366" alt="Horizontal stacked bars extending to both sides of zero"> |

```objc
JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:JHDemoPlotFrame(frame, 246)];
chart.originSize = CGPointMake(36, 24);
chart.colorForXYLine = JHDemoColor(0xA3B2C9);
chart.drawTextColorForX_Y = JHDemoColor(0x475872);
chart.dashColor = JHDemoColor(0xDBE3EF);
chart.xShowInfoText = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May"];
chart.valueArr = @[@[@12, @8], @[@18, @11], @[@14, @10], @[@20, @13], @[@23, @15]];
chart.columnBGcolorsArr = @[JHDemoPalette()[0], JHDemoPalette()[1]];
chart.columnWidth = 22;
chart.typeSpace = 14;
chart.gridLineCount = 4;
[self.view addSubview:chart];
[chart showAnimation];
```

Each outer element is a category. Use `@[@12, @8]` for two columns or `@[@[@12, @8]]` for one column with two stacked segments. Set `isShowLineChart` and supply one `lineValueArray` value per category for a trend line. Use `JHColumnChartOrientationHorizontal` for horizontal bars. [JHColumnChart parameters](chart-parameters.md#jhcolumnchart)

### JHPieChart

<img src="previews/en/pie.png" width="366" alt="Five traffic sources with a legend and percentage labels">

```objc
JHPieChart *chart = [[JHPieChart alloc] initWithFrame:JHDemoPlotFrame(frame, 204)];
chart.colorArr = [JHDemoPalette() subarrayWithRange:NSMakeRange(0, 5)];
chart.backgroundColor = UIColor.whiteColor;
chart.valueArr = @[@36, @24, @18, @13, @9];
chart.descArr = @[@"Search", @"Referral", @"Direct", @"Social", @"Other"];
// The demo lays out its compact legend next to the plot using the same titles and colors.
chart.showDescripotion = NO;
chart.didClickType = JHPieChartDidClickTranslateToBig;
chart.positionChangeLengthWhenClick = 7;
chart.animationType = JHPieChartAnimationByOrder;
chart.animationDuration = 1.0;
[self.view addSubview:chart];
[chart showAnimation];
```

[Compact legend and runnable card](../JHChartDemo/JHShowController.m) · [JHPieChart parameters](chart-parameters.md#jhpiechart)

### JHRingChart

<img src="previews/en/ring.png" width="366" alt="Region shares in a ring chart with a centered caption and a legend">

```objc
JHRingChart *ring = [[JHRingChart alloc] initWithFrame:JHDemoPlotFrame(frame, 260)];
ring.valueDataArr = @[@34, @26, @18, @14, @8];
ring.segmentTitles = @[@"East", @"West", @"North", @"South", @"Other"];
ring.labelPosition = JHRingChartLabelPositionBelow;
ring.centerText = @"100";
ring.ringWidth = 28;
ring.segmentSpacingDegrees = 2.5;
ring.fillColorArray = JHDemoPalette();
[self.view addSubview:ring];
[ring showAnimation];
```

[JHRingChart parameters](chart-parameters.md#jhringchart)

### JHTableChart

<img src="previews/en/table.png" width="366" alt="Inventory table with stock and reorder status">

```objc
JHTableChart *table = [[JHTableChart alloc] initWithFrame:JHDemoPlotFrame(frame, 0)];
JHStyleDemoTable(table);
table.colTitleArr = @[@"Product", @"Stock", @"Reorder", @"Status"];
table.bodyTextColorArr = @[JHDemoColor(0x18243A), JHDemoColor(0x18243A), JHDemoColor(0x18243A), JHDemoColor(0x00786F)];
table.dataArr = @[
    @[@"Studio", @"148", @"40", @"Ready"],
    @[@"Canvas", @"92", @"32", @"Ready"],
    @[@"Atlas", @"24", @"30", @"Order"],
    @[@"Orbit", @"62", @"25", @"Ready"]
];
CGRect tableFrame = table.frame;
tableFrame.size.height = [table heightFromThisDataSource];
table.frame = tableFrame;
[self.view addSubview:table];
[table showAnimation];
```

Wrap the chart in a vertical scroll view when the content is taller than the available space. The Demo does this for the table example. [JHTableChart parameters](chart-parameters.md#jhtablechart)

### JHRadarChart

<img src="previews/en/radar.png" width="366" alt="Two shaded data series across six radar dimensions">

```objc
JHRadarChart *chart = [[JHRadarChart alloc] initWithFrame:JHDemoPlotFrame(frame, 246)];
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
[self.view addSubview:chart];
[chart showAnimation];
```

[JHRadarChart parameters](chart-parameters.md#jhradarchart)

### JHWaveChart

| Positive waveform | Signed waveform |
| --- | --- |
| <img src="previews/en/wave-positive.png" width="366" alt="Waveform whose sample amplitudes are all above the baseline"> | <img src="previews/en/wave-signed.png" width="366" alt="Waveform alternating above and below the zero baseline"> |

```objc
JHWaveChartType type = JHWaveChartUpAndDownType;
JHWaveChart *chart = [[JHWaveChart alloc] initWithFrame:JHDemoPlotFrame(frame, 218) andType:type];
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
[self.view addSubview:chart];
[chart showAnimation];
```

Use `JHWaveChartUpType` for positive amplitudes or `JHWaveChartUpAndDownType` to center zero vertically. The X-axis labels follow sample indices, so use an empty string at each unlabeled sample. [JHWaveChart parameters](chart-parameters.md#jhwavechart)

## Interactive time series and step lines

<img src="previews/en/step-line.png" width="400" alt="Stepped inventory levels over an irregular time axis">

Set `xValues` to ascending dates or numeric coordinates. Equal X values are permitted. Each series uses the corresponding indexes. Enable viewport interaction for pan, pinch, tap and drag-to-inspect.

```objc
JHLineChart *chart = [[JHLineChart alloc] initWithFrame:JHDemoPlotFrame(frame, 250)];
JHStyleDemoLine(chart, @[JHDemoPalette()[0]]);
chart.contentInsets = UIEdgeInsetsMake(26, 38, 32, 14);
NSDateFormatter *formatter = [NSDateFormatter new];
formatter.dateFormat = @"MMM d";
formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
chart.xDateFormatter = formatter;
chart.xLineDataArr = @[];
chart.xValues = @[openingTime, firstUpdate, closingTime];
chart.valueArr = @[@[@100, @80, @93]];
chart.stepMode = JHLineChartStepModeAfter;
chart.enablesViewportInteraction = YES;
chart.hasPoint = NO;
chart.showPointDescription = NO;
chart.showValueLeadingLine = NO;
chart.animationDuration = 0;
chart.chartTitle = @"Inventory";
chart.chartAccessibilitySummary = @"Inventory changes at recorded events.";
chart.chartAccessibilityXTitle = @"Time";
chart.chartAccessibilityYTitle = @"Items";
chart.chartAccessibilitySeriesNames = @[@"Inventory"];
chart.selectionHandler = ^(JHLineChart *chart, NSUInteger series, NSUInteger index, double value) {
    NSLog(@"Series %lu, event %lu, inventory %.0f", (unsigned long)series, (unsigned long)index, value);
};
[chart showAnimation];
[chart setViewportFromFraction:0.5 toFraction:1.0];
```

Choose `JHLineChartStepModeAfter` to hold the previous value until the next X coordinate. `Before` changes at the earlier point and `Center` changes at their midpoint. Use `setViewportFromFraction:toFraction:` to control the view programmatically. Viewport interaction and continuous coordinates work in the first and first/fourth quadrant layouts. Legacy layouts with a negative X quadrant keep their index-based axis.

The [SwiftUI demo](../JHChartDemo/JHSwiftUIExample.swift) uses a `UIViewRepresentable` and sends the original sample index back to SwiftUI state. Its [SwiftUI overlay](chart-overlays.md#swiftui) follows the same sample when the data changes. Call `showAnimation()` when the data changes. On iOS 15 and later, line and bar charts expose audio graphs and VoiceOver summaries. VoiceOver adjustment reads the original samples or categories, including values omitted by audio-graph sampling.

## Interactive column and line combinations

Set `pinsValueAxis` on a vertical column chart to keep the value axis in view and `enablesCategoryZoom` to enable category-axis pinch. Implement `columnChart:didSelectLineValue:atGroup:` for overlay marker taps and `columnChart:columnItem:didClickAtIndexPath:` for bar or segment taps. Both use original group indexes.

```objc
chart.pinsValueAxis = YES;
chart.enablesCategoryZoom = YES;
chart.isShowLineChart = YES;
chart.columnWidth = 36;
chart.columnBGcolorsArr = @[@[JHDemoPalette()[0], JHDemoPalette()[1]]];
chart.lineChartPathColor = [UIColor colorWithRed:0.74 green:0.30 blue:0.12 alpha:1];
chart.lineChartValuePointColor = chart.lineChartPathColor;
chart.lineValueArray = @[@12, @14.4, @16.8, @19.2, @21.4];
chart.delegate = self;
[chart showAnimation];
```

## Merged table cells

<img src="previews/en/merged-table.png" width="400" alt="Regional report with a shared request heading and grouped rows">

Use rectangular spans in the body. A span can cover rows, columns, or both. The upper-left cell supplies text or a custom view and receives all taps in its span. Put multi-row headings in the body when they need spans.

```objc
JHTableChart *table = [[JHTableChart alloc] initWithFrame:JHDemoPlotFrame(frame, 0)];
JHStyleDemoTable(table);
table.dataArr = @[@[@"", @"Requests", @"", @"Period"], @[@"East", @"Total", @"Success", @"Control"],
                  @[@"", @"2200", @"98.7%", @"Prior"], @[@"West", @"3100", @"99.1%", @"Current"],
                  @[@"", @"2700", @"97.9%", @"Prior"]];
table.cellSpans = @[
    [[JHTableCellSpan alloc] initWithRows:NSMakeRange(0, 1) columns:NSMakeRange(1, 2)],
    [[JHTableCellSpan alloc] initWithRows:NSMakeRange(1, 2) columns:NSMakeRange(0, 1)],
    [[JHTableCellSpan alloc] initWithRows:NSMakeRange(3, 2) columns:NSMakeRange(0, 1)],
];
CGRect tableFrame = table.frame;
tableFrame.size.height = [table heightFromThisDataSource];
table.frame = tableFrame;
[self.view addSubview:table];
[table showAnimation];
```

Provide scalar content at the anchor. The first valid span wins when ranges overlap. Cells outside the table dimensions are skipped.

## Bullet chart

<img src="previews/en/bullet.png" width="400" alt="Four stores compared against target markers">

```objc
JHBulletChart *chart = [[JHBulletChart alloc] initWithFrame:JHDemoPlotFrame(frame, 198)];
chart.bandColors = @[JHDemoColor(0xEEF0FA), JHDemoColor(0xDFE5FC), JHDemoColor(0xCCD6F8)];
chart.valueColor = JHDemoPalette()[0];
chart.targetColor = JHDemoColor(0x172B55);
NSArray *ranges = @[@60, @85, @110];
chart.items = @[
    [[JHBulletItem alloc] initWithTitle:@"Soho" value:81 target:85 rangeLimits:ranges],
    [[JHBulletItem alloc] initWithTitle:@"Union" value:96 target:90 rangeLimits:ranges],
    [[JHBulletItem alloc] initWithTitle:@"Market" value:58 target:75 rangeLimits:ranges],
    [[JHBulletItem alloc] initWithTitle:@"Harbor" value:106 target:100 rangeLimits:ranges],
];
[self.view addSubview:chart];
[chart showAnimation];
```

The chart draws all rows on a shared scale. The dark marker is the target and the narrow filled bar is the actual value. `itemIndexAtPoint:` returns the original row.

## Violin plot

<img src="previews/en/violin.png" width="400" alt="Three contrasting latency distributions">

```objc
JHViolinChart *chart = [[JHViolinChart alloc] initWithFrame:JHDemoPlotFrame(frame, 223)];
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
[self.view addSubview:chart];
[chart showAnimation];
```

The mirrored width shows estimated density. The thin vertical mark covers Q1 through Q3 and the horizontal mark is the median. `quartiles` returns exact interpolated quantiles for each finite group. Set `bandwidth` in data units to override automatic smoothing.

## Volume profile

<img src="previews/en/volume-profile.png" width="400" alt="Trade volume by price with the value area highlighted">

```objc
JHVolumeProfileChart *chart = [[JHVolumeProfileChart alloc] initWithFrame:JHDemoPlotFrame(frame, 242)];
chart.valueAreaColor = JHDemoPalette()[1];
chart.outsideValueAreaColor = JHDemoColor(0x9DCBC7);
chart.pointOfControlColor = JHDemoPalette()[0];
NSMutableArray *trades = [NSMutableArray array];
for (NSUInteger i = 0; i < 500; i++) {
    double price = 116 + 5 * sin(i * 0.132) + 1.4 * cos(i * 0.83);
    [trades addObject:[[JHPriceVolumeSample alloc] initWithPrice:price volume:6 + i % 19]];
}
chart.samples = trades;
chart.minimumPrice = @109;
chart.maximumPrice = @123;
chart.binCount = 22;
[self.view addSubview:chart];
[chart showAnimation];
```

Supply trade or price-aggregated records for the time range you want to analyze. Prices are displayed low to high from bottom to top. `pointOfControlIndex` is the largest bin and `valueArea` is the contiguous interval grown around it to reach the requested share. Use `binVolumes`, `binEdges` and `binIndexAtPoint:` to show a readout or coordinate the profile with another chart.

## Network graph

<img src="previews/en/network.png" width="400" alt="Directed links between application services">

```objc
JHNetworkChart *chart = [[JHNetworkChart alloc] initWithFrame:JHDemoPlotFrame(frame, 255)];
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
[self.view addSubview:chart];
[chart showAnimation];
```

Layered layout uses breadth-first traversal. Circular layout and optional normalized positions offer predictable placement for cyclic graphs. Pan or pinch to inspect the graph. Tap a node to get its original index through `selectionHandler`.


## Linked and streaming line charts

<img src="previews/en/linked-trends.png" width="400" alt="Service latency and request volume with a shared time axis">

Place the chart's `seriesLegendView` next to the plot to let users hide and restore series. Give each series a name with `seriesNames` and set `showsAllSeriesInSelection` to show the visible values at a selected X coordinate.

```objc
JHStyleDemoLine(chart, @[JHDemoPalette()[0], JHDemoPalette()[1]]);
chart.contentInsets = UIEdgeInsetsMake(25, 38, 26, 12);
chart.seriesNames = @[@"Service A", @"Service B"];
chart.showsAllSeriesInSelection = YES;
chart.enablesViewportInteraction = YES;
chart.streamCapacity = 600;
[stackView addArrangedSubview:chart.seriesLegendView];
[chart.seriesLegendView.heightAnchor constraintEqualToConstant:44].active = YES;
[stackView addArrangedSubview:chart];

__weak JHLineChart *peer = detailChart;
chart.domainSelectionHandler = ^(JHLineChart *sender, id x, NSDictionary<NSNumber *, NSNumber *> *values) {
    [peer selectXValue:x];
};
chart.rangeSelectionHandler = ^(JHLineChart *sender, id firstX, id lastX) {
    [peer selectXRangeFrom:firstX to:lastX];
};
chart.enablesRangeSelection = YES;

NSDate *first = [NSDate date];
NSDate *second = [first dateByAddingTimeInterval:1];
[chart appendXValues:@[first, second] seriesValues:@[@[@24, @26], @[@18, NSNull.null]]];
[chart replaceLatestSampleValues:@[@25, @19]];
```

A single-finger drag selects a range while range selection is enabled. Switch it off to pan. Pinch remains available in both modes. Programmatic selections update the peer display without firing a second callback. Here the two charts can have different sampling intervals.

Append on the main thread. Provide one Y array per series and strictly increasing, finite X coordinates in each batch. X values can be dates or numbers. A positive capacity drops the earliest samples after each append. Sample indexes refer to the retained data. Use the domain callback to link graphs across window changes. A zoomed chart at the latest sample follows incoming data by default. While browsing, it keeps its previous domain in view as far as the retained data allows.

## Pareto chart

<img src="previews/en/pareto.png" width="400" alt="Incident counts sorted by frequency and a cumulative percentage line">

Categories sort by descending nonnegative value. Ties keep the input order. The right axis represents cumulative percentage. A selected category reports its original index, bar value, and cumulative percentage.

```objc
JHParetoChart *chart = [[JHParetoChart alloc] initWithFrame:JHDemoPlotFrame(frame, 222)];
chart.barColor = JHDemoPalette()[2];
chart.cumulativeColor = JHDemoPalette()[1];
chart.categoryTitles = @[@"Timeout", @"Config", @"Network", @"Upstream", @"Other"];
chart.categoryValues = @[@84, @24, @49, @11, @6];
[self.view addSubview:chart];
[chart showAnimation];
```

## Order book depth

<img src="previews/en/order-book-depth.png" width="400" alt="Cumulative bids and asks with a spread between them">

Supply separate collections of resting bids and asks. The chart groups identical prices and accumulates from the best price outward on each side. Set `enablesViewportInteraction` for zoom and price inspection. The best prices and cumulative arrays are available after submission. The cumulative arrays are ordered from the best price outward.

```objc
JHOrderBookDepthChart *chart = [[JHOrderBookDepthChart alloc] initWithFrame:JHDemoPlotFrame(frame, 229)];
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
[self.view addSubview:chart];
[chart showAnimation];
```

## Dumbbell chart

<img src="previews/en/dumbbell.png" width="400" alt="Paired monthly measurements for four regions">

For each category, pass two measurements in a consistent order. Color identifies the measurement, including when the second value is lower. Tap a row to see the values and the change.

```objc
JHDumbbellChart *chart = [[JHDumbbellChart alloc] initWithFrame:JHDemoPlotFrame(frame, 222)];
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
[self.view addSubview:chart];
[chart showAnimation];
```

## Collapsible tree

<img src="previews/en/collapsible-tree.png" width="400" alt="Product team with Engineering expanded">

Use the same `JHHierarchyNode` model as treemaps and sunbursts. Tap a branch to toggle it. Programmatic expansion preserves the state of descendant branches.

```objc
JHTreeChart *chart = [[JHTreeChart alloc] initWithFrame:JHDemoPlotFrame(frame, 228)];
chart.contentInsets = UIEdgeInsetsZero;
JHHierarchyNode *ios = [[JHHierarchyNode alloc] initWithTitle:@"iOS" weight:4];
JHHierarchyNode *android = [[JHHierarchyNode alloc] initWithTitle:@"Android" weight:4];
JHHierarchyNode *mobile = [[JHHierarchyNode alloc] initWithTitle:@"Mobile" children:@[ios, android]];
JHHierarchyNode *web = [[JHHierarchyNode alloc] initWithTitle:@"Web" weight:3];
JHHierarchyNode *engine = [[JHHierarchyNode alloc] initWithTitle:@"Engineering" children:@[mobile, web]];
JHHierarchyNode *support = [[JHHierarchyNode alloc] initWithTitle:@"Support" weight:2];
chart.root = [[JHHierarchyNode alloc] initWithTitle:@"Product" children:@[engine, support]];
[self.view addSubview:chart];
[chart showAnimation];
[chart setNode:engine expanded:YES];
```

## SwiftUI trend chart

<img src="previews/en/swiftui-trend.png" width="400" alt="Request latency card with a filled trend and a button to switch samples">

The SwiftUI demo wraps a `JHLineChart` in `UIViewRepresentable` and places the 216-point plot inside a rounded card. Change data to switch the series. Touch and hold to read a point. [Runnable SwiftUI view and styling](../JHChartDemo/JHSwiftUIExample.swift)

## Pie and candlestick accessibility

VoiceOver adjustment reads the category, value, and share of pie slices. On a candlestick chart, it moves through visible candles and reads the date and raw OHLC values. Both charts provide an audio graph descriptor on iOS 15 and later. The candlestick audio graph plays closing prices. App localization can override the English format strings through the standard `Localizable.strings` table.
