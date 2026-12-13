# Chart parameters

Configure charts on the main thread. Give each view a frame or Auto Layout constraints, set its data and options, and call `showAnimation` to draw or refresh it. The tables give the initial setting or describe the effective fallback when a value is omitted. Dimensions and font sizes are in points unless specified. Collection indexes start at zero.

All chart classes inherit [JHChart](#jhchart). The [chart examples](chart-examples.md) include runnable snippets and previews.

| Charts | Parameter sections |
| --- | --- |
| Line, area, wave and point charts | [Line and stacked area](#jhlinechart) · [Wave](#jhwavechart) · [Scatter and bubble](#jhscatterchart) |
| Bars and tables | [Column and horizontal bar](#jhcolumnchart) · [Waterfall](#jhwaterfallchart) · [Table](#jhtablechart) |
| Circular and comparison charts | [Pie](#jhpiechart) · [Ring](#jhringchart) · [Radar](#jhradarchart) · [Gauge](#jhgaugechart) · [Funnel](#jhfunnelchart) |
| Statistics | [Histogram](#jhhistogramchart) · [Matrix and calendar heatmap](#jhheatmapchart) · [Range, error bar and box plot](#jhintervalchart) |
| Financial and scheduling charts | [Candlestick, OHLC and K-line indicators](#jhfinancialchart) · [Gantt](#jhganttchart) |
| Relationships and geography | [Treemap and sunburst](#jhhierarchychart) · [Sankey](#jhsankeychart) · [Geographic map](#jhmapchart) |

## JHPlotChart

[Shared table and palette](extended-charts.md#shared-data) · [Composition](extended-charts.md#composition) · [Column widths and streams](extended-charts.md#column-widths-and-streams) · [Compact trends](extended-charts.md#compact-trends) · [Multivariate data](extended-charts.md#multivariate-data)

## JHChart

[Custom views, anchors and tooltips](chart-overlays.md) · [Readout formatting, status overlays and export methods](extended-charts.md#export-and-presentation)

Shared view properties. Use the inherited UIKit `frame`, `bounds` and `backgroundColor` to control the view size, coordinate space and background. Each chart uses the shared drawing properties relevant to its layout.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `overlayViewProvider` | `JHChartViewProvider` | `nil` | Configure [reusable views for visible marks](chart-overlays.md#label-many-marks). |
| `maximumVisibleOverlays` | `NSUInteger` | `100` | Limit batch views. Zero suspends the batch. Individual attachments and the tooltip are independent. |
| `tooltipViewProvider` | `JHChartViewProvider` | `nil` | Supply a [custom tooltip](chart-overlays.md#replace-the-tooltip) for selected marks. |
| `includesOverlaysInExport` | `BOOL` | `YES` | Include visible overlays in images and PDF. Set `includedInExport` on one attachment to opt it out. |
| `eventHandler` | `JHChartEventHandler` | `nil` | Receive [gestures, rendering and chart actions](chart-events.md) on the main thread. |
| `debugEnabled` | `BOOL` | `NO` | Log each event for this chart, with or without a handler. |
| `debugLogHandler` | `JHChartDebugLogHandler` | `nil` | Redirect diagnostic messages from `NSLog` when debugging is on. |
| `contentInsets` | `UIEdgeInsets` | `(10, 20, 10, 10)` in top, left, bottom, right order | Plot margins on charts that use insets. Per-chart overrides are listed below. |
| `chartOrigin` | `CGPoint` | Initially `(left inset, bounds height − bottom inset)` | Origin in view coordinates. Axis-based charts such as line and scatter recalculate it during layout or drawing. Ring and radar preserve an explicitly assigned center. |
| `chartTitle` | `NSString *` | `nil` | Reserved metadata. Use `topDescription` for a visible line chart heading or `tableTitleString` for a table title. |
| `xDescTextFontSize` | `CGFloat` | `8` | Horizontal axis label size or equivalent labels where used. |
| `yDescTextFontSize` | `CGFloat` | `8` | Vertical axis label size or equivalent labels where used. |
| `xAndYLineColor` | `UIColor *` | Dark gray | Shared axis and tick color where used. Some charts provide separate color properties. |
| `revealWithHorizontalDuration:verticalDuration:` | `BOOL` | Opt in | Reveal the submitted chart from the lower left. [Set the duration for each axis](chart-interactions.md#directional-reveal) in seconds. |
| `animationDuration` | `NSTimeInterval` | `2` seconds | A value of `0` or less requests an immediate draw for charts that animate. Some charts draw immediately or use their own timings. |

`showAnimation` submits the chart's configuration for rendering. `clear` clears chart-owned rendering. Subclasses can use the following Core Graphics helpers.

| Method | Effect |
| --- | --- |
| `drawLineWithContext:andStarPoint:andEndPoint:andIsDottedLine:andColor:` | Draws a solid or dashed line segment. |
| `drawText:andContext:atPoint:WithColor:andFontSize:` | Draws text at a point with the system font. |
| `drawText:context:atPoint:WithColor:font:` | Draws text in a rectangle with a supplied font. |
| `drawQuartWithColor:andBeginPoint:andContext:` | Draws a 10-point square at the given top-left point with the same fill and stroke color. |
| `drawPointWithRedius:andColor:andPoint:andContext:` | Draws a circular marker at the given point. |
| `getTextWithWhenDrawWithText:` | Measures text width using a 7-point system font in a 100 × 15 point area. |
| `sizeOfStringWithMaxSize:textFont:aimString:` | Measures text within a size constraint. |
| `drawHorizontalTicks:origin:width:labelOffset:position:context:` | Draws horizontal ticks and fits their labels to the available width. The position block maps the original tick index to a view X coordinate. |

[Public header](../JHChartDemo/JHChart/JHChart.h)

## JHCombinedChart

[Combined series example](chart-styles.md#combined-series) · [Public header](../JHChartDemo/JHChart/JHCombinedChart.h)

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `series` | `NSArray<JHCombinedSeries *> *` | `nil` | Bars, lines, points, bubbles and candles in back-to-front order. Use `NSNull` for missing categories. |
| `categoryLabels` | `NSArray<NSString *> *` | `nil` | Category names shared by all series. |
| `hiddenSeriesIndexes` | `NSIndexSet *` | `nil` | Hides marks and rescales visible data without changing the submitted table or original selection indexes. |
| `showsAxes` | `BOOL` | `YES` | Shows the common grid, value ticks and category labels. |
| `seriesLegendView` | `UIScrollView *` | Created on demand | Place the [legend](chart-styles.md#legends-and-palettes) alongside the plot to filter submitted series. |
| `fallingColor` | `UIColor *` | Red fallback | Color of candles whose closing price is lower than their opening price. |

## JHLineChart

Draws one or more lines and optional area fills, including absolute and percentage stacks. Colors indexed by series follow `valueArr` first, followed by any right-axis series.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `xLineDataArr` | `NSArray *` | String labels 0–7 | One label per sample position. For layouts with negative X, pass two arrays in left-to-right order, `@[leftLabels, rightLabels]`. The first right label sits at the origin. |
| `yLineDataArr` | `NSArray *` | Initially string ticks 1–7, then automatic | Numeric ticks, in increasing distance from the baseline. Use one array for a single positive axis, `@[positiveTicks, negativeTicks]` for a signed axis, or `@[leftTicks, rightTicks]` for dual axes. Explicit ticks take precedence across data updates. Set `nil` or `@[]` to restore automatic ticks. |
| `valueArr` | `NSArray *` | `nil` | Array of series arrays aligned to X labels. Each sample is a number or numeric string. `NSNull` and non-finite values leave gaps. |
| `lineType` | `JHLineChartType` | `JHChartLineEveryValueForEveryX` | Legacy setting. Both this value and `JHChartLineValueNotForEveryX` use the same index-based renderer. The legacy initializer is `initWithFrame:andLineChartType:`. |
| `lineChartQuadrantType` | `JHLineChartQuadrantType` | `JHLineChartQuadrantTypeFirstQuardrant` | Selects allowed sides of the axes. `JHLineChartQuadrantTypeFirstAndSecondQuardrant` adds negative X, `JHLineChartQuadrantTypeFirstAndFouthQuardrant` adds negative Y, and `JHLineChartQuadrantTypeAllQuardrant` adds both. |
| `lineWidth` | `CGFloat` | `0.5` | Width of the axes, tick marks and grid lines in points. Nonpositive and non-finite values restore the default. Use `animationPathWidth` for the data line. |
| `animationPathWidth` | `CGFloat` | Uses `2` when nonpositive | Width of the data line, including static drawing. |
| `valueLineColorArr` | Color array | First series red, other series orange | Stroke color per series. Missing entries use orange. |
| `pointColorArr` | Color array | Orange | Marker fill per series. Missing entries use orange. |
| `xAndYNumberColor` | `UIColor *` | Dark gray | Axis labels and top description. Use inherited `xAndYLineColor` for the axis and grid strokes. |
| `positionLineColorArr` | Color array | First series dark gray, other series orange | Leading line color per series. Missing entries use orange. |
| `pointNumberColorArr` | Color array | First series red, other series orange | Value label color per series. Missing entries use orange. |
| `markerRadius`, `markerShape`, `markerHoleRatio` | `CGFloat`, `JHChartMarkerShape`, `CGFloat` | 2.5, circle, 0 | Radius in points and [symbol style](chart-styles.md#scatter-markers). |
| `showsAxes` | `BOOL` | `YES` | Toggles axes, tick labels and grid lines independently of the data marks. |
| `maximumRenderedPoints` | `NSUInteger` | 0 | Optional path budget for ordinary lines. Zero uses screen density. Retains gap boundaries and extrema. |
| `lineDashPatterns` | Nested number arrays | `nil` | Alternating positive dash and gap lengths per series. An empty array draws a solid stroke. |
| `lineGradientColors`, `areaGradientColors` | Nested color arrays | `nil` | Two or more colors per series for a horizontal stroke or vertical fill. Enable `contentFill` for areas. |
| `pointLabelFormatter` | Block | `nil` | Receives series, source index and value. Return an empty string to hide a label. |
| `hasPoint` | `BOOL` | `YES` | Draws markers at the samples. |
| `pathCurve` | `BOOL` | `NO` | Connects samples with curved segments when enabled. |
| `contentFill` | `BOOL` | `NO` | Fills the area under a series or between the base and top of each stacked series. |
| `areaStacking` | `JHLineChartAreaStacking` | `JHLineChartAreaStackingNone` | With `contentFill` enabled, choose `JHLineChartAreaStackingAbsolute` for cumulative totals or `JHLineChartAreaStackingPercent` for percentages. Positive and negative values stack separately from zero. Use a negative-Y quadrant to show negative stacks. Stacks use one Y axis. |
| `contentFillColorArr` | Color array | Light gray fallback | Area fill per series. Use translucent colors to show overlapping areas. |
| `showPointDescription` | `BOOL` | `YES` | Shows sample values near points. |
| `showYLine` | `BOOL` | `YES` | Shows the vertical axis stroke. |
| `showYLevelLine` | `BOOL` | `NO` | Shows horizontal grid lines. |
| `showXLevelLine`, `xGridLineCount`, `xGridLinesDashed` | `BOOL`, `NSUInteger`, `BOOL` | `NO`, 0, `YES` | Vertical grid guides. Zero uses each visible tick. |
| `gridLineColor` | `UIColor *` | Axis color | Color shared by horizontal and vertical guides. |
| `xAxisLabelFormatter`, `yAxisLabelFormatter` | Blocks | `nil` | X receives index and category, number or date. Y receives value and a right-axis flag. |
| `yGridLinesDashed` | `BOOL` | `YES` | Chooses dashed or solid horizontal grid lines. |
| `yGridLineCount` | `NSUInteger` | `0` for automatic | Requests automatic levels, capped at 100. Explicit `yLineDataArr` takes precedence. |
| `minimumYValue` | `CGFloat` | `0` | Baseline for an automatically scaled, non-stacked, positive-only single Y axis. Values below it draw at the baseline. |
| `guides` | `NSArray<JHLineChartGuide *> *` | `nil` | Additional horizontal thresholds and vertical events. [Guide examples](chart-styles.md#thresholds-and-events) |
| `referenceLineValue` | `NSNumber *` | `nil` | Horizontal reference line at an in-range value on the left Y scale. |
| `referenceLineTitle` | `NSString *` | `nil` | Optional label near the end of the reference line. |
| `referenceLineColor` | `UIColor *` | Red | Reference line and label color. |
| `topDescription` | `NSString *` | `nil` | Optional annotation within the top inset. |
| `showValueLeadingLine` | `BOOL` | `YES` | Draws horizontal and vertical dashed guides from a sample to the axes. |
| `valueFontSize` | `CGFloat` | `8` | Sample and reference line label size. |
| `showXDescVertical` | `BOOL` | `NO` | Uses rotated X-axis labels. |
| `xDescMaxWidth` | `CGFloat` | `20` | Text measurement width for rotated X-axis labels. |
| `xDescriptionAngle` | `CGFloat` | `π/30` radians | Rotation of labels when `showXDescVertical` is enabled. |
| `showDoubleYLevelLine` | `BOOL` | `NO` | Enables a right Y axis in the first quadrant when stacking is disabled. |
| `valueBaseRightYLineArray` | `NSArray *` | `nil` | Additional series arrays using the right-axis scale. |
| `drawPathFromXIndex` | `NSInteger` | `0` | First sample index to render on layouts without negative X. Negative indexes are treated as zero. |

[Public header](../JHChartDemo/JHChart/JHLineChart.h)

## JHWaveChart

Draws a smoothed wave from evenly spaced samples. Default insets are `(10, 10, 10, 10)`. The wave and axis share `xAndYLineColor`.

| Parameter | Type | Default | Effect |
| --- | --- | --- | --- |
| `waveChartType` | `JHWaveChartType` | `JHWaveChartUpType` | Constructor argument to `initWithFrame:andType:`. `JHWaveChartUpType` places zero at the bottom. `JHWaveChartUpAndDownType` places zero in the middle and scales by the largest absolute sample. |
| `xLineDataArr` | `NSArray *` | Numbers 0–7 | Labels at the corresponding sample positions. |
| `valueDataArr` | `NSArray *` | `nil` | One sample per position. Use numbers or numeric strings. Missing and non-finite samples break the curve. |

[Public header](../JHChartDemo/JHChart/JHWaveChart.h)

## JHScatterChart

Set `trendlineColor` to opt into a [linear fit and coefficient readout](extended-charts.md#statistics).

Set `bubbleSizeArray` for a bubble chart. Set a positive `markerRadius` for a fixed-size scatter plot with signed coordinates. Omit both to use positive Y values to scale the marker radius.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `valueDataArray` | `NSArray<NSValue *> *` | `nil` | One `CGPoint` boxed with `valueWithCGPoint:` per marker. Bubble coordinates can be positive or negative. Non-finite coordinates are skipped. |
| `showsAxes` | `BOOL` | `YES` | Hides or displays the axes. A trendline can remain visible. |
| `markerRadius`, `markerShape`, `markerHoleRatio` | `CGFloat`, `JHChartMarkerShape`, `CGFloat` | 0, circle, 0 | Positive radius enables fixed-size markers unless bubble weights are present. The optional hole ratio is capped at 0.95. |
| `markerColor` | `UIColor *` | Blue | Default color for points without a level-specific color. |
| `bubbleSizeArray` | `NSArray<NSNumber *> *` | `nil` | Positive finite weights in point order. Circle area is proportional to weight. Missing, nonpositive or invalid weights omit the corresponding point. |
| `levelEnable` | `BOOL` | `NO` | Enables per-point color by Y-value band. |
| `levelValueArray` | Numeric array | `nil` | Increasing upper bounds for the color bands. A value equal to a threshold stays in the lower band. |
| `levelColorArray` | Color array | Blue fallback | One color per band, including a final color for values above the last threshold. |
| `xLineDataArray` | Numeric array | `nil` | Numeric X ticks and scale endpoints. Supply ticks for scatter mode. Bubble mode can derive them from points with valid weights and coordinates. |
| `maxRadius` | `float` | `15` | Radius limit. Bubble mode also caps it to fit the plot. |

[Public header](../JHChartDemo/JHChart/JHScatterChart.h)

## JHPieChart

Tap a slice to highlight it and see its value and share. Tap it again to clear the selection.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `valueArr` | `NSArray *` | `nil` | Finite nonnegative numbers or numeric strings in slice order. At least one value must be positive. |
| `descArr` | String array | `nil` | Slice names. Supply a name for every value to display the legend. |
| `colorArr` | Color array | Built-in palette | Slice colors in input order. Supply one per value to replace the palette. |
| `positionChangeLengthWhenClick` | `CGFloat` | `0` | Outward displacement or radius increase for the selected slice, depending on the click mode. |
| `startAngleDegrees` | `CGFloat` | 0 | Clockwise from three o'clock. Use −90 for twelve o'clock. |
| `sliceSpacingDegrees` | `CGFloat` | 0 | Gap between adjacent slices. A small slice keeps at least half of its sweep. |
| `showsSliceValues` | `BOOL` | `NO` | Show percentages inside slices when the text fits. |
| `sliceValueFormatter` | `JHPieValueFormatter` | `nil` | Receives index, value and share. Empty or nil labels are hidden. |
| `sliceValueColor`, `sliceValueFont` | `UIColor *`, `UIFont *` | Automatic | Override the appearance of internal labels. |
| `showDescripotion` | `BOOL` | `YES` | Shows the legend when descriptions match the data. |
| `animationType` | `JHPieChartAnimationType` | `JHPieChartAnimationNormalType` | Standard animation or `JHPieChartAnimationByOrder` to animate slices in order. |
| `didClickType` | `JHPieChartDidClickType` | `JHPieChartDidClickNormalType` | Moves the selected slice outward. `JHPieChartDidClickTranslateToBig` increases its radius. |

[Public header](../JHChartDemo/JHChart/JHPieChart.h)

## JHRingChart

The ring center follows the available plot area unless `chartOrigin` is set explicitly.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `valueDataArr` | `NSArray *` | `nil` | Numbers or numeric strings in segment order. Negative and non-finite values are treated as zero. At least one value must be positive. |
| `fillColorArray` | Color array | Built-in palette | Segment colors in input order. Missing entries use the built-in palette. |
| `holeRadiusRatio` | `CGFloat` | 0 | An inner-to-outer radius ratio strictly between zero and one supersedes the fixed ring width. |
| `ringWidth` | `CGFloat` | `40` | Thickness of the ring stroke. |
| `segmentTitles` | `NSArray<NSString *> *` | `nil` | Optional names in segment order. Segments without names can still display their percentage. |
| `labelPosition` | `JHRingChartLabelPosition` | `JHRingChartLabelPositionOutside` | Outside labels with leader lines, `JHRingChartLabelPositionBelow` for a legend, or `JHRingChartLabelPositionHidden` to hide segment labels. |
| `segmentSpacingDegrees` | `CGFloat` | `10` | Total gap angle shared by visible segments. Set `0` for a continuous ring. Finite values are clamped to 0–359 degrees. |
| `centerText` | `NSString *` | `nil` | Optional caption in the ring hole. |

[Public header](../JHChartDemo/JHChart/JHRingChart.h)

## JHColumnChart

Supports grouped and stacked bars in either orientation. Each outer entry is a group. Within a group, a scalar is a single bar and a nested array is a stacked bar. Use horizontal orientation to compare signed stacks extending in both directions from zero.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `orientation` | `JHColumnChartOrientation` | `JHColumnChartOrientationVertical` | Vertical bars with horizontal scrolling, or `JHColumnChartOrientationHorizontal` with vertical scrolling. |
| `gridLineCount` | `NSUInteger` | `5` | Requests value-axis guides, capped at 100. Set `0` to omit the guides. |
| `columnBGcolorsArr` | Color or nested color array | Green fallback | Colors by bar position within a group. When every group contains one bar and there is one color entry per group, colors are assigned by group. Use nested color arrays for individual stack segments. |
| `delegate` | `id<JHColumnChartDelegate>`, weak | `nil` | Receives bar taps. |
| `valueArr` | `NSArray<NSArray *> *` | `nil` | Groups of bars. Use numbers or numeric strings for scalar values and segment values. Missing and non-finite entries occupy zero space and preserve the original segment indexes. |
| `xShowInfoText` | `NSArray *` | `nil` | Category labels in group order. In vertical mode, supply one label per group. The default bottom margin accommodates explicit line breaks. |
| `bgVewBackgoundColor` | `UIColor *` | `nil` | Background of the internal scroll view. |
| `typeSpace` | `CGFloat` | `15` when unset or nonpositive | Gap between groups. |
| `showsValueLabels`, `showsLineMarkers` | `BOOL` | `YES` | Control bar totals and optional line symbols independently. |
| `usesSignedVerticalScale` | `BOOL` | `NO` | Place negative values below the zero baseline and split vertical stacks by sign. |
| `barCornerRadius`, `barBorderWidth`, `barBorderColor` | `CGFloat`, `CGFloat`, `UIColor *` | 0, 0, `nil` | Style the perimeter of each bar. |
| `barGradientColors` | Color array | `nil` | Apply a gradient to scalar bars along the value axis. Stacks keep segment colors. |
| `valueLabelFormatter` | Block | `nil` | Format the original total or return an empty string to hide it. |
| `columnWidth` | `CGFloat` | `30` when unset or nonpositive | Bar thickness, measured vertically in horizontal mode. |
| `needXandYLine` | `BOOL` | `YES` | Shows the axis and guide drawing. |
| `colorForXYLine` | `UIColor *` | Black fallback | Axis stroke color. |
| `drawTextColorForX_Y` | `UIColor *` | Black fallback | Axis and category label color. Also used for horizontal bar values and as the fallback for vertical bar values. |
| `dashColor` | `UIColor *` | Dark gray fallback | Dashed guide color. |
| `originSize` | `CGPoint` | `CGPointZero` | Left and bottom margins in vertical mode. A zero component reserves room automatically for its axis labels. Horizontal mode uses these values as a requested left margin and extra bottom space. |
| `drawFromOriginX` | `CGFloat` | `0` | Extra offset from the axis to the first vertical bar group. |
| `isShowYLine` | `BOOL` | `YES` | Shows the vertical axis stroke. |
| `isShowLineChart` | `BOOL` | `NO` | Overlays a line through the groups using the value scale. |
| `lineValueArray` | Numeric array | `nil` | One overlay value per group. |
| `lineChartPathWidth` | `CGFloat` | `2.5` | Sets the overlaid line width in points. Animated and scrolling charts use the same width. |
| `lineChartPathColor` | `UIColor *` | Blue | Overlay line color. |
| `lineChartValuePointColor` | `UIColor *` | Yellow | Overlay marker color. |

Implement `columnChart:columnItem:didClickAtIndexPath:` to receive the tapped `JHColumnItem` and a `JHIndexPath`. Its `section` is the group index, `row` is the bar index within the group, and `index` is the segment index (zero for a scalar bar). The compatibility callback `columnChart:columnItem:didClickAtIndexRow:` returns the group and bar as an `NSIndexPath`.

[Public header](../JHChartDemo/JHChart/JHColumnChart.h) · [Index type](../JHChartDemo/JHChart/JHIndexPath.h) · [Bar item](../JHChartDemo/JHChart/JHColumnItem.h)

## JHTableChart

Set the table width before measuring. Use `heightFromThisDataSource` to get the height for the configured data, including headers and margins.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `tableTitleString` | `NSString *` | `nil` | Overall title. A nonempty string makes the title row available for text or a custom view. |
| `tableChartTitleItemsHeight` | `CGFloat` | `50` | Overall title row height. |
| `tableTitleFont` | `UIFont *` | System, `15` | Overall title font. |
| `tableTitleColor` | `UIColor *` | Dark gray | Overall title text color. |
| `lineColor` | `UIColor *` | Dark gray | Borders and dividers. |
| `dataArr` | `NSArray *` | `nil` | Array of body rows. Each row is an array of cell values. An array in a cell divides it vertically into subrows. Default cells display the value's description. |
| `colWidthArr` | Numeric array | Equal widths | Supply one entry per column. All widths except the last must be greater than two points and leave space for the remaining columns. The last column fills the remaining width. Invalid configurations use equal widths. |
| `minHeightItems` | `CGFloat` | `40` | Minimum body cell height, including each subrow. |
| `automaticallySizesRows` | `BOOL` | `NO` | Wraps text and expands body rows to fit. |
| `bodyTextFont` | `UIFont *` | System, `15` | Body text font. |
| `bodyTextColor` | `UIColor *` | Dark gray | Default body text color. |
| `bodyTextColorArr` | Color array | `nil` | Optional body text color per column. Missing or invalid entries use `bodyTextColor`. |
| `colTitleFont` | `UIFont *` | `bodyTextFont` | Column title font. |
| `colTitleArr` | String array | `nil` | Column headings. A pipe-separated first heading draws the top-left cell with a diagonal and two labels. |
| `colTitleColor` | `UIColor *` | `bodyTextColor` fallback | Default column title color. |
| `colTitleColorArr` | Color array | `nil` | Optional column title color per column. Missing or invalid entries use the default title color. |
| `colTitleHeight` | `CGFloat` | `minHeightItems` when unset or nonpositive | Column heading row height. |
| `rowAndColTitleArr` | `NSArray *` | `nil` | Legacy property. Use the first entry of `colTitleArr` for a split heading. |
| `beginSpace` | `CGFloat` | `15` | Outer margin on all sides. |
| `delegate` | `id<JHTableChartDelegate>`, weak | `nil` | Supplies optional custom views and receives taps. |

| Optional delegate method | Effect |
| --- | --- |
| `tableChart:viewForContentAtRow:column:subRow:contentSize:` | Supplies a body cell view. Return `nil` for default drawing. |
| `tableChart:viewForPropertyAtColumn:contentSize:` | Supplies a column heading view. Return `nil` for default drawing. |
| `tableChart:viewForTableHeaderWithContentSize:` | Supplies a view for the overall title row. Return `nil` for default drawing. |
| `tableChart:didSelectCellAtRow:column:subRow:value:` | Reports the original value and its indexes. A scalar cell uses subrow zero. |
| `tableChart:didSelectColumnTitleAtIndex:` | Reports the column heading index. |
| `tableChartDidSelectTitle:` | Reports a tap on the overall title. |

[Public header](../JHChartDemo/JHChart/JHTableChart.h)

## JHRadarChart

Use one value per dimension in every series. Set `chartOrigin` explicitly to override the centered placement.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `showsAxisValuesOnTap` | `BOOL` | `NO` | Displays all series values for the tapped dimension label. |
| `valueDataArray` | `NSArray<NSArray *> *` | `nil` | One numeric array per series, in dimension order. Missing or non-finite readings and values beyond the last dimension are skipped. |
| `valueDescArray` | `NSArray<NSString *> *` | `nil` | Dimension labels in axis order. Supply three or more dimensions. |
| `layerCount` | `NSInteger` | `3` | Number of concentric grid polygons. |
| `layerFillColor` | `UIColor *` | 50% gray at 30% opacity | Grid polygon fill. |
| `layerBoardColor` | `UIColor *` | 50% gray at 30% opacity | Grid polygon outline. |
| `speraLineColor` | `UIColor *` | White | Radial spoke color. |
| `labelMargin` | `CGFloat` | `50` | Reserve this many points for visible labels, up to half the available radius. Use a smaller margin for short names. |
| `labelStyle` | `JHRadarChartLabelStyle` | `JHRadarChartLabelStyleHorizontal` | Use `JHRadarChartLabelStyleTangent` for upright text around the rim. `JHRadarChartLabelStyleHidden` removes labels and their tap targets. |
| `perfectNumber` | `CGFloat` | `100` | Positive finite full-scale value. Larger values draw at the outer edge. |
| `descTextFont` | `UIFont *` | System, `14` | Dimension label font. |
| `descTextColor` | `UIColor *` | Dark gray | Dimension label color. |
| `valueDrawFillColorArray` | `NSArray<UIColor *> *` | Clear fallback | Fill color per series. |
| `valueBoardColorArray` | `NSArray<UIColor *> *` | Clear fallback | Outline color per series. |

[Public header](../JHChartDemo/JHChart/JHRadarChart.h)

## JHHistogramChart

Bins raw observations by value. Default insets are `(16, 42, 28, 14)`.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `samples` | `NSArray<NSNumber *> *` | `nil` | Raw observations. Only finite numbers contribute. |
| `binEdges` | `NSArray<NSNumber *> *` | `nil` | Explicitly set two or more finite, strictly increasing boundaries. Bins include their lower edge and exclude their upper edge, except that the last bin includes both. Outside samples are ignored. Invalid explicit edges produce an empty chart. |
| `binCount` | `NSUInteger` | `0` for Sturges' rule | Requested number of automatic bins when `binEdges` is omitted. Automatic bins are capped at 4,096. Constant data uses one bin, and edges indistinguishable at floating-point precision are merged. |
| `showsProbabilityDensity` | `BOOL` | `NO` | Uses count divided by bin width and the total included sample count as each bar's height. The default draws counts. |
| `barColor` | `UIColor *` | Blue | Bar fill for all bins. |
| `resolvedBinEdges` | `NSArray<NSNumber *> *`, read-only | `@[]` | Boundaries used by the last render. |
| `binCounts` | `NSArray<NSNumber *> *`, read-only | `@[]` | Raw count for each resolved bin, including when density is shown. |

[Public header](../JHChartDemo/JHChart/JHHistogramChart.h)

## JHHeatmapChart

Use `setCorrelationSeries:labels:` for a [pairwise Pearson matrix](extended-charts.md#statistics).

Draws a value matrix or a calendar with one column per week. Default insets are `(10, 42, 24, 12)`.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `values` | `NSArray<NSArray *> *` | `nil` | Rows of numeric values. `NSNull`, non-finite values and absent cells use the missing color. Assigning this property switches the chart to matrix mode and clears automatically generated calendar labels. |
| `xLabels` | `NSArray<NSString *> *` | `nil` | Column labels. The calendar method populates the week headings. |
| `yLabels` | `NSArray<NSString *> *` | `nil` | Row labels. The calendar method populates weekday labels. |
| `colorDomain` | `NSArray<NSNumber *> *` | Inferred from finite data | Optional `@[minimum, maximum]` with finite, nondecreasing endpoints. Values outside the domain use its nearest endpoint color. |
| `minimumColor` | `UIColor *` | Pale blue | Lower end of the scale. |
| `maximumColor` | `UIColor *` | Dark blue | Upper end of the scale. |
| `missingColor` | `UIColor *` | Light gray | Missing cell fill. |
| `showsColorScale` | `BOOL` | `YES` | Shows the color scale. |

Call `setCalendarValues:fromDate:throughDate:calendar:` with a dictionary of timestamps to numbers, an inclusive start and end date, and an `NSCalendar`. The calendar's time zone and first weekday determine placement. If a date has several finite values, the latest timestamp wins. Call `showAnimation` to render the result. `dateForRow:column:` returns the start of the corresponding calendar day, or `nil` for matrix mode and cells outside the date range.

[Public header](../JHChartDemo/JHChart/JHHeatmapChart.h)

## JHIntervalChart

Shares one data model across range columns, range areas, error bars and box plots. Default insets are `(14, 44, 24, 14)`.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `style` | `JHIntervalChartStyle` | `JHIntervalChartStyleRangeColumn` | Select `JHIntervalChartStyleRangeArea` for a band across categories, `JHIntervalChartStyleErrorBar` for whiskers, or `JHIntervalChartStyleBoxPlot` for quartiles and outliers. |
| `samples` | `NSArray *` | `nil` | One `JHIntervalSample` per category. `NSNull` preserves the category and breaks a range-area band. |
| `xLabels` | `NSArray<NSString *> *` | Numbered categories starting at 1 | Labels in category order. |
| `lineColor` | `UIColor *` | Blue | Outline, estimate, whisker and outlier color. |
| `fillColor` | `UIColor *` | `lineColor` at 68% opacity for range columns, 22% for other styles | Optional bar, band or box fill. |

`JHIntervalSample` exposes read-only `lowerValue`, `upperValue`, `estimate`, `lowerQuartile`, `upperQuartile` and `outliers`. An omitted estimate or quartile is `NAN`.

| Sample factory | Inputs |
| --- | --- |
| `rangeFrom:to:` | Finite lower and upper values with lower ≤ upper. |
| `rangeFrom:to:estimate:` | As above, with a finite estimate inside the interval. For a range area, estimates form a line where successive values are available. |
| `boxFrom:lowerQuartile:median:upperQuartile:to:outliers:` | Finite ordered values from lower whisker through upper whisker, with equality allowed. Only finite outliers outside the whiskers are kept. The median is stored as `estimate`. |
| `boxWithValues:` | Finite numeric observations used to compute quartiles by linear interpolation and whiskers within 1.5× IQR. Missing and non-finite values are skipped. |

Factories return `nil` for invalid bounds or when no usable observations are available.

[Public header](../JHChartDemo/JHChart/JHIntervalChart.h)

## JHFinancialChart

Use the [Heikin-Ashi and Renko transformations](extended-charts.md#derived-candles) to generate synthetic samples for the same chart.

Displays candlesticks or OHLC bars with panning, pinch zoom, volume, and a shared crosshair. Tap to select a candle. Long-press and slide to inspect adjacent candles. Default insets are `(24, 46, 22, 12)`. Use the view and update methods on the main thread.

Live updates, history pagination, moving averages and indicators have been available since 2.1.0. Version 2.2.0 adds price scale controls, date navigation, custom indicator parameters, panel controls and annotations.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `samples` | `NSArray<JHFinancialSample *> *` | `nil` | Samples in ascending open-time order, all from the same trading interval. Set this property and call `showAnimation` to commit the snapshot. The getter returns an immutable snapshot. |
| `style` | `JHFinancialChartStyle` | `JHFinancialChartStyleCandlestick` | Candlesticks or `JHFinancialChartStyleOHLC` bars. |
| `showsAxes` | `BOOL` | `YES` | Toggle axes independently of volume, study panels, price lines and the crosshair. |
| `showsVolume` | `BOOL` | `YES` | Shows the volume panel. |
| `showsLatestPrice` | `BOOL` | `NO` | Shows a close-price guide and badge when the newest candle is visible. |
| `showsCrosshairLabels` | `BOOL` | `NO` | Adds price and time badges and shows change from open to close and the high–low range as percentages of the open. |
| `priceDecimalPlaces` | `NSInteger` | `-1` | Automatic significant-digit formatting at `-1`, or fixed precision from 0 to 18 decimals. |
| `priceScaleMode` | `JHFinancialPriceScaleMode` | `JHFinancialPriceScaleModeLinear` | Linear, logarithmic, or percentage. Logarithmic mode falls back to linear when the price domain contains a nonpositive value. Percentage labels use the first visible valid close as the baseline. A zero baseline uses raw prices. |
| `rightMargin` | `CGFloat` | `0` | Blank space at the right of the plot in points, capped at half the plot width. Changes preserve the visible candle indexes. |
| `gesturesEnabled` | `BOOL` | `YES` | Enables built-in pan, pinch, tap and long-press. Drag vertically over the left price labels to zoom the price axis and double-tap them to restore automatic scaling. Programmatic viewport and selection APIs remain available when disabled. |
| `risingColor` | `UIColor *` | Green | Candle and volume color when close exceeds open. |
| `fallingColor` | `UIColor *` | Red | Candle and volume color when close is below open. |
| `flatColor` | `UIColor *` | Dark gray | Candle and volume color when open and close match. |
| `dateFormatter` | `NSDateFormatter *` | Localized short date | Formats axis dates and the crosshair time badge. Set its time zone and format for intraday data. |
| `priceLines` | `NSArray<JHFinancialPriceLine *> *` | `@[]` | Horizontal annotations drawn at a raw price. Each line shows its numeric price and optional title. |
| `markers` | `NSArray<JHFinancialMarker *> *` | `@[]` | Buy, sell, or event markers keyed by candle opening time and raw price. Marks outside the visible chart are skipped. |
| `delegate` | `id<JHFinancialChartDelegate>`, weak | `nil` | Receives sample selections and supplies older pages. |
| `priceMovingAveragePeriods` | `NSArray<NSNumber *> *` | `@[]` | Simple moving averages of close prices, with positive integer periods in candles. Duplicate and invalid periods are skipped. A line starts once its full window is available. On long histories, price and volume averages appear after a background rebuild. |
| `volumeMovingAveragePeriods` | `NSArray<NSNumber *> *` | `@[]` | Same period rules as price averages, applied to candle volumes in the volume panel. |
| `indicators` | `JHFinancialIndicators` bitmask | `JHFinancialIndicatorNone` | Combine indicator flags with the bitwise OR operator. With long histories, recalculation runs in the background and indicator lines appear when it completes. |
| `macdFastPeriod`, `macdSlowPeriod`, `macdSignalPeriod` | `NSUInteger`, read-only | `12`, `26`, `9` | Requested periods in candles. Set them together with `setMACDFastPeriod:slowPeriod:signalPeriod:`. |
| `rsiPeriod` | `NSUInteger` | `14` | Number of candles in the Wilder smoothing window. A zero assignment is ignored. |
| `emaPeriods` | `NSArray<NSNumber *> *` | `@[@20, @50]` | Up to six distinct positive integer periods. EMA colors and legends follow the input order. An empty array suppresses the EMA overlays. |
| `bollingerPeriod`, `bollingerDeviationMultiplier` | `NSUInteger`, `double`, read-only | `20`, `2` | Requested window and standard deviation multiplier. Set them together with `setBollingerPeriod:deviationMultiplier:`. |
| `vwapTimeZone` | `NSTimeZone *` | UTC | Sets the calendar-day boundary for VWAP. The VWAP starts from the first loaded candle of each day. |
| `hasMoreHistory` | `BOOL` | `YES` | Allows history requests at the oldest loaded candle. Set `NO` when the source is exhausted. |
| `visibleRange` | `NSRange` | Follows the latest 60 candles | On write, `location = NSNotFound` follows the latest data, and `length = 0` displays all data. The getter returns the resolved, clamped visible range. Gestures update that range too. |
| `selectedSampleIndex` | `NSUInteger`, read-only | `NSNotFound` | Index of the selected candle in the complete loaded array. `NSNotFound` indicates no selection. |

Use `initWithDate:open:high:low:close:volume:` to create a `JHFinancialSample`. Its read-only fields are `date`, `open`, `high`, `low`, `close` and `volume`. The date is the candle's opening time. The initializer returns `nil` for a missing or non-finite opening timestamp, non-finite prices or volume, high below low, open or close outside the low/high range, or negative volume.

| Indicator flag | Placement | Calculation |
| --- | --- | --- |
| `JHFinancialIndicatorEMA` | Price overlay | One EMA on close per configured period, seeded by the corresponding SMA. Defaults to 20 and 50. |
| `JHFinancialIndicatorBollingerBands` | Price overlay | Moving mean and configurable population standard deviation bands. Defaults to a 20-candle window and ±2 standard deviations. |
| `JHFinancialIndicatorVWAP` | Price overlay | Per-day average of `(high + low + close) / 3` weighted by candle volume. |
| `JHFinancialIndicatorSupertrend` | Price overlay | Wilder ATR(10) with multiplier 3. |
| `JHFinancialIndicatorMACD` | Indicator panel | Fast EMA minus slow EMA, its signal EMA, and their difference as a histogram. Defaults to 12, 26 and 9. |
| `JHFinancialIndicatorRSI` | Indicator panel | Wilder RSI on a 0–100 scale, with a default period of 14. |
| `JHFinancialIndicatorKDJ` | Indicator panel | Nine-candle high/low window and three-period smoothing, with K and D seeded at 50. |
| `JHFinancialIndicatorATR` | Indicator panel | 14-period Wilder average true range. |
| `JHFinancialIndicatorOBV` | Indicator panel | Starts at zero in the loaded history and adds or subtracts volume according to the change in close. |
| `JHFinancialIndicatorDMI` | Indicator panel | 14-period Wilder +DI, −DI and ADX. |

| Method | Effect |
| --- | --- |
| `resetWithSamples:` | Commits a new symbol or period, follows its latest 60 candles, clears selection, enables history and invalidates outstanding history callbacks. Since 2.2.0, this also restores automatic price scaling. |
| `upsertSample:` | Replaces the last candle when its open time matches, or appends a newer candle. Returns `NO` for an earlier time or while a replacement snapshot is awaiting commit. An already committed empty chart can receive its first candle. |
| `prependSamples:` | Inserts a strictly ascending page of older candles and returns the count inserted. An overlapping tail is skipped. The visible candles, selection and configured window size are preserved. For long histories, moving averages and indicators refresh after the background rebuild. |
| `scrollToLatest` | Returns to the latest candles and resumes following updates at the current zoom level. |
| `scrollToDate:` | Selects the first loaded candle at or after the date, or the last loaded candle for a later date. Keeps the current number of visible candles and positions the selection near the center when possible. Returns `NO` for an invalid date or empty chart. |
| `showDateRangeFrom:through:` | Shows the loaded candles within an inclusive range of opening times. Returns `NO` for an empty or invalid range. |
| `setPriceRangeFrom:to:` | Fixes the main price axis to finite, increasing raw price bounds. Volume and study panels retain their own scales. |
| `resetPriceRange` | Restores automatic price scaling and keeps the chosen price scale mode and visible candles. |
| `setMACDFastPeriod:slowPeriod:signalPeriod:` | Sets three positive periods. The fast period must be smaller than the slow period. Returns `NO` for invalid settings. |
| `setBollingerPeriod:deviationMultiplier:` | Sets a period of 2–512 and a finite positive multiplier. Returns `NO` for invalid settings. |
| `setPanelHeight:forIndicator:` | Sets a preferred panel height in points for one of MACD, RSI, KDJ, ATR, OBV or DMI. Zero collapses the panel while its indicator keeps updating. The layout constrains the actual height. |
| `resetIndicatorPanelHeights` | Restores default study panel heights and expands collapsed panels. |
| `selectSampleAtIndex:` | Selects the original candle at a visible index. Pass `NSNotFound` or an index outside the viewport to clear the selection. |

Implement `financialChart:didSelectSample:index:` for selection changes and `financialChart:loadHistoryBeforeDate:completion:` for pagination. The history callback requests an ascending page older than the supplied date. Call its `JHFinancialHistoryCompletion` block as `completion(page, hasMore)` from any thread. Pass `nil` on failure to allow a later retry, or an empty array when history is exhausted. The chart keeps at most one request in flight.

Use `JHFinancialPriceLine` with a finite price, an optional title and a color. Use `JHFinancialMarker` with the matching candle's opening date, a finite price, a style, an optional title and a color. Markers and lines follow the current price projection. A marker with a timestamp absent from the visible candle data stays hidden. Dense layouts keep the first drawable marker of each style in each group and hide marker text.

[Public header](../JHChartDemo/JHChart/JHFinancialChart.h)

## JHWaterfallChart

Draws a running total across successive changes. Default insets are `(14, 44, 24, 14)`.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `values` | `NSArray *` | `nil` | Signed numeric changes in order. `NSNull`, invalid values and steps that overflow preserve their slot and are skipped in the total. |
| `xLabels` | `NSArray<NSString *> *` | Numbered steps starting at 1 | Labels in step order. |
| `totalIndexes` | `NSIndexSet *` | `nil` | Positions that show the current total from zero. The chart skips their input values and applies subsequent changes to that total. |
| `increaseColor` | `UIColor *` | Green | Fill for upward changes. |
| `decreaseColor` | `UIColor *` | Red | Fill for downward changes. |
| `totalColor` | `UIColor *` | Blue | Fill for totals. |
| `showsConnectors` | `BOOL` | `YES` | Shows horizontal connectors between steps. |
| `runningTotals` | `NSArray<NSNumber *> *`, read-only | `@[]` | Running total at each input position after `showAnimation`. |

[Public header](../JHChartDemo/JHChart/JHWaterfallChart.h)

## JHFunnelChart

Draws stages in the order supplied. Default insets are `(10, 10, 10, 10)` and label size is 11.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `values` | `NSArray<NSNumber *> *` | `nil` | One nonnegative finite value per stage. Zero, negative and invalid values retain their stage position. |
| `stageLabels` | `NSArray<NSString *> *` | Stage numbers starting at 1 | Optional names in stage order. |
| `stageColors` | `NSArray<UIColor *> *` | Built-in palette | Fill colors in stage order. Missing entries use the built-in palette. |
| `showsLabels` | `BOOL` | `YES` | Shows stage names and values alongside the funnel. |
| `showsConversion` | `BOOL` | `YES` | Adds each valid stage's percentage of the first stage when the first value is positive. |

[Public header](../JHChartDemo/JHChart/JHFunnelChart.h)

## JHGaugeChart

Draws a needle and readout against a numeric range. Default insets are `(10, 10, 10, 10)`.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `minimumValue` | `double` | `0` | Lower scale endpoint. Both endpoints must be finite and the lower one must be strictly smaller. An invalid range clears the gauge. |
| `maximumValue` | `double` | `100` | Upper scale endpoint. |
| `value` | `double` | `0` | Needle position and readout. Finite out-of-range values are clamped. Non-finite values hide the needle and readout. |
| `unit` | `NSString *` | `nil` | Optional suffix for the readout. |
| `bands` | `NSArray<JHGaugeBand *> *` | `nil` | Colored bands in increasing upper-bound order. Each band starts at the prior endpoint or the gauge minimum. |
| `trackColor` | `UIColor *` | Light gray | Arc color where no band covers the track. |
| `needleColor` | `UIColor *` | Dark gray | Needle and readout color. |
| `tickCount` | `NSUInteger` | `5` | Requested number of intervals between ticks. Set `0` to hide ticks. Smaller frames can use fewer intervals. |
| `displayedValue` | `double`, read-only | `NAN` | Value after clamping in the most recent `showAnimation` call, or `NAN` when there is no valid reading. |

Create a `JHGaugeBand` with `initWithUpperBound:color:`. It exposes read-only `upperBound` and `color`. The upper bound must be finite and the color is required.

[Public header](../JHChartDemo/JHChart/JHGaugeChart.h)

## JHGanttChart

Draws one task or milestone per row. Default insets are `(16, 10, 24, 14)`, and task labels default to 10 points through `yDescTextFontSize`.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `tasks` | `NSArray<JHGanttTask *> *` | `nil` | Tasks in display order. The timeline spans their dates. |
| `predecessorsByTaskIndex` | `NSDictionary<NSNumber *, NSIndexSet *> *` | `nil` | Maps each successor's row index to its predecessor indexes. Arrows run from predecessor end to successor start. |
| `dateFormatter` | `NSDateFormatter *` | Localized short time for spans under 24 hours, short date otherwise | Custom formatter for the time axis. |
| `taskColor` | `UIColor *` | Pale blue | Task bar background. |
| `progressColor` | `UIColor *` | Blue | Filled progress and milestone marker color. |
| `dependencyColor` | `UIColor *` | Dark gray | Dependency arrow color. |
| `delegate` | `id<JHGanttChartDelegate>`, weak | `nil` | Receives task and milestone taps. |

Create a `JHGanttTask` using `initWithTitle:startDate:endDate:progress:`. Its read-only fields are `title`, `startDate`, `endDate` and `progress`. Dates must be finite with start ≤ end. Matching dates represent a milestone. Progress ranges from 0 to 1.

Use `taskIndexAtPoint:` to get the original row index at a point in view coordinates, or `NSNotFound` for blank space. The optional `ganttChart:didSelectTask:index:` method receives the task and index.

[Public header](../JHChartDemo/JHChart/JHGanttChart.h)

## JHHierarchyChart

Displays a weighted tree as a treemap or concentric sunburst. Default insets are `(6, 6, 6, 6)` and label size is 10.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `root` | `JHHierarchyNode *` | `nil` | Root of the hierarchy. |
| `style` | `JHHierarchyChartStyle` | `JHHierarchyChartStyleTreemap` | Squarified rectangles, or `JHHierarchyChartStyleSunburst` for concentric sectors. |
| `showsLabels` | `BOOL` | `YES` | Shows node titles where space permits. |
| `groupColors` | `NSArray<UIColor *> *` | Four-color palette | Colors cycle across groups. An empty palette uses one blue. |
| `maximumDepth` | `NSUInteger` | `0` for automatic | Limits the number of descendant levels displayed. The root's children are level 1. |
| `delegate` | `id<JHHierarchyChartDelegate>`, weak | `nil` | Receives node taps. |

Create a `JHHierarchyNode` with `initWithTitle:weight:` for a leaf, or `initWithTitle:children:` for a branch. The read-only fields are `title`, `weight` and `children`. A leaf weight must be finite and nonnegative. Zero-weight nodes occupy no space. A branch weight is the sum of its children, and initialization fails if the sum overflows.

`nodeAtPoint:` returns the deepest hit node at a point in view coordinates, the root at the sunburst center, or `nil` for blank space. Use `hierarchyChart:didSelectNode:` to receive taps.

[Public header](../JHChartDemo/JHChart/JHHierarchyChart.h)

## JHSankeyChart

Draws directed flows between indexed nodes. Default insets are `(10, 60, 10, 60)` and label size is 10.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `nodeTitles` | `NSArray<NSString *> *` | `nil` | Defines the nodes and their original indexes. Unconnected nodes occupy no space. |
| `links` | `NSArray<JHSankeyLink *> *` | `nil` | Directed links between node indexes. The graph must be acyclic. |
| `nodeColors` | `NSArray<UIColor *> *` | Four-color palette | Colors cycle in node index order. An empty palette uses one blue. |
| `delegate` | `id<JHSankeyChartDelegate>`, weak | `nil` | Receives node and link taps. |
| `layoutError` | `JHSankeyLayoutError`, read-only | `JHSankeyLayoutErrorNone` | Layout status after `showAnimation`. Invalid links or cycles clear the chart and return `JHSankeyLayoutErrorInvalidLink` or `JHSankeyLayoutErrorCycle`. |

Construct a `JHSankeyLink` with `initWithSourceIndex:targetIndex:value:`. The read-only `sourceIndex` and `targetIndex` must refer to different nodes, and `value` must be positive and finite. The initializer validates the value and self-links. Layout validates that the indexes fall inside `nodeTitles`.

`nodeIndexAtPoint:` and `linkIndexAtPoint:` look up original indexes in view coordinates and return `NSNotFound` for a miss. Optional delegate methods are `sankeyChart:didSelectNodeAtIndex:` and `sankeyChart:didSelectLink:index:`.

[Public header](../JHChartDemo/JHChart/JHSankeyChart.h)

## JHMapChart

Draws local GeoJSON regions as a choropleth map. Default insets are `(8, 10, 8, 10)`.

| Property | Type | Default | Effect |
| --- | --- | --- | --- |
| `regions` | `NSArray<JHMapRegion *> *` | `nil` | Polygon or multipolygon regions parsed from GeoJSON. |
| `valuesByRegion` | `NSDictionary<NSString *, NSNumber *> *` | `nil` | Numeric values keyed by region identifier. Missing and non-finite values use `missingColor`. |
| `projection` | `JHMapChartProjection` | `JHMapChartProjectionMercator` | Mercator clamps latitude to about ±85.05°. Choose `JHMapChartProjectionEquirectangular` for a linear longitude/latitude projection. |
| `colorDomain` | `NSArray<NSNumber *> *` | Inferred from finite region values | Optional `@[minimum, maximum]` with finite, nondecreasing endpoints. Values outside the domain use its nearest endpoint color. |
| `minimumColor` | `UIColor *` | Pale blue | Lower end of the color scale. |
| `maximumColor` | `UIColor *` | Dark blue | Upper end of the color scale. |
| `missingColor` | `UIColor *` | Light gray | Fill for regions without a finite value. |
| `borderColor` | `UIColor *` | White | Boundary color. |
| `showsLabels` | `BOOL` | `YES` | Shows region titles where space permits. |
| `showsLegend` | `BOOL` | `YES` | Shows the numeric color scale when a domain is available. |
| `delegate` | `id<JHMapChartDelegate>`, weak | `nil` | Receives tapped regions. |

Call `regionsFromGeoJSONData:identifierProperty:error:` on `JHMapRegion` to parse a WGS84 `FeatureCollection` containing `Polygon` and `MultiPolygon` features. Pass `nil` to read each `feature.id`, or a property name to use that property. IDs must be unique and are exposed as strings in `identifier`. `title` uses `properties.name` when it is a string, or the identifier otherwise. Use closed rings and split polygons that cross the antimeridian. Parse errors use `JHMapChartErrorDomain` with `JHMapChartErrorInvalidGeoJSON`, `JHMapChartErrorInvalidIdentifier` or `JHMapChartErrorInvalidGeometry`.

`regionAtPoint:` accepts view coordinates and returns `nil` for background and polygon holes. Implement `mapChart:didSelectRegion:` for taps.

[Public header](../JHChartDemo/JHChart/JHMapChart.h)

## Interactive chart extensions

| Chart | API | Behavior |
| --- | --- | --- |
| Line | `xValues`, `xDateFormatter` | A finite, nondecreasing numeric or date array defines the sample count. Equal values share a coordinate. Matching `xLineDataArr` entries override generated labels. Invalid input restores the legacy category axis. |
| Line | `stepMode` | Before, after or center interpolation takes precedence over curved paths. The default draws the configured straight or curved path. |
| Line | `enablesViewportInteraction`, `setViewportFromFraction:toFraction:`, `selectionHandler` | Opt-in navigation for the first and first/fourth quadrant layouts. The initial viewport is the full X domain. The selection callback reports original series, index and value. |
| Column | `pinsValueAxis`, `enablesCategoryZoom`, `setCategoryScale:anchoredAtPoint:` | Fixed value axis for vertical columns and opt-in category zoom. The initial scale is 1 and the supported range is 0.25–4. |
| Column | `lineGroupAtPoint:` and `columnChart:didSelectLineValue:atGroup:` | Hit tests and selects overlay markers using original group indexes. |
| Table | `cellSpans`, `cellSpanAtRow:column:` | Uses body rows and columns with zero-based indexes. A span owns all covered clicks and uses the upper-left scalar cell for content. Invalid and later overlapping spans are ignored. |
| Base | `chartAccessibilitySummary`, `chartAccessibilityXTitle`, `chartAccessibilityYTitle`, `chartAccessibilitySeriesNames` | Set names before submitting data. Line and column charts lazily provide an audio-graph descriptor on iOS 15 or later. VoiceOver also offers adjustable exploration of original values. Set `accessibilityChartDescriptor` to supply a custom descriptor. |

## Bullet, violin, volume profile and network charts

| Chart | Primary configuration | Result and interaction |
| --- | --- | --- |
| `JHBulletChart` | `items`, `bandColors`, `valueColor`, `targetColor` | Each item has a title, actual value, target and ascending band endpoints. Nonfinite values are skipped. `itemIndexAtPoint:` returns the row. |
| `JHViolinChart` | `sampleGroups`, `groupTitles`, `groupColors`, `bandwidth` | Calculates KDE over 128 density positions per group. A zero bandwidth selects automatic smoothing. `quartiles` contains Q1, median and Q3 from sorted source values. |
| `JHVolumeProfileChart` | `samples`, price bounds, `binCount`, `valueAreaFraction` | Equal-width bins include their lower bound and the final bin includes the upper bound. Defaults to 24 bins and a 70% value area. Ties select the lower price bin. Records with nonfinite prices, nonpositive volumes or out-of-range prices are ignored. |
| `JHNetworkChart` | `nodeTitles`, `links`, `networkLayout`, `nodePositions`, `directed` | Draws cyclic or acyclic connections, self-links and isolated nodes. Invalid indexes are skipped. Provide one unit-square point per node to override automatic layout. Supports pan, pinch, `resetViewport`, and node selection. |

[Runnable examples](chart-examples.md#interactive-time-series-and-step-lines)


## Linked selection and streaming

| API | Behavior |
| --- | --- |
| `seriesNames`, `seriesLegendView` | Controls the series labels and exposes a separate scrollable row of accessible buttons. Give the legend a height of 44 points. |
| `hiddenSeriesIndexes` | Hides series by original index. Automatic axes and stacks use the visible series. |
| `showsAllSeriesInSelection`, `domainSelectionHandler` | Shows the visible readings together at a selected sample. The callback reports the original X and a dictionary keyed by series index. |
| `enablesRangeSelection`, `rangeSelectionHandler` | Uses single-finger drag to select an inclusive range while viewport interaction is on. |
| `selectXValue:`, `selectXRangeFrom:to:`, `clearXRangeSelection` | Applies selections by numeric or date coordinates without sending callbacks. Point selection uses the nearest visible sample. A range must overlap the visible window, including its endpoints. An invalid or disjoint range clears the highlight and returns `NO`. |
| `appendXValues:seriesValues:`, `replaceLatestSampleValues:` | Updates continuous-X series on the main thread. Uses the single-axis layout with nonnegative X direction, including signed Y. Values can include `NSNull`. |
| `streamCapacity`, `followsLatestSamples` | Optional retained-sample limit and follow mode for an already right-aligned chart. A zero capacity retains the entire series. |

## Pareto, depth, dumbbell, and tree charts

| Chart | Data and interaction |
| --- | --- |
| `JHParetoChart` | Uses aligned category titles and values. Sorts descending with stable ties, uses a separate percentage axis, and returns original category indexes. |
| `JHOrderBookDepthChart` | Aggregates finite positive price and quantity pairs by side, exposing the best bid, best ask, and the cumulative book after submission. |
| `JHDumbbellChart` | Uses a pair of finite values per row, shared value scale, separate colors for the two measurements, and a row callback. |
| `JHTreeChart` | Displays a parent–child tree with scrollable, accessible rows. `initialExpandedDepth` sets the first display and `setNode:expanded:` updates a specific branch. |
