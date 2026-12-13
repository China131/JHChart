# Chart combinations and styling

The [demo controller](../JHChartDemo/JHShowController.m) contains the complete examples. The snippets below assume a UIKit view controller, an available `CGRect frame` and `#import "JHChartHeader.h"`. Add each chart to a view and call `[chart showAnimation]` after assigning its data. Set `animationDuration` to zero for static updates.

## Combined series

Choose `JHColumnChart` for grouped or stacked columns with a single optional line. Choose `JHCombinedChart` to mix several series on a shared category axis. The first series paints at the back. Each category keeps its position even if one series has no value there.

![Orders and forecasts with campaign markers](previews/en/combined-series.png)

```objc
JHCombinedChart *chart = [[JHCombinedChart alloc] initWithFrame:frame];
chart.categoryLabels = @[@"Mon", @"Tue", @"Wed", @"Thu", @"Fri"];
chart.palette = @[UIColor.lightGrayColor, UIColor.blueColor, UIColor.orangeColor];
chart.series = @[
    [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBar title:@"Orders"
                              values:@[@26, @38, @32, @55, @43]],
    [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeLine title:@"Forecast"
                              values:@[@34, @36, @44, @45, @51]],
    [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeScatter title:@"Campaign"
                              values:@[NSNull.null, @48, NSNull.null, @65, NSNull.null]]
];
chart.dataInspectionEnabled = YES;
[self.view addSubview:chart];
[chart showAnimation];
```

| Series type | One category | Example |
| --- | --- | --- |
| Bar, line, scatter | A number | `@42` |
| Bubble | Value and relative area | `@[@42, @8]` |
| Candle | A financial sample | `JHFinancialSample` with open, high, low and close |
| Missing | Skip the mark or break the line | `NSNull.null` |

Set `chart.hiddenSeriesIndexes = [NSIndexSet indexSetWithIndex:1]` to hide the forecast immediately. A selection reports the category in `index` and the original series in `secondaryIndex`. Use the dedicated [financial chart](chart-parameters.md#jhfinancialchart) for time-based navigation and technical indicators.

## Legends and palettes

Both `JHCombinedChart` and `JHLineChart` expose an optional scrolling legend. It takes the titles and colors from the series and keeps the original indexes for callbacks. Add the legend to a neighboring view with a height of 44 points. Tapping an entry toggles that series.

```objc
UIScrollView *legend = chart.seriesLegendView;
legend.frame = CGRectMake(CGRectGetMinX(chart.frame), CGRectGetMaxY(chart.frame),
                          CGRectGetWidth(chart.frame), 44);
[self.view addSubview:legend];
```

Choose `JHChartPalette.categoricalColors` for distinct series, `sequentialColors` for increasing values, or `divergingColors` for values on either side of a midpoint. Assign the array to a plot's `palette` or a line chart's `valueLineColorArr` before submitting data.

## Progress rings

![Three concentric activity goals](previews/en/progress-rings.png)

```objc
JHRadialBarChart *chart = [[JHRadialBarChart alloc] initWithFrame:frame];
chart.labels = @[@"Move", @"Exercise", @"Stand"];
chart.values = @[@435, @22, @7];
chart.targetValues = @[@500, @30, @12];
chart.fullCircle = YES;
chart.roundedEnds = YES;
chart.ringWidth = 17;
chart.ringSpacing = 6;
chart.dataInspectionEnabled = YES;
```

Each ring has its own target. Set `trackColor` for a common inactive color, or `progressGradientStartColor` for a gradient that ends in each ring's palette color. To put a summary in the middle, use a [center overlay](chart-overlays.md). For a single donut whose slices add up to a whole, use `JHRingChart`. Set its `holeRadiusRatio` to `1.0 / 3` to keep the hole proportional after rotation. The default of zero preserves the fixed `ringWidth`.

To show an animated percentage, add a label after placing the chart in a window. Give it enough room for the longest reading.

```objc
JHChartCounterLabel *counter = [[JHChartCounterLabel alloc] initWithFrame:CGRectMake(0, 0, 80, 30)];
counter.textAlignment = NSTextAlignmentCenter;
counter.valueFormatter = ^NSString *(double value) {
    return [NSString stringWithFormat:@"%.0f%%", value];
};
[chart addOverlayView:counter position:JHChartPositionCenter];
[chart showAnimation];
[chart layoutIfNeeded];
[counter displayValue:87 duration:0.6];
```

A new target starts from the current reading. A detached label, a zero duration or Reduce Motion shows the final value immediately.

## Gradient line

![A comparison with gradients and a dashed line](previews/en/gradient-line.png)

```objc
JHLineChart *chart = [[JHLineChart alloc] initWithFrame:frame];
UIColor *blue = UIColor.blueColor, *teal = [UIColor colorWithRed:0 green:0.55 blue:0.5 alpha:1];
chart.xLineDataArr = @[@"Mon", @"Tue", @"Wed", @"Thu", @"Fri"];
chart.yLineDataArr = @[@0, @5, @10, @15, @20, @25];
chart.valueArr = @[@[@7, @13, @11, @16, @15], @[@4, @6, @8, @8, @10]];
chart.yAxisLabelFormatter = ^NSString *(double value, BOOL right) {
    return [NSString stringWithFormat:@"%.0f%%", value];
};
chart.hasPoint = YES;
chart.markerRadius = 4;
chart.markerHoleRatio = 0.5;
chart.showPointDescription = NO;
chart.showValueLeadingLine = NO;
chart.showXLevelLine = YES;
chart.contentFill = YES;
chart.contentFillColorArr = @[UIColor.clearColor, UIColor.clearColor];
chart.areaGradientColors = @[@[[blue colorWithAlphaComponent:0.35], [teal colorWithAlphaComponent:0.03]]];
chart.lineGradientColors = @[@[blue, teal]];
chart.lineDashPatterns = @[@[], @[@5, @4]];
```

Nested arrays follow series order. Use an empty array for a solid stroke or a series without a gradient. The marker hole reveals the content below it. For a dense trace, disable point descriptions, guide lines and markers if they are unnecessary. `maximumRenderedPoints` controls the geometry budget for ordinary paths. The renderer preserves gaps and extrema, so multiple runs can exceed the budget. Selection and inspection use the source values.

## Thresholds and events

Use the original `referenceLineValue` for one horizontal marker. To show several thresholds or highlight a specific observation, add guides before submitting the chart.

```objc
chart.guides = @[
    [JHLineChartGuide horizontalAtValue:15 title:@"Target" color:UIColor.blueColor],
    [JHLineChartGuide horizontalAtValue:20 title:@"Stretch" color:UIColor.greenColor],
    [JHLineChartGuide verticalAtIndex:2 title:@"Launch" color:UIColor.orangeColor]
];
```

Horizontal guides use the left axis and contribute to its automatic range. Explicit ticks take priority. A vertical guide follows its original sample index through sampling and zooming. It disappears when the sample leaves the viewport. Pass `nil` for the title to draw only the line.

## Signed bars

![Monthly gains and losses](previews/en/signed-bars.png)

```objc
JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:frame];
chart.usesSignedVerticalScale = YES;
chart.xShowInfoText = @[@"Jan", @"Feb", @"Mar", @"Apr"];
chart.valueArr = @[@[@18], @[@(-8)], @[@23], @[@15]];
chart.barCornerRadius = 5;
chart.barGradientColors = @[UIColor.blueColor, UIColor.cyanColor];
chart.valueLabelFormatter = ^NSString *(double value) {
    return [NSString stringWithFormat:@"%+.0f", value];
};
```

For a single stack with two positive segments and a negative segment, assign `@[@[@[@3, @5, @(-4)]]]` to `valueArr`. With signed scaling, gains and losses start on opposite sides of zero. A stack uses its segment colors. A single bar can use a gradient along the value axis.

## Scatter markers

![Fixed-size hollow diamonds with a trendline](previews/en/scatter-markers.png)

```objc
JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:frame];
chart.markerShape = JHChartMarkerShapeDiamond;
chart.markerRadius = 7;
chart.markerHoleRatio = 0.52;
chart.markerColor = UIColor.blueColor;
chart.trendlineColor = UIColor.darkGrayColor;
chart.xLineDataArray = @[@(-10), @(-5), @0, @5, @10];
chart.valueDataArray = @[
    [NSValue valueWithCGPoint:CGPointMake(-8, 4)],
    [NSValue valueWithCGPoint:CGPointMake(0, 1)],
    [NSValue valueWithCGPoint:CGPointMake(6, -3)]
];
chart.dataInspectionEnabled = YES;
```

Choose a circle, square, triangle, diamond, plus, cross, upward chevron or downward chevron. Circles, squares, triangles and diamonds support a hollow center. The same shapes work with line markers.

A positive `markerRadius` enables fixed-size symbols on a signed domain. Use `bubbleSizeArray` to map a third variable to area. Omitting both retains the original value-based radius.

## Pie values

![Rotated slices with internal percentage labels](previews/en/pie-values.png)

```objc
JHPieChart *chart = [[JHPieChart alloc] initWithFrame:frame];
chart.valueArr = @[@44, @26, @18, @12];
chart.descArr = @[@"Delivery", @"Pickup", @"Locker", @"In-store"];
chart.startAngleDegrees = -90;
chart.sliceSpacingDegrees = 2;
chart.showsSliceValues = YES;
chart.sliceValueFont = [UIFont boldSystemFontOfSize:13];
chart.showDescripotion = NO;
```

The default label shows a percentage. `sliceValueFormatter` receives the index, raw value and share from zero to one. Return `nil` to suppress a label. Text that would overlap a neighboring slice is omitted. The chart excludes gaps from hit testing.

## SwiftUI

Add the `JHChartSwiftUI` Swift Package Manager product. The adapter keeps its UIKit view while SwiftUI recomputes the body.

```swift
import SwiftUI
import JHChart
import JHChartSwiftUI

struct WeeklyTrend: View {
    @State private var values = [7.0, 13, 11, 16, 15, 21, 19]
    @State private var selected: Double?

    var body: some View {
        VStack {
            if let selected = selected { Text(String(selected)) }
            JHChartView(line: values, configure: { chart in
                chart.showsAxes = false
            }, onSelect: { _, value in selected = value })
                .frame(height: 180)
        }
    }
}
```

Use `JHChartView(bars: values)`, `JHChartView(pie: values)` or `JHChartView(rings: values)` for the other presets. The generic initializer accepts any chart and an `Equatable` input. Configure durable styling in `make`, attach the latest callbacks in `bind`, assign changed inputs in `update` and release subscriptions in `cleanup`. The wrapper calls `showAnimation()` after updating. Include changing styles in the input or use a revision counter, as shown in the [SwiftUI demo](../JHChartDemo/JHSwiftUIExample.swift).
