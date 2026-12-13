#import "Adapters.h"
#import "JHChartHeader.h"
#import "PNChart.h"

/// Override the documented radius hook for a solid pie, leaving PNChart's slice renderer intact.
@interface SolidPie : PNPieChart
@end
@implementation SolidPie
- (void)recompute {
    [super recompute];
    self.innerCircleRadius = 0;
}
@end

/// Match the values of the second series in the Swift adapters.
static NSArray *reversedValues(NSArray *values) {
    return values.reverseObjectEnumerator.allObjects;
}

/// Alternate the same three colors for all slices, independent of each library's fallback palette.
static NSArray *sliceColors(NSArray *palette, NSUInteger count) {
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) [colors addObject:palette[i % palette.count]];
    return colors;
}

/// Give the standalone and combined price plots the same ordered OHLC samples.
static NSArray *financialSamples(NSArray<NSNumber *> *values) {
    NSMutableArray *samples = [NSMutableArray arrayWithCapacity:values.count];
    for (NSUInteger i = 0; i < values.count; i++) {
        double close = values[i].doubleValue, open = i ? values[i-1].doubleValue : close;
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:1700000000 + i*60];
        [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:open high:MAX(open,close)+2
                               low:MIN(open,close)-2 close:close volume:0]];
    }
    return samples;
}

#if __has_include("JHCombinedChart.h")
/// Use all five series in the same draw order as the combined DGCharts workload.
static UIView *submitCombined(CGRect frame, NSArray<NSNumber *> *values, NSArray *labels, UIView *existing) {
    JHCombinedChart *chart = (id)existing ?: [[JHCombinedChart alloc] initWithFrame:frame];
    NSMutableArray *points = [NSMutableArray arrayWithCapacity:values.count];
    NSMutableArray *bubbles = [NSMutableArray arrayWithCapacity:values.count];
    for (NSUInteger i = 0; i < values.count; i++) {
        [points addObject:@(values[i].doubleValue * 0.5)];
        [bubbles addObject:@[@(values[i].doubleValue * 0.75), values[values.count-1-i]]];
    }
    chart.categoryLabels = labels;
    chart.series = @[
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBar title:@"Bars" values:values],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBubble title:@"Bubbles" values:bubbles],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeLine title:@"Line" values:reversedValues(values)],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeCandle title:@"Price" values:financialSamples(values)],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeScatter title:@"Points" values:points]
    ];
    chart.palette = @[UIColor.systemBlueColor, UIColor.systemPurpleColor, UIColor.systemOrangeColor,
                      UIColor.systemGreenColor, UIColor.blackColor];
    chart.showsAxes = NO;
    chart.animationDuration = 0;
    [chart showAnimation];
    return chart;
}
#endif

/// Configure JHChart through public input properties. Include the cost of model construction.
static UIView *submitJH(NSString *kind, CGRect frame, NSArray<NSNumber *> *values, NSArray *labels, UIView *existing) {
    JHChart *chart;
    NSUInteger count = values.count;
    NSArray *palette = @[UIColor.systemBlueColor, UIColor.systemOrangeColor, UIColor.systemGreenColor];
#if __has_include("JHCombinedChart.h")
    if ([kind isEqual:@"allmarks"]) return submitCombined(frame,values,labels,existing);
#endif
    if ([@[@"bar",@"hbar",@"stack",@"mixed",@"signed",@"barValues"] containsObject:kind]) {
        JHColumnChart *bar = (id)existing ?: [[JHColumnChart alloc] initWithFrame:frame];
        bar.needXandYLine = NO;
        if ([bar respondsToSelector:NSSelectorFromString(@"setShowsValueLabels:")]) {
            [bar setValue:@([kind isEqual:@"barValues"]) forKey:@"showsValueLabels"];
            [bar setValue:@NO forKey:@"showsLineMarkers"];
        }
#if __has_include("JHCombinedChart.h")
        if ([kind isEqual:@"barValues"]) bar.valueLabelFormatter = ^NSString *(double value) {
            return [NSString stringWithFormat:@"%.0f", value];
        };
#endif
        BOOL horizontal = [kind isEqual:@"hbar"];
        bar.orientation = horizontal ? JHColumnChartOrientationHorizontal : JHColumnChartOrientationVertical;
        CGFloat step = (horizontal ? frame.size.height - 22 : frame.size.width - 4) / (count + 1);
        bar.typeSpace = step * 0.3;
        bar.columnWidth = step * 0.7;
        BOOL signedStack = [kind isEqual:@"signed"];
        if (signedStack) [bar setValue:@YES forKey:@"usesSignedVerticalScale"];
        BOOL stacked = [kind isEqual:@"stack"] || signedStack;
        bar.columnBGcolorsArr = stacked ? @[palette] : palette;
        NSMutableArray *groups = [NSMutableArray arrayWithCapacity:count];
        for (NSUInteger i = 0; i < count; i++) {
            NSNumber *second = signedStack ? @(-values[count-1-i].doubleValue) : values[count-1-i];
            [groups addObject:stacked ? @[@[values[i],second]] : @[values[i]]];
        }
        bar.valueArr = groups;
        if ([kind isEqual:@"mixed"]) {
            bar.isShowLineChart = YES;
            bar.lineChartPathColor = palette[1];
            if ([bar respondsToSelector:NSSelectorFromString(@"setLineChartPathWidth:")])
                [bar setValue:@2 forKey:@"lineChartPathWidth"];
            bar.lineValueArray = reversedValues(values);
        }
        chart = bar;
    } else if ([kind isEqual:@"pie"] || [kind isEqual:@"pieValues"]) {
        JHPieChart *pie = (id)existing ?: [[JHPieChart alloc] initWithFrame:frame];
        pie.showDescripotion = NO;
        if ([kind isEqual:@"pieValues"]) [pie setValue:@YES forKey:@"showsSliceValues"];
        pie.colorArr = sliceColors(palette, count);
        if ([pie respondsToSelector:NSSelectorFromString(@"setStartAngleDegrees:")])
            [pie setValue:@(-90) forKey:@"startAngleDegrees"];
        pie.valueArr = values;
        chart = pie;
    } else if ([kind isEqual:@"rings"]) {
        JHRadialBarChart *rings = (id)existing ?: [[JHRadialBarChart alloc] initWithFrame:frame];
        NSCAssert([rings respondsToSelector:NSSelectorFromString(@"setFullCircle:")], @"Revision lacks full rings");
        rings.contentInsets = UIEdgeInsetsZero;
        [rings setValue:@YES forKey:@"fullCircle"];
        [rings setValue:@10 forKey:@"ringWidth"];
        [rings setValue:@5 forKey:@"ringSpacing"];
        [rings setValue:@YES forKey:@"roundedEnds"];
        rings.values = values;
        rings.palette = palette;
        chart = rings;
    } else if ([kind isEqual:@"donut"]) {
        JHRingChart *ring = (id)existing ?: [[JHRingChart alloc] initWithFrame:frame];
        ring.labelPosition = JHRingChartLabelPositionHidden;
        ring.ringWidth = frame.size.height / 5;
        ring.segmentSpacingDegrees = 0;
        ring.fillColorArray = sliceColors(palette, count);
        if ([ring respondsToSelector:NSSelectorFromString(@"setHoleRadiusRatio:")])
            [ring setValue:@(1.0 / 3) forKey:@"holeRadiusRatio"];
        ring.valueDataArr = values;
        chart = ring;
    } else if ([kind isEqual:@"scatter"] || [kind isEqual:@"bubble"] || [kind isEqual:@"symbols"]) {
        JHScatterChart *scatter = (id)existing ?: [[JHScatterChart alloc] initWithFrame:frame];
        NSMutableArray *points = [NSMutableArray arrayWithCapacity:count];
        for (NSUInteger i = 0; i < count; i++)
            [points addObject:[NSValue valueWithCGPoint:CGPointMake(i,values[i].doubleValue)]];
        scatter.valueDataArray = points;
#if __has_include("JHCombinedChart.h")
        if ([kind isEqual:@"symbols"]) scatter.markerShape = JHChartMarkerShapeTriangle;
#endif
        if ([scatter respondsToSelector:NSSelectorFromString(@"setMarkerColor:")])
            [scatter setValue:palette.firstObject forKey:@"markerColor"];
        scatter.xLineDataArray = @[@0,@(count - 1)];
        if ([kind isEqual:@"bubble"]) scatter.bubbleSizeArray = reversedValues(values);
        else if ([scatter respondsToSelector:NSSelectorFromString(@"setMarkerRadius:")]) {
            [scatter setValue:@3 forKey:@"markerRadius"];
        } else if (!existing) {
            NSMutableArray *sizes = [NSMutableArray arrayWithCapacity:count];
            for (NSUInteger i = 0; i < count; i++) [sizes addObject:@1];
            scatter.bubbleSizeArray = sizes;
        }
        scatter.maxRadius = [kind isEqual:@"bubble"] ? 8 : 3;
        chart = scatter;
    } else if ([kind isEqual:@"radar"]) {
        JHRadarChart *radar = (id)existing ?: [[JHRadarChart alloc] initWithFrame:frame];
        radar.valueDataArray = @[values];
        radar.valueBoardColorArray = @[UIColor.systemBlueColor];
        radar.valueDrawFillColorArray = @[[UIColor.systemBlueColor colorWithAlphaComponent:0.4]];
        radar.valueDescArray = labels;
        radar.layerCount = 5;
        radar.layerBoardColor = radar.speraLineColor = UIColor.grayColor;
        radar.layerFillColor = nil;
        radar.descTextFont = [UIFont systemFontOfSize:10];
        if ([radar respondsToSelector:NSSelectorFromString(@"setLabelMargin:")])
            [radar setValue:@16 forKey:@"labelMargin"];
        radar.perfectNumber = 100;
        chart = radar;
    } else if ([kind isEqual:@"candle"] || [kind isEqual:@"ohlc"]) {
        JHFinancialChart *financial = (id)existing ?: [[JHFinancialChart alloc] initWithFrame:frame];
        NSArray *samples = financialSamples(values);
        financial.contentInsets = UIEdgeInsetsMake(15,15,15,15);
        financial.samples = samples;
        financial.showsVolume = NO;
        financial.showsLatestPrice = NO;
        financial.style = [kind isEqual:@"ohlc"] ? JHFinancialChartStyleOHLC : JHFinancialChartStyleCandlestick;
        financial.visibleRange = NSMakeRange(0,count);
        chart = financial;
    } else {
        JHLineChart *line = (id)existing ?: [[JHLineChart alloc] initWithFrame:frame];
        line.lineChartQuadrantType = JHLineChartQuadrantTypeFirstQuardrant;
        line.valueLineColorArr = palette;
        line.lineWidth = 2;
        line.animationPathWidth = 2;
        line.showPointDescription = NO;
        line.showValueLeadingLine = NO;
        line.showYLevelLine = [kind isEqual:@"axes"];
        if (line.showYLevelLine && [line respondsToSelector:NSSelectorFromString(@"setShowXLevelLine:")]) {
            [line setValue:@YES forKey:@"showXLevelLine"];
            [line setValue:@5 forKey:@"xGridLineCount"];
            line.yGridLineCount = 5;
        }
        if (!existing) line.yLineDataArr = @[@0,@20,@40,@60,@80,@100];
        line.pathCurve = [kind isEqual:@"curve"];
        if ([kind isEqual:@"step"]) line.stepMode = JHLineChartStepModeAfter;
        if ([kind isEqual:@"dash"]) [line setValue:@[@[@6,@3]] forKey:@"lineDashPatterns"];
        line.hasPoint = [kind isEqual:@"points"];
        if (line.hasPoint) {
            line.pointColorArr = palette;
            if ([line respondsToSelector:NSSelectorFromString(@"setMarkerRadius:")])
                [line setValue:@3 forKey:@"markerRadius"];
        }
        line.contentFill = [kind isEqual:@"area"];
        if (line.contentFill) line.contentFillColorArr = @[[UIColor.systemBlueColor colorWithAlphaComponent:0.3]];
        if ([kind isEqual:@"sampled"] && [line respondsToSelector:NSSelectorFromString(@"setMaximumRenderedPoints:")])
            [line setValue:@1200 forKey:@"maximumRenderedPoints"];
        if ([kind isEqual:@"interactive"]) {
            line.enablesViewportInteraction = YES;
            NSMutableArray *xs = [NSMutableArray arrayWithCapacity:count];
            for (NSUInteger i = 0; i < count; i++) [xs addObject:@(i)];
            line.xValues = xs;
            line.xLineDataArr = @[];
        } else {
            line.xLineDataArr = labels;
        }
        line.valueArr = [kind isEqual:@"multi"] ? @[values,reversedValues(values)] : @[values];
        chart = line;
    }
    if ([chart respondsToSelector:NSSelectorFromString(@"setShowsAxes:")])
        [chart setValue:@([kind isEqual:@"axes"]) forKey:@"showsAxes"];
    chart.animationDuration = 0;
    [chart showAnimation];
    return chart;
}

/// Use PNChart's documented rendering entry points. Its scatter update method is a stub.
static UIView *submitPN(NSString *kind, CGRect frame, NSArray<NSNumber *> *values, NSArray *labels, UIView *existing) {
    NSUInteger count = values.count;
    NSArray *palette = @[UIColor.systemBlueColor,UIColor.systemOrangeColor,UIColor.systemGreenColor];
    if ([kind isEqual:@"pie"] || [kind isEqual:@"donut"] || [kind isEqual:@"pieValues"]) {
        NSMutableArray *items = [NSMutableArray arrayWithCapacity:count];
        for (NSUInteger i = 0; i < count; i++)
            [items addObject:[PNPieChartDataItem dataItemWithValue:values[i].doubleValue color:palette[i%3]]];
        Class type = [kind isEqual:@"donut"] ? PNPieChart.class : SolidPie.class;
        PNPieChart *pie = (id)existing ?: [[type alloc] initWithFrame:frame items:items];
        if (existing) [pie updateChartData:items];
        pie.displayAnimated = NO;
        pie.hideValues = ![kind isEqual:@"pieValues"];
        [pie strokeChart];
        return pie;
    }
    if ([kind isEqual:@"radar"]) {
        NSMutableArray *items = [NSMutableArray arrayWithCapacity:count];
        for (NSUInteger i = 0; i < count; i++)
            [items addObject:[PNRadarChartDataItem dataItemWithValue:values[i].doubleValue description:labels[i]]];
        PNRadarChart *radar = [[PNRadarChart alloc] initWithFrame:frame items:items valueDivider:20];
        radar.displayAnimated = NO;
        radar.maxValue = 100;
        radar.plotColor = [UIColor.systemBlueColor colorWithAlphaComponent:0.4];
        radar.fontSize = 10;
        radar.isLabelTouchable = NO;
        [radar strokeChart];
        return radar;
    }
    if ([kind isEqual:@"bar"] || [kind isEqual:@"barValues"]) {
        PNBarChart *bar = (id)existing ?: [[PNBarChart alloc] initWithFrame:frame];
        bar.displayAnimated = NO;
        bar.showLabel = NO;
        bar.isGradientShow = NO;
        bar.isShowNumbers = [kind isEqual:@"barValues"];
        bar.barBackgroundColor = UIColor.clearColor;
        bar.showChartBorder = NO;
        bar.showLevelLine = NO;
        bar.strokeColor = UIColor.systemBlueColor;
        bar.barRadius = 0;
        if (existing) [bar updateChartData:values];
        else {
            bar.xLabels = labels;
            bar.yValues = values;
            [bar strokeChart];
        }
        return bar;
    }
    if ([kind isEqual:@"scatter"]) {
        PNScatterChart *scatter = [[PNScatterChart alloc] initWithFrame:frame];
        scatter.displayAnimated = NO;
        scatter.showLabel = NO;
        [scatter setAxisXWithMinimumValue:0 andMaxValue:count-1 toTicks:5];
        [scatter setAxisYWithMinimumValue:0 andMaxValue:100 toTicks:5];
        [scatter setup];
        PNScatterChartData *data = [PNScatterChartData new];
        data.size = 3;
        data.strokeColor = data.fillColor = UIColor.systemBlueColor;
        data.itemCount = count;
        data.getData = ^PNScatterChartDataItem *(NSUInteger i) {
            return [PNScatterChartDataItem dataItemWithX:i AndWithY:values[i].doubleValue];
        };
        scatter.chartData = @[data];
        return scatter;
    }
    PNLineChart *line = (id)existing ?: [[PNLineChart alloc] initWithFrame:frame];
    line.displayAnimated = NO;
    line.showLabel = [kind isEqual:@"axes"];
    line.showGenYLabels = line.showLabel;
    if (!line.showLabel) line.chartMarginLeft = line.chartMarginRight = 0;
    line.showCoordinateAxis = line.showLabel;
    line.showYGridLines = line.showLabel;
    line.showSmoothLines = [kind isEqual:@"curve"];
    line.yFixedValueMin = 0;
    line.yFixedValueMax = 100;
    if (!existing) line.xLabels = labels;
    NSMutableArray *series = [NSMutableArray array];
    for (NSUInteger s = 0; s < ([kind isEqual:@"multi"] ? 2 : 1); s++) {
        PNLineChartData *data = [PNLineChartData new];
        data.color = palette[s];
        data.itemCount = count;
        data.lineWidth = 2;
        data.inflexionPointStyle = [kind isEqual:@"points"] ? PNLineChartPointStyleCircle : PNLineChartPointStyleNone;
        data.getData = ^PNLineChartDataItem *(NSUInteger i) {
            return [PNLineChartDataItem dataItemWithY:values[s ? count-1-i : i].doubleValue];
        };
        [series addObject:data];
    }
    // The pinned updateChartData: treats each array of CAShapeLayers as a single layer.
    line.chartData = series;
    [line strokeChart];
    return line;
}

/// Both libraries receive the same immutable sequence and matching label strings.
UIView *PeerSubmit(NSString *library, NSString *kind, CGRect frame, NSArray *values, NSArray *labels, UIView *existing) {
    return [library isEqual:@"JH"] ? submitJH(kind,frame,values,labels,existing)
                                   : submitPN(kind,frame,values,labels,existing);
}

/// Exercise the public interactive viewport, including the layout it schedules.
void PeerViewport(UIView *chart, double start, double end) {
    [(JHLineChart *)chart setViewportFromFraction:start toFraction:end];
}

/// Resolve the nearest domain value silently, as in linked charts.
BOOL PeerSelect(UIView *chart, double x) {
    return [(JHLineChart *)chart selectXValue:@(x)];
}
