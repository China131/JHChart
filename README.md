# JHChart 2.2.0

[![CI Status](http://img.shields.io/travis/简豪/JHChart.svg?style=flat)](https://travis-ci.org/简豪/JHChart)
[![Version](https://img.shields.io/github/v/release/China131/JHChart)](https://github.com/China131/JHChart/releases)
[![License](https://img.shields.io/cocoapods/l/JHChart.svg?style=flat)](http://cocoapods.org/pods/JHChart)
[![Platform](https://img.shields.io/cocoapods/p/JHChart.svg?style=flat)](http://cocoapods.org/pods/JHChart)

Version 2.2.0 adds K-line date navigation, adjustable price scales, price lines and trade markers. It also improves rendering for dense charts. [Version history](#version-history) · [Installation](#installation) · [Run the Demo App](#run-the-demo-app) · [Chart examples](#detailed-usage)

| K-line with indicators | Stacked area | Calendar heatmap |
| --- | --- | --- |
| <a href="#indicator-panels-and-scrubbing"><img src="docs/previews/kline-indicators.png" width="185" alt="K-line with MACD, RSI, volume and a crosshair"></a> | <a href="#stacked-area-and-100-stacked-area"><img src="docs/previews/stacked-area.png" width="290" alt="Three data series stacked by value"></a> | <a href="#calendar-heatmap"><img src="docs/previews/calendar-heatmap.png" width="290" alt="Daily activity rendered as a calendar heatmap"></a> |

Well, I admit that there are a lot of other graphics libraries on the GitHub. But, because of my project needs, most of the library can not fully meet my needs. So I took out a little free time, I wrote a chart library. Initial plan to write only a few lines (my project needs), did not expect the release to GitHub after a number of friends told me that they need more styles.I don't want to tell them I just intend to do it here, so it's a bit of a development to the present 0.1.1 version, basically meet the needs of users before. Of course, the follow-up will continue to update, add more features.


## Version history

### 2.2.0 (2026-12-08)

- **K-line charts.** Navigate to a date or date range, switch between linear and logarithmic price scales, and adjust the visible price range. Configure indicator periods and panel heights, and add price lines and buy, sell or event markers. [K-line examples](#k-line-examples)
- **Rendering.** Dense line and wave charts retain peaks, troughs and gaps when sampling paths. Financial charts rebuild indicators in the background, tables reuse measured heights, and gauges redraw the needle separately when the value changes. [Rendering benchmarks](benchmarks/README.md)
- **Correctness.** Price and volume moving averages include live candle revisions and appends received during a queued history load. Clearing a table’s body font restores the default, and partial gauge redraws refresh the displayed unit.
- **Display and accessibility.** Dense heatmaps preserve color order when cells share a pixel. Dense rings redraw at the current display scale, and VoiceOver focus follows radar axis labels as the chart scrolls.
- **Demo app.** Try price-axis controls, date navigation, indicator settings and annotations in the K-line example. The README includes updated simulator previews.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v2.2.0) · [Compare 2.1.0 to 2.2.0](https://github.com/China131/JHChart/compare/v2.1.0...v2.2.0)

### 2.1.0 (2026-12-08)

#### K-line charts

- Replace the current candle with `upsertSample:` or append a newer candle. A view that follows the latest price advances as data arrives, while a fixed historical view stays in place.
- Request an earlier page when the user drags to the start of the series. Prepending history preserves the visible candles and the selected time. Use `resetWithSamples:` when switching symbols or intervals.
- Configure independent price and volume moving averages. Add a latest-price line and crosshair labels for price, time, percentage change and the high–low range.
- Enable any of ten indicator groups. EMA, Bollinger Bands, VWAP and Supertrend overlay the price chart. MACD, RSI, KDJ, ATR, OBV and DMI have separate panels. The demo includes intraday, trend and volume examples. [K-line examples](#k-line-examples) · [Financial chart parameters](docs/chart-parameters.md#jhfinancialchart)

#### Bug fixes

- **Column and radar charts.** Handle missing and non-finite readings. Keep stacked bars within finite coordinates at extreme magnitudes, preserve segment indexes, and ignore radar readings beyond the declared dimensions.
- **Pie and ring charts.** Preserve segment proportions when a finite set of values sums beyond the floating-point range. Pie tooltips use the values, labels and colors from the rendered chart.
- **Layout and interaction.** Keep line and scatter plots aligned when the view's bounds origin changes. Table cell taps follow the rendered positions. Clearing a scatter chart also removes its axis labels.
- **Heatmaps and maps.** Label lunar leap months correctly and clamp values outside a single-value color domain to the matching endpoint color.
- **Financial charts.** Reject non-finite opening timestamps. Keep indicator values and selections consistent after live revisions, history loads and interval changes.

#### Performance and documentation

- K-line panning reuses candle and indicator aggregates where the visible windows overlap. Large indicator rebuilds run off the main thread.
- Custom line scales find the interval for each point with a binary search. Sparse calendar heatmaps process populated dates and month boundaries. Map value updates reuse the projected geometry.
- Added parameter tables with defaults and effects for each chart, linked from the examples. All 171 regression tests passed on Mac Catalyst. [Chart parameter reference](docs/chart-parameters.md)

Median times on an Apple M2 with Mac Catalyst show the effect of each optimization.

| Operation | Before | After |
| --- | ---: | ---: |
| Submit 10,000 line points with 5,000 custom Y-axis ticks | 15.87 ms | 1.27 ms |
| Prepare a ten-year sparse calendar heatmap | 21.90 ms | 1.78 ms |
| Submit new values for a map with about 100,000 boundary vertices | 3.57 ms | 0.007 ms |

[GitHub release](https://github.com/China131/JHChart/releases/tag/v2.1.0) · [Compare 2.0.0 to 2.1.0](https://github.com/China131/JHChart/compare/v2.0.0...v2.1.0)

### 2.0.0 (2026-12-08)

- **Data and statistics.** Added bubble charts, stacked and 100% stacked area charts, histograms, matrix and calendar heatmaps, range area and range column charts, error bars and box plots.
- **Finance and planning.** Added candlestick and OHLC charts with volume, drag-to-pan, pinch-to-zoom and a crosshair. Added waterfall and Gantt charts.
- **Business and geography.** Added funnels, gauges, treemaps, sunbursts, Sankey diagrams and offline choropleth maps from GeoJSON.
- **Rendering.** Batched dense line and scatter drawing, reused wave paths, and limited the column and table content created around the visible area.
- **Correctness.** Fixed column redraws after Auto Layout, stale table rows and tap indexes after in-place edits, calendar heatmap placement across skipped local dates and Y-axis tick overflow in stacked area charts.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v2.0.0) · [Chart examples](#new-chart-types-in-200) · [Rendering benchmarks](benchmarks/README.md) · [Compare 1.3.0 to 2.0.0](https://github.com/China131/JHChart/compare/v1.3.0...v2.0.0)

### 1.3.0 (2026-12-07)

- Added horizontal grouped and stacked bars with signed values, configurable grid lines and selection callbacks that report group, bar and segment indexes.
- Added configurable line grid counts and styles, a configurable minimum for an automatically scaled Y axis, a labeled reference line and a top caption.
- Added automatic table row heights for wrapped text and selection callbacks for the table title, column headers and body cells.
- Added ring segment names, legend placement, segment spacing and center text. Radar dimension labels can show the selected axis values.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v1.3.0) · [Community-requested options](#community-requested-options-in-130)

### 1.2.5 (2026-12-07)

- Added Swift Package Manager support and exported the chart API as the `JHChart` module. SwiftPM targets iOS 12+ and Mac Catalyst 14+ and requires Swift tools 5.5 or later.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v1.2.5)

### 1.2.4 (2026-12-07)

- Fixed single-point line geometry, dual Y-axis refreshes, straight-line fills, repeated tick labels, and point labels when animations are disabled.
- Fixed pie percentages and selection, ring labels that overlap, and stale layers when refreshing pie, ring and radar charts.
- Fixed empty column data, stacked bar placement, click indexes, tick fonts, table redraws and restored column widths.
- Aligned scatter points with numeric X-axis ticks, added scatter colors by Y-value range, and added wave rendering for positive and signed values.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v1.2.4)

### 1.2.3 (2019-04-02)

- Last version listed in the public CocoaPods index. The GitHub history since 1.2.2 includes a pie chart fix. [CocoaPods record](https://trunk.cocoapods.org/api/v1/pods/JHChart) · [Pie chart fix](https://github.com/China131/JHChart/commit/e53eee65cabe5ca7ffaa1800d9180182a690a41d)

### 1.2.2 (2017-08-08)

- Added a second Y axis and controls for the start index and animation duration of a line chart.
- Added mixed column-and-line charts, pie animation and selection styles, and a table chart fix.

[Git tag comparison](https://github.com/China131/JHChart/compare/v1.2.0...1.2.2)

### 1.2.1 (2017-08-08)

- Published to CocoaPods shortly before 1.2.2. GitHub records the merge of the two versions. [Merge commit](https://github.com/China131/JHChart/commit/94134339c652eb2267c02db8fe06d46e2f425010)

### 1.2.0 (2017-06-06)

- Added vertical line-chart X-axis labels to fit dense ticks, tap callbacks for columns, and custom table cell content, backgrounds and text attributes.

[Git tag](https://github.com/China131/JHChart/tree/v1.2.0)

### Earlier release records

The CocoaPods index records publication dates for the versions below. The descriptions link to related repository history where available.

| Version | Published | Record |
| --- | --- | --- |
| 1.1.0 | 2016-12-22 | The repository added scatter charts around this release. [Commit](https://github.com/China131/JHChart/commit/867b6759be805669ed4579629ae2453b4040a6d7) |
| 1.0.3 | 2016-12-13 | The repository fixed line rendering for large Y-axis values around this release. [Commit](https://github.com/China131/JHChart/commit/3c7178277f3aa802abbda5c7ec88a25c19b5f9b8) |
| 0.1.1 | 2016-10-25 | Early CocoaPods release. |
| 0.1.0 | 2016-08-26 | First version listed in the public CocoaPods index. |

The repository also contains the [0.01 Git tag](https://github.com/China131/JHChart/tree/0.01) from 2016-07-25. [CocoaPods version index](https://trunk.cocoapods.org/api/v1/pods/JHChart)

## Introduction  

A simple, feature rich and customizable iOS development chart library.
[Click here](http://www.jianshu.com/p/299066102982) if you want to see the usage of the Chinese description.


## Run the Demo App

Open [JHChartDemo.xcodeproj](JHChartDemo.xcodeproj), select the **JHChartDemo** scheme, and run it on an iPhone simulator. The project builds the chart sources directly. The example list includes 35 runnable screens. In **K 线图**, use **组合示例** to switch between intraday, trend and volume views. The app generates its market data locally.

The previews on this page were captured from the Demo App on an iPhone 15 simulator. The complete Objective-C implementations and sample data are in [JHShowController.m](JHChartDemo/JHShowController.m).

## Installation

### Swift Package Manager

In Xcode, choose **File → Add Package Dependencies** and enter `https://github.com/China131/JHChart.git`.
Select **Up to Next Major Version**, enter `2.2.0`, and add the **JHChart** product to your app target.
The package supports iOS 12 and later and Mac Catalyst 14 and later. It requires Swift tools 5.5 or later.

```swift
import JHChart
import UIKit

final class LineExampleViewController: UIViewController {
    private let chart = JHLineChart(frame: .zero)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white

        chart.xLineDataArr = ["Mon", "Tue", "Wed"]
        chart.valueArr = [[12, 18, 15]]
        chart.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chart)

        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            chart.topAnchor.constraint(equalTo: area.topAnchor, constant: 12),
            chart.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 12),
            chart.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -12),
            chart.heightAnchor.constraint(equalToConstant: 220)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        chart.showAnimation()
    }
}
```

[JHLineChart parameters](docs/chart-parameters.md#jhlinechart)

### CocoaPods

Install version 2.2.0 from the GitHub tag. The CocoaPods specification declares iOS 8.0 as its minimum deployment target.

```ruby
pod 'JHChart', :git => 'https://github.com/China131/JHChart.git', :tag => 'v2.2.0'
```

CocoaPods Trunk is [read-only](https://blog.cocoapods.org/CocoaPods-Specs-Repo/) and lists JHChart up to version 1.2.3.

You can also add the `JHChartDemo/JHChart` folder to your project, or use a local checkout:

```ruby
pod 'JHChart', :path => '../JHChart'
```

### Development version

To track development on `master`, select **Branch** in Xcode or use this CocoaPods declaration.

```ruby
pod 'JHChart', :git => 'https://github.com/China131/JHChart.git', :branch => 'master'
```

## Detailed usage

[Chart parameter reference](docs/chart-parameters.md)

### New chart types in 2.0.0

Import JHChart with `@import JHChart;` for Swift Package Manager, `#import <JHChart/JHChartHeader.h>` for CocoaPods, or `#import "JHChartHeader.h"` for copied sources. Run one Objective-C snippet at a time after the controller’s view has been laid out. The snippets share this initial frame. See the Demo App source for the complete screen and its sample data.

```objc
CGRect safeArea = self.view.safeAreaLayoutGuide.layoutFrame;
CGRect frame = CGRectMake(CGRectGetMinX(safeArea) + 12, CGRectGetMinY(safeArea) + 12,
                          CGRectGetWidth(safeArea) - 24, 290);
```

#### Bubble chart

<img src="docs/previews/bubble.png" width="366" alt="Bubble chart with four circles sized by their values">

```objc
JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:frame];
chart.contentInsets = UIEdgeInsetsMake(24, 38, 28, 16);
chart.maxRadius = 28;
chart.valueDataArray = @[
    [NSValue valueWithCGPoint:CGPointMake(-2, -1)],
    [NSValue valueWithCGPoint:CGPointMake(0, 2)],
    [NSValue valueWithCGPoint:CGPointMake(3, 2)],
    [NSValue valueWithCGPoint:CGPointMake(7, 5)]
];
chart.bubbleSizeArray = @[@3, @4, @9, @16];
chart.levelEnable = YES;
chart.levelValueArray = @[@0, @3];
chart.levelColorArray = @[
    [UIColor colorWithRed:0.85 green:0.30 blue:0.24 alpha:0.8],
    [UIColor colorWithRed:0.16 green:0.46 blue:0.76 alpha:0.8],
    [UIColor colorWithRed:0.13 green:0.60 blue:0.48 alpha:0.8]
];
[self.view addSubview:chart];
[chart showAnimation];
```

Bubble area encodes the corresponding entry in `bubbleSizeArray`. Use `maxRadius` to cap the largest bubble. Omit `xLineDataArray` for automatic X ticks and assign `nil` to `bubbleSizeArray` to return to scatter points.

[JHScatterChart parameters](docs/chart-parameters.md#jhscatterchart)

#### Stacked area and 100% stacked area

| Stacked area | 100% stacked area |
| --- | --- |
| <img src="docs/previews/stacked-area.png" width="366" alt="Three series stacked by their absolute values"> | <img src="docs/previews/percent-stacked-area.png" width="366" alt="The same three series normalized to percentages"> |

```objc
JHLineChart *chart = [[JHLineChart alloc] initWithFrame:frame];
chart.contentInsets = UIEdgeInsetsMake(24, 38, 24, 16);
chart.xLineDataArr = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May", @"Jun"];
chart.valueArr = @[@[@12, @18, @17, @25, @20, @29],
                   @[@15, @14, @19, @21, @26, @18],
                   @[@7, @12, @11, @15, @19, @22]];
NSArray<UIColor *> *colors = @[
    [UIColor colorWithRed:0.13 green:0.36 blue:0.70 alpha:1],
    [UIColor colorWithRed:0.07 green:0.52 blue:0.42 alpha:1],
    [UIColor colorWithRed:0.75 green:0.35 blue:0.10 alpha:1]
];
chart.valueLineColorArr = colors;
chart.contentFillColorArr = @[[colors[0] colorWithAlphaComponent:0.36],
                              [colors[1] colorWithAlphaComponent:0.36],
                              [colors[2] colorWithAlphaComponent:0.36]];
chart.contentFill = YES;
chart.areaStacking = JHLineChartAreaStackingAbsolute;
// To show shares, use JHLineChartAreaStackingPercent.
chart.hasPoint = NO;
chart.showPointDescription = NO;
chart.showValueLeadingLine = NO;
chart.showYLevelLine = YES;
[self.view addSubview:chart];
[chart showAnimation];
```

Percent mode normalizes positive and negative totals separately. Choose a quadrant that includes negative Y values to draw negative bands. Explicit Y ticks and reference lines use percentage points in percent mode.

[JHLineChart parameters](docs/chart-parameters.md#jhlinechart)

#### Histogram

<img src="docs/previews/histogram.png" width="366" alt="Histogram of sample counts across six numeric bins">

```objc
JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:frame];
chart.samples = @[@36, @41, @42, @45, @48, @50, @50, @52, @53, @54, @56,
                  @58, @59, @60, @62, @64, @65, @66, @67, @71, @75, @81];
chart.binEdges = @[@30, @40, @50, @60, @70, @80, @90];
[self.view addSubview:chart];
[chart showAnimation];
```

Omit `binEdges` for automatic equal-width bins. Intervals include the left edge, and the last interval also includes its right edge. Read `resolvedBinEdges` and `binCounts` after drawing. For unequal bin widths, `showsProbabilityDensity` makes each bar’s area proportional to its sample share.

[JHHistogramChart parameters](docs/chart-parameters.md#jhhistogramchart)

#### Matrix heatmap

<img src="docs/previews/matrix-heatmap.png" width="366" alt="Matrix heatmap of activity by weekday and hour, with one missing cell">

```objc
JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:frame];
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

[JHHeatmapChart parameters](docs/chart-parameters.md#jhheatmapchart)

#### Calendar heatmap

<img src="docs/previews/calendar-heatmap.png" width="366" alt="Calendar heatmap arranged in week columns starting on Monday">

```objc
JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:frame];
NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
calendar.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
calendar.firstWeekday = 2;

NSDateComponents *components = [NSDateComponents new];
components.year = 2026;
components.month = 9;
components.day = 1;
NSDate *start = [calendar dateFromComponents:components];
NSDate *end = [calendar dateByAddingUnit:NSCalendarUnitDay value:55 toDate:start options:0];
NSMutableDictionary<NSDate *, NSNumber *> *daily = [NSMutableDictionary dictionary];
for (NSInteger day = 0; day < 56; day++) {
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

[JHHeatmapChart parameters](docs/chart-parameters.md#jhheatmapchart)

#### Range area, range column and error bars

| Range area | Range column | Error bars |
| --- | --- | --- |
| <img src="docs/previews/range-area.png" width="280" alt="Filled band showing monthly lower and upper bounds"> | <img src="docs/previews/range-column.png" width="280" alt="Vertical columns spanning the same monthly intervals"> | <img src="docs/previews/error-bars.png" width="280" alt="Error bars with estimates for the same monthly intervals"> |

```objc
JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:frame];
chart.style = JHIntervalChartStyleRangeArea;
// For range columns, use JHIntervalChartStyleRangeColumn.
// For error bars, use JHIntervalChartStyleErrorBar.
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

[JHIntervalChart parameters](docs/chart-parameters.md#jhintervalchart)

#### Box plot

<img src="docs/previews/box-plot.png" width="366" alt="Box plots for four sample groups with outliers above and below the whiskers">

```objc
JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:frame];
chart.style = JHIntervalChartStyleBoxPlot;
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

[JHIntervalChart parameters](docs/chart-parameters.md#jhintervalchart)

#### Candlestick and OHLC

| Candlestick | OHLC |
| --- | --- |
| <img src="docs/previews/candlestick.png" width="366" alt="Candlestick price chart with a volume panel"> | <img src="docs/previews/ohlc.png" width="366" alt="Open, high, low and close bars with the same volume panel"> |

```objc
JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:frame];
chart.style = JHFinancialChartStyleCandlestick;
// For OHLC bars, use JHFinancialChartStyleOHLC.
NSDateFormatter *formatter = [NSDateFormatter new];
formatter.dateFormat = @"MM-dd";
formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
chart.dateFormatter = formatter;

NSDate *start = [NSDate dateWithTimeIntervalSince1970:1788220800]; // Sep 1, 2026 UTC
NSArray<NSNumber *> *closes = @[@99, @102, @101, @103, @100, @97, @95, @97,
                                @101, @103, @107, @105, @109, @112, @110, @114];
NSMutableArray<JHFinancialSample *> *samples = [NSMutableArray array];
for (NSUInteger i = 0; i < closes.count; i++) {
    double open = i == 0 ? 96 : closes[i - 1].doubleValue;
    double close = closes[i].doubleValue;
    double high = MAX(open, close) + 1 + i % 3;
    double low = MIN(open, close) - 1 - i % 2;
    NSDate *date = [start dateByAddingTimeInterval:i * 86400];
    [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:open high:high
                                                         low:low close:close volume:80 + (i * 37) % 180]];
}
chart.samples = samples;
chart.showsVolume = YES;
[self.view addSubview:chart];
[chart showAnimation];
```

Supply samples in chronological order. By default the visible range follows the last 60 samples. Drag to browse, pinch to zoom, and tap either panel for a crosshair and OHLCV values. Set `visibleRange` to control the window programmatically.

[JHFinancialChart parameters](docs/chart-parameters.md#jhfinancialchart)

##### Live updates, history and moving averages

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

[JHFinancialChart parameters](docs/chart-parameters.md#jhfinancialchart)

##### Price scale and date navigation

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

##### Indicator panels and scrubbing

<img src="docs/previews/kline-indicators.png" width="390" alt="Candlestick, volume, MACD and RSI panels with a shared crosshair and price and date labels">

```objc
chart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI;
chart.showsCrosshairLabels = YES;
chart.priceDecimalPlaces = 2;
```

MACD (12, 26, 9) uses SMA-seeded exponential averages and a histogram of the MACD line minus the signal line. Wilder RSI (14) uses a fixed 0–100 scale with guides at 30 and 70. Both start once their first full windows are available. The indicator panels share the price chart’s time axis, viewport and crosshair.

Long-press any panel, then slide to read adjacent candles. Release to keep the last selection. Use `showsCrosshairLabels` to add price and time badges, percentage change from open to close, and the high–low range as a percentage of the opening price. Set `priceDecimalPlaces` to `-1` for automatic formatting.

[JHFinancialChart parameters](docs/chart-parameters.md#jhfinancialchart)

##### Additional trading indicators

<img src="docs/previews/kline-all-indicators.png" width="390" alt="K-line chart with EMA, Bollinger Bands, VWAP and Supertrend overlays and six indicator panels">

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

[JHFinancialChart parameters](docs/chart-parameters.md#jhfinancialchart)

##### Indicator parameters and panel layout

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

##### Price lines and markers

<img src="docs/previews/kline-annotations.png" width="390" alt="Candlestick chart with a reference price line, buy and sell markers, and an event label">

Add a labeled horizontal price line or place a buy, sell or event marker at a candle's opening time and a raw price. In the demo, choose **价格轴 → 显示样例标注**.

```objc
JHFinancialSample *candle = chart.samples.lastObject;
if (candle) {
    JHFinancialPriceLine *line = [[JHFinancialPriceLine alloc] initWithPrice:candle.close
        title:@"Reference" color:UIColor.darkGrayColor];
    JHFinancialMarker *marker = [[JHFinancialMarker alloc] initWithCandleDate:candle.date
        price:candle.close style:JHFinancialMarkerStyleBuy title:@"Buy" color:UIColor.blueColor];
    chart.priceLines = @[line];
    chart.markers = @[marker];
}
```

Annotations use a separate drawing layer. Marker timestamps stay attached to the same candles when an earlier page is inserted. Dense windows draw at most one marker of each style per candle group. Set either array to `@[]` to remove its annotations.

##### K-line examples

Open **K 线图 → 组合示例** in the Demo. All three examples use simulated candles and support the same live updates, history loader and gestures. Add the shared Objective-C helpers below to a controller’s `.m` file and run one example inside a controller method. The previews include the Demo’s period selector and chart controls.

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
    chart.risingColor = [UIColor colorWithRed:0.74 green:0.20 blue:0.19 alpha:1];
    chart.fallingColor = [UIColor colorWithRed:0.08 green:0.54 blue:0.32 alpha:1];
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = interval < 86400 ? @"MM-dd HH:mm" : @"MM-dd";
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    chart.dateFormatter = formatter;
    [chart resetWithSamples:KlinePage(interval, 480, 720)];
    return chart;
}
```

[JHFinancialChart parameters](docs/chart-parameters.md#jhfinancialchart)

###### Intraday live view

<img src="docs/previews/kline-example-intraday.png" width="390" alt="15-minute K-line example with latest price, EMA, VWAP, volume averages and MACD">

The 15-minute view follows the latest 60 candles. Use EMA and VWAP on the main chart, moving averages in the volume panel, and MACD on its own panel. The latest-price tag moves as the active candle is updated.

```objc
JHFinancialChart *chart = KlineExample(frame, 15 * 60);
chart.indicators = JHFinancialIndicatorEMA | JHFinancialIndicatorVWAP | JHFinancialIndicatorMACD;
chart.vwapTimeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
chart.volumeMovingAveragePeriods = @[@5, @10];
chart.visibleRange = NSMakeRange(NSNotFound, 60);
[self.view addSubview:chart];
```

Call `upsertSample:` on the main thread for each update from the active feed. Send the original candle opening time to replace it, or a later opening time to append a new candle. A **Back to latest** button can call `scrollToLatest` after the user browses history.

[JHFinancialChart parameters](docs/chart-parameters.md#jhfinancialchart)

###### Trend and volatility review

<img src="docs/previews/kline-example-trend.png" width="390" alt="Hourly K-line example with a Bollinger band, Supertrend, ATR and DMI after loading a history page">

Bollinger Bands and Supertrend share the price panel. ATR and DMI / ADX have separate panels. The example starts at the oldest loaded candle so a rightward drag requests the previous page. The preview shows the same time window after that page has loaded.

```objc
JHFinancialChart *chart = KlineExample(frame, 60 * 60);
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

[JHFinancialChart parameters](docs/chart-parameters.md#jhfinancialchart)

###### Volume and momentum inspection

<img src="docs/previews/kline-example-volume.png" width="390" alt="Daily candlestick, volume, RSI, KDJ and OBV panels with a shared crosshair and selected-candle readout">

The daily view combines price and volume averages with RSI, KDJ and OBV. The example selects a candle at startup. Long-press the volume or an indicator panel and slide to inspect the same candle’s price, volume and indicator values.

```objc
JHFinancialChart *chart = KlineExample(frame, 86400);
chart.priceMovingAveragePeriods = @[@7, @25];
chart.volumeMovingAveragePeriods = @[@5, @10];
chart.indicators = JHFinancialIndicatorRSI | JHFinancialIndicatorKDJ | JHFinancialIndicatorOBV;
chart.visibleRange = NSMakeRange(NSNotFound, 48);
NSRange visible = chart.visibleRange;
if (visible.length >= 12) [chart selectSampleAtIndex:NSMaxRange(visible) - 12];
[self.view addSubview:chart];
```

[JHFinancialChart parameters](docs/chart-parameters.md#jhfinancialchart)

#### Waterfall chart

<img src="docs/previews/waterfall.png" width="366" alt="Waterfall showing revenue, costs, subtotals and net balance">

```objc
JHWaterfallChart *chart = [[JHWaterfallChart alloc] initWithFrame:frame];
chart.xLabels = @[@"Sales", @"Cost", @"Gross", @"Fees", @"Other", @"Net"];
chart.values = @[@150, @-58, NSNull.null, @-37, @12, NSNull.null];
NSMutableIndexSet *totals = [NSMutableIndexSet indexSetWithIndex:2];
[totals addIndex:5];
chart.totalIndexes = totals;
[self.view addSubview:chart];
[chart showAnimation];
```

A marked subtotal is drawn from zero and leaves the running balance available for subsequent changes.

[JHWaterfallChart parameters](docs/chart-parameters.md#jhwaterfallchart)

#### Funnel chart

<img src="docs/previews/funnel.png" width="366" alt="A five-stage funnel from visitors to paid orders">

```objc
JHFunnelChart *chart = [[JHFunnelChart alloc] initWithFrame:frame];
chart.stageLabels = @[@"Visits", @"Views", @"Cart", @"Checkout", @"Paid"];
chart.values = @[@1200, @870, @480, @350, @240];
[self.view addSubview:chart];
[chart showAnimation];
```

Stages appear in the supplied order. Percentages show each stage’s value relative to the first stage.

[JHFunnelChart parameters](docs/chart-parameters.md#jhfunnelchart)

#### Gauge

<img src="docs/previews/gauge.png" width="366" alt="Three-band gauge showing 76 percent">

```objc
JHGaugeChart *chart = [[JHGaugeChart alloc] initWithFrame:frame];
chart.value = 76;
chart.unit = @"%";
chart.bands = @[
    [[JHGaugeBand alloc] initWithUpperBound:45
                                    color:[UIColor colorWithRed:0.78 green:0.29 blue:0.24 alpha:1]],
    [[JHGaugeBand alloc] initWithUpperBound:70
                                    color:[UIColor colorWithRed:0.82 green:0.53 blue:0.14 alpha:1]],
    [[JHGaugeBand alloc] initWithUpperBound:100
                                    color:[UIColor colorWithRed:0.14 green:0.55 blue:0.42 alpha:1]]
];
[self.view addSubview:chart];
[chart showAnimation];
```

Each band begins at the preceding band’s upper bound or at the gauge minimum. The default scale is 0 to 100.

[JHGaugeChart parameters](docs/chart-parameters.md#jhgaugechart)

#### Gantt chart

<img src="docs/previews/gantt.png" width="366" alt="Gantt timeline with task progress, dependencies and a launch milestone">

```objc
JHGanttChart *chart = [[JHGanttChart alloc] initWithFrame:frame];
NSDate *start = [NSDate dateWithTimeIntervalSince1970:1788220800]; // Sep 1, 2026 UTC
NSDate *designEnd = [start dateByAddingTimeInterval:4 * 86400];
NSDate *buildEnd = [start dateByAddingTimeInterval:10 * 86400];
NSDate *launch = [start dateByAddingTimeInterval:15 * 86400];
chart.tasks = @[
    [[JHGanttTask alloc] initWithTitle:@"Design" startDate:start endDate:designEnd progress:1],
    [[JHGanttTask alloc] initWithTitle:@"Build" startDate:designEnd endDate:buildEnd progress:0.65],
    [[JHGanttTask alloc] initWithTitle:@"Test" startDate:buildEnd endDate:launch progress:0.20],
    [[JHGanttTask alloc] initWithTitle:@"Launch" startDate:launch endDate:launch progress:0]
];
chart.predecessorsByTaskIndex = @{@1: [NSIndexSet indexSetWithIndex:0],
                                  @2: [NSIndexSet indexSetWithIndex:1],
                                  @3: [NSIndexSet indexSetWithIndex:2]};
[self.view addSubview:chart];
[chart showAnimation];
```

Equal start and end dates draw a milestone. Dependencies use zero-based indexes and run from the predecessor’s finish to the successor’s start.

[JHGanttChart parameters](docs/chart-parameters.md#jhganttchart)

#### Treemap and sunburst

| Treemap | Sunburst |
| --- | --- |
| <img src="docs/previews/treemap.png" width="366" alt="Sales categories as weighted nested rectangles"> | <img src="docs/previews/sunburst.png" width="366" alt="The same sales categories as weighted sectors in concentric rings"> |

```objc
JHHierarchyChart *chart = [[JHHierarchyChart alloc] initWithFrame:frame];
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

[JHHierarchyChart parameters](docs/chart-parameters.md#jhhierarchychart)

#### Sankey diagram

<img src="docs/previews/sankey.png" width="366" alt="Sankey diagram showing visitors flowing from source to page to order or exit">

```objc
JHSankeyChart *chart = [[JHSankeyChart alloc] initWithFrame:frame];
chart.nodeTitles = @[@"Search", @"Share", @"Home", @"Sale", @"Order", @"Exit"];
chart.links = @[
    [[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:2 value:80],
    [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:2 value:28],
    [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:3 value:50],
    [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:4 value:28],
    [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:5 value:80],
    [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:4 value:22],
    [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:5 value:28]
];
[self.view addSubview:chart];
[chart showAnimation];
```

Node indexes are zero-based. Link widths use a common scale across columns, and selections retain the original input indexes. The directed graph must be acyclic. Read `layoutError` after drawing to detect a cycle or an out-of-range endpoint.

[JHSankeyChart parameters](docs/chart-parameters.md#jhsankeychart)

#### Geographic map chart

<img src="docs/previews/choropleth.png" width="366" alt="Four Corners choropleth with a color scale and one missing region">

Add the example GeoJSON to your application target’s bundle resources. [four-corners.geojson](docs/examples/four-corners.geojson)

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

JHMapChart *chart = [[JHMapChart alloc] initWithFrame:frame];
chart.regions = regions;
chart.valuesByRegion = @{@"UT": @42, @"CO": @78, @"AZ": @55};
chart.colorDomain = @[@0, @100];
[self.view addSubview:chart];
[chart showAnimation];
```

A `nil` identifier property uses `feature.id`. The chart renders WGS84 Polygon and MultiPolygon features offline, including holes. Mercator is the default projection, and equirectangular projection is also available. Split features that cross the antimeridian in the GeoJSON.

[JHMapChart parameters](docs/chart-parameters.md#jhmapchart)

### Community-requested options in 1.3.0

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

[JHLineChart parameters](docs/chart-parameters.md#jhlinechart)

**Bar charts.** Set `orientation` to `JHColumnChartOrientationHorizontal` to place categories on the left and values on the horizontal axis. Each outer array is a group and each nested array inside a group is a stacked bar. Positive and negative segments extend from the same zero axis; the existing delegate still reports group, bar and segment indexes. `gridLineCount` configures the value-axis guides in either orientation. [#33](https://github.com/China131/JHChart/issues/33) · [#36](https://github.com/China131/JHChart/issues/36) · [PR #52](https://github.com/China131/JHChart/pull/52)

```objc
column.orientation = JHColumnChartOrientationHorizontal;
column.xShowInfoText = @[@"January", @"February"];
column.valueArr = @[@[@[@-2, @4, @3]], @[@[@-3, @6, @2]]];
column.gridLineCount = 4;
[column showAnimation];
```

[JHColumnChart parameters](docs/chart-parameters.md#jhcolumnchart)

**Tables.** Set `automaticallySizesRows = YES` to wrap text and grow body rows. Call `heightFromThisDataSource` after setting the table width and data. Implement one or more methods on `JHTableChartDelegate`: `tableChartDidSelectTitle:`, `tableChart:didSelectColumnTitleAtIndex:`, or `tableChart:didSelectCellAtRow:column:subRow:value:`. The latter returns zero-based indexes and the original cell value. [#56](https://github.com/China131/JHChart/issues/56) · [PR #46](https://github.com/China131/JHChart/pull/46)

[JHTableChart parameters](docs/chart-parameters.md#jhtablechart)

**Ring charts.** Supply `segmentTitles` in data order. Choose `JHRingChartLabelPositionBelow` for a legend below the ring or `JHRingChartLabelPositionHidden` for just the ring. Set `segmentSpacingDegrees = 0` for a continuous ring and use `centerText` for a caption in the hole. [#55](https://github.com/China131/JHChart/issues/55) · [PR #64](https://github.com/China131/JHChart/pull/64)

[JHRingChart parameters](docs/chart-parameters.md#jhringchart)

**Radar charts.** Set `showsAxisValuesOnTap = YES` to show all series values when a dimension label is tapped. [#43](https://github.com/China131/JHChart/issues/43)

[JHRadarChart parameters](docs/chart-parameters.md#jhradarchart)

### Classic chart examples

#### JHLineChart

| First quadrant | First and second quadrants |
| --- | --- |
| <img src="docs/previews/line-first.png" width="366" alt="Two curves with a reference line"> | <img src="docs/previews/line-first-second.png" width="366" alt="Two filled curves across negative and positive X values"> |
| **First and fourth quadrants** | **All four quadrants** |
| <img src="docs/previews/line-first-fourth.png" width="366" alt="Curves above and below the horizontal axis"> | <img src="docs/previews/line-all-quadrants.png" width="366" alt="Line series across all four quadrants"> |

```objc
JHLineChart *chart = [[JHLineChart alloc] initWithFrame:frame];
chart.xLineDataArr = @[@"Mon", @"Tue", @"Wed", @"Thu", @"Fri"];
chart.valueArr = @[@[@12, @18, @14, @23, @27], @[@8, @12, @16, @15, @21]];
chart.showYLevelLine = YES;
chart.pathCurve = YES;
[self.view addSubview:chart];
[chart showAnimation];
```

For quadrants with negative X values, supply the negative labels and the zero-to-positive labels as two arrays inside `xLineDataArr`. Each value series stays in display order. [JHLineChart parameters](docs/chart-parameters.md#jhlinechart)

#### JHScatterChart

<img src="docs/previews/scatter.png" width="366" alt="Scatter plot with three colors assigned by Y-value thresholds">

```objc
JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:frame];
chart.xLineDataArray = @[@0, @2, @4, @6, @8, @10];
chart.valueDataArray = @[
    [NSValue valueWithCGPoint:CGPointMake(1, 3.8)],
    [NSValue valueWithCGPoint:CGPointMake(3.1, 7.6)],
    [NSValue valueWithCGPoint:CGPointMake(7.3, 12.7)]
];
chart.levelEnable = YES;
chart.levelValueArray = @[@5, @10];
chart.levelColorArray = @[
    [UIColor colorWithRed:0.14 green:0.44 blue:0.76 alpha:0.85],
    [UIColor colorWithRed:0.07 green:0.56 blue:0.52 alpha:0.85],
    [UIColor colorWithRed:0.79 green:0.37 blue:0.15 alpha:0.85]
];
[self.view addSubview:chart];
[chart showAnimation];
```

[JHScatterChart parameters](docs/chart-parameters.md#jhscatterchart) · [Bubble chart](#bubble-chart)

#### JHColumnChart

| Single columns | Grouped columns |
| --- | --- |
| <img src="docs/previews/column-single.png" width="366" alt="One column for each month"> | <img src="docs/previews/column-grouped.png" width="366" alt="Two columns side by side for each month"> |
| **Stacked columns with a line** | **Horizontal bars** |
| <img src="docs/previews/column-line.png" width="366" alt="Stacked monthly columns with a trend line overlay"> | <img src="docs/previews/horizontal-bars.png" width="366" alt="Horizontal stacked bars extending to both sides of zero"> |

```objc
JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:frame];
chart.xShowInfoText = @[@"Jan", @"Feb", @"Mar", @"Apr", @"May"];
chart.valueArr = @[@[@12, @8], @[@18, @11], @[@14, @10], @[@20, @13], @[@23, @15]];
chart.columnBGcolorsArr = @[
    [UIColor colorWithRed:0.16 green:0.40 blue:0.72 alpha:1],
    [UIColor colorWithRed:0.06 green:0.53 blue:0.54 alpha:1]
];
chart.columnWidth = 22;
chart.typeSpace = 14;
chart.gridLineCount = 4;
[self.view addSubview:chart];
[chart showAnimation];
```

Each outer element is a category. Use `@[@12, @8]` for two columns or `@[@[@12, @8]]` for one column with two stacked segments. Set `isShowLineChart` and supply one `lineValueArray` value per category for a trend line. Use `JHColumnChartOrientationHorizontal` for horizontal bars. [JHColumnChart parameters](docs/chart-parameters.md#jhcolumnchart)

#### JHPieChart

<img src="docs/previews/pie.png" width="366" alt="Five traffic sources with a legend and percentage labels">

```objc
JHPieChart *chart = [[JHPieChart alloc] initWithFrame:frame];
chart.backgroundColor = UIColor.whiteColor;
chart.valueArr = @[@36, @24, @18, @13, @9];
chart.descArr = @[@"Search", @"For you", @"Direct", @"Shares", @"Other"];
chart.showDescripotion = YES;
chart.didClickType = JHPieChartDidClickTranslateToBig;
[self.view addSubview:chart];
[chart showAnimation];
```

[JHPieChart parameters](docs/chart-parameters.md#jhpiechart)

#### JHRingChart

<img src="docs/previews/ring.png" width="366" alt="Region shares in a ring chart with a centered caption and a legend">

```objc
JHRingChart *chart = [[JHRingChart alloc] initWithFrame:frame];
chart.valueDataArr = @[@0.5, @5, @2, @10, @6, @6];
chart.segmentTitles = @[@"North", @"Northeast", @"East", @"South", @"Southwest", @"Northwest"];
chart.centerText = @"Share";
chart.labelPosition = JHRingChartLabelPositionBelow;
[self.view addSubview:chart];
[chart showAnimation];
```

[JHRingChart parameters](docs/chart-parameters.md#jhringchart)

#### JHTableChart

<img src="docs/previews/table.png" width="366" alt="Inventory table with wrapped text and several values in individual cells">

```objc
JHTableChart *chart = [[JHTableChart alloc] initWithFrame:frame];
chart.tableTitleString = @"Inventory";
chart.colTitleArr = @[@"Model", @"Colors", @"Stock"];
chart.dataArr = @[
    @[@"Standard", @[@"White", @"Green"], @4],
    @[@"Professional", @[@"Black", @"Silver"], @7]
];
chart.automaticallySizesRows = YES;
CGRect tableFrame = chart.frame;
tableFrame.size.height = [chart heightFromThisDataSource];
chart.frame = tableFrame;
[self.view addSubview:chart];
[chart showAnimation];
```

Wrap the chart in a vertical scroll view when the content is taller than the available space. The Demo does this for the table example. [JHTableChart parameters](docs/chart-parameters.md#jhtablechart)

#### JHRadarChart

<img src="docs/previews/radar.png" width="366" alt="Two shaded data series across six radar dimensions">

```objc
JHRadarChart *chart = [[JHRadarChart alloc] initWithFrame:frame];
chart.valueDescArray = @[@"Attack", @"Support", @"Survival", @"Control", @"Farming", @"Other"];
chart.valueDataArray = @[@[@80, @40, @100, @76, @75, @50], @[@50, @80, @30, @46, @35, @50]];
chart.layerCount = 5;
chart.showsAxisValuesOnTap = YES;
[self.view addSubview:chart];
[chart showAnimation];
```

[JHRadarChart parameters](docs/chart-parameters.md#jhradarchart)

#### JHWaveChart

| Positive waveform | Signed waveform |
| --- | --- |
| <img src="docs/previews/wave-positive.png" width="366" alt="Waveform whose sample amplitudes are all above the baseline"> | <img src="docs/previews/wave-signed.png" width="366" alt="Waveform alternating above and below the zero baseline"> |

```objc
JHWaveChartType type = JHWaveChartUpAndDownType;
JHWaveChart *chart = [[JHWaveChart alloc] initWithFrame:frame andType:type];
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

Use `JHWaveChartUpType` for positive amplitudes or `JHWaveChartUpAndDownType` to center zero vertically. The X-axis labels follow sample indices, so use an empty string at each unlabeled sample. [JHWaveChart parameters](docs/chart-parameters.md#jhwavechart)

### 联系方式
* 邮箱：JHSilktree@icloud.com
* 简书：[不睡觉的鸟](http://www.jianshu.com/users/f9333c379b76/latest_articles)
* 博客：[Silktree](http://www.cnblogs.com/ToBeTheOne/)

