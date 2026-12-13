# Feature comparison

This page maps common charting tasks to JHChart's public API. It covers the revisions used by the [benchmark](README.md). Entries describe behavior at those revisions. A direct timing comparison also requires a sufficiently similar rendering or interaction path.

## DGCharts

The pinned [feature list](https://github.com/ChartsOrg/Charts/blob/1bad5469f57628782110b05996d4fa00473abf06/README.md#features) and [chart classes](https://github.com/ChartsOrg/Charts/tree/1bad5469f57628782110b05996d4fa00473abf06/Source/Charts/Charts) cover Cartesian, circular and financial plots.

| Task | JHChart API | Change from 3aeff51 |
| --- | --- | --- |
| Straight, curved, stepped and area lines | `JHLineChart`, `pathCurve`, `stepMode`, `contentFill`, `areaStacking` | Retained original line modes. Added per-series dash lengths, horizontal stroke gradients and vertical area gradients. |
| Vertical, horizontal, grouped and stacked bars | `JHColumnChart` | Added signed vertical scaling, diverging stacks, corner radius, borders, scalar gradients, configurable overlay line width and optional total labels. |
| Scatter and bubbles | `JHScatterChart`, `bubbleSizeArray` | Added fixed-radius symbols on signed axes, hollow markers and eight shapes shared with line charts. |
| Pie and donut | `JHPieChart`, `JHRingChart` | Added pie rotation, per-slice gaps, percentage or custom labels, and a proportional hole in donuts. |
| Radar | `JHRadarChart` | Added horizontal, upright tangential and hidden label modes, plus an adjustable label margin. |
| Candles and OHLC | `JHFinancialChart` | Added optional axes and a compact price surface. The existing price scales, volume, studies, indicators, history, annotations and crosshair remain available. |
| Several kinds of mark on one scale | `JHCombinedChart`, `JHCombinedSeries` | Added [bars, line, points, bubbles and candles](../../docs/chart-styles.md#combined-series) in caller-defined order. Filtering keeps the source series indexes and the exported table. The existing column/line API remains available. |
| Axes, dual scales and reference lines | `JHLineChart`, `valueBaseRightYLineArray`, `guides` | Added optional axes, vertical grids, tint, tick and point formatters, multiple horizontal thresholds and sample-index event lines. |
| Panning and magnification | Dedicated time-series, price and bar navigation, plus `JHChartViewportView` | Added horizontal-only and vertical-only pinch or programmatic zoom to the [shared viewport](../../docs/chart-interactions.md#pan-and-pinch). One-axis layout keeps text at its original size. |
| Highlighting, callouts and arbitrary views | `dataInspectionEnabled`, `tooltipViewProvider`, [overlays](../../docs/chart-overlays.md) | Extended geometry and readouts to new series, styled markers, signed stacks and rotated slices. |
| Legends and linked charts | `seriesLegendView`, `hiddenSeriesIndexes`, range and point selection | Shared the interactive, accessible series legend with combined charts. Added [categorical, sequential and diverging palettes](../../docs/chart-styles.md#legends-and-palettes). |
| Accessibility, exports and animation | VoiceOver, chart descriptors where supported, image and table export, Reduce Motion and chart-specific animations | Added category and series readouts and table export to the new combined chart, plus a [two-axis reveal](../../docs/chart-interactions.md#directional-reveal) for every chart. |

### Practical differences

- The combined chart shares one category axis and one numeric Y scale. Use the dedicated line chart for a second Y axis or irregular time spacing. Use the financial chart for synchronized studies and history.
- The viewport offers uniform zoom or reflow of one dimension at a time. A chart's dedicated domain navigation remains separate. Use a single owner for pinch gestures.
- The horizontal and vertical reveal durations control a mask over the entire chart. Individual marks retain their own chart-specific animations. DGCharts' renderer objects, per-mark animation phases and data-set API are specific to that library.
- The pinned [DGCharts Swift package](https://github.com/ChartsOrg/Charts/blob/1bad5469f57628782110b05996d4fa00473abf06/Package.swift) exports DGCharts and DGChartsDynamic. Neither the benchmark nor JHChart imports a database. Map records to numeric arrays or `JHFinancialSample` values in the host app.
- The app controls image delivery and privacy. It can pass a rendered image to a share sheet. Configure the popover anchor for iPad.

```objc
UIImage *image = [chart chartImageWithScale:2];
if (image) {
    UIActivityViewController *share = [[UIActivityViewController alloc]
        initWithActivityItems:@[image] applicationActivities:nil];
    share.popoverPresentationController.sourceView = chart;
    share.popoverPresentationController.sourceRect = chart.bounds;
    [self presentViewController:share animated:YES completion:nil];
}
```

## PNChart

The pinned [Objective-C headers](https://github.com/kevinzhow/PNChart/tree/75e54fe69609f3c2e446e6d8ff995977a273098a/PNChart) define line, bar, pie, circle, scatter and radar views.

| Task | JHChart API | Change from 3aeff51 |
| --- | --- | --- |
| Multiple series, smooth lines and custom symbols | `JHLineChart` | Added marker radius, fill holes, a symbol selection and formatted point labels. |
| Bar styling | `JHColumnChart` | Added gradients, outlines, rounded corners, signed vertical bars and optional value labels. |
| Pie labels and slice layout | `JHPieChart` | Added values, formatter, angular gaps and starting rotation. |
| A single progress circle or several independent goals | `JHRadialBarChart` | Added [full tracks](../../docs/chart-styles.md#progress-rings), per-ring goals, track width, spacing, rounded ends, inactive tint and optional gradient. Added an animated center counter with custom formatting. |
| A point cloud with fixed symbols | `JHScatterChart` | Added a signed domain independent of bubble weights and batched rendering for fixed circles. |
| Readable radar axes and tap details | `JHRadarChart` | Added label placement choices while retaining label taps. Dense horizontal axes share a text surface when taps are disabled. |

Attach a `JHChartCounterLabel` to a ring or another chart using a center overlay. Change the target at any time to count up or down from the current reading. Each progress ring can use its own maximum.

## ChartView / SwiftUICharts

The pinned [usage guide](https://github.com/AppPear/ChartView/blob/df0b2641132b916fafe81b0c899014c01c7f98e8/README.md) covers composition, selection callbacks, streaming and performance mode.

| Task | JHChart API | Change from 3aeff51 |
| --- | --- | --- |
| Declarative chart construction | Optional [JHChartSwiftUI product](../../docs/chart-styles.md#swiftui) | Added `JHChartView` for every UIKit chart and line, bar, pie and ring convenience initializers. An equatable input or revision controls resubmission. |
| Shared selection and callbacks | `selectionHandler`, `selectXValue:`, range APIs and [chart events](../../docs/chart-events.md) | Added SwiftUI selection binding and lifecycle cleanup. See the [live SwiftUI example](../../JHChartDemo/JHSwiftUIExample.swift). |
| Streaming and replacements | `appendXValues:seriesValues:`, rolling capacity, latest-value replacement | The wrapper can receive new revisions without recreating its UIKit view. The existing streaming API remains available for incremental changes. |
| Mixed plots and rings | `JHCombinedChart`, `JHColumnChart`, `JHRadialBarChart` | Added shared-axis composition and independent full progress tracks. |
| Grid, alignment and appearance | Axis formatters, grid visibility and styles, gradients | New styling options work with UIKit and the wrapper. Use `make` for fixed styles and include variable styles in the submitted input. |
| Large data sets | `maximumRenderedPoints` and automatic pixel-density sampling | Added an explicit target for stroke geometry. Gaps and extrema can require extra vertices. Original samples remain available to gestures and accessibility. |

The SwiftUI adapter uses a persistent UIKit chart inside `UIViewRepresentable`. ChartView uses SwiftUI view composition. This difference is part of the end-to-end timings. For a fair interpretation, compare both the ordinary input and the explicit sampling workload.
