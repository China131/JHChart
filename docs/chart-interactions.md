# Chart interactions and animations

[Chart gallery](../README.md#detailed-usage) · [Chart examples](chart-examples.md) · [Event callbacks and debugging](chart-events.md) · [API reference](chart-parameters.md)

Call `showAnimation` on the main thread after assigning data. Set `animationDuration` to zero for an immediate display. The chart also respects the system Reduce Motion setting when a presentation starts. Layout and viewport gestures preserve the current data without replaying its entrance. Use `clear` to remove the submitted content, selection, and framework animations.

Use [custom overlays](chart-overlays.md) to pin a control, follow an input mark or replace the selection tooltip. Views pass touches to the chart by default. Set the attachment’s `interactionEnabled` to `YES` for buttons or custom gestures.

[Readout formatting, loading and empty states, and export](extended-charts.md#export-and-presentation) work with the shared chart API. [Parallel coordinates](extended-charts.md#multivariate-data) also support filtering a dimension by range.

## Directional reveal

To reveal a chart from the lower left, submit the data and set a duration in seconds for each direction. Zero keeps that dimension fully visible.

```objc
chart.animationDuration = 0;
[chart showAnimation];
[chart revealWithHorizontalDuration:0.5 verticalDuration:0.25];
```

This optional animation masks the whole view, including overlays. It leaves geometry, export and hit testing unchanged. The method returns `NO` when the chart already has a custom mask, the bounds are empty, animations are disabled, Reduce Motion is active or the durations are invalid or both zero. A new submission, a size change or `clear` ends the reveal.

## Tap and long-press readout

Charts with the shared readout support `dataInspectionEnabled`. Set it to `YES` to enable tap and long-press inspection. Move an active long press across the plot to inspect additional elements. A miss clears the previous readout. The optional `dataSelectionHandler` runs when a different element is selected.

```objc
JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:frame];
chart.samples = @[@2.0, @2.5, @3.0, @5.0];
chart.binEdges = @[@2, @3, @4, @6];
chart.animationDuration = 0.35;
chart.dataInspectionEnabled = YES;
chart.dataSelectionHandler = ^(JHChart *chart, JHChartDataSelection *selection) {
    NSLog(@"Bin %lu count %@", (unsigned long)selection.index, selection.readings[@"Count"]);
};
[chart showAnimation];
```

For custom UI, call `dataSelectionAtPoint:` to query a hit without affecting the displayed selection. `selectDataAtPoint:` displays the framework readout and invokes the handler. Coordinates are local to the chart. Indexes are zero-based. For heatmaps, they are the row and column. Blank heatmap cells return an empty readings dictionary. Label and numeric values in a returned selection describe the currently submitted data.

## Pan and pinch

Line, depth, column, candlestick, OHLC, and network charts provide their own viewports. Use the options in the table below for chart-specific navigation. For a map, a dense scatter plot, a heatmap, or a wide timeline, wrap the chart in `JHChartViewportView` to pan and pinch with UIKit. Chart callbacks and hit tests still use the chart's local coordinates. Match the wrapper's frame to the available layout, and assign `chartSize` when the unzoomed plot should be larger than the wrapper. A zero dimension fits the available space.

```objc
JHHeatmapChart *heatmap = [[JHHeatmapChart alloc] initWithFrame:frame];
heatmap.values = @[@[@3, @8], @[@1, @5]];
heatmap.dataInspectionEnabled = YES;
JHChartViewportView *viewport = [[JHChartViewportView alloc] initWithChart:heatmap];
viewport.frame = frame;
viewport.maximumZoomScale = 4;
[container addSubview:viewport];
[heatmap showAnimation];
```

The default `JHChartZoomAxisBoth` magnifies the canvas. For a wider timeline or taller heatmap, set `viewport.zoomAxis` to `JHChartZoomAxisHorizontal` or `JHChartZoomAxisVertical`. A directional zoom changes the chart's layout along that axis and keeps fonts and overlay controls at their normal size. Changing the axis resets the previous zoom. Pinch, or pass a point in the wrapper's coordinate space to `setZoomScale:anchoredAtPoint:animated:`.

```objc
viewport.zoomAxis = JHChartZoomAxisHorizontal;
CGPoint center = CGPointMake(CGRectGetMidX(viewport.bounds), CGRectGetMidY(viewport.bounds));
[viewport setZoomScale:2 anchoredAtPoint:center animated:NO];
```

Call `resetViewportAnimated:` to return to the original scale and scroll position.

## Support by chart

| Chart | Data interaction and navigation | Animation |
| --- | --- | --- |
| Combined series | Tap to read a category and the original series index. Filter series with `hiddenSeriesIndexes`. | Fade in |
| Line, step, and stacked area | Tap, drag to inspect with a long press, range selection, horizontal pan and pinch with `enablesViewportInteraction`. Negative X layouts support inspection. | Stroke reveal |
| Order book depth | Uses the line chart's inspection, pan, and pinch options. | Stroke reveal |
| Column, horizontal bar, and column with line | Bar and overlay selection, category scrolling, optional pinch with `enablesCategoryZoom`. | Bar growth and overlay reveal |
| Pie | Tap a slice to show its value and share. | Concurrent or sequential sector reveal |
| Ring | Shared tap and long-press readout for segments. | Arc reveal |
| Radar | Tap an axis label with `showsAxisValuesOnTap`. | Fade in |
| Scatter and bubble | Shared point readout. Optional pan and pinch through `JHChartViewportView`. | Fade in |
| Positive and signed wave | Shared sample readout. Optional pan and pinch through `JHChartViewportView`. | Stroke reveal |
| Histogram | Shared bin readout. | Bar fade in |
| Matrix and calendar heatmap | Shared cell readout. Optional pan and pinch through `JHChartViewportView`. | Fade in |
| Range area, range column, error bar, and box plot | Shared category readout for bounds and available statistics. | Geometry reveal |
| Table and merged cells | Cell and header selection through the delegate or `eventHandler`. Embed in a scroll view for long tables. | Fade in |
| Candlestick and OHLC | Tap or long-press for OHLC, pan and pinch for time, independent price-axis control. | Fade in on explicit presentation |
| Waterfall | Shared category readout with change and running total. | Fade in |
| Funnel | Shared stage readout with value and conversion. | Fade in |
| Gauge | Shared tap and long-press readout. | Dial and reading fade |
| Gantt | Select tasks or milestones through the delegate. Optional timeline pan and pinch through `JHChartViewportView`. | Fade in |
| Treemap and sunburst | Select hierarchy nodes through the delegate. | Fade in |
| Sankey | Select nodes or links through the delegate. | Fade in |
| Geographic map | Select regions through the delegate. Optional pan and pinch through `JHChartViewportView`. | Fade in |
| Bullet | Shared row readout with actual and target values. | Fade in |
| Violin | Shared group readout with quartiles. | Fade in |
| Volume profile | Shared price-bin readout. | Fade in |
| Network | Tap a node, pan the graph, or pinch to zoom. | Fade in |
| Pareto | Tap a category for its original value and cumulative percentage. | Fade in |
| Dumbbell | Tap a row for both endpoints and their difference. | Fade in |
| Collapsible tree | Tap to expand or collapse and scroll to browse nodes. | Fade in |

See the [demo catalog](../JHChartDemo/JHShowController.m) for configurations that enable these interactions.
