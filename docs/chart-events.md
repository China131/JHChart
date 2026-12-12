# Chart events and debugging

[Chart gallery](../README.md#detailed-usage) · [Interaction options](chart-interactions.md) · [Event declarations](../JHChartDemo/JHChart/JHChartEvent.h)

All 40 concrete chart classes share the event API introduced in JHChart 2.5.0. Set the handler before calling `showAnimation` to observe the initial submission.

## Listen to one chart

```objc
#import "JHChartHeader.h"

/// Observe one chart without changing its existing selection delegate.
static void ObserveChart(JHChart *chart) {
    chart.debugEnabled = YES;
    chart.eventHandler = ^(JHChart *sender, JHChartEvent *event) {
        if ([event.type isEqual:JHChartEventPan] && event.phase == UIGestureRecognizerStateChanged) {
            NSLog(@"Drag on %@ %@", sender.class, NSStringFromCGPoint(event.translation));
        }
        if ([event.type isEqual:JHChartEventSelection]) {
            NSLog(@"Selected %@", event.details[@"source"]);
        }
    };
}
```

```swift
import JHChart
import UIKit

/// Observe chart actions and input while retaining the existing readout.
@MainActor
func observe(_ chart: JHChart) {
    chart.debugEnabled = true
    chart.eventHandler = { sender, event in
        if event.type == .pan && event.phase == .changed {
            print(sender, event.translation)
        }
        if event.type == .selection {
            print(event.details["index"] as Any)
        }
    }
}
```

Set either property independently. `debugEnabled` defaults to off. With it on, each event writes one message to `NSLog`. Set `debugLogHandler` to redirect those messages to your logger. A line includes the chart class, instance address, event type, phase and relevant coordinates or indexes. Labels, model objects and raw readings stay out of the built-in log.

```text
[JHChart JHLineChart 0x1234] pan changed at {154, 98} translation={22, -4}
[JHChart JHLineChart 0x1234] selection ended source=point index=7 secondaryIndex=0
```

Set `debugEnabled` to `NO` to stop logging. Clear `eventHandler` as well to remove the extra gesture recognizers. Existing delegates and selection blocks continue to work. Handlers run synchronously on the main thread. Use the sender parameter or a weak capture to avoid a retain cycle. Keep the handler short and avoid submitting, exporting or redrawing the chart from inside its drawing callbacks.

In the UIKit demo, use the action button at the top right to enable logging. Reopen the menu to see the event types received. The overview and detail charts have independent switches. In the SwiftUI example, touch and hold **Change data** to enable or disable logging.

## Input and drawing

| Event | Trigger and payload |
| --- | --- |
| `tap`, `doubleTap` | A completed gesture anywhere on the chart. Single tap waits for double tap and long press to fail. |
| `longPress`, `pan` | Hold or drag with one finger. `location` is in chart coordinates. `translation` is cumulative pan movement in points. |
| `swipe` | A recognized left, right, up or down swipe. Read `swipeDirection`. |
| `pinch`, `rotation` | Two-finger input. Read the cumulative `scale` ratio or `rotation` in radians. |
| `submit` | Beginning and end of `showAnimation`, including empty or cached submissions. |
| `layout` | First observed layout and subsequent bounds changes. Read `details[@"size"]`. |
| `render` | Beginning and end of a drawing pass or layer rebuild. Read `source` and `size` in `details`. A single update may draw several components, such as candles, annotations and a crosshair. |
| `clear` | Completion of an explicit `clear`. |
| `overlay` | [Custom views](chart-overlays.md) report `add`, `layout`, `hide`, `tap`, `remove`, `tooltip` or `tooltipDismiss` in `details[@"source"]`. When available, read `identifier`, `index` and `secondaryIndex`. |
| `status` | The status overlay shows a message, starts loading or disappears. |
| `export` | A main-thread image, PNG, JPEG or PDF export ended or failed. Read `source` and `success`. The static CSV encoder has no chart instance. |

Discrete gestures use `ended`. Continuous gestures use `began`, `changed`, then `ended` or `cancelled`. A quick drag may also count as a swipe. Rotation and pinch can occur together. Observation leaves each chart's navigation settings intact. Enable the [appropriate viewport](chart-interactions.md#pan-and-pinch) to make a plot move or zoom.

A tap can miss every mark. Use `selection` to detect a data hit, which may arrive before the single-tap recognizer finishes waiting. Use `viewport` to track effective changes to scrolling, zoom or visible bounds. A `JHChartViewportView` reports these via its contained chart. Drawing can happen later than submission, or be skipped when cached. A completed render describes that drawing pass only. Animation may still be in progress.

## Chart-specific actions

Read `details[@"source"]` to identify the hit or change. Indexes start at zero. Fields vary by source. Optional secondary indexes can be `NSNotFound`.

| Chart | Selection and other actions |
| --- | --- |
| `JHLineChart`, `JHOrderBookDepthChart` | Enable `enablesViewportInteraction`. A point reports original sample `index`, series `secondaryIndex`, `x` and `value`. Viewport changes carry fractional bounds. With `enablesRangeSelection`, a `range` drag reports indexes and domain bounds. A `legend` toggle includes the series index and `hidden` flag. Linked programmatic selection avoids echoing the original gesture. |
| `JHFinancialChart` | With `gesturesEnabled`, inspect a candle's `index` and `sample`. Viewport changes cover candles, price and panel size. A `history` request begins and then ends, fails or is cancelled. A completed page reports `count` and `hasMore`. |
| `JHColumnChart` | A bar reports group, row and segment. An overlay marker reports group and line value. Scrolling and category zoom report viewport changes. |
| `JHPieChart` | A tap selects a slice by index and value. Tapping it again sends `deselection`. |
| `JHRadarChart` | With `showsAxisValuesOnTap`, an axis label reports its index and formatted values. |
| `JHTableChart` | Title, column or cell. Cells report row `index`, column `secondaryIndex`, `subRow` and `value`. The table also reports scroll offsets. |
| `JHGanttChart`, `JHMapChart`, `JHHierarchyChart` | A selected task, region or node is available under the corresponding key. |
| `JHSankeyChart` | Node or link index. A link hit includes its model. |
| `JHNetworkChart` | Node selection and deselection by index. Viewport changes carry scale and offset. |
| `JHTreeChart` | Visible row and node, `expansion` with the new `expanded` flag, and vertical scroll offset. |
| `JHParetoChart`, `JHDumbbellChart` | Category index, value and cumulative percentage, or row index and item. |

### Shared readouts

Set `dataInspectionEnabled` to `YES` for tap and long-press inspection. A changed hit sends `selection` with source `readout`, `index`, `secondaryIndex` and a `JHChartDataSelection` in `details[@"selection"]`. Clearing a previous readout sends one `deselection`. Querying `dataSelectionAtPoint:` alone leaves the displayed readout unchanged.

| Chart | What a hit identifies |
| --- | --- |
| `JHRingChart`, `JHRoseChart`, `JHRadialBarChart` | Segment, sector or bar |
| `JHScatterChart`, `JHWaveChart`, `JHSparklineChart` | Point or sample |
| `JHHistogramChart`, `JHVolumeProfileChart` | Bin or price level |
| `JHHeatmapChart`, `JHMekkoChart`, `JHStreamgraphChart` | Cell, segment or band with row and column indexes |
| `JHIntervalChart`, `JHViolinChart`, `JHWaterfallChart` | Category and its available statistics |
| `JHGaugeChart`, `JHBulletChart` | Gauge reading or bullet row |
| `JHFunnelChart`, `JHPyramidChart`, `JHWaffleChart` | Stage or category |
| `JHPackedBubbleChart`, `JHWordCloudChart`, `JHVennChart` | Bubble, word, set or intersection |
| `JHParallelChart` | Matching row. A `filter` change reports column and bounds or a reset. |
| `JHTernaryChart`, `JHChordChart` | Observation or directed flow |
