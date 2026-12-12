# JHChart

**Native iOS charts for UIKit and Mac Catalyst**

JHChart is a UIKit data visualization library for Swift and Objective-C. It includes real-time candlestick (K-line) and OHLC stock charts with technical indicators, plus interactive time series, step lines, bar charts, violin plots, volume profiles, network graphs, and heatmaps.

[![Latest release](https://img.shields.io/github/v/release/China131/JHChart?label=release)](https://github.com/China131/JHChart/releases/latest)
[![Swift Package Manager](https://img.shields.io/badge/SwiftPM-supported-F05138)](#swift-package-manager)
[![MIT license](https://img.shields.io/github/license/China131/JHChart)](LICENSE)

[Chart gallery](#detailed-usage) · **[Custom overlays](#custom-overlays)** · [Installation](#installation) · [Quick start](#quick-start) · [Demo app](#run-the-demo-app) · [Interactions and animations](docs/chart-interactions.md) · [Chart events](docs/chart-events.md) · [API reference](docs/chart-parameters.md)

## Detailed usage

[Common charts](#common-charts) · [Financial charts](#k-line-examples) · [Line and area](#line-and-area-charts) · [Statistics and heatmaps](#statistics-and-heatmaps) · [Dashboards](#dashboard-charts) · [Flows, schedules and maps](#flows-schedules-and-maps) · [Waveforms](#waveforms)

Each card comes from the runnable Demo App. Select a chart for sample data and code. See [extended charts](docs/extended-charts.md) for the 23 examples added in 2.4.0 and [export options](docs/extended-charts.md#export-and-presentation) for PNG, JPEG, PDF and CSV.

### Custom overlays

**Add your own views to any of the 40 chart types.** Pin a button to the viewport, place a summary in a ring, or attach a badge to a data point. JHChart keeps it aligned during scrolling, zooming and layout changes.

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-overlays.md#track-a-data-point"><img src="docs/previews/en/overlay-line.png" width="248" alt="A Launch tag follows the April sample. A button toggles the tag."><br>Point tag and button</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-overlays.md#pin-a-view"><img src="docs/previews/en/overlay-ring.png" width="248" alt="A custom stack shows 78 percent used in the center of a ring."><br>Custom center view</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-overlays.md#label-many-marks"><img src="docs/previews/en/overlay-heatmap.png" width="248" alt="Reused labels show ticket counts in each visible heatmap cell."><br>Reusable cell labels</a>
    </td>
  </tr>
</table>

**Objective-C** · Place a custom summary inside a ring or pin a label to the fourth sample in the first line series.

```objc
[ring addOverlayView:summaryView position:JHChartPositionCenter];
[line addOverlayView:badge series:0 index:3].offset = CGPointMake(0, -22);
```

**Swift** · Try the same sample on the [monthly line chart](#quick-start). Indexes start at zero.

```swift
let badge = UILabel()
badge.text = "Launch"
let tag = chart.addOverlayView(badge, at: 3, secondaryIndex: 0)
tag.offset = CGPoint(x: 0, y: -22)
```

**[Overlay guide](docs/chart-overlays.md)** · [Objective-C](docs/chart-overlays.md#track-a-data-point) · [SwiftUI](docs/chart-overlays.md#swiftui) · [Custom tooltips](docs/chart-overlays.md#replace-the-tooltip) · [K-line markers](docs/chart-overlays.md#anchor-a-candle-by-time-and-price) · [Index reference](docs/chart-overlays.md#anchor-reference)

**Unreleased** · Use this checkout as a local Swift package or open the [demo app](#run-the-demo-app) and search for `overlay` to try all three examples.

### Common charts

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhlinechart"><img src="docs/previews/en/line-first.png" width="248" alt=""><br>Line chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhcolumnchart"><img src="docs/previews/en/column-single.png" width="248" alt=""><br>Column chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhpiechart"><img src="docs/previews/en/pie.png" width="248" alt=""><br>Pie chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhlinechart"><img src="docs/previews/en/line-first-second.png" width="248" alt=""><br>Filled line chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhcolumnchart"><img src="docs/previews/en/column-grouped.png" width="248" alt=""><br>Grouped columns</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhringchart"><img src="docs/previews/en/ring.png" width="248" alt=""><br>Ring chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#community-requested-options-in-130"><img src="docs/previews/en/horizontal-bars.png" width="248" alt=""><br>Stacked bars</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhcolumnchart"><img src="docs/previews/en/column-line.png" width="248" alt=""><br>Columns with line</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhtablechart"><img src="docs/previews/en/table.png" width="248" alt=""><br>Table</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhscatterchart"><img src="docs/previews/en/scatter.png" width="248" alt=""><br>Scatter plot</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#histogram"><img src="docs/previews/en/histogram.png" width="248" alt=""><br>Histogram</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#gauge"><img src="docs/previews/en/gauge.png" width="248" alt=""><br>Gauge</a>
    </td>
  </tr>
</table>

The demo covers basic charts in UIKit and includes a SwiftUI integration example. Line, bar, pie, and candlestick charts provide VoiceOver audio graphs on iOS 15 and later. [SwiftUI example](JHChartDemo/JHSwiftUIExample.swift) · [VoiceOver configuration](docs/chart-parameters.md#interactive-chart-extensions)

### K-line examples

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#candlestick-and-ohlc"><img src="docs/previews/en/candlestick.png" width="248" alt=""><br>Candlestick</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#candlestick-and-ohlc"><img src="docs/previews/en/ohlc.png" width="248" alt=""><br>OHLC bars</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#indicator-panels-and-scrubbing"><img src="docs/previews/en/kline-indicators.png" width="248" alt=""><br>MACD and RSI</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#additional-trading-indicators"><img src="docs/previews/en/kline-all-indicators.png" width="248" alt=""><br>Trading indicators</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#price-lines-and-markers"><img src="docs/previews/en/kline-annotations.png" width="248" alt=""><br>Price lines and markers</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#intraday-live-view"><img src="docs/previews/en/kline-example-intraday.png" width="248" alt=""><br>Intraday view</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#trend-and-volatility-review"><img src="docs/previews/en/kline-example-trend.png" width="248" alt=""><br>Trend and volatility</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#volume-and-momentum-inspection"><img src="docs/previews/en/kline-example-volume.png" width="248" alt=""><br>Volume and RSI</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#volume-profile"><img src="docs/previews/en/volume-profile.png" width="248" alt=""><br>Volume profile</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#order-book-depth"><img src="docs/previews/en/order-book-depth.png" width="248" alt=""><br>Order book depth</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#derived-candles"><img src="docs/previews/en/heikin-ashi.png" width="248" alt=""><br>Heikin-Ashi</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#derived-candles"><img src="docs/previews/en/renko.png" width="248" alt=""><br>Renko</a>
    </td>
  </tr>
</table>

The financial chart supports live candle updates, history pagination, date navigation, linear and logarithmic price scales, and indicators such as MACD, RSI, Bollinger Bands and VWAP. [Financial chart parameters](docs/chart-parameters.md#jhfinancialchart)

### Line and area charts

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#stacked-area-and-100-stacked-area"><img src="docs/previews/en/stacked-area.png" width="248" alt=""><br>Stacked area</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#stacked-area-and-100-stacked-area"><img src="docs/previews/en/percent-stacked-area.png" width="248" alt=""><br>100% stacked area</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#interactive-time-series-and-step-lines"><img src="docs/previews/en/step-line.png" width="248" alt=""><br>Step line with time axis</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhlinechart"><img src="docs/previews/en/line-first-fourth.png" width="248" alt=""><br>Signed line chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#range-area-range-column-and-error-bars"><img src="docs/previews/en/range-area.png" width="248" alt=""><br>Range area</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhlinechart"><img src="docs/previews/en/line-all-quadrants.png" width="248" alt=""><br>Four-quadrant line chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#linked-and-streaming-line-charts"><img src="docs/previews/en/linked-trends.png" width="248" alt=""><br>Linked trends</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#swiftui-trend-chart"><img src="docs/previews/en/swiftui-trend.png" width="248" alt=""><br>SwiftUI trend</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#column-widths-and-streams"><img src="docs/previews/en/streamgraph.png" width="248" alt=""><br>Streamgraph</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#compact-trends"><img src="docs/previews/en/baseline.png" width="248" alt=""><br>Baseline chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#compact-trends"><img src="docs/previews/en/sparkline.png" width="248" alt=""><br>Line sparkline</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#compact-trends"><img src="docs/previews/en/spark-area.png" width="248" alt=""><br>Area sparkline</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#compact-trends"><img src="docs/previews/en/spark-column.png" width="248" alt=""><br>Column sparkline</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#compact-trends"><img src="docs/previews/en/win-loss.png" width="248" alt=""><br>Win/loss sparkline</a>
    </td>
  </tr>
</table>

Use dates or numeric values to space samples along the X axis. Pan or pinch to explore a time series, then tap a point to read its original value. Use the legend to filter series, link point and range selections between plots, or append readings to a rolling window. Combined column and line charts can pin the value axis and report taps on the overlaid line. [Time-series gestures](docs/chart-examples.md#interactive-time-series-and-step-lines) · [Linked and streaming charts](docs/chart-examples.md#linked-and-streaming-line-charts) · [Column and line selection](docs/chart-examples.md#interactive-column-and-line-combinations)

### Statistics and heatmaps

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#matrix-heatmap"><img src="docs/previews/en/matrix-heatmap.png" width="248" alt=""><br>Matrix heatmap</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#calendar-heatmap"><img src="docs/previews/en/calendar-heatmap.png" width="248" alt=""><br>Calendar heatmap</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#bubble-chart"><img src="docs/previews/en/bubble.png" width="248" alt=""><br>Bubble chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#box-plot"><img src="docs/previews/en/box-plot.png" width="248" alt=""><br>Box plot</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#range-area-range-column-and-error-bars"><img src="docs/previews/en/range-column.png" width="248" alt=""><br>Range columns</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#range-area-range-column-and-error-bars"><img src="docs/previews/en/error-bars.png" width="248" alt=""><br>Error bars</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#dumbbell-chart"><img src="docs/previews/en/dumbbell.png" width="248" alt=""><br>Dumbbell chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#violin-plot"><img src="docs/previews/en/violin.png" width="248" alt=""><br>Violin plot</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#pareto-chart"><img src="docs/previews/en/pareto.png" width="248" alt=""><br>Pareto chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#statistics"><img src="docs/previews/en/regression.png" width="248" alt=""><br>Linear regression</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#statistics"><img src="docs/previews/en/correlation.png" width="248" alt=""><br>Correlation matrix</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#composition"><img src="docs/previews/en/packed-bubbles.png" width="248" alt=""><br>Packed bubbles</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#multivariate-data"><img src="docs/previews/en/parallel.png" width="248" alt=""><br>Parallel coordinates</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#multivariate-data"><img src="docs/previews/en/ternary.png" width="248" alt=""><br>Ternary plot</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#composition"><img src="docs/previews/en/venn.png" width="248" alt=""><br>Venn diagram</a>
    </td>
  </tr>
</table>

### Dashboard charts

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhradarchart"><img src="docs/previews/en/radar.png" width="248" alt=""><br>Radar chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#waterfall-chart"><img src="docs/previews/en/waterfall.png" width="248" alt=""><br>Waterfall chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#funnel-chart"><img src="docs/previews/en/funnel.png" width="248" alt=""><br>Funnel chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#bullet-chart"><img src="docs/previews/en/bullet.png" width="248" alt=""><br>Bullet chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#merged-table-cells"><img src="docs/previews/en/merged-table.png" width="248" alt=""><br>Merged table cells</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#composition"><img src="docs/previews/en/waffle.png" width="248" alt=""><br>Waffle chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#column-widths-and-streams"><img src="docs/previews/en/percent-columns.png" width="248" alt=""><br>100% stacked columns</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#column-widths-and-streams"><img src="docs/previews/en/marimekko.png" width="248" alt=""><br>Marimekko</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#column-widths-and-streams"><img src="docs/previews/en/variwide.png" width="248" alt=""><br>Variable-width columns</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#composition"><img src="docs/previews/en/rose.png" width="248" alt=""><br>Nightingale rose</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#composition"><img src="docs/previews/en/radial-bars.png" width="248" alt=""><br>Radial bars</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#composition"><img src="docs/previews/en/pyramid.png" width="248" alt=""><br>Pyramid</a>
    </td>
  </tr>
</table>

### Flows, schedules and maps

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#gantt-chart"><img src="docs/previews/en/gantt.png" width="248" alt=""><br>Gantt chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#treemap-and-sunburst"><img src="docs/previews/en/treemap.png" width="248" alt=""><br>Treemap</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#treemap-and-sunburst"><img src="docs/previews/en/sunburst.png" width="248" alt=""><br>Sunburst chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#sankey-diagram"><img src="docs/previews/en/sankey.png" width="248" alt=""><br>Sankey diagram</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#geographic-map-chart"><img src="docs/previews/en/choropleth.png" width="248" alt=""><br>GeoJSON map</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#network-graph"><img src="docs/previews/en/network.png" width="248" alt=""><br>Network graph</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#collapsible-tree"><img src="docs/previews/en/collapsible-tree.png" width="248" alt=""><br>Collapsible tree</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#multivariate-data"><img src="docs/previews/en/chord.png" width="248" alt=""><br>Chord diagram</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/extended-charts.md#composition"><img src="docs/previews/en/word-cloud.png" width="248" alt=""><br>Word cloud</a>
    </td>
  </tr>
</table>

### Waveforms

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhwavechart"><img src="docs/previews/en/wave-positive.png" width="248" alt=""><br>Positive waveform</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhwavechart"><img src="docs/previews/en/wave-signed.png" width="248" alt=""><br>Signed waveform</a>
    </td>
  </tr>
</table>

## Installation

### Swift Package Manager

In Xcode, choose **File → Add Package Dependencies** and enter `https://github.com/China131/JHChart.git`. Select **Up to Next Major Version**, starting from `2.5.0`, and add the **JHChart** product to your target.

SwiftPM requires iOS 12+ or Mac Catalyst 14+ and Swift tools 5.5+. The optional [JHChartSwiftUI product](docs/chart-overlays.md#swiftui) in this checkout hosts SwiftUI content on iOS 13+ and Mac Catalyst 14+.

### CocoaPods

Add the GitHub release tag to your Podfile, then run `pod install`. The podspec declares iOS 8.0 as its minimum deployment target.

```ruby
pod 'JHChart', :git => 'https://github.com/China131/JHChart.git', :tag => 'v2.5.0'
```

For manual integration, add the [library source folder](JHChartDemo/JHChart) to your target.

### Development version

To try changes ahead of the latest release, choose **Branch** in Xcode and enter `master`. With CocoaPods, point the dependency at the same branch.

```ruby
pod 'JHChart', :git => 'https://github.com/China131/JHChart.git', :branch => 'master'
```

## Quick start

Call this Swift function after layout to draw the gallery’s monthly revenue trend. A container height of 260 points fits the 228-point plot and its outer spacing.

```swift
import JHChart
import UIKit

@MainActor
func addLineChart(to container: UIView) {
    let chart = JHLineChart(frame: container.bounds.insetBy(dx: 16, dy: 16))
    chart.autoresizingMask = [.flexibleWidth, .flexibleHeight]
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
    container.addSubview(chart)
    chart.showAnimation()
}
```

[Swift view controller with Auto Layout](docs/chart-examples.md#swift-line-chart) · [Objective-C line chart](docs/chart-examples.md#jhlinechart) · [Line chart parameters](docs/chart-parameters.md#jhlinechart)

## Run the Demo App

Open [JHChartDemo.xcodeproj](JHChartDemo.xcodeproj), choose the **JHChartDemo** scheme, and run it on an iPhone simulator. The app has 72 UIKit examples and adds a SwiftUI time-series example on iOS 13 and later. The candlestick screen includes intraday, trend and volume presets with simulated market data.

Search by the localized name, English card title or gallery filename without the extension. For example, enter `parallel` to explore filtering and export. Use the action button to export a single UIKit chart or turn on [event logging](docs/chart-events.md) for an individual chart. In the SwiftUI example, touch and hold **Change data** to open the logging menu.

The gallery uses the chart configurations and card layouts from the app. Run `bash docs/capture-previews.sh` with an iPhone simulator booted to refresh the full set. [UIKit examples and sample data](JHChartDemo/JHShowController.m) · [SwiftUI example](JHChartDemo/JHSwiftUIExample.swift)

## Version history

Version 2.5.0 adds [gesture, rendering and selection callbacks](docs/chart-events.md) and per-chart debug logging across all 40 chart classes. [Release notes](CHANGELOG.md#250-2026-12-12)

[Full version history](CHANGELOG.md) · [GitHub Releases](https://github.com/China131/JHChart/releases) · [Rendering benchmarks](benchmarks/README.md)

## Support and license

Report reproducible issues on GitHub. Include the JHChart and iOS versions, the chart type and a small sample that shows the behavior. [GitHub Issues](https://github.com/China131/JHChart/issues)

JHChart is available under the MIT license. [License text](LICENSE)
