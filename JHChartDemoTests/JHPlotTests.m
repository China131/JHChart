#import <XCTest/XCTest.h>
#import "../JHChartDemo/JHChart/JHChartHeader.h"

/// Build a deterministic plot with a known frame and no entrance animation.
static id Plot(Class type) {
    JHChart *chart = [[type alloc] initWithFrame:CGRectMake(0,0,300,240)];
    chart.animationDuration = 0;
    chart.contentInsets = UIEdgeInsetsZero;
    return chart;
}

/// Read an actual bitmap pixel, independent of the private drawing commands.
static uint32_t Pixel(JHChart *chart, CGFloat x, CGFloat y) {
    UIImage *image = [chart chartImageWithScale:1];
    uint32_t rgba = 0;
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(&rgba,1,1,8,4,rgb,kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(context, CGRectMake(-x, y+1-image.size.height, image.size.width,image.size.height), image.CGImage);
    CGContextRelease(context);
    CGColorSpaceRelease(rgb);
    return CFSwapInt32BigToHost(rgba);
}

/// Find distinct selectable source indexes without relying on a particular packing algorithm.
static NSIndexSet *SelectedRows(JHChart *chart) {
    NSMutableIndexSet *rows = [NSMutableIndexSet indexSet];
    for (CGFloat y = 2; y < chart.bounds.size.height; y += 5) {
        for (CGFloat x = 2; x < chart.bounds.size.width; x += 5) {
            JHChartDataSelection *hit = [chart dataSelectionAtPoint:CGPointMake(x,y)];
            if (hit && hit.index != NSNotFound) [rows addIndex:hit.index];
        }
    }
    return rows;
}

/// Build one immutable daily candle from a known close.
static JHFinancialSample *Quote(NSInteger day, double close) {
    return [[JHFinancialSample alloc] initWithDate:[NSDate dateWithTimeIntervalSince1970:day*86400]
        open:close-1 high:close+3 low:close-2 close:close volume:50];
}

@interface JHPlotTests : XCTestCase
@end

@implementation JHPlotTests

/// A quarter-weight sector has half the radius. The other sectors keep their original angles.
- (void)testRoseAreaAndMissingCategories {
    JHRoseChart *chart = Plot(JHRoseChart.class);
    chart.values = @[@1,@4,NSNull.null,@(-3)];
    chart.palette = @[UIColor.redColor,UIColor.blueColor];
    [chart showAnimation];
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(150,80)].readings[@"Value"],@1);
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(150,55)]);
    XCTAssertEqual([chart dataSelectionAtPoint:CGPointMake(235,120)].index,1u);
    XCTAssertEqual(Pixel(chart,235,120),0x0000FFFFu);
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(150,175)]);
}

/// The entire track can be inspected, including a zero or an over-target measurement.
- (void)testRadialBarsRetainOriginalValuesAndTarget {
    JHRadialBarChart *chart = Plot(JHRadialBarChart.class);
    chart.values = @[@120,@0];
    chart.target = 80;
    [chart showAnimation];
    chart.target = 400;
    JHChartDataSelection *outer = [chart dataSelectionAtPoint:CGPointMake(250,120)];
    XCTAssertEqualObjects(outer.readings[@"Target"],@80);
    XCTAssertEqualObjects(outer.readings[@"Value"],@120);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(200,120)].readings[@"Value"],@0);
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(150,120)]);
}

/// One fourth of the total area occupies half of the triangle's height.
- (void)testPyramidUsesArea {
    JHPyramidChart *chart = Plot(JHPyramidChart.class);
    chart.values = @[@1,@3];
    [chart showAnimation];
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(90,119)].readings[@"Value"],@1);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(90,121)].readings[@"Value"],@3);
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(170,12)]);
}

/// Rounding thirds must allocate all 100 cells without overflowing large counts.
- (void)testWaffleApportionment {
    JHWaffleChart *chart = Plot(JHWaffleChart.class);
    chart.values = @[@(DBL_MAX),@(DBL_MAX),@(DBL_MAX)];
    [chart showAnimation];
    NSUInteger counts[3] = {0};
    for (NSUInteger i = 0; i < 100; i++) {
        JHChartDataSelection *hit = [chart dataSelectionAtPoint:CGPointMake((i%10+0.5)*17.1,34.5+(i/10+0.5)*17.1)];
        XCTAssertNotNil(hit);
        if (hit && hit.index < 3) counts[hit.index]++;
        XCTAssertEqualWithAccuracy(hit.readings[@"Percent"].doubleValue,100.0/3,1e-8);
    }
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(17.1,43.05)]);
    XCTAssertEqual(counts[0],33u);
    XCTAssertEqual(counts[1],34u);
    XCTAssertEqual(counts[2],33u);
}

/// Packing and layout keep source indexes, even with pending edits to the input array.
- (void)testPackingKeepsDisksSeparateAndReprojects {
    JHPackedBubbleChart *chart = Plot(JHPackedBubbleChart.class);
    NSMutableArray *values = [@[@4, NSNull.null, @25, @9, @16, @0] mutableCopy];
    chart.values = values;
    [chart showAnimation];
    [values removeAllObjects];
    chart.values = @[@1];
    for (NSNumber *width in @[@300,@190]) {
        chart.frame = CGRectMake(0,0,width.doubleValue,240);
        [chart layoutIfNeeded];
        NSIndexSet *seen = SelectedRows(chart);
        XCTAssertEqual(seen.count,4u);
        XCTAssertFalse([seen containsIndex:1]);
        XCTAssertTrue([seen containsIndex:4]);
        NSArray *marks = [chart valueForKey:@"marks"];
        NSMutableArray<UIBezierPath *> *circles = [NSMutableArray array];
        for (id mark in marks) {
            if (![mark valueForKey:@"selection"]) continue;
            UIBezierPath *circle = [mark valueForKey:@"path"];
            CGRect a = circle.bounds;
            XCTAssertTrue(CGRectContainsRect(CGRectInset(chart.bounds,-0.01,-0.01),a));
            for (UIBezierPath *other in circles) {
                CGRect b = other.bounds;
                CGFloat distance = hypot(CGRectGetMidX(a)-CGRectGetMidX(b),CGRectGetMidY(a)-CGRectGetMidY(b));
                XCTAssertGreaterThanOrEqual(distance,(a.size.width+b.size.width)/2-0.001);
            }
            [circles addObject:circle];
        }
        XCTAssertEqual(circles.count,4u);
    }
    [chart showAnimation];
    XCTAssertEqual(SelectedRows(chart).count,1u);
}

/// Larger weights occupy the center and text hit regions do not overlap.
- (void)testCloudDeterministicWordPlacement {
    JHWordCloudChart *chart = Plot(JHWordCloudChart.class);
    chart.labels = @[@"Red",@"Blue",@"Green",@"Missing"];
    chart.values = @[@1,@6,@3,@0];
    [chart showAnimation];
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(150,120)].title,@"Blue");
    XCTAssertEqual(SelectedRows(chart).count,3u);
    NSData *data = [chart chartPNGDataWithScale:1];
    [chart showAnimation];
    XCTAssertEqualObjects(data,[chart chartPNGDataWithScale:1]);
    NSMutableArray *frames = [NSMutableArray array];
    for (id mark in [chart valueForKey:@"marks"]) {
        if (![mark valueForKey:@"text"]) continue;
        CGRect rect = [[mark valueForKey:@"textFrame"] CGRectValue];
        for (NSValue *other in frames) XCTAssertFalse(CGRectIntersectsRect(rect,other.CGRectValue));
        [frames addObject:[NSValue valueWithCGRect:rect]];
    }
    XCTAssertEqual(frames.count,3u);
}

/// Check the overlap fraction against a numerical area measurement and exercise containment and disjoint sets.
- (void)testVennUsesIntersectionArea {
    JHVennChart *chart = Plot(JHVennChart.class);
    chart.values = @[@100,@100,@30];
    [chart showAnimation];
    NSUInteger left = 0, overlap = 0;
    for (NSUInteger i = 0; i < 300; i += 2) {
        for (NSUInteger j = 0; j < 240; j += 2) {
            JHChartDataSelection *hit = [chart dataSelectionAtPoint:CGPointMake(i,j)];
            if (!hit) continue;
            if (hit.index == 0) left++;
            if (hit.index == 2) overlap++;
        }
    }
    XCTAssertEqualWithAccuracy(overlap/(double)(left+overlap),0.30,0.015);
    chart.values = @[@10,@10,@0];
    [chart showAnimation];
    XCTAssertFalse([SelectedRows(chart) containsIndex:2]);
    chart.values = @[@10,@10,@10];
    [chart showAnimation];
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(150,108)].readings[@"Intersection"],@10);
    chart.values = @[@1,@3,@2];
    [chart showAnimation];
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(150,108)]);
}

/// The three encodings use total, equal or explicit widths without changing their source values.
- (void)testMekkoPercentAndVariableWidths {
    JHMekkoChart *chart = Plot(JHMekkoChart.class);
    chart.rows = @[@[@1,@1],@[@2,@4]];
    [chart showAnimation];
    CGPoint point = CGPointMake(100,180);
    JHChartDataSelection *hit = [chart dataSelectionAtPoint:point];
    XCTAssertEqual(hit.index,1u);
    XCTAssertEqualWithAccuracy(hit.readings[@"Percent"].doubleValue,100.0/3,0.001);
    chart.style = JHMekkoStylePercent;
    [chart showAnimation];
    hit = [chart dataSelectionAtPoint:point];
    XCTAssertEqualObjects(hit.readings[@"Value"],@1);
    XCTAssertEqual(hit.index,0u);
    XCTAssertEqual(hit.secondaryIndex,0u);
    chart.style = JHMekkoStyleVariwide;
    [chart showAnimation];
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(50,60)]);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:point].readings[@"Width"],@4);
}

/// Rounding displayed labels cannot change the original fractional readouts.
- (void)testPercentageLabelsSumToOneHundred {
    JHMekkoChart *chart = Plot(JHMekkoChart.class);
    chart.style = JHMekkoStylePercent;
    chart.rows = @[@[@38,@30,@12]];
    [chart showAnimation];
    NSInteger sum = 0;
    for (id mark in [chart valueForKey:@"marks"]) {
        NSString *label = [[mark valueForKey:@"text"] string];
        if ([label hasSuffix:@"%"]) sum += label.integerValue;
    }
    XCTAssertEqual(sum,100);
    XCTAssertEqualWithAccuracy([chart dataSelectionAtPoint:CGPointMake(50,180)].readings[@"Percent"].doubleValue,47.5,0.0001);
}

/// The readout follows the curved band and selects the nearest observation.
- (void)testStreamgraphCenteredStack {
    JHStreamgraphChart *chart = Plot(JHStreamgraphChart.class);
    chart.rows = @[@[@1,@1],@[@3,@1],@[@1,@1]];
    [chart showAnimation];
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(1,45)]);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(150,100)].readings[@"Value"],@3);
    XCTAssertEqual([chart dataSelectionAtPoint:CGPointMake(150,40)].secondaryIndex,1u);
    XCTAssertEqual([chart dataSelectionAtPoint:CGPointMake(270,120)].index,2u);
}

/// Turning the dimension filter on and off uses the last submitted matrix.
- (void)testParallelFilterAndMissingSegments {
    JHParallelChart *chart = Plot(JHParallelChart.class);
    chart.columnTitles = @[@"Cost",@"Area",@"Speed"];
    chart.rows = @[@[@1,@1,@1],@[@5,@5,@5],@[@3,NSNull.null,@3]];
    [chart showAnimation];
    CGPoint point = CGPointMake(150,32);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:point].readings[@"Cost"],@5);
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(150,127)]);
    chart.rows = @[];
    XCTAssertTrue([chart filterColumn:0 minimum:0 maximum:1]);
    XCTAssertNil([chart dataSelectionAtPoint:point]);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(150,222)].readings[@"Cost"],@1);
    XCTAssertFalse([chart filterColumn:3 minimum:0 maximum:1]);
    XCTAssertFalse([chart filterColumn:0 minimum:NAN maximum:1]);
    [chart clearFilter];
    XCTAssertNotNil([chart dataSelectionAtPoint:point]);
}

/// Equal parts project onto the centroid, while invalid compositions create no markers.
- (void)testTernaryWeightsAndNormalization {
    JHTernaryChart *chart = Plot(JHTernaryChart.class);
    chart.columnTitles = @[@"A",@"B",@"C"];
    chart.rows = @[@[@0,@0,@0],@[@1,@(-1),@2],@[@(DBL_MAX),@(DBL_MAX),@(DBL_MAX)],@[@1,@0,@0]];
    [chart showAnimation];
    JHChartDataSelection *hit = [chart dataSelectionAtPoint:CGPointMake(150,152)];
    XCTAssertEqual(hit.index,2u);
    XCTAssertEqualWithAccuracy(hit.readings[@"B"].doubleValue,100.0/3,0.001);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(150,24)].readings[@"A"],@100);
    XCTAssertEqual(SelectedRows(chart).count,2u);
}

/// Directed flows retain source and destination indexes and ignore the diagonal.
- (void)testChordDirectedFlow {
    JHChordChart *chart = Plot(JHChordChart.class);
    chart.rows = @[@[@100,@7],@[@0,@40]];
    [chart showAnimation];
    JHChartDataSelection *hit = [chart dataSelectionAtPoint:CGPointMake(180,120)];
    XCTAssertEqualObjects(hit.readings[@"Flow"],@7);
    XCTAssertEqual(hit.index,0u);
    XCTAssertEqual(hit.secondaryIndex,1u);
    chart.rows = @[@[@1,@2,@3],@[@4,@5,@6]];
    [chart showAnimation];
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(180,120)]);
}

/// The same signed samples drive five distinct visual encodings and preserve a gap.
- (void)testSparklineStylesAndSignColors {
    JHSparklineChart *chart = Plot(JHSparklineChart.class);
    chart.palette = @[UIColor.blueColor, UIColor.redColor];
    chart.backgroundColor = UIColor.whiteColor;
    chart.values = @[@(-4),@4,NSNull.null,@2];
    NSMutableSet *images = [NSMutableSet set];
    for (NSInteger style = JHSparklineStyleLine; style <= JHSparklineStyleBaseline; style++) {
        chart.style = style;
        [chart showAnimation];
        [images addObject:[chart chartPNGDataWithScale:1]];
        XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(188,120)]);
        XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(267,80)].readings[@"Value"],@2);
        if (style == JHSparklineStyleColumn) XCTAssertEqual(Pixel(chart,260,20),0xFFFFFFFFu);
        if (style == JHSparklineStyleWinLoss) XCTAssertEqual(Pixel(chart,260,20),0x0000FFFFu);
        if (style == JHSparklineStyleBaseline) {
            XCTAssertGreaterThan(Pixel(chart,50,150)>>24,(Pixel(chart,50,150)>>8)&255);
            XCTAssertGreaterThan((Pixel(chart,100,90)>>8)&255,Pixel(chart,100,90)>>24);
        }
    }
    XCTAssertEqual(images.count,5u);
}

/// Avoid false precision for constant variables and preserve pairwise alignment across missing cells.
- (void)testCorrelationMatrix {
    JHHeatmapChart *chart = Plot(JHHeatmapChart.class);
    [chart setCorrelationSeries:@[@[@1,@2,NSNull.null,@4],@[@4,@3,@30,@1],@[@7,@7,@7],@[@1]]
                          labels:@[@"A",@"B",@"C",@"D"]];
    [chart showAnimation];
    XCTAssertEqualWithAccuracy([chart.values[0][1] doubleValue],-1,1e-10);
    XCTAssertEqualWithAccuracy([chart.values[0][0] doubleValue],1,1e-10);
    XCTAssertEqualObjects(chart.values[0][1],chart.values[1][0]);
    XCTAssertEqualObjects(chart.values[2][2],NSNull.null);
    XCTAssertEqualObjects(chart.values[0][3],NSNull.null);
    XCTAssertEqualObjects(chart.colorDomain,(@[@(-1),@1]));
    XCTAssertEqualObjects(chart.xLabels,chart.yLabels);
    XCTAssertNotNil([chart chartPNGDataWithScale:1]);
}

/// Both scatter renderers use the same least-squares coefficients, excluding hidden points.
- (void)testRegressionAndDegenerateInputs {
    JHScatterChart *chart = Plot(JHScatterChart.class);
    chart.trendlineColor = UIColor.redColor;
    chart.xLineDataArray = @[@0,@10];
    for (NSNumber *n in @[@3,@150]) {
        NSMutableArray *points = [NSMutableArray array];
        for (NSUInteger i = 0; i < n.unsignedIntegerValue; i++) {
            double x = i%3 * 5.0;
            [points addObject:[NSValue valueWithCGPoint:CGPointMake(x,2*x+3)]];
        }
        [points addObject:[NSValue valueWithCGPoint:CGPointMake(1,-100)]];
        chart.valueDataArray = points;
        [chart showAnimation];
        XCTAssertEqualWithAccuracy(chart.trendlineSlope,2,1e-10);
        XCTAssertEqualWithAccuracy(chart.trendlineIntercept,3,1e-10);
        XCTAssertEqualWithAccuracy(chart.trendlineRSquared,1,1e-10);
        chart.valueDataArray = @[];
        chart.frame = CGRectMake(0,0,chart.frame.size.width+10,240);
        [chart layoutIfNeeded];
        XCTAssertEqualWithAccuracy(chart.trendlineSlope,2,1e-10);
    }
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(2,3)],[NSValue valueWithCGPoint:CGPointMake(2,5)]];
    [chart showAnimation];
    XCTAssertTrue(isnan(chart.trendlineSlope));
    [chart clear];
    XCTAssertTrue(isnan(chart.trendlineRSquared));
}

/// Heikin-Ashi uses the preceding transformed candle rather than the preceding raw candle.
- (void)testHeikinAshiRecurrenceAndVolume {
    NSArray *input = @[Quote(1,10),Quote(2,20),Quote(3,13)];
    NSArray<JHFinancialSample *> *candles = [JHFinancialSample heikinAshiFromSamples:input];
    XCTAssertEqual(candles.count,3u);
    XCTAssertEqualWithAccuracy(candles[0].open,9.5,0.0001);
    XCTAssertEqualWithAccuracy(candles[0].close,10,0.0001);
    XCTAssertEqualWithAccuracy(candles[1].low,9.75,0.0001);
    XCTAssertEqualWithAccuracy(candles[2].open,14.875,0.0001);
    XCTAssertEqual(candles[2].volume,50);
    XCTAssertEqualObjects(candles[2].date,[input[2] date]);
    XCTAssertNil(([JHFinancialSample heikinAshiFromSamples:@[input[2],input[1]]]));
    JHFinancialChart *chart = Plot(JHFinancialChart.class);
    [chart resetWithSamples:candles];
    [chart selectSampleAtIndex:2];
    XCTAssertEqual(chart.selectedSampleIndex,2u);
}

/// Renko emits all completed boxes and waits for a full two-box reversal.
- (void)testRenkoReversalsAndFractionalPrices {
    NSArray *input = @[Quote(1,10),Quote(2,13.1),Quote(3,12),Quote(4,10.9)];
    NSArray<JHFinancialSample *> *bricks = [JHFinancialSample renkoFromSamples:input boxSize:1];
    XCTAssertEqual(bricks.count,4u);
    XCTAssertEqual(bricks[0].open,10);
    XCTAssertEqual(bricks[2].close,13);
    XCTAssertEqual(bricks[3].open,12);
    XCTAssertEqual(bricks[3].close,11);
    XCTAssertEqual(bricks[3].volume,0);
    XCTAssertEqualObjects(bricks[3].date,[input[3] date]);
    XCTAssertEqual(([JHFinancialSample renkoFromSamples:@[Quote(1,1.1),Quote(2,1.4)] boxSize:0.1]).count,3u);
    XCTAssertNil([JHFinancialSample renkoFromSamples:input boxSize:0]);
    XCTAssertNil([JHFinancialSample renkoFromSamples:input boxSize:1e-9]);
    XCTAssertNil([JHFinancialSample renkoFromSamples:input boxSize:1e-100]);
    XCTAssertNil(([JHFinancialSample renkoFromSamples:@[input[1],input[0]] boxSize:1]));
    JHFinancialChart *chart = Plot(JHFinancialChart.class);
    [chart resetWithSamples:bricks];
    [chart selectSampleAtIndex:3];
    XCTAssertEqual(chart.selectedSampleIndex,3u);
}

/// Deferred layout must preserve the submitted category labels, geometry, accessibility and readouts.
- (void)testSubmissionAndClearAcrossPlotFamilies {
    for (Class type in @[JHRoseChart.class,JHWaffleChart.class,JHPyramidChart.class,JHPackedBubbleChart.class,
                         JHWordCloudChart.class,JHRadialBarChart.class,JHSparklineChart.class,JHVennChart.class]) {
        JHValuePlot *chart = [[type alloc] initWithFrame:CGRectZero];
        XCTAssertEqualObjects(chart.submittedRows, @[]);
        chart.animationDuration = 0;
        NSMutableString *name = [@"A" mutableCopy];
        chart.labels = @[name,@"B",@"C"];
        chart.values = @[@4,@3,@2];
        [chart showAnimation];
        XCTAssertNil([chart chartPNGDataWithScale:1]);
        [name setString:@"Pending"];
        chart.values = @[];
        chart.frame = CGRectMake(0,0,220,200);
        [chart layoutIfNeeded];
        XCTAssertEqualObjects(chart.submittedRows[1][0],@"A");
        XCTAssertGreaterThan(SelectedRows(chart).count,0u,@"%@",type);
        [chart clear];
        XCTAssertEqual(chart.submittedRows.count,0u);
        XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(110,100)]);
        [chart showAnimation];
        XCTAssertEqual(SelectedRows(chart).count,0u);
    }
}

/// Mutating a ragged input row after submission must not alter the rendered table.
- (void)testMatrixFreezesRaggedRows {
    JHMekkoChart *chart = Plot(JHMekkoChart.class);
    NSMutableArray *first = [@[@1] mutableCopy];
    chart.rows = @[first,@[@1,@2]];
    [chart showAnimation];
    first[0] = @99;
    chart.rows = @[];
    chart.frame = CGRectMake(0,0,450,220);
    [chart layoutIfNeeded];
    XCTAssertEqualObjects(chart.submittedRows[1],(@[@"1",@1,NSNull.null]));
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(10,100)].readings[@"Value"],@1);
    [chart clear];
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(10,100)]);
}

/// Status overlays stop shared inspection without discarding the previous submitted table.
- (void)testStatusAndFormatter {
    JHSparklineChart *chart = Plot(JHSparklineChart.class);
    chart.values = @[@42];
    chart.dataReadoutFormatter = ^NSString *(JHChartDataSelection *hit) {
        return [NSString stringWithFormat:@"%@ orders",hit.readings[@"Value"]];
    };
    [chart showAnimation];
    CGPoint p = CGPointMake(150,120);
    XCTAssertTrue([chart selectDataAtPoint:p]);
    UILabel *label = [chart valueForKey:@"inspectionLabel"];
    XCTAssertEqualObjects(label.text,@"42 orders");
    NSData *withReadout = [chart chartPNGDataWithScale:1];
    [chart showStatusMessage:@"Loading" loading:YES];
    [chart layoutIfNeeded];
    XCTAssertNil(chart.selectedData);
    XCTAssertFalse([chart selectDataAtPoint:p]);
    [chart showStatusMessage:@"No orders" loading:NO];
    XCTAssertEqualObjects([[chart valueForKey:@"statusText"] text],@"No orders");
    NSData *withStatus = [chart chartPNGDataWithScale:1];
    [chart hideStatusMessage];
    NSData *plain = [chart chartPNGDataWithScale:1];
    XCTAssertNotEqualObjects(plain, withReadout);
    XCTAssertNotEqualObjects(plain, withStatus);
    chart.dataReadoutFormatter = ^NSString *(JHChartDataSelection *hit) { return nil; };
    XCTAssertTrue([chart selectDataAtPoint:p]);
    XCTAssertTrue([label.text containsString:@"42"]);
}

/// Verify image dimensions, PDF page geometry, and rejection of dangerous allocation sizes.
- (void)testChartExports {
    JHPyramidChart *chart = Plot(JHPyramidChart.class);
    chart.values = @[@10,@20];
    [chart showAnimation];
    NSData *png = [chart chartPNGDataWithScale:2];
    NSData *jpeg = [chart chartJPEGDataWithScale:1 quality:0.9];
    XCTAssertEqual(CGImageGetWidth([UIImage imageWithData:png].CGImage),600u);
    XCTAssertEqual(CGImageGetHeight([UIImage imageWithData:jpeg].CGImage),240u);
    XCTAssertNil([chart chartJPEGDataWithScale:1 quality:-1]);
    XCTAssertNil([chart chartImageWithScale:INFINITY]);
    XCTAssertNil([chart chartImageWithScale:10000]);
    NSData *pdf = [chart chartPDFData];
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)pdf);
    CGPDFDocumentRef doc = CGPDFDocumentCreateWithProvider(provider);
    XCTAssertEqual(CGPDFDocumentGetNumberOfPages(doc),1u);
    XCTAssertTrue(CGRectEqualToRect(CGPDFPageGetBoxRect(CGPDFDocumentGetPage(doc,1),kCGPDFMediaBox),chart.bounds));
    CGPDFDocumentRelease(doc);
    CGDataProviderRelease(provider);
}

/// CSV preserves embedded punctuation, blanks and negative numbers, while neutralizing text formulas.
- (void)testCSVEncoding {
    NSArray *rows = @[@[@"A,B",@"say \"hi\"", @"line\nnext"],@[@(-42),NSNull.null,@" =1+2"]];
    NSString *csv = [[NSString alloc] initWithData:[JHChart CSVDataForRows:rows] encoding:NSUTF8StringEncoding];
    XCTAssertEqualObjects(csv,@"\"A,B\",\"say \"\"hi\"\"\",\"line\nnext\"\r\n-42,,\"' =1+2\"\r\n");
}

/// Freeze per-ring targets, including fallback, and keep the whole track available for tap and overlay lookup.
- (void)testFullProgressTracksSnapshotTargetsGapsAndResize {
    JHRadialBarChart *chart = Plot(JHRadialBarChart.class);
    chart.values = @[@25,@0,@100];
    chart.labels = @[@"Outer",@"Middle",@"Inner"];
    chart.target = 80;
    chart.targetValues = @[@50,@(-1)];
    chart.fullCircle = YES;
    chart.roundedEnds = YES;
    chart.ringWidth = 10;
    chart.ringSpacing = 5;
    chart.palette = @[UIColor.redColor];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.submittedRows[1],(@[@"Outer",@25,@50]));
    XCTAssertEqualObjects(chart.submittedRows[2][2],@80);
    XCTAssertEqual([chart dataSelectionAtPoint:CGPointMake(35,120)].index,0u);
    XCTAssertEqual([chart dataSelectionAtPoint:CGPointMake(50,120)].index,1u);
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(42,120)]);
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(150,120)]);
    XCTAssertNotEqual(Pixel(chart,265,120),Pixel(chart,35,120));
    chart.fullCircle = NO;
    chart.targetValues = nil;
    chart.ringWidth = 1000;
    chart.frame = CGRectMake(0,0,200,200);
    [chart layoutIfNeeded];
    XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(33,33)].readings[@"Target"],@50);
    [chart showAnimation];
    XCTAssertEqualObjects(chart.submittedRows[1],(@[@"Outer",@25]));
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(33,33)]);
    XCTAssertEqual(SelectedRows(chart).count,3u);
}

/// Check every mark against a shared signed scale, plus CSV headings and source indexes after filtering.
- (void)testCombinedPlotSharesAxesAndPreservesIndexes {
    JHCombinedChart *chart = Plot(JHCombinedChart.class);
    chart.showsAxes = NO;
    chart.categoryLabels = @[@"A",@"B",@"C"];
    NSMutableArray *bubble = [@[@6,@4] mutableCopy];
    chart.series = @[
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBar title:@"Orders" values:@[@(-4),@4]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeLine title:@"Plan" values:@[@1,NSNull.null,@3]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeScatter title:@"Actual" values:@[NSNull.null,@8]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBubble title:@"Weight" values:@[NSNull.null,NSNull.null,bubble]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeCandle title:@"Quote" values:@[Quote(0,7)]]
    ];
    [chart showAnimation];
    bubble[0] = @99;
    XCTAssertEqual(chart.submittedRows.count,4u);
    XCTAssertEqual(chart.submittedRows.firstObject.count,10u);
    XCTAssertEqualObjects(chart.submittedRows.firstObject.lastObject,@"Quote Close");
    XCTAssertEqualObjects(chart.submittedRows[1].lastObject,@7);
    XCTAssertEqualObjects(chart.submittedRows[3][1],NSNull.null);
    XCTAssertEqualObjects(chart.submittedRows[3][4],@6);
    NSArray *points = @[[NSValue valueWithCGPoint:CGPointMake(55,200)],
                        [NSValue valueWithCGPoint:CGPointMake(245,120)],
                        [NSValue valueWithCGPoint:CGPointMake(150,40)],
                        [NSValue valueWithCGPoint:CGPointMake(245,72)],
                        [NSValue valueWithCGPoint:CGPointMake(55,64)]];
    NSArray *categories = @[@0,@2,@1,@2,@0];
    for (NSUInteger i = 0; i < points.count; i++) {
        JHChartDataSelection *hit = [chart dataSelectionAtPoint:[points[i] CGPointValue]];
        XCTAssertNotNil(hit);
        XCTAssertEqual(hit.index,[categories[i] unsignedIntegerValue]);
        XCTAssertEqual(hit.secondaryIndex,i);
        if (i == 3) XCTAssertEqualObjects(hit.readings[@"Size"],@4);
        if (i == 4) XCTAssertEqualObjects(hit.readings[@"High"],@10);
    }
    NSArray *table = chart.submittedRows;
    chart.series = @[];
    chart.showsAxes = YES;
    chart.hiddenSeriesIndexes = [NSIndexSet indexSetWithIndex:4];
    XCTAssertEqual(table,chart.submittedRows);
    JHChartDataSelection *visible = [chart dataSelectionAtPoint:CGPointMake(150,8)];
    XCTAssertNotNil(visible);
    XCTAssertEqual(visible.secondaryIndex,2u);
    chart.hiddenSeriesIndexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0,5)];
    XCTAssertEqual(SelectedRows(chart).count,0u);
    chart.hiddenSeriesIndexes = nil;
    XCTAssertEqual(SelectedRows(chart).count,3u);
    [chart showAnimation];
    XCTAssertEqual(SelectedRows(chart).count,0u);
}

/// Invalid values become empty cells. Multiple bar series receive separate slots and a gap never creates a bridge.
- (void)testCombinedPlotGroupsBarsSkipsInvalidCellsAndKeepsLineGaps {
    JHCombinedChart *chart = Plot(JHCombinedChart.class);
    chart.showsAxes = NO;
    chart.backgroundColor = UIColor.whiteColor;
    chart.series = @[
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBar title:@"One" values:@[@4,@0,@1]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBar title:@"Two" values:@[@3,@0,@1]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeLine title:@"Line" values:@[@5,@(NAN),@5]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBubble title:@"Gap" values:@[@[@2,@0],@1,@[@5,@(INFINITY)]]]
    ];
    [chart showAnimation];
    XCTAssertEqual([chart dataSelectionAtPoint:CGPointMake(38,170)].secondaryIndex,0u);
    XCTAssertEqual([chart dataSelectionAtPoint:CGPointMake(72,170)].secondaryIndex,1u);
    XCTAssertEqualObjects(chart.submittedRows[2][3],NSNull.null);
    XCTAssertEqualObjects(chart.submittedRows[2].lastObject,NSNull.null);
    XCTAssertEqual(Pixel(chart,150,8),0xFFFFFFFFu);
    chart.showsAxes = YES;
    chart.series = @[[JHCombinedSeries seriesWithType:JHCombinedSeriesTypeLine title:@"Limits"
                                              values:@[@(-DBL_MAX),@0,@(DBL_MAX)]]];
    [chart showAnimation];
    XCTAssertEqual(SelectedRows(chart).count,3u);
    [chart clear];
    XCTAssertEqual(SelectedRows(chart).count,0u);
}

/// Track styling, hole geometry and submitted colors stay consistent during resizing.
- (void)testProgressGradientSnapshotAndTrackColors {
    JHRadialBarChart *chart = [[JHRadialBarChart alloc] initWithFrame:CGRectMake(0,0,280,280)];
    chart.animationDuration = 0;
    chart.values = @[@65];
    chart.labels = @[@"Visits"];
    chart.fullCircle = YES;
    chart.ringWidth = 20;
    chart.trackColor = UIColor.lightGrayColor;
    chart.progressGradientStartColor = UIColor.redColor;
    chart.palette = @[UIColor.blueColor];
    [chart showAnimation];
    chart.progressGradientStartColor = nil;
    chart.bounds = CGRectMake(6,8,230,230);
    [chart layoutIfNeeded];
    CALayer *plot = [chart valueForKey:@"progressLayer"];
    CAShapeLayer *track = (id)plot.sublayers.firstObject;
    CAGradientLayer *gradient = (id)plot.sublayers.lastObject;
    XCTAssertTrue(CGColorEqualToColor(track.fillColor, UIColor.lightGrayColor.CGColor));
    XCTAssertEqualObjects(track.fillRule, kCAFillRuleEvenOdd);
    XCTAssertTrue([gradient isKindOfClass:CAGradientLayer.class]);
    XCTAssertEqual(gradient.colors.count,2u);
    XCTAssertTrue(CGRectEqualToRect(gradient.frame,chart.bounds));
    XCTAssertTrue(CGRectEqualToRect(gradient.mask.bounds,chart.bounds));
    XCTAssertNotNil([chart chartImageWithScale:2]);
    [chart showAnimation];
    plot = [chart valueForKey:@"progressLayer"];
    XCTAssertTrue([plot.sublayers.lastObject isKindOfClass:CAShapeLayer.class]);
}

/// A shared legend follows submitted series and keeps the original category table intact.
- (void)testCombinedChartLegendRetainsSubmittedNamesAndFilters {
    JHCombinedChart *chart = Plot(JHCombinedChart.class);
    UIScrollView *legend = chart.seriesLegendView;
    chart.palette = JHChartPalette.categoricalColors;
    chart.series = @[
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBar title:@"Output" values:@[@2,@3]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeLine title:@"Target" values:@[@5,@5]]
    ];
    [chart showAnimation];
    NSArray *table = chart.submittedRows;
    UIButton *button = (id)legend.subviews.firstObject;
    XCTAssertEqualObjects(button.accessibilityLabel, @"Output");
    XCTAssertEqualObjects([button titleColorForState:UIControlStateNormal], JHChartPalette.categoricalColors[0]);
    chart.series = @[];
    chart.palette = JHChartPalette.sequentialColors;
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertTrue([chart.hiddenSeriesIndexes containsIndex:0]);
    XCTAssertEqual(chart.submittedRows, table);
    button = (id)legend.subviews.firstObject;
    XCTAssertEqualObjects(button.accessibilityLabel, @"Output");
    XCTAssertLessThan(button.alpha,1);
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertEqual(chart.hiddenSeriesIndexes.count,0u);
    [chart clear];
    XCTAssertEqual(legend.contentSize.width,0);
    XCTAssertEqual(JHChartPalette.divergingColors.count,5u);
}

/// A compact mixed chart composites transparent samples in order and keeps readouts independent of the view.
- (void)testCombinedShapeCacheComposesAndReleasesOnModeChange {
    JHCombinedChart *chart = Plot(JHCombinedChart.class);
    chart.showsAxes = NO;
    chart.categoryLabels = @[@"May"];
    chart.series = @[
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeBubble title:@"Base" values:@[@[@3,@8]]],
        [JHCombinedSeries seriesWithType:JHCombinedSeriesTypeScatter title:@"Cap" values:@[@3]]
    ];
    chart.palette = @[UIColor.redColor,[UIColor.blueColor colorWithAlphaComponent:0.5]];
    [chart showAnimation];
    CALayer *layer = [chart valueForKey:@"shapeLayer"];
    XCTAssertNotNil(layer);
    uint32_t rgba = Pixel(chart,150,120);
    XCTAssertEqualWithAccuracy(rgba >> 24,128,2);
    XCTAssertEqualWithAccuracy((rgba >> 8) & 255,128,2);
    XCTAssertEqual(rgba & 255,255u);
    JHChartDataSelection *hit = [chart dataSelectionAtPoint:CGPointMake(150,120)];
    chart.contentScaleFactor = 1;
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    XCTAssertEqual(layer.contentsScale,1);
    chart.hiddenSeriesIndexes = [NSIndexSet indexSetWithIndex:1];
    XCTAssertNil(layer.superlayer);
    XCTAssertEqual(Pixel(chart,150,120),0xFF0000FFu);
    chart.showsAxes = YES;
    [chart showAnimation];
    XCTAssertNil([chart valueForKey:@"shapeLayer"]);
    [chart clear];
    chart.series = nil;
    XCTAssertEqualObjects(hit.title,@"May · Cap");
    XCTAssertEqualObjects(hit.readings,(@{@"Value":@3}));
}

/// The progress outline has two round ends and keeps its hole when they meet.
- (void)testProgressRingRoundCapsAndCompleteGradientHole {
    JHRadialBarChart *chart = Plot(JHRadialBarChart.class);
    chart.backgroundColor = UIColor.whiteColor;
    chart.fullCircle = YES;
    chart.roundedEnds = YES;
    chart.ringWidth = 20;
    chart.palette = @[UIColor.blueColor];
    chart.trackColor = UIColor.lightGrayColor;
    chart.values = @[@25];
    [chart showAnimation];
    XCTAssertEqual(Pixel(chart,145,10),0x0000FFFFu);
    XCTAssertEqual(Pixel(chart,260,125),0x0000FFFFu);
    XCTAssertNotEqual(Pixel(chart,260,140),0x0000FFFFu);
    XCTAssertEqual(Pixel(chart,150,120),0xFFFFFFFFu);
    chart.roundedEnds = NO;
    [chart showAnimation];
    XCTAssertNotEqual(Pixel(chart,145,10),0x0000FFFFu);
    XCTAssertNotEqual(Pixel(chart,260,125),0x0000FFFFu);
    chart.values = @[@100];
    chart.progressGradientStartColor = UIColor.redColor;
    [chart showAnimation];
    XCTAssertEqual(Pixel(chart,150,120),0xFFFFFFFFu);
    XCTAssertNotEqual(Pixel(chart,150,230),0xFFFFFFFFu);
}
@end
