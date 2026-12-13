# Version history

[README](README.md) · [GitHub Releases](https://github.com/China131/JHChart/releases)

## 2.6.0 (2026-12-13)

- Added [combined charts](docs/chart-styles.md#combined-series) with bars, lines, scatter, bubbles and candlesticks on one scale. The interactive legend filters series while preserving the original data for export.
- Added [SwiftUI chart views](docs/chart-styles.md#swiftui), progress rings with individual targets, signed stacks, gradients, marker shapes, reference lines and formatted values. The demo includes six new styling and composition examples.
- Improved rendering for dense lines, columns, scatter plots, bubbles and financial data. Added a [performance report](benchmarks/peers/results/REPORT.md) and [reproducible benchmarks](benchmarks/peers/README.md) for native rendering, live updates, exports and SwiftUI.
- Added [custom overlays](docs/chart-overlays.md) across all 41 chart classes. Attach UIKit views to nine fixed positions or to data, including candle time and price. Use the optional JHChartSwiftUI product for SwiftUI content.
- Added reusable labels for visible marks, custom tooltips, touch handling, collision avoidance and export controls. Search the demo app for `overlay` to try three new examples.
- Fixed taps reaching bars behind a pinned axis and controls behind the loading screen. Custom tooltips now follow linked line selections and stay on the selected candle when older history loads.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v2.6.0) · [Compare 2.5.0 to 2.6.0](https://github.com/China131/JHChart/compare/v2.5.0...v2.6.0)

## 2.5.0 (2026-12-12)

- Added a shared [event handler](docs/chart-events.md) for all 40 chart classes. Observe taps, double taps, long presses, drags, swipes, pinches and rotations alongside existing delegates and selection blocks.
- Separated data submission from drawing callbacks. Track layout, selection, viewport changes and chart-specific actions such as range selection, tree expansion and K-line history loading.
- Added per-chart debug logging with an optional custom logger. The UIKit and SwiftUI examples include logging controls.
- Added pie slice and radar axis selection callbacks. Dragging across a pie chart no longer selects a slice, and releasing a long press no longer emits an extra tap.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v2.5.0) · [Compare 2.4.0 to 2.5.0](https://github.com/China131/JHChart/compare/v2.4.0...v2.5.0)

## 2.4.0 (2026-12-12)

- Added 23 [examples and chart modes](docs/extended-charts.md), including percentage and variable-width columns, sparklines, parallel coordinates, ternary plots and chord diagrams.
- Added linear regression for scatter plots, pairwise correlation heatmaps and [Heikin-Ashi and Renko transformations](docs/extended-charts.md#derived-candles).
- Added custom readouts, loading and empty states, and [PNG, JPEG, PDF and CSV export](docs/extended-charts.md#export-and-presentation).
- Added search and sharing to the Demo App. The [gallery](README.md#detailed-usage) now includes 76 previews.
- Fixed pie slice seams, compact layouts, streaming boundaries, data refresh and VoiceOver navigation. Improved rendering for dense datasets.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v2.4.0) · [Compare 2.3.0 to 2.4.0](https://github.com/China131/JHChart/compare/v2.3.0...v2.4.0)

## 2.3.0 (2026-12-10)

- **Time series.** Added step rendering, date and numeric axes, bounded streaming updates, linked point and range selection, and a legend that toggles individual series. [Time-series examples](docs/chart-examples.md#linked-and-streaming-line-charts)
- **New chart types.** Added bullet, violin, volume profile, network, dumbbell, Pareto, order-book depth, and collapsible tree charts. [Chart gallery](README.md#detailed-usage)
- **Interaction and presentation.** Added tap and long-press readouts, a reusable pan and pinch viewport, and entrance animations that respect Reduce Motion. Column charts support category zoom, a pinned value axis, and selection on the overlay line. Tables support merged cells. [Interaction guide](docs/chart-interactions.md)
- **Correctness.** Viewport offsets survive pending layout, readouts fit within the visible viewport, and ring hit testing follows the displayed geometry. Positive-only waves retain the original sample in the readout, and immediate gauge updates cancel the previous needle animation.
- **Maintainability.** Split column and table rendering into focused methods and organized the shared chart drawing and readout code.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v2.3.0) · [Compare 2.2.0 to 2.3.0](https://github.com/China131/JHChart/compare/v2.2.0...v2.3.0)

## 2.2.0 (2026-12-08)

- **K-line charts.** Navigate to a date or date range, switch between linear and logarithmic price scales, and adjust the visible price range. Configure indicator periods and panel heights, and add price lines and buy, sell or event markers. [K-line examples](docs/chart-examples.md#k-line-examples)
- **Rendering.** Dense line and wave charts retain peaks, troughs and gaps when sampling paths. Financial charts rebuild indicators in the background, tables reuse measured heights, and gauges redraw the needle separately when the value changes. [Rendering benchmarks](benchmarks/README.md)
- **Correctness.** Price and volume moving averages include live candle revisions and appends received during a queued history load. Clearing a table’s body font restores the default, and partial gauge redraws refresh the displayed unit.
- **Display and accessibility.** Dense heatmaps preserve color order when cells share a pixel. Dense rings redraw at the current display scale, and VoiceOver focus follows radar axis labels as the chart scrolls.
- **Demo app.** Try price-axis controls, date navigation, indicator settings and annotations in the K-line example. The README includes updated simulator previews.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v2.2.0) · [Compare 2.1.0 to 2.2.0](https://github.com/China131/JHChart/compare/v2.1.0...v2.2.0)

## 2.1.0 (2026-12-08)

### K-line charts

- Replace the current candle with `upsertSample:` or append a newer candle. A view that follows the latest price advances as data arrives, while a fixed historical view stays in place.
- Request an earlier page when the user drags to the start of the series. Prepending history preserves the visible candles and the selected time. Use `resetWithSamples:` when switching symbols or intervals.
- Configure independent price and volume moving averages. Add a latest-price line and crosshair labels for price, time, percentage change and the high–low range.
- Enable any of ten indicator groups. EMA, Bollinger Bands, VWAP and Supertrend overlay the price chart. MACD, RSI, KDJ, ATR, OBV and DMI have separate panels. The demo includes intraday, trend and volume examples. [K-line examples](docs/chart-examples.md#k-line-examples) · [Financial chart parameters](docs/chart-parameters.md#jhfinancialchart)

### Bug fixes

- **Column and radar charts.** Handle missing and non-finite readings. Keep stacked bars within finite coordinates at extreme magnitudes, preserve segment indexes, and ignore radar readings beyond the declared dimensions.
- **Pie and ring charts.** Preserve segment proportions when a finite set of values sums beyond the floating-point range. Pie tooltips use the values, labels and colors from the rendered chart.
- **Layout and interaction.** Keep line and scatter plots aligned when the view's bounds origin changes. Table cell taps follow the rendered positions. Clearing a scatter chart also removes its axis labels.
- **Heatmaps and maps.** Label lunar leap months correctly and clamp values outside a single-value color domain to the matching endpoint color.
- **Financial charts.** Reject non-finite opening timestamps. Keep indicator values and selections consistent after live revisions, history loads and interval changes.

### Performance and documentation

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

## 2.0.0 (2026-12-08)

- **Data and statistics.** Added bubble charts, stacked and 100% stacked area charts, histograms, matrix and calendar heatmaps, range area and range column charts, error bars and box plots.
- **Finance and planning.** Added candlestick and OHLC charts with volume, drag-to-pan, pinch-to-zoom and a crosshair. Added waterfall and Gantt charts.
- **Business and geography.** Added funnels, gauges, treemaps, sunbursts, Sankey diagrams and offline choropleth maps from GeoJSON.
- **Rendering.** Batched dense line and scatter drawing, reused wave paths, and limited the column and table content created around the visible area.
- **Correctness.** Fixed column redraws after Auto Layout, stale table rows and tap indexes after in-place edits, calendar heatmap placement across skipped local dates and Y-axis tick overflow in stacked area charts.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v2.0.0) · [Chart examples](docs/chart-examples.md#new-chart-types-in-200) · [Rendering benchmarks](benchmarks/README.md) · [Compare 1.3.0 to 2.0.0](https://github.com/China131/JHChart/compare/v1.3.0...v2.0.0)

## 1.3.0 (2026-12-07)

- Added horizontal grouped and stacked bars with signed values, configurable grid lines and selection callbacks that report group, bar and segment indexes.
- Added configurable line grid counts and styles, a configurable minimum for an automatically scaled Y axis, a labeled reference line and a top caption.
- Added automatic table row heights for wrapped text and selection callbacks for the table title, column headers and body cells.
- Added ring segment names, legend placement, segment spacing and center text. Radar dimension labels can show the selected axis values.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v1.3.0) · [Community-requested options](docs/chart-examples.md#community-requested-options-in-130)

## 1.2.5 (2026-12-07)

- Added Swift Package Manager support and exported the chart API as the `JHChart` module. SwiftPM targets iOS 12+ and Mac Catalyst 14+ and requires Swift tools 5.5 or later.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v1.2.5)

## 1.2.4 (2026-12-07)

- Fixed single-point line geometry, dual Y-axis refreshes, straight-line fills, repeated tick labels, and point labels when animations are disabled.
- Fixed pie percentages and selection, ring labels that overlap, and stale layers when refreshing pie, ring and radar charts.
- Fixed empty column data, stacked bar placement, click indexes, tick fonts, table redraws and restored column widths.
- Aligned scatter points with numeric X-axis ticks, added scatter colors by Y-value range, and added wave rendering for positive and signed values.

[GitHub release](https://github.com/China131/JHChart/releases/tag/v1.2.4)

## 1.2.3 (2019-04-02)

- Last version listed in the public CocoaPods index. The GitHub history since 1.2.2 includes a pie chart fix. [CocoaPods record](https://trunk.cocoapods.org/api/v1/pods/JHChart) · [Pie chart fix](https://github.com/China131/JHChart/commit/e53eee65cabe5ca7ffaa1800d9180182a690a41d)

## 1.2.2 (2017-08-08)

- Added a second Y axis and controls for the start index and animation duration of a line chart.
- Added mixed column-and-line charts, pie animation and selection styles, and a table chart fix.

[Git tag comparison](https://github.com/China131/JHChart/compare/v1.2.0...1.2.2)

## 1.2.1 (2017-08-08)

- Published to CocoaPods shortly before 1.2.2. GitHub records the merge of the two versions. [Merge commit](https://github.com/China131/JHChart/commit/94134339c652eb2267c02db8fe06d46e2f425010)

## 1.2.0 (2017-06-06)

- Added vertical line-chart X-axis labels to fit dense ticks, tap callbacks for columns, and custom table cell content, backgrounds and text attributes.

[Git tag](https://github.com/China131/JHChart/tree/v1.2.0)

## Earlier release records

The CocoaPods index records publication dates for the versions below. The descriptions link to related repository history where available.

| Version | Published | Record |
| --- | --- | --- |
| 1.1.0 | 2016-12-22 | The repository added scatter charts around this release. [Commit](https://github.com/China131/JHChart/commit/867b6759be805669ed4579629ae2453b4040a6d7) |
| 1.0.3 | 2016-12-13 | The repository fixed line rendering for large Y-axis values around this release. [Commit](https://github.com/China131/JHChart/commit/3c7178277f3aa802abbda5c7ec88a25c19b5f9b8) |
| 0.1.1 | 2016-10-25 | Early CocoaPods release. |
| 0.1.0 | 2016-08-26 | First version listed in the public CocoaPods index. |

The repository also contains the [0.01 Git tag](https://github.com/China131/JHChart/tree/0.01) from 2016-07-25. [CocoaPods version index](https://trunk.cocoapods.org/api/v1/pods/JHChart)

## Project origins

Well, I admit that there are a lot of other graphics libraries on the GitHub. But, because of my project needs, most of the library can not fully meet my needs. So I took out a little free time, I wrote a chart library. Initial plan to write only a few lines (my project needs), did not expect the release to GitHub after a number of friends told me that they need more styles.I don't want to tell them I just intend to do it here, so it's a bit of a development to the present 0.1.1 version, basically meet the needs of users before. Of course, the follow-up will continue to update, add more features.

[项目中文介绍](https://www.jianshu.com/p/299066102982)
