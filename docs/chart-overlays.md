# Custom chart overlays

[Gallery](../README.md#custom-overlays) · [UIKit examples](../JHChartDemo/JHShowController.m) · [SwiftUI example](../JHChartDemo/JHSwiftUIExample.swift) · [Public types](../JHChartDemo/JHChart/JHChartOverlay.h)

Custom overlays are available in JHChart 2.6.0 and later. Search for `overlay` in the demo app to try a button and a moving tag, a ring summary and a labeled heatmap.

| What you want | Start here |
| --- | --- |
| A button, watermark or summary that stays in place | [Pin a view](#pin-a-view) |
| One badge that follows a mark | [Track a data point](#track-a-data-point) |
| An entry, alert or order at a given price | [Anchor a candle by time and price](#anchor-a-candle-by-time-and-price) |
| A view for the current selection | [Replace the tooltip](#replace-the-tooltip) |
| A label for each visible mark | [Label many marks](#label-many-marks) |
| A SwiftUI view in a UIKit chart | [SwiftUI](#swiftui) |

Configure views on the main thread. Each snippet assumes an existing chart with data, as in the [quick start](../README.md#quick-start). Attach views before or after `showAnimation`. The chart computes positions at layout time. You can use a UILabel or UIStackView with a fitting size, or supply explicit bounds for a custom UIView.

## Pin a view

Pass any UIView to one of nine positions. Inside a `JHChartViewportView`, a pinned control stays at the same position in the visible window.

```swift
let button = UIButton(type: .system)
button.setTitle("Reset", for: .normal)
let control = chart.addOverlayView(button, position: .topRight)
control.offset = CGPoint(x: -12, y: 8)
control.interactionEnabled = true
control.includedInExport = false
```

Wire the button to your normal target and action. Display-only views let touches pass through. Enable interaction for buttons or views with gesture recognizers. The button in `showOverlayLine` toggles a data tag by identifier.

| Left | Middle | Right |
| --- | --- | --- |
| `.topLeft` | `.topCenter` | `.topRight` |
| `.left` | `.center` | `.right` |
| `.bottomLeft` | `.bottomCenter` | `.bottomRight` |

For a ring, use `JHChartPositionCenter`, hide the built-in labels and leave `centerText` empty. The `showOverlayRing` example uses two labels in a vertical stack. For a value that counts up or down, attach a [`JHChartCounterLabel`](chart-styles.md#progress-rings) and call `displayValue:duration:`.

## Track a data point

A line attachment follows the **original sample and series** as the chart pans, zooms or redraws. A hidden series, missing point or offscreen anchor hides the tag. It returns when its mark becomes visible.

```objc
UILabel *badge = [UILabel new];
badge.text = @"Launch";
JHChartOverlay *tag = [line addOverlayView:badge series:0 index:3];
tag.identifier = @"launch";
tag.offset = CGPointMake(0, -22);
```

The equivalent Swift call is `line.addOverlayView(badge, at: 3, secondaryIndex: 0)`. The generic methods work on every chart. Omit the secondary index to use the first visible mark at that index. For a specific series, row or cell always supply both indexes.

```objc
[pie addOverlayView:sliceLabel slice:2];
[bars addOverlayView:totalLabel group:3 row:0 position:JHChartPositionTopCenter];
[grid addOverlayView:highlight atIndex:1 secondaryIndex:2];
```

Bar positions refer to the rendered bar rectangle. A top-center anchor centers the view on that edge. Use a negative vertical offset to lift it above the bar.

## Anchor a candle by time and price

```objc
JHChartOverlay *order = [candles addOverlayView:orderBadge date:sample.date price:sample.close];
order.offset = CGPointMake(0, -16);
order.zIndex = 10;
```

Use the candle’s **exact opening date**. This binding survives prepending history and follows the price axis, including logarithmic scaling. The price is the constant you passed. Missing candles and prices outside the active panel hide the view. The marker leaves automatic price limits unchanged. To follow a live close instead, use an index attachment or batch provider. Indexes refer to the current data and shift when you prepend history.

## Replace the tooltip

Enable the chart’s [selection behavior](chart-events.md#chart-specific-actions) as usual. For example, use `enablesViewportInteraction` on a line, `gesturesEnabled` on a candle chart or `dataInspectionEnabled` on a heatmap. The tooltip coexists with the delegate, selection block and event handler.

```swift
line.enablesViewportInteraction = true
line.tooltipViewProvider = { point, reusable in
    let label = (reusable as? UILabel) ?? UILabel()
    label.backgroundColor = .black
    label.textColor = .white
    label.text = "  \(point.details["x"] ?? point.index) · \(point.formattedValue)  "
    return label
}
```

The tooltip follows the selected mark. It flips below the anchor near the top edge and stays within the visible chart. Return `nil` to suppress this hit. Call `dismissTooltip()` to close it while retaining the selection. Set the provider to `nil` to use the standard readout on subsequent selections.

For linked line charts, `selectXValue` moves the tooltip without sending a selection event back to the source chart. If you prepend historical candles, the active tooltip stays with the selected candle and receives its updated index.

`JHChartElement` contains `index`, `secondaryIndex`, `point`, `frame`, `value` and `formattedValue`. Positions are in chart coordinates. A point mark has a zero-size frame. Marks without a scalar reading have a nonfinite value and an empty formatted string. A tooltip also receives the [selection event fields](chart-events.md#chart-specific-actions) in `details`, including `sample` for candles and `selection` for shared readouts. A table title has no index.

## Label many marks

A provider receives visible marks and, when available, a reusable view from the same chart. Set all variable content on every call. The heatmap demo adjusts the label color to match the cell.

```objc
grid.maximumVisibleOverlays = 40;
grid.overlayViewProvider = ^UIView *(JHChartElement *cell, UIView *reusable) {
    if (!isfinite(cell.value)) return nil;
    UILabel *label = (UILabel *)reusable ?: [UILabel new];
    label.text = cell.formattedValue;
    label.textColor = cell.value >= 34 ? UIColor.whiteColor : UIColor.blackColor;
    return label;
};
```

- The default limit is 100 accepted views. A zero limit suspends the batch. Individual attachments and the tooltip have separate lifetimes.
- Return `nil` to skip a mark. Skips leave room for later marks and can increase the number of provider calls. Use a direct attachment for a few known indexes.
- Layout repositions retained marks without calling the provider again. Offscreen views enter a bounded reuse pool. The chart tries the original position and four nearby positions, then hides labels that still overlap. The limit applies before collision handling.
- Keep providers lightweight. Avoid I/O, data submission or layout changes on the chart during a callback. Capture the chart or owning controller weakly if needed. The chart owns the blocks.
- Call `reloadOverlays()` after external content, theme or size changes. Use `showAnimation()` to submit new chart data. The [regression tests](../JHChartDemoTests/JHChartOverlayTests.m) exercise 10,000 samples and 100 disjoint heatmap viewport changes.

### Reuse benchmark

`testDenseGridReuse` moves a 320 × 200 pt viewport across a 100 × 100 heatmap. With a limit of 24, the initial layout and 100 page changes made 2,424 requests and created 48 labels in each of five runs. The median of the five per-run averages was 5.01 ms per page layout in a Release test build on the iPhone SE (3rd generation) simulator, iOS 26.3.1. This measures changing the offset and laying out views. Rendering to the screen and device frame rate are outside the measurement.

## SwiftUI

Add the **JHChart** and **JHChartSwiftUI** products from the local Swift package. The adapter requires iOS 13+ or Mac Catalyst 14+. UIKit-only clients keep the core product. With manual integration or CocoaPods, add [JHChartSwiftUI.swift](../JHChartDemo/JHChartSwiftUI/JHChartSwiftUI.swift) to the app target and expose the core module or bridging header. Omit the separate adapter import when the file is part of the app.

```swift
import JHChart
import JHChartSwiftUI
import SwiftUI

/// Register once when constructing the UIKit view.
@MainActor
func markDeployment(on line: JHLineChart) {
    let tag = line.addOverlay(at: 3, secondaryIndex: 0) {
        Text("Deploy")
            .font(.caption)
            .padding(6)
            .background(Capsule().fill(Color.blue))
            .foregroundColor(.white)
    }
    tag.offset = CGPoint(x: 0, y: -24)
}
```

Use `chart.addOverlay(position: .topRight) { Text("Live") }` for a fixed view. In a `UIViewRepresentable`, register it once in `makeUIView`. For reusable SwiftUI content in either provider, use `JHChartHostingView` and its `update` builder. See [TrendChart](../JHChartDemo/JHSwiftUIExample.swift) for a working example that changes the input while keeping a marker attached.

## Manage and export views

| Operation | Behavior |
| --- | --- |
| `identifier` and `overlayForIdentifier:` | Look up the most recently added matching attachment. Prefer a unique ID per chart. |
| `offset` | Shift in screen points before clamping to the viewport. Positive Y moves down. |
| `zIndex` and `avoidsCollisions` | Higher priorities appear above lower ones and are placed first. Individual views opt into collision avoidance. |
| `hidden` and `remove` | Temporarily hide or permanently detach a view. The chart retains a registered attachment even when its mark is offscreen. |
| `scalesWithChart` | Defaults to false. Enable to scale the attached view with a zooming `JHChartViewportView`. |
| `includedInExport` | Defaults to true. Disable for a specific control or decoration. |
| `includesOverlaysInExport` on the chart | Defaults to true. Disable to omit all attachments, batch views and the tooltip in images and PDF. CSV contains data only. |
| `clear` | Hide data attachments and dismiss the tooltip. Keep fixed views and registrations for the next submission. |
| `removeAllOverlays` | Detach all views and release both providers. Useful when reusing a chart in a list. |

Use [chart events](chart-events.md#input-and-drawing) to observe overlay actions. Set `debugEnabled` on a single chart to inspect layout and interaction without logging view contents.

## Anchor reference

All indexes start at zero. One-dimensional marks use `NSNotFound` as the secondary index. Bind a new index after reordering or replacing the input if the original item moved. Each row below names a chart class without the `JH` prefix and `Chart` suffix.

| Chart | Index | Secondary index or anchor detail |
| --- | --- | --- |
| Line, OrderBookDepth | Sample | Series, with left-axis series first |
| Combined | Category | Original series index, including hidden series in the count |
| Column | Group | Row within group. Stacked bars use the whole bar |
| Pie, Ring | Slice or segment | Midpoint of its arc |
| Financial | Candle | Closing price. For history loads use [time and price](#anchor-a-candle-by-time-and-price) |
| Heatmap | Row | Column, including calendar and correlation grids |
| Table | Row | Column. A merged cell belongs to its top-left owner. A subrow tooltip reports the tapped subrow in `details["subRow"]` |
| Scatter | Input point | Center of the point or bubble |
| Radar | Axis | Outer end of the axis |
| Histogram, VolumeProfile | Bin | Top or end of the bar |
| Interval | Sample | Estimate or midpoint of the range |
| Violin | Distribution | Median |
| Wave, Sparkline | Sample | Displayed point or bar |
| Gauge | 0 | Needle position |
| Bullet, Dumbbell | Item | Actual value or second endpoint |
| Pareto, Waterfall, Funnel | Original category or stage | Bar top, running end or stage center |
| Gantt | Task | Task rectangle |
| Network, Map | Node or region | Node position or a point inside the region |
| Hierarchy | Projected region | Region order, followed by the center root when present |
| Tree | Visible row | Current expanded tree order |
| Sankey | Node or link | 0 for a node, 1 for a link |
| Mekko, Streamgraph | Row or time step | Column or band. In Variwide mode, `value` is the bar height |
| Chord | Source | Destination |
| Parallel, Ternary | Input row | Visible line or point |
| Rose, RadialBar, Pyramid, Waffle, PackedBubble, WordCloud | Category | One representative mark per category |
| Venn | Set | 0 and 1 are the two sets. Index 2 is their intersection |
