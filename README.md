# JHChart

**Native iOS charts for UIKit and Mac Catalyst**

JHChart is a UIKit data visualization library for Swift and Objective-C. It includes real-time candlestick (K-line) and OHLC stock charts with technical indicators, plus interactive time series, step lines, bar charts, violin plots, volume profiles, network graphs, and heatmaps.

[![Latest release](https://img.shields.io/github/v/release/China131/JHChart?label=release)](https://github.com/China131/JHChart/releases/latest)
[![Swift Package Manager](https://img.shields.io/badge/SwiftPM-supported-F05138)](#swift-package-manager)
[![MIT license](https://img.shields.io/github/license/China131/JHChart)](LICENSE)

[Chart gallery](#detailed-usage) · [Installation](#installation) · [Quick start](#quick-start) · [Demo app](#run-the-demo-app) · [Interactions and animations](docs/chart-interactions.md) · [API reference](docs/chart-parameters.md)

## Detailed usage

[Common charts](#common-charts) · [Financial charts](#k-line-examples) · [Line and area](#line-and-area-charts) · [Statistics and heatmaps](#statistics-and-heatmaps) · [Dashboards](#dashboard-charts) · [Flows, schedules and maps](#flows-schedules-and-maps) · [Waveforms](#waveforms)

Select any preview for its setup and sample data. The newest examples are available on `master`. [Install the development version](#development-version)

### Common charts

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhlinechart"><img src="docs/previews/en/line-first.png" width="224" alt=""><br>Line chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhcolumnchart"><img src="docs/previews/en/column-single.png" width="224" alt=""><br>Column chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhpiechart"><img src="docs/previews/en/pie.png" width="224" alt=""><br>Pie chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhlinechart"><img src="docs/previews/en/line-first-second.png" width="224" alt=""><br>Filled line chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhcolumnchart"><img src="docs/previews/en/column-grouped.png" width="224" alt=""><br>Grouped columns</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhringchart"><img src="docs/previews/en/ring.png" width="224" alt=""><br>Ring chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#community-requested-options-in-130"><img src="docs/previews/en/horizontal-bars.png" width="224" alt=""><br>Stacked bars</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhcolumnchart"><img src="docs/previews/en/column-line.png" width="224" alt=""><br>Columns with line</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhtablechart"><img src="docs/previews/en/table.png" width="224" alt=""><br>Table</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhscatterchart"><img src="docs/previews/en/scatter.png" width="224" alt=""><br>Scatter plot</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#histogram"><img src="docs/previews/en/histogram.png" width="224" alt=""><br>Histogram</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#gauge"><img src="docs/previews/en/gauge.png" width="224" alt=""><br>Gauge</a>
    </td>
  </tr>
</table>

The demo covers basic charts in UIKit and includes a SwiftUI integration example. Line, bar, pie, and candlestick charts provide VoiceOver audio graphs on iOS 15 and later. [SwiftUI example](JHChartDemo/JHSwiftUIExample.swift) · [VoiceOver configuration](docs/chart-parameters.md#interactive-chart-extensions)

### K-line examples

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#candlestick-and-ohlc"><img src="docs/previews/en/candlestick.png" width="224" alt=""><br>Candlestick</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#candlestick-and-ohlc"><img src="docs/previews/en/ohlc.png" width="224" alt=""><br>OHLC bars</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#indicator-panels-and-scrubbing"><img src="docs/previews/en/kline-indicators.png" width="224" alt=""><br>MACD and RSI</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#additional-trading-indicators"><img src="docs/previews/en/kline-all-indicators.png" width="224" alt=""><br>Trading indicators</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#price-lines-and-markers"><img src="docs/previews/en/kline-annotations.png" width="224" alt=""><br>Price lines and markers</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#intraday-live-view"><img src="docs/previews/en/kline-example-intraday.png" width="224" alt=""><br>Intraday view</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#trend-and-volatility-review"><img src="docs/previews/en/kline-example-trend.png" width="224" alt=""><br>Trend and volatility</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#volume-and-momentum-inspection"><img src="docs/previews/en/kline-example-volume.png" width="224" alt=""><br>Volume and RSI</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#volume-profile"><img src="docs/previews/en/volume-profile.png" width="224" alt=""><br>Volume profile</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#order-book-depth"><img src="docs/previews/en/order-book-depth.png" width="224" alt=""><br>Order book depth</a>
    </td>
  </tr>
</table>

The financial chart supports live candle updates, history pagination, date navigation, linear and logarithmic price scales, and indicators such as MACD, RSI, Bollinger Bands and VWAP. [Financial chart parameters](docs/chart-parameters.md#jhfinancialchart)

### Line and area charts

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#stacked-area-and-100-stacked-area"><img src="docs/previews/en/stacked-area.png" width="224" alt=""><br>Stacked area</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#stacked-area-and-100-stacked-area"><img src="docs/previews/en/percent-stacked-area.png" width="224" alt=""><br>100% stacked area</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#interactive-time-series-and-step-lines"><img src="docs/previews/en/step-line.png" width="224" alt=""><br>Step line with time axis</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhlinechart"><img src="docs/previews/en/line-first-fourth.png" width="224" alt=""><br>Signed line chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#range-area-range-column-and-error-bars"><img src="docs/previews/en/range-area.png" width="224" alt=""><br>Range area</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhlinechart"><img src="docs/previews/en/line-all-quadrants.png" width="224" alt=""><br>Four-quadrant line chart</a>
    </td>
  </tr>
</table>

Use dates or numeric values to space samples along the X axis. Pan or pinch to explore a time series, then tap a point to read its original value. Use the legend to filter series, link point and range selections between plots, or append readings to a rolling window. Combined column and line charts can pin the value axis and report taps on the overlaid line. [Time-series gestures](docs/chart-examples.md#interactive-time-series-and-step-lines) · [Linked and streaming charts](docs/chart-examples.md#linked-and-streaming-line-charts) · [Column and line selection](docs/chart-examples.md#interactive-column-and-line-combinations)

### Statistics and heatmaps

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#matrix-heatmap"><img src="docs/previews/en/matrix-heatmap.png" width="224" alt=""><br>Matrix heatmap</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#calendar-heatmap"><img src="docs/previews/en/calendar-heatmap.png" width="224" alt=""><br>Calendar heatmap</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#bubble-chart"><img src="docs/previews/en/bubble.png" width="224" alt=""><br>Bubble chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#box-plot"><img src="docs/previews/en/box-plot.png" width="224" alt=""><br>Box plot</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#range-area-range-column-and-error-bars"><img src="docs/previews/en/range-column.png" width="224" alt=""><br>Range columns</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#range-area-range-column-and-error-bars"><img src="docs/previews/en/error-bars.png" width="224" alt=""><br>Error bars</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#dumbbell-chart"><img src="docs/previews/en/dumbbell.png" width="224" alt=""><br>Dumbbell chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#violin-plot"><img src="docs/previews/en/violin.png" width="224" alt=""><br>Violin plot</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#pareto-chart"><img src="docs/previews/en/pareto.png" width="224" alt=""><br>Pareto chart</a>
    </td>
  </tr>
</table>

### Dashboard charts

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhradarchart"><img src="docs/previews/en/radar.png" width="224" alt=""><br>Radar chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#waterfall-chart"><img src="docs/previews/en/waterfall.png" width="224" alt=""><br>Waterfall chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#funnel-chart"><img src="docs/previews/en/funnel.png" width="224" alt=""><br>Funnel chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#bullet-chart"><img src="docs/previews/en/bullet.png" width="224" alt=""><br>Bullet chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#merged-table-cells"><img src="docs/previews/en/merged-table.png" width="224" alt=""><br>Merged table cells</a>
    </td>
  </tr>
</table>

### Flows, schedules and maps

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#gantt-chart"><img src="docs/previews/en/gantt.png" width="224" alt=""><br>Gantt chart</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#treemap-and-sunburst"><img src="docs/previews/en/treemap.png" width="224" alt=""><br>Treemap</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#treemap-and-sunburst"><img src="docs/previews/en/sunburst.png" width="224" alt=""><br>Sunburst chart</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#sankey-diagram"><img src="docs/previews/en/sankey.png" width="224" alt=""><br>Sankey diagram</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#geographic-map-chart"><img src="docs/previews/en/choropleth.png" width="224" alt=""><br>GeoJSON map</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#network-graph"><img src="docs/previews/en/network.png" width="224" alt=""><br>Network graph</a>
    </td>
  </tr>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#collapsible-tree"><img src="docs/previews/en/collapsible-tree.png" width="224" alt=""><br>Collapsible tree</a>
    </td>
  </tr>
</table>

### Waveforms

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhwavechart"><img src="docs/previews/en/wave-positive.png" width="224" alt=""><br>Positive waveform</a>
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/chart-examples.md#jhwavechart"><img src="docs/previews/en/wave-signed.png" width="224" alt=""><br>Signed waveform</a>
    </td>
  </tr>
</table>

## Installation

### Swift Package Manager

In Xcode, choose **File → Add Package Dependencies** and enter `https://github.com/China131/JHChart.git`. Select **Up to Next Major Version**, starting from `2.2.0`, and add the **JHChart** product to your target.

SwiftPM requires iOS 12+ or Mac Catalyst 14+ and Swift tools 5.5+.

### CocoaPods

Add the GitHub release tag to your Podfile, then run `pod install`. The podspec declares iOS 8.0 as its minimum deployment target.

```ruby
pod 'JHChart', :git => 'https://github.com/China131/JHChart.git', :tag => 'v2.2.0'
```

For manual integration, add the [library source folder](JHChartDemo/JHChart) to your target.

### Development version

For the interactive time-series API, bullet and violin charts, volume profiles, network graphs, or merged table cells, choose **Branch** in Xcode and enter `master`. With CocoaPods, point the dependency at the same branch.

```ruby
pod 'JHChart', :git => 'https://github.com/China131/JHChart.git', :branch => 'master'
```

## Quick start

Call this Swift function after the container view has completed layout to display a three-point line chart.

```swift
import JHChart
import UIKit

func addLineChart(to container: UIView) {
    let chart = JHLineChart(frame: container.bounds.insetBy(dx: 12, dy: 12))
    chart.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    chart.xLineDataArr = ["Mon", "Tue", "Wed"]
    chart.valueArr = [[12, 18, 15]]
    container.addSubview(chart)
    chart.showAnimation()
}
```

[Swift view controller with Auto Layout](docs/chart-examples.md#swift-line-chart) · [Objective-C line chart](docs/chart-examples.md#jhlinechart) · [Line chart parameters](docs/chart-parameters.md#jhlinechart)

## Run the Demo App

Open [JHChartDemo.xcodeproj](JHChartDemo.xcodeproj), choose the **JHChartDemo** scheme, and run it on an iPhone simulator. The app has 46 UIKit examples and adds a SwiftUI time-series example on iOS 13 and later. The candlestick screen includes intraday, trend and volume presets with simulated market data.

The gallery uses the demo chart configurations with English labels. [Demo implementations and sample data](JHChartDemo/JHShowController.m)

## Version history

Version 2.2.0 adds K-line date navigation, adjustable price scales and trade annotations, along with rendering improvements and regression fixes across multiple chart types.

[Full version history](CHANGELOG.md) · [GitHub Releases](https://github.com/China131/JHChart/releases) · [Rendering benchmarks](benchmarks/README.md)

## Support and license

Report reproducible issues on GitHub. Include the JHChart and iOS versions, the chart type and a small sample that shows the behavior. [GitHub Issues](https://github.com/China131/JHChart/issues)

JHChart is available under the MIT license. [License text](LICENSE)
