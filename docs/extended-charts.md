# Extended charts

[Gallery](../README.md#detailed-usage) · [API reference](chart-parameters.md) · [Demo data and drawing code](../JHChartDemo/JHShowController.m) · [Tests](../JHChartDemoTests/JHPlotTests.m)

The examples below run on the main thread. In Objective-C, import `JHChartHeader.h` and use a sized `UIView *container`. Each example stands alone. Call `showAnimation` again to submit edited data. Set `animationDuration` to zero for an immediate update.

## Choosing a chart

This comparison focuses on 2D visualizations that fit a UIKit view. The linked libraries document the chart conventions. JHChart draws the examples locally with UIKit and Core Graphics.

| Question | Existing option | Additional option and reference |
| --- | --- | --- |
| How does the mix vary by category and by market size? | A stacked area tracks shares over time. | [100% columns](https://help.syncfusion.com/flutter/cartesian-charts/chart-types/stacked-column-100-chart) and [variable widths](https://www.highcharts.com/docs/chart-and-series-types/variwide-chart) make category totals explicit. A [streamgraph](https://www.highcharts.com/docs/chart-and-series-types/stream-graph) centers time series. |
| How can a dashboard show proportions, progress or ranks? | Pie, funnel, gauge and XY bubble charts | [Rose](https://echarts.apache.org/handbook/en/how-to/chart-types/pie/rose/), [radial bars](https://help.syncfusion.com/flutter/circular-charts/charts-type), [pyramid](https://help.syncfusion.com/xamarin-ios/sfchart/chart-types), a 100-cell version of an [item chart](https://www.highcharts.com/docs/chart-and-series-types/item-chart), [packed bubbles](https://www.highcharts.com/docs/chart-and-series-types/packed-bubble) and [weighted words](https://www.highcharts.com/docs/chart-and-series-types/word-cloud-series) |
| Which groups overlap or exchange data? | Network and Sankey charts | [Venn areas](https://www.highcharts.com/docs/chart-and-series-types/venn-series) and [circular flows](https://www.highcharts.com/docs/chart-and-series-types/dependency-wheel) |
| How do several measures vary together? | Scatter, radar and matrix heatmaps | [Parallel coordinates](https://plotly.com/python/parallel-coordinates-plot/), [ternary plots](https://plotly.com/python/ternary-plots/), [linear fits](https://help.syncfusion.com/chart-sdk/flutter/cartesian-chart/trendline) and [correlation heatmaps](https://plotly.com/python/heatmaps/) |
| What fits in a small trend panel? | Line and bar charts with axes | [Line, area, column and win/loss sparklines](https://help.syncfusion.com/chart-sdk/flutter/sparkcharts/sparkcharts-types) and a [two-color baseline](https://tradingview.github.io/lightweight-charts/docs/series-types) |
| How can price data be transformed before rendering? | Candlesticks and OHLC bars | [Heikin-Ashi](https://www.highcharts.com/docs/stock/heikinashi) and [Renko](https://www.highcharts.com/docs/stock/renko) |
| How can a user inspect and reuse the view? | Built-in data readouts | [Custom readouts](https://www.highcharts.com/docs/chart-concepts/tooltip), explicit loading and empty states, [image and document export](https://www.highcharts.com/docs/export-module/export-module-overview) and [CSV](https://api.highcharts.com/highcharts/exporting.csv) |

## Shared data

The [plot classes](../JHChartDemo/JHChart/JHPlotChart.h) snapshot the submitted data and `palette` for layout, selection and CSV. The default colors repeat in source order. Set `dataInspectionEnabled` to enable tap and long-press readouts. Charts expose spoken readings when VoiceOver is active.

- `JHValuePlot` takes `values` and optional `labels`. Pass a number for each category and `NSNull` for an absent sample.
- `JHMatrixPlot` takes `rows`, `rowTitles` and `columnTitles`. Short rows are padded with missing cells. Use distinct column titles for unambiguous readouts.
- `submittedRows` includes the header and original values, including filtered rows. Missing and nonfinite numbers export as blank cells. The table is empty before the first submission and after `clear`.

## Composition

Use a [value chart](../JHChartDemo/JHChart/JHCompositionCharts.h) for a set of positive weights. In Swift, the following example draws equal-angle sectors with area proportional to value.

```swift
import JHChart
import UIKit

/// Show order counts by region.
@MainActor
func addOrders(to container: UIView) {
    let chart = JHRoseChart(frame: container.bounds)
    chart.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    chart.labels = ["North", "West", "East", "South"]
    chart.values = [38, 12, 23, 13]
    chart.dataInspectionEnabled = true
    container.addSubview(chart)
    chart.showAnimation()
}
```

| Class | Interpretation |
| --- | --- |
| `JHRoseChart` | A fourfold value doubles the sector radius. |
| `JHRadialBarChart` | Concentric progress tracks use a positive `target` that defaults to 100. Set `targetValues` for separate goals. A full track can still report an above-target value. Use `fullCircle`, `ringWidth`, `ringSpacing`, `roundedEnds`, `trackColor` and `progressGradientStartColor` for [activity rings](chart-styles.md#progress-rings). |
| `JHPyramidChart` | Top-to-bottom slices encode weights by area. |
| `JHWaffleChart` | Cumulative rounding assigns exactly 100 cells. A small category may receive zero cells. The readout keeps the unrounded percentage. |
| `JHPackedBubbleChart` | Circle area encodes weight. The chart finds non-overlapping positions without X and Y input. |
| `JHWordCloudChart` | Supply words in `labels` and weights in `values`. Larger words get placement priority. Words that cannot fit are omitted. |
| `JHVennChart` | Supply two set totals and their intersection. The intersection area follows its value. Each total includes the shared members. |

Packed bubbles and word clouds work best with a short list of categories. For a two-set Venn diagram, both totals must be positive and the intersection must be between zero and the smaller total.

```objc
JHVennChart *chart = [[JHVennChart alloc] initWithFrame:container.bounds];
chart.labels = @[@"Web", @"Mobile"];
chart.values = @[@120, @90, @40];
chart.dataInspectionEnabled = YES;
[container addSubview:chart];
[chart showAnimation];
```

## Column widths and streams

Each [Mekko](../JHChartDemo/JHChart/JHTrendCharts.h) row is one category. Use positive components. The example draws columns of equal width. Change the style to `JHMekkoStyleMarimekko` to make each column's width proportional to its row total. Both styles normalize the stack to 100%. Small segments may omit their labels.

```objc
JHMekkoChart *chart = [[JHMekkoChart alloc] initWithFrame:container.bounds];
chart.style = JHMekkoStylePercent;
chart.rowTitles = @[@"North", @"West", @"East"];
chart.columnTitles = @[@"Direct", @"Retail", @"Partner"];
chart.rows = @[@[@38,@30,@12], @[@12,@27,@21], @[@23,@10,@7]];
chart.dataInspectionEnabled = YES;
[container addSubview:chart];
[chart showAnimation];
```

- `JHMekkoStyleVariwide` takes exactly two values per row in the order `[height, width]`. For example, use `@[@[@18,@25], @[@27,@14], @[@14,@42]]` for unit cost and sales volume.
- `JHStreamgraphChart` takes one row per equally spaced time step and one column per series. Use the same matrix as above with time labels in `rowTitles`. Nonnegative bands stack symmetrically around the center.

## Compact trends

Use `JHSparklineChart` for short sequences at equal intervals. Gaps retain their positions. The baseline defaults to zero. The baseline style changes color precisely where a segment crosses the reference value.

```objc
JHSparklineChart *chart = [[JHSparklineChart alloc] initWithFrame:container.bounds];
chart.style = JHSparklineStyleBaseline;
chart.baseline = 10;
chart.values = @[@8, @15, @9, NSNull.null, @11, @12, @7];
chart.palette = @[UIColor.blueColor, UIColor.redColor];
chart.dataInspectionEnabled = YES;
[container addSubview:chart];
[chart showAnimation];
```

Choose `JHSparklineStyleLine` for a simple trend, `JHSparklineStyleArea` for a filled trend, or `JHSparklineStyleColumn` for magnitudes relative to the baseline. `JHSparklineStyleWinLoss` gives all wins and losses equal height and draws ties as short marks.

## Multivariate data

[Parallel coordinates](../JHChartDemo/JHChart/JHMultivariateCharts.h) scale each column independently. An inclusive filter on one column fades unmatched rows and excludes them from inspection. Call `clearFilter` to restore them. A new submission resets the filter.

```objc
JHParallelChart *chart = [[JHParallelChart alloc] initWithFrame:container.bounds];
chart.rowTitles = @[@"A", @"B", @"C"];
chart.columnTitles = @[@"Price", @"Storage", @"Seats"];
chart.rows = @[@[@19,@10,@3], @[@45,@80,@12], @[@29,@30,@8]];
chart.dataInspectionEnabled = YES;
[container addSubview:chart];
[chart showAnimation];
[chart filterColumn:0 minimum:0 maximum:30];
```

- `JHTernaryChart` uses three nonnegative values per row in top, left, right order. A positive total is normalized to 100%. Use `columnTitles` for vertex labels.
- `JHChordChart` takes a square matrix. Cell `[i][j]` gives the flow from node `i` to node `j`. Use `rowTitles` for nodes. The chart skips diagonal and nonpositive cells. Ribbon color identifies the source.

```objc
JHChordChart *chart = [[JHChordChart alloc] initWithFrame:container.bounds];
chart.rowTitles = @[@"Sales", @"Support", @"Engineering"];
chart.rows = @[@[@0,@15,@2], @[@4,@0,@12], @[@1,@7,@0]];
chart.dataInspectionEnabled = YES;
[container addSubview:chart];
[chart showAnimation];
```

## Statistics

Set `trendlineColor` before submitting a [scatter chart](../JHChartDemo/JHChart/JHScatterChart.h). The ordinary least-squares fit uses drawable points. Read `trendlineSlope`, `trendlineIntercept` and `trendlineRSquared` after submission and layout. An undefined result is `NaN`, for example when all X values are equal.

```objc
JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:container.bounds];
chart.xLineDataArray = @[@0, @5, @10];
chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(1, 5)],
                         [NSValue valueWithCGPoint:CGPointMake(5, 13)],
                         [NSValue valueWithCGPoint:CGPointMake(9, 21)]];
chart.trendlineColor = UIColor.redColor;
[container addSubview:chart];
[chart showAnimation];
```

For a [correlation matrix](../JHChartDemo/JHChart/JHHeatmapChart.h), supply one array per variable and align observations by index. Each Pearson coefficient uses only indexes with both values present. Constant series and pairs with fewer than two usable observations produce missing cells. The color domain is fixed to `[-1, 1]`.

```objc
JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:container.bounds];
[chart setCorrelationSeries:@[@[@3,@5,@4,@7], @[@6,NSNull.null,@5,@1], @[@4,@6,@2,@9]]
                     labels:@[@"Sales", @"Churn", @"Visits"]];
chart.dataInspectionEnabled = YES;
[container addSubview:chart];
[chart showAnimation];
```

## Derived candles

Pass an array named `samples` of [JHFinancialSample](../JHChartDemo/JHChart/JHFinancialChart.h) objects in strictly increasing date order. Both methods return a new array or `nil` on invalid input. Keep the raw series and recompute the batch when the source changes.

```objc
NSArray<JHFinancialSample *> *bricks = [JHFinancialSample renkoFromSamples:samples boxSize:1.5];
if (bricks.count) {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:container.bounds];
    chart.samples = bricks;
    chart.showsVolume = NO;
    [container addSubview:chart];
    [chart showAnimation];
}
```

- **Renko** anchors fixed-size boxes to the first close. Continuation takes one full box and reversal takes two. One source candle may trigger several bricks with the same date. Inspect them by index. Volume is zero. A nonpositive box size, unrepresentable price or output above 100,000 bricks returns `nil`. A valid series with no completed boxes returns an empty array.
- **Heikin-Ashi** uses `[JHFinancialSample heikinAshiFromSamples:samples]`. The close averages the source open, high, low and close. The first open averages the source open and close. Later opens average the previous transformed open and close. Each high and low includes the transformed body and the source extremes. Dates and volumes are preserved.

## Export and presentation

Use the shared [JHChart methods](../JHChartDemo/JHChart/JHChart.h) on the main thread after layout. A status message covers the current view and clears the shared readout. Call `hideStatusMessage` when loading finishes. Use `loading:NO` to display an empty state. Returning `nil` from the formatter restores the built-in text for a reading.

```objc
JHSparklineChart *chart = [[JHSparklineChart alloc] initWithFrame:container.bounds];
[container addSubview:chart];
chart.dataInspectionEnabled = YES;
chart.dataReadoutFormatter = ^NSString *(JHChartDataSelection *selection) {
    return [NSString stringWithFormat:@"%@ orders", selection.readings[@"Value"]];
};
[chart showStatusMessage:@"Loading orders" loading:YES];
// When the response arrives, submit the data and remove the message.
chart.values = @[@8,@14,@10,@17];
[chart showAnimation];
[chart hideStatusMessage];
NSData *png = [chart chartPNGDataWithScale:2];
NSData *csv = [JHChart CSVDataForRows:chart.submittedRows];
```

| Method | Result |
| --- | --- |
| `chartImageWithScale:` or `chartPNGDataWithScale:` | Image or PNG of the current chart bounds with transparency. |
| `chartJPEGDataWithScale:quality:` | JPEG with a white background. Use quality from 0 to 1. |
| `chartPDFData` | One page at the chart's size in points. Bitmap layers stay rasterized. |
| `+[JHChart CSVDataForRows:]` | UTF-8 CSV with quoted text, escaped double quotes, and blank missing cells. Formula-like text gets a leading apostrophe. Numbers keep their signs. |

Snapshots include visible chart readouts and use the model layers during animations. Clear the selection first for a clean image. Invalid sizes, nonpositive scales, dimensions above 16,384 pixels or more than 16,777,216 pixels return `nil`.

The Demo App offers PNG, JPEG and PDF for standalone UIKit charts. For `JHPlotChart` it also offers CSV from the last submission. Other charts can pass their application data directly to the CSV encoder, for example `[JHChart CSVDataForRows:@[@[@"Month", @"Units"], @[@"Jan", @12]]]`.
