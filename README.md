# JHChart 1.3.0

[![CI Status](http://img.shields.io/travis/简豪/JHChart.svg?style=flat)](https://travis-ci.org/简豪/JHChart)
[![Version](https://img.shields.io/github/v/release/China131/JHChart)](https://github.com/China131/JHChart/releases)
[![License](https://img.shields.io/cocoapods/l/JHChart.svg?style=flat)](http://cocoapods.org/pods/JHChart)
[![Platform](https://img.shields.io/cocoapods/p/JHChart.svg?style=flat)](http://cocoapods.org/pods/JHChart)

![some nice chart](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/JHChart.png)

Well, I admit that there are a lot of other graphics libraries on the GitHub. But, because of my project needs, most of the library can not fully meet my needs. So I took out a little free time, I wrote a chart library. Initial plan to write only a few lines (my project needs), did not expect the release to GitHub after a number of friends told me that they need more styles.I don't want to tell them I just intend to do it here, so it's a bit of a development to the present 0.1.1 version, basically meet the needs of users before. Of course, the follow-up will continue to update, add more features.


## List of new features for the 1.2.0 version
* The X axis scale of the line chart is displayed vertically, and the overlap of the X axis scales is solved after the data is too long.
* Histogram add click function.
* The table view adds custom background and text attribute functions.

## Introduction  

A simple, feature rich and customizable iOS development chart library.
[Click here](http://www.jianshu.com/p/299066102982) if you want to see the usage of the Chinese description.


## Installation

### Swift Package Manager

In Xcode, choose **File → Add Package Dependencies** and enter `https://github.com/China131/JHChart.git`.
Select **Up to Next Major Version**, enter `1.3.0`, and add the **JHChart** product to your app target.
The package supports iOS 12 and later and Mac Catalyst 14 and later. It requires Swift tools 5.5 or later.

```swift
import JHChart
import UIKit

let chart = JHLineChart(frame: CGRect(x: 0, y: 0, width: 320, height: 220))
chart.xLineDataArr = ["Mon", "Tue", "Wed"]
chart.valueArr = [[12, 18, 15]]
chart.showAnimation()
```

### CocoaPods

Install version 1.3.0 from the GitHub tag. The CocoaPods specification declares iOS 8.0 as its minimum deployment target.

```ruby
pod 'JHChart', :git => 'https://github.com/China131/JHChart.git', :tag => 'v1.3.0'
```

CocoaPods Trunk is read-only and lists JHChart up to version 1.2.3. [CocoaPods announcement](https://blog.cocoapods.org/CocoaPods-Specs-Repo/)

You can also add the `JHChartDemo/JHChart` folder to your project, or use a local checkout:

```ruby
pod 'JHChart', :path => '../JHChart'
```

## Detailed usage

### Community-requested options in 1.3.0

Set these options before calling `showAnimation` to draw or refresh the chart.

**Line charts.** Enable `showYLevelLine` to show grid lines. Set `yGridLineCount` to choose the number of automatic levels and `yGridLinesDashed` to choose dashed or solid lines. Set `minimumYValue` to raise the baseline of an automatically scaled, positive-only Y axis. If you set `yLineDataArr`, the explicit ticks take precedence. The reference line uses the left Y axis. Use `xDescTextFontSize` and `yDescTextFontSize` to size axis labels independently. [#38](https://github.com/China131/JHChart/issues/38) · [#42](https://github.com/China131/JHChart/issues/42) · [#51](https://github.com/China131/JHChart/issues/51) · [#72](https://github.com/China131/JHChart/issues/72) · [PR #64](https://github.com/China131/JHChart/pull/64)

```objc
line.contentInsets = UIEdgeInsetsMake(24, 30, 20, 10);
line.showYLevelLine = YES;
line.yGridLineCount = 4;
line.yGridLinesDashed = NO;
line.minimumYValue = 40;
line.topDescription = @"Heart rate";
line.referenceLineValue = @60;
line.referenceLineTitle = @"Resting rate";
[line showAnimation];
```

**Bar charts.** Set `orientation` to `JHColumnChartOrientationHorizontal` to place categories on the left and values on the horizontal axis. Each outer array is a group and each nested array inside a group is a stacked bar. Positive and negative segments extend from the same zero axis; the existing delegate still reports group, bar and segment indexes. `gridLineCount` configures the value-axis guides in either orientation. [#33](https://github.com/China131/JHChart/issues/33) · [#36](https://github.com/China131/JHChart/issues/36) · [PR #52](https://github.com/China131/JHChart/pull/52)

```objc
column.orientation = JHColumnChartOrientationHorizontal;
column.xShowInfoText = @[@"January", @"February"];
column.valueArr = @[@[@[@-2, @4, @3]], @[@[@-3, @6, @2]]];
column.gridLineCount = 4;
[column showAnimation];
```

**Tables.** Set `automaticallySizesRows = YES` to wrap text and grow body rows. Call `heightFromThisDataSource` after setting the table width and data. Implement one or more methods on `JHTableChartDelegate`: `tableChartDidSelectTitle:`, `tableChart:didSelectColumnTitleAtIndex:`, or `tableChart:didSelectCellAtRow:column:subRow:value:`. The latter returns zero-based indexes and the original cell value. [#56](https://github.com/China131/JHChart/issues/56) · [PR #46](https://github.com/China131/JHChart/pull/46)

**Ring charts.** Supply `segmentTitles` in data order. Choose `JHRingChartLabelPositionBelow` for a legend below the ring or `JHRingChartLabelPositionHidden` for just the ring. Set `segmentSpacingDegrees = 0` for a continuous ring and use `centerText` for a caption in the hole. [#55](https://github.com/China131/JHChart/issues/55) · [PR #64](https://github.com/China131/JHChart/pull/64)

**Radar charts.** Set `showsAxisValuesOnTap = YES` to show all series values when a dimension label is tapped. [#43](https://github.com/China131/JHChart/issues/43)

### JHLineChart
**Description: JHLineChart can create a variety of data sources linear charts, including broken lines and curves, can be based on the data source to determine whether the multiple linear table. And, according to the needs of the interval fill color. At the same time the table supports the different needs of different quadrant, here is just set the first quadrant of the sample, the other quadrant of the use of the same method.**


- first quardrant.
![折线图1](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/折线图demo-1.png)    
- first and second quardrant.
![折线图2](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/折线图demo2.png)
- first and fouth quardrant.
![折线图2](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/折线图demo3.png)  

*** 
### JHScatterChart
![折线图1](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/散点图demo1.png) 



***
### JHColumnChart
**Description: JHColumnChart is a rolling column, you can set the data source you need to draw an array of flexible style, it not only set the column of different color, can also provide you a number of descriptive attributes used to mark different styles**



- ColumnChart for group
![柱状图](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/柱状图demo1.png)
- Nomal ColumnChart
![柱状图](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/柱状图demo2.png)
- ColumnChart with lineChart
![柱状图](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/柱状图demo3.png)
***

## JHPieChart
**Description: JHPieChart can be based on your data source and view size settings, automatically generate the appropriate size, and there is a hint of animation pie chart. When you click on a piece of pie chart, the animation shows the current cake block information.** 

![饼状图](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/饼状图demo1.png)
***
## JHRingChart
**Description: JHRingChart according to your data source, automatically calculate the proportion of relevant data, the animation shows a ring graph, and from each loop to elicit relevant information tips**


![环形图](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/环状图demo1.png)
***

## JHTableChart
**Description: JHTableChart for static drawing style changing table view, all the cell display style depends on the data source, do not need a special treatment of a cell, is very flexible and easy to use**



![表格图](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/表格图demo-1.png)
***
### JHRadarChart
**Description: JHRadarChart can according to your incoming data description and calculation of drawing data, and pruning, the advantages and disadvantages of each attribute can reflect the image of the**


![some nice chart](https://raw.githubusercontent.com/China131/JHChart/master/JHChartDemo/GIFResource/雷达图demo1.png) 

### 联系方式
* 邮箱：JHSilktree@icloud.com
* 简书：[不睡觉的鸟](http://www.jianshu.com/users/f9333c379b76/latest_articles)
* 博客：[Silktree](http://www.cnblogs.com/ToBeTheOne/)

