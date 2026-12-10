# JHChart

**Native iOS charts for UIKit and Mac Catalyst**

JHChart is a UIKit data visualization library for Swift and Objective-C. It includes real-time candlestick (K-line) and OHLC stock charts with technical indicators, plus line, bar, pie and heatmap charts.

JHChart 是原生 iOS 图表库，支持 Swift 和 Objective-C。可绘制股票 K 线、分时图、折线图、柱状图、饼图和热力图。

[![Latest release](https://img.shields.io/github/v/release/China131/JHChart?label=release)](https://github.com/China131/JHChart/releases/latest)
[![Swift Package Manager](https://img.shields.io/badge/SwiftPM-supported-F05138)](#swift-package-manager)
[![MIT license](https://img.shields.io/github/license/China131/JHChart)](LICENSE)

[Installation](#installation) · [Quick start](#quick-start) · [Chart examples](#detailed-usage) · [Demo app](#run-the-demo-app) · [API reference](docs/chart-parameters.md)

| Candlestick | Stacked area | Calendar heatmap |
| :---: | :---: | :---: |
| <a href="docs/chart-examples.md#indicator-panels-and-scrubbing"><img src="docs/previews/kline-indicators.png" width="158" alt="iOS candlestick chart with MACD, RSI, volume and a crosshair"></a> | <a href="docs/chart-examples.md#stacked-area-and-100-stacked-area"><img src="docs/previews/stacked-area.png" width="270" alt="Stacked area chart showing three data series"></a> | <a href="docs/chart-examples.md#calendar-heatmap"><img src="docs/previews/calendar-heatmap.png" width="270" alt="Calendar heatmap showing daily activity"></a> |

## Installation

### Swift Package Manager

In Xcode, choose **File → Add Package Dependencies** and enter `https://github.com/China131/JHChart.git`. Select **Up to Next Major Version**, starting from `2.2.0`, and add the **JHChart** product to your target.

SwiftPM requires iOS 12+ or Mac Catalyst 14+ and Swift tools 5.5+.

### CocoaPods

Add the GitHub release tag to your Podfile, then run `pod install`. The podspec declares iOS 8.0 as its minimum deployment target.

```ruby
pod 'JHChart', :git => 'https://github.com/China131/JHChart.git', :tag => 'v2.2.0'
```

The public CocoaPods index lists releases through 1.2.3. For manual integration, add the [library source folder](JHChartDemo/JHChart) to your target.

### Development version

To use the development version, select the `master` branch in Xcode or use this Podfile entry.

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

## Detailed usage

| Use case | Chart examples |
| --- | --- |
| Time series and comparisons | [Line](docs/chart-examples.md#jhlinechart), [bar and column](docs/chart-examples.md#jhcolumnchart), [stacked area](docs/chart-examples.md#stacked-area-and-100-stacked-area), [waveform](docs/chart-examples.md#jhwavechart) |
| Data distributions | [Scatter](docs/chart-examples.md#jhscatterchart), [bubble](docs/chart-examples.md#bubble-chart), [histogram](docs/chart-examples.md#histogram), [box plot](docs/chart-examples.md#box-plot), [range and error bars](docs/chart-examples.md#range-area-range-column-and-error-bars) |
| Dashboards | [Pie](docs/chart-examples.md#jhpiechart), [ring](docs/chart-examples.md#jhringchart), [radar](docs/chart-examples.md#jhradarchart), [gauge](docs/chart-examples.md#gauge), [table](docs/chart-examples.md#jhtablechart) |
| Flows and hierarchies | [Funnel](docs/chart-examples.md#funnel-chart), [waterfall](docs/chart-examples.md#waterfall-chart), [Sankey](docs/chart-examples.md#sankey-diagram), [treemap and sunburst](docs/chart-examples.md#treemap-and-sunburst) |
| Schedules, activity and maps | [Gantt](docs/chart-examples.md#gantt-chart), [matrix heatmap](docs/chart-examples.md#matrix-heatmap), [calendar heatmap](docs/chart-examples.md#calendar-heatmap), [GeoJSON choropleth](docs/chart-examples.md#geographic-map-chart) |

### K-line examples

The financial chart supports live candle updates, history pagination, date navigation, linear and logarithmic price scales, price lines and trade markers. Display volume and technical indicators such as moving averages, MACD, RSI, Bollinger Bands and VWAP.

[Candlestick and OHLC](docs/chart-examples.md#candlestick-and-ohlc) · [Intraday, trend and volume setups](docs/chart-examples.md#k-line-examples) · [Financial chart parameters](docs/chart-parameters.md#jhfinancialchart)

## Run the Demo App

Open [JHChartDemo.xcodeproj](JHChartDemo.xcodeproj), choose the **JHChartDemo** scheme, and run it on an iPhone simulator. The app includes 35 runnable screens. In **K 线图**, open **组合示例** to try intraday, trend and volume views with locally generated market data.

The previews were captured from the demo on an iPhone 15 simulator. [Demo implementations and sample data](JHChartDemo/JHShowController.m)

## Version history

Version 2.2.0 adds K-line date navigation, adjustable price scales and trade annotations, along with rendering improvements and regression fixes across multiple chart types.

[Full version history](CHANGELOG.md) · [GitHub Releases](https://github.com/China131/JHChart/releases) · [Rendering benchmarks](benchmarks/README.md)

## Support and license

Report reproducible issues on GitHub. Include the JHChart and iOS versions, the chart type and a small sample that shows the behavior. [GitHub Issues](https://github.com/China131/JHChart/issues)

JHChart is available under the MIT license. [License text](LICENSE)

### 联系方式

- 邮箱：JHSilktree@icloud.com
- 简书：[不睡觉的鸟](https://www.jianshu.com/users/f9333c379b76/latest_articles)
- 博客：[Silktree](https://www.cnblogs.com/ToBeTheOne/)
