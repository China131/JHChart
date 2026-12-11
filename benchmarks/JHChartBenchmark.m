#import <UIKit/UIKit.h>
#import <sys/resource.h>
#import "JHChartHeader.h"

typedef void (^JHConfigureChart)(JHChart *);
typedef JHChart *(^JHMakeChart)(CGRect);
typedef JHConfigureChart (^JHMakeData)(NSUInteger, NSUInteger);
typedef void (^JHVisitChartCase)(NSString *, NSUInteger, NSUInteger, JHMakeChart, JHMakeData);

/// Generate repeatable sample values using the same algorithm and inputs in both versions.
static NSArray *Values(NSUInteger count, NSUInteger seed, BOOL signedValues) {
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) {
        NSInteger value = ((i * 37 + seed * 13) % 97) + 1;
        [values addObject:@(signedValues ? value - 48 : value)];
    }
    return values;
}

/// Build X-axis ticks, group names, and axis titles.
static NSArray *Labels(NSUInteger count) {
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) [labels addObject:[NSString stringWithFormat:@"%lu", (unsigned long)i + 1]];
    return labels;
}

/// Build one to three line series and retain point, text, and guide line options.
static JHMakeData LineData(JHLineChartQuadrantType quadrant) {
    return ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
        BOOL negativeX = quadrant == JHLineChartQuadrantTypeFirstAndSecondQuardrant || quadrant == JHLineChartQuadrantTypeAllQuardrant;
        BOOL negativeY = quadrant == JHLineChartQuadrantTypeFirstAndFouthQuardrant || quadrant == JHLineChartQuadrantTypeAllQuardrant;
        NSArray *ticks = Labels(count);
        NSArray *x = negativeX ? @[[ticks subarrayWithRange:NSMakeRange(0, count / 2)],
                                   [ticks subarrayWithRange:NSMakeRange(count / 2, count - count / 2)]] : ticks;
        NSArray *values = @[Values(count, seed, negativeY), Values(count, seed + 3, negativeY), Values(count, seed + 6, negativeY)];
        return ^(JHChart *base) {
            JHLineChart *chart = (JHLineChart *)base;
            chart.xLineDataArr = x;
            chart.valueArr = values;
        };
    };
}

/// Prepare alternating datasets in advance so timing covers only chart work.
static JHMakeData ColumnData(BOOL signedValues) {
    return ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
        NSMutableArray *values = [NSMutableArray arrayWithCapacity:count];
        NSMutableArray *overlay = [NSMutableArray arrayWithCapacity:count];
        NSArray *categories = Labels(count);
        for (NSUInteger i = 0; i < count; i++) {
            NSUInteger a = (i * 11 + seed) % 60 + 1;
            NSInteger segment = (NSInteger)(a / 2 + 1) * (signedValues ? -1 : 1);
            [values addObject:@[@[@(a), @(segment)], @(a / 3 + 1)]];
            [overlay addObject:@(a + 5)];
        }
        return ^(JHChart *base) {
            JHColumnChart *chart = (JHColumnChart *)base;
            chart.valueArr = values;
            chart.xShowInfoText = categories;
            chart.lineValueArray = overlay;
        };
    };
}

/// Use the same data for pie and donut charts to compare their slice implementations.
static JHMakeData const SliceData = ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
    NSArray *values = Values(count, seed, NO);
    NSArray *names = Labels(count);
    return ^(JHChart *base) {
        if ([base isKindOfClass:JHPieChart.class]) {
            JHPieChart *chart = (JHPieChart *)base;
            chart.valueArr = values;
            chart.descArr = names;
        } else {
            JHRingChart *chart = (JHRingChart *)base;
            chart.valueDataArr = values;
            chart.segmentTitles = names;
        }
    };
};

/// Use three radar datasets spanning every dimension.
static JHMakeData const RadarData = ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
    NSArray *names = Labels(count);
    NSArray *values = @[Values(count, seed, NO), Values(count, seed + 1, NO), Values(count, seed + 2, NO)];
    return ^(JHChart *base) {
        JHRadarChart *chart = (JHRadarChart *)base;
        chart.valueDescArray = names;
        chart.valueDataArray = values;
    };
};

/// Use three scatter colors and preserve overlap and draw order.
static JHMakeData const ScatterData = ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) {
        CGPoint point = CGPointMake((i * 33 % 991) / 10.0, (i * 73 + seed * 17) % 99 + 1);
        [values addObject:[NSValue valueWithCGPoint:point]];
    }
    return ^(JHChart *base) { ((JHScatterChart *)base).valueDataArray = values; };
};

/// Include multiline text, subcells, and numeric values in the table.
static JHMakeData const TableData = ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) {
        NSString *name = [NSString stringWithFormat:@"Item %lu", (unsigned long)i + seed];
        NSString *description = i % 4 ? @"Available" : @"Inventory pending inspection and delivery confirmation";
        [values addObject:@[name, @[@"East", @"West"], @(i + seed), description]];
    }
    return ^(JHChart *base) { ((JHTableChart *)base).dataArr = values; };
};

/// Use sparse X-axis ticks while sampling the whole waveform.
static JHMakeData const WaveData = ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
    NSArray *values = Values(count, seed, YES);
    return ^(JHChart *base) { ((JHWaveChart *)base).valueDataArr = values; };
};

/// Finish drawing sublayer bitmaps before rendering the layer tree.
static void DisplayChildLayers(CALayer *layer) {
    for (CALayer *child in layer.sublayers) {
        [child displayIfNeeded];
        DisplayChildLayers(child);
    }
}

/// Flush UIKit layout and drawing. At an explicit scale, flush each sublayer as well.
static void DrawViewportAtScale(UIView *view, CGFloat scale) {
    [view layoutIfNeeded];
    [view.layer displayIfNeeded];
    if (scale > 0) DisplayChildLayers(view.layer);
    UIGraphicsBeginImageContextWithOptions(view.bounds.size, NO, scale > 0 ? scale : 2);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextTranslateCTM(context, -view.bounds.origin.x, -view.bounds.origin.y);
    [view.layer renderInContext:context];
    UIGraphicsEndImageContext();
}

/// Keep the standard scenarios' 2× bitmap scale.
static void DrawViewport(UIView *view) {
    DrawViewportAtScale(view, 0);
}

/// Count Core Animation layers in the chart tree.
static NSUInteger LayerCount(CALayer *root) {
    NSUInteger count = 1;
    for (CALayer *child in root.sublayers) count += LayerCount(child);
    return count;
}

/// Count UIKit views in the chart tree.
static NSUInteger ViewCount(UIView *root) {
    NSUInteger count = 1;
    for (UIView *child in root.subviews) count += ViewCount(child);
    return count;
}

/// Find the UIScrollView used by the bar chart.
static UIScrollView *ChartScrollView(JHChart *chart) {
    for (UIView *child in chart.subviews) {
        if ([child isKindOfClass:UIScrollView.class]) return (UIScrollView *)child;
    }
    return nil;
}

/// Return the pth percentile of the sorted samples.
static double Percentile(NSArray<NSNumber *> *times, double p) {
    if (!times.count) return NAN;
    NSArray<NSNumber *> *ordered = [times sortedArrayUsingSelector:@selector(compare:)];
    NSUInteger index = MAX(1, (NSUInteger)ceil(ordered.count * p)) - 1;
    return ordered[index].doubleValue;
}

/// Record initial draw, data refresh, and scroll frame times for the given data size.
static void Measure(NSString *name, NSUInteger count, NSUInteger samples, JHMakeChart makeChart, JHMakeData makeData,
                    CGRect bounds, CGFloat scale) {
    NSArray<JHConfigureChart> *inputs = @[makeData(count, 1), makeData(count, 2)];
    NSMutableArray *first = [NSMutableArray array];
    NSMutableArray *refresh = [NSMutableArray array];
    NSMutableArray *scrollTimes = [NSMutableArray array];
    NSUInteger layers = 0, views = 0;
    for (NSUInteger i = 0; i < samples + 2; i++) {
        @autoreleasepool {
            CFTimeInterval start = CACurrentMediaTime();
            JHChart *chart = makeChart(bounds);
            chart.animationDuration = 0;
            if (scale > 0) chart.contentScaleFactor = scale;
            inputs[0](chart);
            [chart showAnimation];
            DrawViewportAtScale(chart, scale);
            double firstTime = (CACurrentMediaTime() - start) * 1000;
            if (scale > 0) [CATransaction flush];

            start = CACurrentMediaTime();
            inputs[1](chart);
            [chart showAnimation];
            DrawViewportAtScale(chart, scale);
            double refreshTime = (CACurrentMediaTime() - start) * 1000;
            if (scale > 0) [CATransaction flush];

            if (i >= 2) {
                [first addObject:@(firstTime)];
                [refresh addObject:@(refreshTime)];
                UIScrollView *scroll = ChartScrollView(chart);
                CGFloat maximumX = MAX(0, scroll.contentSize.width - scroll.bounds.size.width);
                CGFloat maximumY = MAX(0, scroll.contentSize.height - scroll.bounds.size.height);
                if (maximumX || maximumY) {
                    CGFloat offset = (i % 7 + 1) / 8.0;
                    start = CACurrentMediaTime();
                    scroll.contentOffset = CGPointMake(maximumX * offset, maximumY * offset);
                    DrawViewportAtScale(chart, scale);
                    [scrollTimes addObject:@((CACurrentMediaTime() - start) * 1000)];
                }
                layers = MAX(layers, LayerCount(chart.layer));
                views = MAX(views, ViewCount(chart));
            }
        }
        if (scale > 0) [CATransaction flush];
    }
    printf("%s,%lu,%.3f,%.3f,%.3f,%.3f,%.3f,%lu,%lu\n", name.UTF8String, (unsigned long)count,
           Percentile(first, .50), Percentile(first, .95), Percentile(refresh, .50), Percentile(refresh, .95),
           Percentile(scrollTimes, .95), (unsigned long)layers, (unsigned long)views);
    fflush(stdout);
}

/// Build a single-quadrant or multi-quadrant line chart.
static JHMakeChart LineChart(JHLineChartQuadrantType quadrant, BOOL curved) {
    return ^JHChart *(CGRect rect) {
        JHLineChart *chart = [[JHLineChart alloc] initWithFrame:rect];
        chart.lineChartQuadrantType = quadrant;
        chart.pathCurve = curved;
        chart.showYLevelLine = YES;
        return chart;
    };
}

/// Use translucent markers of different colors to exercise overlapping compositing.
static JHChart *LineChartWithTranslucentMarkers(CGRect rect) {
    JHLineChart *chart = (JHLineChart *)LineChart(JHLineChartQuadrantTypeAllQuardrant, YES)(rect);
    chart.pointColorArr = @[[UIColor.orangeColor colorWithAlphaComponent:0.45],
                            [UIColor.blueColor colorWithAlphaComponent:0.45],
                            [UIColor.greenColor colorWithAlphaComponent:0.45]];
    return chart;
}

/// Build a horizontal or vertical bar chart with an overlaid line series.
static JHMakeChart ColumnChart(JHColumnChartOrientation orientation) {
    return ^JHChart *(CGRect rect) {
        JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:rect];
        chart.orientation = orientation;
        chart.isShowLineChart = YES;
        return chart;
    };
}

/// Build a donut chart in the requested style.
static JHMakeChart RingChart(JHRingChartLabelPosition position) {
    return ^JHChart *(CGRect rect) {
        JHRingChart *chart = [[JHRingChart alloc] initWithFrame:rect];
        chart.labelPosition = position;
        return chart;
    };
}

/// Build a table with fixed or content-based row heights.
static JHMakeChart TableChart(BOOL automatic) {
    return ^JHChart *(CGRect rect) {
        JHTableChart *chart = [[JHTableChart alloc] initWithFrame:rect];
        chart.automaticallySizesRows = automatic;
        chart.colTitleArr = @[@"Item", @"Region", @"Count", @"Details"];
        return chart;
    };
}

/// Time only main-thread work before submitting the animation to Core Animation.
static void MeasureAnimation(NSString *name, NSUInteger count, NSUInteger samples, JHMakeChart makeChart, JHMakeData makeData) {
    JHConfigureChart input = makeData(count, 1);
    NSMutableArray *times = [NSMutableArray array];
    for (NSUInteger i = 0; i < samples + 2; i++) {
        @autoreleasepool {
            JHChart *chart = makeChart(CGRectMake(0, 0, 390, 320));
            chart.animationDuration = .3;
            CFTimeInterval start = CACurrentMediaTime();
            input(chart);
            [chart showAnimation];
            [chart layoutIfNeeded];
            if (i >= 2) [times addObject:@((CACurrentMediaTime() - start) * 1000)];
            [chart clear];
        }
    }
    printf("%s,%lu,%.3f,%.3f\n", name.UTF8String, (unsigned long)count, Percentile(times, .50), Percentile(times, .95));
}

/// Compare common charts with explicit animations and report sequential pie animation separately.
static void RunAnimations(NSUInteger samples) {
    puts("chart,items,animation_setup_p50_ms,animation_setup_p95_ms");
    MeasureAnimation(@"line", 1000, samples, LineChart(JHLineChartQuadrantTypeFirstQuardrant, YES),
                     LineData(JHLineChartQuadrantTypeFirstQuardrant));
    MeasureAnimation(@"column", 500, samples, ColumnChart(JHColumnChartOrientationVertical), ColumnData(NO));
    MeasureAnimation(@"bar-horizontal", 500, samples, ColumnChart(JHColumnChartOrientationHorizontal), ColumnData(YES));
    MeasureAnimation(@"pie-parallel", 240, samples, ^JHChart *(CGRect r) { return [[JHPieChart alloc] initWithFrame:r]; }, SliceData);
    MeasureAnimation(@"pie-ordered", 240, samples, ^JHChart *(CGRect r) {
        JHPieChart *chart = [[JHPieChart alloc] initWithFrame:r];
        chart.animationType = JHPieChartAnimationByOrder;
        return chart;
    }, SliceData);
    MeasureAnimation(@"ring", 240, samples, RingChart(JHRingChartLabelPositionOutside), SliceData);
    MeasureAnimation(@"wave", 4000, samples, ^JHChart *(CGRect r) { return [[JHWaveChart alloc] initWithFrame:r]; }, WaveData);
}

/// Scroll through the entire list and back, recording tail latency for incremental offscreen drawing and resource limits.
static void MeasureScrollSweep(NSString *name, JHColumnChartOrientation orientation, BOOL signedValues, NSUInteger passes) {
    NSUInteger groups = 500;
    JHChart *chart = ColumnChart(orientation)(CGRectMake(0, 0, 390, 320));
    chart.animationDuration = 0;
    ColumnData(signedValues)(groups, 1)(chart);
    [chart showAnimation];
    DrawViewport(chart);

    UIScrollView *scroll = ChartScrollView(chart);
    CGFloat maximumX = MAX(0, scroll.contentSize.width - CGRectGetWidth(scroll.bounds));
    CGFloat maximumY = MAX(0, scroll.contentSize.height - CGRectGetHeight(scroll.bounds));
    NSUInteger steps = (NSUInteger)ceil(MAX(maximumX, maximumY) / 72.0);
    if (!steps) return;
    NSMutableArray<NSNumber *> *times = [NSMutableArray arrayWithCapacity:passes * steps * 2];
    NSUInteger layers = LayerCount(chart.layer), views = ViewCount(chart), overBudget = 0;
    double maximum = 0;
    for (NSUInteger pass = 0; pass < passes; pass++) {
        for (NSUInteger i = 1; i <= steps * 2; i++) {
            @autoreleasepool {
                CGFloat position = (i <= steps ? i : steps * 2 - i) / (CGFloat)steps;
                CFTimeInterval start = CACurrentMediaTime();
                scroll.contentOffset = CGPointMake(maximumX * position, maximumY * position);
                DrawViewport(chart);
                double elapsed = (CACurrentMediaTime() - start) * 1000;
                [times addObject:@(elapsed)];
                if (elapsed > 1000.0 / 60) overBudget++;
                maximum = MAX(maximum, elapsed);
                layers = MAX(layers, LayerCount(chart.layer));
                views = MAX(views, ViewCount(chart));
            }
        }
    }
    printf("%s,%lu,%lu,%.3f,%.3f,%.3f,%.3f,%lu,%lu,%lu\n", name.UTF8String, (unsigned long)groups,
           (unsigned long)times.count, Percentile(times, .50), Percentile(times, .95), Percentile(times, .99),
           maximum, (unsigned long)overBudget, (unsigned long)layers, (unsigned long)views);
}

/// Time full-height queries for first measurement, repeated requests, and relayout after narrowing.
static void RunTableHeights(NSUInteger samples) {
    const NSUInteger rows = 2000;
    JHConfigureChart input = TableData(rows, 1);
    NSMutableArray *first = [NSMutableArray array], *repeat = [NSMutableArray array], *resized = [NSMutableArray array];
    for (NSUInteger i = 0; i < samples + 2; i++) {
        @autoreleasepool {
            JHTableChart *chart = (JHTableChart *)TableChart(YES)(CGRectMake(0, 0, 390, 320));
            input(chart);
            CFTimeInterval start = CACurrentMediaTime();
            CGFloat height = [chart heightFromThisDataSource];
            double firstMs = (CACurrentMediaTime() - start) * 1000;
            start = CACurrentMediaTime();
            CGFloat identicalHeight = [chart heightFromThisDataSource];
            double repeatMs = (CACurrentMediaTime() - start) * 1000;
            chart.bounds = CGRectMake(0, 0, 270, 320);
            start = CACurrentMediaTime();
            CGFloat narrowHeight = [chart heightFromThisDataSource];
            double resizedMs = (CACurrentMediaTime() - start) * 1000;
            if (height != identicalHeight || narrowHeight < height) abort();
            if (i >= 2) {
                [first addObject:@(firstMs)];
                [repeat addObject:@(repeatMs)];
                [resized addObject:@(resizedMs)];
            }
        }
    }
    puts("rows,first_p50_ms,first_p95_ms,repeat_p50_ms,repeat_p95_ms,resize_p50_ms,resize_p95_ms");
    printf("%lu,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f\n", (unsigned long)rows, Percentile(first, .50),
           Percentile(first, .95), Percentile(repeat, .50), Percentile(repeat, .95), Percentile(resized, .50), Percentile(resized, .95));
}

/// Embed the full-height table in an outer scroll view and composite only the current viewport's bitmap.
static void DrawEmbeddedTable(UIScrollView *scroll, JHTableChart *table) {
    [table layoutIfNeeded];
    [table.layer displayIfNeeded];
    for (UIView *child in table.subviews) [child.layer displayIfNeeded];
    DrawViewport(scroll);
}

/// Check the grid line in the middle of the viewport to catch blank snapshots.
static BOOL EmbeddedTableHasInk(UIScrollView *scroll, JHTableChart *table) {
    uint8_t pixels[8 * 8 * 4] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(pixels, 8, 8, 8, 8 * 4, rgb,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    if (!bitmap) return NO;
    CGContextTranslateCTM(bitmap, 0, 8);
    CGContextScaleCTM(bitmap, 1, -1);
    CGContextTranslateCTM(bitmap, 4 - table.beginSpace, -CGRectGetMidY(scroll.bounds));
    [scroll.layer renderInContext:bitmap];
    CGContextRelease(bitmap);
    for (NSUInteger index = 3; index < sizeof(pixels); index += 4) {
        if (pixels[index]) return YES;
    }
    return NO;
}

/// Time initial rendering and continuous scrolling between endpoints separately and confirm both ends actually render.
static void RunEmbeddedTable(NSUInteger passes, NSUInteger rows) {
    CGRect viewport = CGRectMake(0, 0, 390, 320);
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:viewport];
    scroll.showsVerticalScrollIndicator = NO;
    scroll.showsHorizontalScrollIndicator = NO;
    JHTableChart *table = (JHTableChart *)TableChart(YES)(viewport);
    TableData(rows, 1)(table);
    CGRect frame = viewport;
    frame.size.height = [table heightFromThisDataSource];
    table.frame = frame;
    scroll.contentSize = frame.size;
    [scroll addSubview:table];

    CFTimeInterval start = CACurrentMediaTime();
    [table showAnimation];
    DrawEmbeddedTable(scroll, table);
    double firstMs = (CACurrentMediaTime() - start) * 1000;
    BOOL firstVisible = EmbeddedTableHasInk(scroll, table), endVisible = NO;

    NSMutableArray<NSNumber *> *times = [NSMutableArray array];
    CGFloat end = MAX(0, frame.size.height - CGRectGetHeight(viewport));
    NSUInteger steps = MAX(1, (NSUInteger)ceil(end / 72.0));
    for (NSUInteger pass = 0; pass < passes; pass++) {
        for (NSUInteger i = 1; i <= steps * 2; i++) {
            @autoreleasepool {
                CGFloat position = (i <= steps ? i : steps * 2 - i) / (CGFloat)steps;
                start = CACurrentMediaTime();
                scroll.contentOffset = CGPointMake(0, end * position);
                DrawEmbeddedTable(scroll, table);
                [times addObject:@((CACurrentMediaTime() - start) * 1000)];
                if (i == steps) endVisible = EmbeddedTableHasInk(scroll, table);
            }
        }
    }
    puts("rows,content_height_pt,steps,first_ms,scroll_p50_ms,scroll_p95_ms,scroll_p99_ms,first_visible,last_visible");
    printf("%lu,%.1f,%lu,%.3f,%.3f,%.3f,%.3f,%d,%d\n", (unsigned long)rows, frame.size.height,
           (unsigned long)times.count, firstMs, Percentile(times, .50), Percentile(times, .95),
           Percentile(times, .99), firstVisible, endVisible);
}

/// Time main-thread setup for repeated identical submissions and for changed data separately.
static void MeasureRepeatedRefresh(NSString *name, NSUInteger count, NSUInteger samples, JHMakeChart makeChart,
                                   JHMakeData makeData, BOOL change) {
    JHChart *chart = makeChart(CGRectMake(0, 0, 390, 320));
    chart.animationDuration = 0;
    NSArray<JHConfigureChart> *inputs = @[makeData(count, 1), makeData(count, 2)];
    inputs[0](chart);
    [chart showAnimation];
    DrawViewport(chart);
    NSMutableArray *setup = [NSMutableArray array], *total = [NSMutableArray array];
    for (NSUInteger i = 0; i < samples + 2; i++) {
        @autoreleasepool {
            CFTimeInterval start = CACurrentMediaTime();
            inputs[change ? i % 2 : 0](chart);
            [chart showAnimation];
            [chart layoutIfNeeded];
            double setupMs = (CACurrentMediaTime() - start) * 1000;
            DrawViewport(chart);
            double totalMs = (CACurrentMediaTime() - start) * 1000;
            if (i >= 2) {
                [setup addObject:@(setupMs)];
                [total addObject:@(totalMs)];
            }
        }
    }
    printf("%s,%lu,%s,%.3f,%.3f,%.3f,%.3f\n", name.UTF8String, (unsigned long)count, change ? "changing" : "unchanged",
           Percentile(setup, .50), Percentile(setup, .95), Percentile(total, .50), Percentile(total, .95));
}

/// Cover common charts that submit static data through their original APIs.
static void RunRepeatedRefresh(NSUInteger samples) {
    puts("chart,items,data,setup_p50_ms,setup_p95_ms,total_p50_ms,total_p95_ms");
    for (NSUInteger mode = 0; mode < 2; mode++) {
        BOOL change = mode == 1;
        MeasureRepeatedRefresh(@"line", 1000, samples, LineChart(JHLineChartQuadrantTypeFirstQuardrant, NO),
                               LineData(JHLineChartQuadrantTypeFirstQuardrant), change);
        MeasureRepeatedRefresh(@"column", 500, samples, ColumnChart(JHColumnChartOrientationVertical), ColumnData(NO), change);
        MeasureRepeatedRefresh(@"pie", 240, samples, ^JHChart *(CGRect r) { return [[JHPieChart alloc] initWithFrame:r]; },
                               SliceData, change);
        MeasureRepeatedRefresh(@"ring", 240, samples, RingChart(JHRingChartLabelPositionOutside), SliceData, change);
        MeasureRepeatedRefresh(@"radar", 72, samples, ^JHChart *(CGRect r) { return [[JHRadarChart alloc] initWithFrame:r]; },
                               RadarData, change);
        MeasureRepeatedRefresh(@"scatter", 4000, samples, ^JHChart *(CGRect r) {
            JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:r];
            chart.xLineDataArray = @[@0, @20, @40, @60, @80, @100];
            chart.levelEnable = YES;
            chart.levelValueArray = @[@33, @66];
            chart.levelColorArray = @[UIColor.greenColor, UIColor.orangeColor, UIColor.blueColor];
            return chart;
        }, ScatterData, change);
        MeasureRepeatedRefresh(@"table", 400, samples, TableChart(YES), TableData, change);
        MeasureRepeatedRefresh(@"wave", 4000, samples, ^JHChart *(CGRect r) { return [[JHWaveChart alloc] initWithFrame:r]; },
                               WaveData, change);
    }
}

/// Share the same chart, layout, and data between offscreen and live-window benchmarks.
static void VisitChartCases(JHVisitChartCase run) {
    run(@"line-positive", 30, 1000, LineChart(JHLineChartQuadrantTypeFirstQuardrant, NO), LineData(JHLineChartQuadrantTypeFirstQuardrant));
    run(@"line-negative-x", 30, 1000, LineChart(JHLineChartQuadrantTypeFirstAndSecondQuardrant, NO), LineData(JHLineChartQuadrantTypeFirstAndSecondQuardrant));
    run(@"line-negative-y", 30, 1000, LineChart(JHLineChartQuadrantTypeFirstAndFouthQuardrant, YES), LineData(JHLineChartQuadrantTypeFirstAndFouthQuardrant));
    run(@"line-four-quadrants", 30, 1000, LineChart(JHLineChartQuadrantTypeAllQuardrant, YES), LineData(JHLineChartQuadrantTypeAllQuardrant));
    run(@"line-translucent", 30, 1000, ^JHChart *(CGRect r) { return LineChartWithTranslucentMarkers(r); },
        LineData(JHLineChartQuadrantTypeAllQuardrant));
    run(@"line-dual-axis", 30, 1000, ^JHChart *(CGRect r) {
        JHLineChart *chart = [[JHLineChart alloc] initWithFrame:r];
        chart.showDoubleYLevelLine = YES;
        chart.showYLevelLine = YES;
        chart.contentFill = YES;
        chart.showXDescVertical = YES;
        return chart;
    }, ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
        NSArray *left = Values(count, seed, NO), *right = Values(count, seed + 1, NO), *ticks = Labels(count);
        return ^(JHChart *base) {
            JHLineChart *chart = (JHLineChart *)base;
            chart.xLineDataArr = ticks;
            chart.valueArr = @[left];
            chart.valueBaseRightYLineArray = @[right];
        };
    });
    run(@"column", 18, 500, ColumnChart(JHColumnChartOrientationVertical), ColumnData(NO));
    run(@"bar-horizontal", 18, 500, ColumnChart(JHColumnChartOrientationHorizontal), ColumnData(NO));
    run(@"bar-signed", 18, 500, ColumnChart(JHColumnChartOrientationHorizontal), ColumnData(YES));
    run(@"pie", 8, 240, ^JHChart *(CGRect r) { return [[JHPieChart alloc] initWithFrame:r]; }, SliceData);
    run(@"ring-outside", 8, 240, RingChart(JHRingChartLabelPositionOutside), SliceData);
    run(@"ring-legend", 8, 240, RingChart(JHRingChartLabelPositionBelow), SliceData);
    run(@"ring-hidden", 8, 240, RingChart(JHRingChartLabelPositionHidden), SliceData);
    run(@"radar", 6, 72, ^JHChart *(CGRect r) { return [[JHRadarChart alloc] initWithFrame:r]; }, RadarData);
    run(@"scatter", 80, 4000, ^JHChart *(CGRect r) {
        JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:r];
        chart.xLineDataArray = @[@0, @20, @40, @60, @80, @100];
        chart.levelEnable = YES;
        chart.levelValueArray = @[@33, @66];
        chart.levelColorArray = @[UIColor.greenColor, UIColor.orangeColor, UIColor.blueColor];
        return chart;
    }, ScatterData);
    run(@"table-fixed", 12, 400, TableChart(NO), TableData);
    run(@"table-auto", 12, 400, TableChart(YES), TableData);
    run(@"wave-up", 80, 4000, ^JHChart *(CGRect r) { return [[JHWaveChart alloc] initWithFrame:r]; }, WaveData);
    run(@"wave-signed", 80, 4000, ^JHChart *(CGRect r) {
        return [[JHWaveChart alloc] initWithFrame:r andType:JHWaveChartUpAndDownType];
    }, WaveData);
}

/// Keep the same data points and add an X-axis tick for every sample.
static void VisitDenseAxisCases(JHVisitChartCase run) {
    VisitChartCases(^(NSString *name, NSUInteger typical, NSUInteger dense, JHMakeChart makeChart, JHMakeData makeData) {
        BOOL numericAxis = [name isEqualToString:@"scatter"];
        if (!numericAxis && ![name hasPrefix:@"wave-"]) return;
        run([name stringByAppendingString:@"-dense-axis"], typical, dense, makeChart,
            ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
                JHConfigureChart configure = makeData(count, seed);
                NSMutableArray *ticks = [NSMutableArray arrayWithCapacity:count];
                for (NSUInteger i = 0; i < count; i++) {
                    NSString *text = numericAxis ? [NSString stringWithFormat:@"%.3f", 100.0 * i / MAX(1, count - 1)] :
                        [NSString stringWithFormat:@"T%lu s", (unsigned long)i];
                    [ticks addObject:text];
                }
                return ^(JHChart *chart) {
                    configure(chart);
                    if (numericAxis) ((JHScatterChart *)chart).xLineDataArray = ticks;
                    else ((JHWaveChart *)chart).xLineDataArr = ticks;
                };
            });
    });
}

/// Measure translucent scatter points with repeated positions, contiguous positions, local clusters, and small radii.
static void VisitScatterBlendCases(JHVisitChartCase run) {
    for (NSString *variant in @[@"scatter-translucent", @"scatter-translucent-continuous",
                                @"scatter-translucent-clustered", @"scatter-translucent-small"]) {
        BOOL small = [variant hasSuffix:@"-small"];
        BOOL clustered = [variant hasSuffix:@"-clustered"];
        BOOL continuous = clustered || [variant hasSuffix:@"-continuous"];
        run(variant, 4000, 16000, ^JHChart *(CGRect rect) {
            JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:rect];
            chart.xLineDataArray = @[@0, @20, @40, @60, @80, @100];
            chart.levelEnable = YES;
            chart.levelValueArray = @[@33, @66];
            chart.levelColorArray = @[[UIColor.greenColor colorWithAlphaComponent:0.5],
                                      [UIColor.orangeColor colorWithAlphaComponent:0.5],
                                      [UIColor.blueColor colorWithAlphaComponent:0.5]];
            if (small) chart.maxRadius = 1.5;
            return chart;
        }, ^JHConfigureChart(NSUInteger count, NSUInteger seed) {
            if (!continuous) return ScatterData(count, seed);
            NSMutableArray *points = [NSMutableArray arrayWithCapacity:count];
            for (NSUInteger i = 0; i < count; i++) {
                double x = fmod(i * 0.61803398875 + seed * 0.23, 1) * 100;
                double yFraction = fmod(i * 0.75487766625 + seed * 0.17, 1);
                double y = clustered ? 85 + yFraction * 14 : 1 + yFraction * 99;
                [points addObject:[NSValue valueWithCGPoint:CGPointMake(x, y)]];
            }
            return ^(JHChart *chart) { ((JHScatterChart *)chart).valueDataArray = points; };
        });
    }
}

@interface JHChartFrameBenchmark : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) JHChart *chart;
@property (nonatomic, copy) NSString *scenario;
@property (nonatomic, copy) NSArray<JHConfigureChart> *inputs;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *gaps;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *updates;
@property (nonatomic) NSUInteger samples;
@property (nonatomic) NSUInteger items;
@property (nonatomic) NSUInteger frame;
@property (nonatomic) NSUInteger longGaps;
@property (nonatomic) CFTimeInterval lastCallback;
@property (nonatomic) double warmCPUTime;
@end

/// Sum user and system CPU time across all threads in this process.
static double ProcessCPUTime(void) {
    struct rusage usage;
    if (getrusage(RUSAGE_SELF, &usage)) return NAN;
    return usage.ru_utime.tv_sec + usage.ru_stime.tv_sec +
           (usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1000000.0;
}

@implementation JHChartFrameBenchmark
/// Mount the chart in a live window to measure display refresh callbacks and main-thread work.
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    NSArray<NSString *> *arguments = NSProcessInfo.processInfo.arguments;
    self.samples = MAX(1, arguments[1].integerValue);
    self.scenario = arguments.count > 3 ? arguments[3] : @"line";
    self.window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 400, 340)];
    UIViewController *controller = [UIViewController new];
    controller.view.backgroundColor = UIColor.whiteColor;
    self.window.rootViewController = controller;
    NSString *selected = [@[@"idle", @"line"] containsObject:self.scenario] ? @"line-four-quadrants" : self.scenario;
    JHVisitChartCase selectCase = ^(NSString *name, NSUInteger typical, NSUInteger dense, JHMakeChart makeChart, JHMakeData makeData) {
        if (![name isEqualToString:selected]) return;
        self.items = arguments.count > 4 ? MAX(1, arguments[4].integerValue) : dense;
        self.chart = makeChart(CGRectMake(0, 0, 390, 320));
        self.inputs = @[makeData(self.items, 1), makeData(self.items, 2)];
    };
    if ([selected hasPrefix:@"scatter-translucent"]) VisitScatterBlendCases(selectCase);
    else if ([selected hasSuffix:@"-dense-axis"]) VisitDenseAxisCases(selectCase);
    else VisitChartCases(selectCase);
    if (!self.chart) {
        fprintf(stderr, "Unknown chart case: %s\n", self.scenario.UTF8String);
        exit(2);
    }
    self.chart.animationDuration = 0;
    [controller.view addSubview:self.chart];
    self.gaps = [NSMutableArray array];
    self.updates = [NSMutableArray array];
    self.inputs[0](self.chart);
    [self.chart showAnimation];
    [self.window makeKeyAndVisible];
    CADisplayLink *link = [CADisplayLink displayLinkWithTarget:self selector:@selector(sampleFrame:)];
    link.preferredFramesPerSecond = 60;
    [link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    return YES;
}

/// Record callback intervals and data refresh times after the window starts up.
- (void)sampleFrame:(CADisplayLink *)link {
    self.frame++;
    CFTimeInterval start = CACurrentMediaTime();
    if (![self.scenario isEqualToString:@"idle"]) {
        self.inputs[self.frame % 2](self.chart);
        [self.chart showAnimation];
        [self.chart layoutIfNeeded];
    }
    double updateMs = (CACurrentMediaTime() - start) * 1000;
    if (self.frame == 60) self.warmCPUTime = ProcessCPUTime();
    if (self.frame > 60) {
        double gapMs = (start - self.lastCallback) * 1000;
        [self.gaps addObject:@(gapMs)];
        [self.updates addObject:@(updateMs)];
        if (gapMs > 25) self.longGaps++;
    }
    self.lastCallback = start;
    if (self.gaps.count == self.samples) {
        [link invalidate];
        double cpuPerCallback = (ProcessCPUTime() - self.warmCPUTime) * 1000 / self.samples;
        puts("scenario,items,scale,samples,gap_p50_ms,gap_p95_ms,gap_p99_ms,gaps_over_25ms,update_p95_ms,cpu_ms_per_callback");
        printf("%s,%lu,%.1f,%lu,%.3f,%.3f,%.3f,%lu,%.3f,%.3f\n", self.scenario.UTF8String,
               (unsigned long)self.items, self.chart.contentScaleFactor, (unsigned long)self.samples, Percentile(self.gaps, .50), Percentile(self.gaps, .95),
               Percentile(self.gaps, .99), (unsigned long)self.longGaps, Percentile(self.updates, .95), cpuPerCallback);
        exit(0);
    }
}
@end

#if __has_include("JHVolumeProfileChart.h")
/// Repeatedly zoom or submit the same data and record main-thread time.
static void MeasureFeature(NSString *name, NSUInteger samples, NSUInteger items, void (^update)(NSUInteger)) {
    NSMutableArray<NSNumber *> *times = [NSMutableArray arrayWithCapacity:samples];
    for (NSUInteger i = 0; i < samples + 4; i++) {
        @autoreleasepool {
            CFTimeInterval start = CACurrentMediaTime();
            update(i);
            double elapsed = (CACurrentMediaTime() - start) * 1000;
            if (i >= 4) [times addObject:@(elapsed)];
        }
    }
    printf("%s,%lu,%lu,%.3f,%.3f\n", name.UTF8String, (unsigned long)items, (unsigned long)samples,
           Percentile(times, 0.50), Percentile(times, 0.95));
}

/// Measure rolling windows, bar relayout, volume binning, and density estimation at typical dense chart sizes.
static void RunFeatureBenchmarks(NSUInteger samples) {
    CGRect bounds = CGRectMake(0, 0, 390, 320);
    puts("scenario,items,samples,p50_ms,p95_ms");
    JHLineChart *line = [[JHLineChart alloc] initWithFrame:bounds];
    NSUInteger lineCount = 100000;
    NSMutableArray *x = [NSMutableArray arrayWithCapacity:lineCount];
    for (NSUInteger i = 0; i < lineCount; i++) [x addObject:@(i * 60 + i % 7)];
    line.xValues = x;
    line.xLineDataArr = @[];
    line.valueArr = @[Values(lineCount, 1, NO), Values(lineCount, 4, NO)];
    line.enablesViewportInteraction = YES;
    line.animationDuration = 0;
    line.showPointDescription = NO;
    line.showValueLeadingLine = NO;
    line.hasPoint = NO;
    [line showAnimation];
    MeasureFeature(@"line-pan-1-percent", samples, lineCount, ^(NSUInteger step) {
        double start = 0.25 + (step % 80) / 200.0;
        [line setViewportFromFraction:start toFraction:start + 0.01];
        [line layoutIfNeeded];
        [line.layer displayIfNeeded];
    });
    MeasureFeature(@"line-zoom-dense", samples, lineCount, ^(NSUInteger step) {
        [line setViewportFromFraction:0.02 toFraction:0.65 + (step % 10) * 0.03];
        [line layoutIfNeeded];
        [line.layer displayIfNeeded];
    });

    // The readout and viewport components were introduced in the same release. Older versions can still run the other benchmarks.
#if __has_include("JHChartViewportView.h")
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:bounds];
    scatter.xLineDataArray = @[@0, @100];
    ScatterData(lineCount, 1)(scatter);
    [scatter showAnimation];
    MeasureFeature(@"scatter-inspect", samples, lineCount, ^(NSUInteger step) {
        [scatter dataSelectionAtPoint:CGPointMake(100 + step % 90, 120)];
    });
#endif

    NSUInteger groups = 10000;
    JHColumnChart *columns = [[JHColumnChart alloc] initWithFrame:bounds];
    ColumnData(NO)(groups, 2)(columns);
    columns.animationDuration = 0;
    columns.pinsValueAxis = YES;
    columns.isShowLineChart = YES;
    [columns showAnimation];
    MeasureFeature(@"column-zoom", samples, groups, ^(NSUInteger step) {
        [columns setCategoryScale:1 + (step % 12) * 0.1 anchoredAtPoint:CGPointMake(210, 120)];
        [columns layoutIfNeeded];
    });

    JHVolumeProfileChart *profile = [[JHVolumeProfileChart alloc] initWithFrame:bounds];
    NSMutableArray *trades = [NSMutableArray arrayWithCapacity:lineCount];
    for (NSUInteger i = 0; i < lineCount; i++) {
        [trades addObject:[[JHPriceVolumeSample alloc] initWithPrice:120 + sin(i * 0.031) * 7 volume:1 + i % 73]];
    }
    profile.samples = trades;
    MeasureFeature(@"volume-profile-submit", samples, lineCount, ^(NSUInteger step) {
        [profile showAnimation];
        [profile.layer displayIfNeeded];
    });

    JHViolinChart *violin = [[JHViolinChart alloc] initWithFrame:bounds];
    violin.sampleGroups = @[Values(25000, 1, NO), Values(25000, 2, NO), Values(25000, 3, NO), Values(25000, 4, NO)];
    MeasureFeature(@"violin-submit", samples, lineCount, ^(NSUInteger step) {
        [violin showAnimation];
        [violin.layer displayIfNeeded];
    });

    JHNetworkChart *network = [[JHNetworkChart alloc] initWithFrame:bounds];
    NSUInteger nodeCount = 3000;
    network.nodeTitles = Labels(nodeCount);
    NSMutableArray *links = [NSMutableArray arrayWithCapacity:nodeCount * 3];
    for (NSUInteger i = 0; i < nodeCount; i++) {
        for (NSUInteger j = 0; j < 3; j++) {
            [links addObject:[[JHNetworkLink alloc] initWithSourceIndex:i targetIndex:(i + 1 + j * 67) % nodeCount]];
        }
    }
    network.links = links;
    network.directed = YES;
    MeasureFeature(@"network-submit-and-render", samples, nodeCount, ^(NSUInteger step) {
        [network showAnimation];
        [network.layer displayIfNeeded];
    });
    NSMutableArray *alternateLinks = [links mutableCopy];
    alternateLinks[0] = [[JHNetworkLink alloc] initWithSourceIndex:0 targetIndex:5];
    MeasureFeature(@"network-topology-change", samples, nodeCount, ^(NSUInteger step) {
        network.links = (step % 2) ? links : alternateLinks;
        [network showAnimation];
        [network.layer displayIfNeeded];
    });
    MeasureFeature(@"network-pan-overview", samples, nodeCount, ^(NSUInteger step) {
        [network setViewportScale:1.5 translation:CGPointMake(-(double)(step % 30) * 3.0, -30)];
        [network.layer displayIfNeeded];
    });
}
#endif

/// Run all public chart types and layout variants, with an optional name filter.
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSUInteger samples = argc > 1 ? MAX(1, atoi(argv[1])) : 15;
        NSString *filter = argc > 2 ? @(argv[2]) : nil;
        if ([filter isEqualToString:@"frame-callbacks"]) {
            return UIApplicationMain(argc, (char **)argv, nil, NSStringFromClass(JHChartFrameBenchmark.class));
        }
#if __has_include("JHVolumeProfileChart.h")
        if ([filter isEqualToString:@"new-features"]) {
            RunFeatureBenchmarks(samples);
            return 0;
        }
#endif
        if ([filter isEqualToString:@"animation"]) {
            RunAnimations(samples);
            return 0;
        }
        if ([filter isEqualToString:@"scroll-sweep"]) {
            puts("chart,groups,steps,p50_ms,p95_ms,p99_ms,worst_ms,steps_over_16_67_ms,max_layers,max_views");
            MeasureScrollSweep(@"column", JHColumnChartOrientationVertical, NO, samples);
            MeasureScrollSweep(@"bar-horizontal", JHColumnChartOrientationHorizontal, NO, samples);
            MeasureScrollSweep(@"bar-signed", JHColumnChartOrientationHorizontal, YES, samples);
            return 0;
        }
        if ([filter isEqualToString:@"table-height"]) {
            RunTableHeights(samples);
            return 0;
        }
        if ([filter isEqualToString:@"embedded-table"]) {
            RunEmbeddedTable(samples, argc > 3 ? MAX(1, atoi(argv[3])) : 400);
            return 0;
        }
        if ([filter isEqualToString:@"repeat-refresh"]) {
            RunRepeatedRefresh(samples);
            return 0;
        }
        if ([filter isEqualToString:@"viewport"]) {
            if (argc != 8 || atoi(argv[4]) < 1 || atof(argv[5]) <= 0 || atof(argv[6]) <= 0 || atof(argv[7]) <= 0) {
                fputs("Usage: benchmark samples viewport scenario items width height scale\n", stderr);
                return 2;
            }
            NSString *selected = @(argv[3]);
            NSUInteger count = (NSUInteger)atoi(argv[4]);
            CGRect bounds = CGRectMake(0, 0, atof(argv[5]), atof(argv[6]));
            CGFloat scale = atof(argv[7]);
            __block BOOL found = NO;
            JHVisitChartCase run = ^(NSString *name, NSUInteger typical, NSUInteger dense, JHMakeChart chart, JHMakeData data) {
                if (![selected isEqualToString:name]) return;
                found = YES;
                puts("chart,items,first_p50_ms,first_p95_ms,refresh_p50_ms,refresh_p95_ms,scroll_p95_ms,layers,views");
                Measure(name, count, samples, chart, data, bounds, scale);
            };
            if ([selected hasPrefix:@"scatter-translucent"]) VisitScatterBlendCases(run);
            else if ([selected hasSuffix:@"-dense-axis"]) VisitDenseAxisCases(run);
            else VisitChartCases(run);
            if (!found) fprintf(stderr, "Unknown chart case: %s\n", selected.UTF8String);
            return found ? 0 : 2;
        }
        NSUInteger maximum = argc > 3 ? MAX(1, atoi(argv[3])) : NSUIntegerMax;
        CGRect bounds = CGRectMake(0, 0, 390, 320);
        JHVisitChartCase run =
            ^(NSString *name, NSUInteger typical, NSUInteger dense, JHMakeChart chart, JHMakeData data) {
                if (filter.length && ![name containsString:filter]) return;
                if (typical <= maximum) Measure(name, typical, samples, chart, data, bounds, 0);
                NSUInteger stress = MIN(dense, maximum);
                if (stress > typical) Measure(name, stress, samples, chart, data, bounds, 0);
            };
        puts("chart,items,first_p50_ms,first_p95_ms,refresh_p50_ms,refresh_p95_ms,scroll_p95_ms,layers,views");
        if ([filter hasPrefix:@"scatter-translucent"]) VisitScatterBlendCases(run);
        else if ([filter containsString:@"dense-axis"]) VisitDenseAxisCases(run);
        else VisitChartCases(run);
    }
    return 0;
}
