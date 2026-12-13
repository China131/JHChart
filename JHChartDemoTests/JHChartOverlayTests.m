#import <XCTest/XCTest.h>
#import "../JHChartDemo/JHChart/JHChartHeader.h"
#import "../JHChartDemo/JHChart/JHChartRenderingInternal.h"
#import "../JHChartDemo/JHShowController.h"

@interface JHShowController (OverlayTests)
@property (nonatomic) BOOL capturesPreview;
@property (nonatomic) CGFloat previewFinancialHeight;
@property (nonatomic, readonly) JHChart *exampleChart;
@property (nonatomic, readonly) JHFinancialChart *financialChart;
@property (nonatomic, readonly) JHLineChart *trendOverview;
@property (nonatomic, readonly) JHLineChart *trendDetail;
@end

@interface JHTableChart (OverlayTests)
- (void)selectCellAtPoint:(CGPoint)point;
@end

/// Use a view with explicit dimensions to compare rendered and projected centers.
static UIView *JHBadge(void) {
    UIView *view = [[UIView alloc] initWithFrame:CGRectMake(0,0,12,10)];
    view.backgroundColor = UIColor.magentaColor;
    return view;
}

/// Measure in chart coordinates so tests never depend on an intermediate host's frame.
static CGRect JHBadgeRect(UIView *view, UIView *chart) {
    return [view convertRect:view.bounds toView:chart];
}

/// Check visibility through the overlay host, including after reuse or removal.
static BOOL JHBadgeVisible(UIView *view, JHChart *chart) {
    for (UIView *v = view; v && !v.hidden; v = v.superview) if (v == chart) return YES;
    return NO;
}

@interface JHChartOverlayTests : XCTestCase
@property (nonatomic, strong) JHShowController *demo;
@end
@implementation JHChartOverlayTests

/// Use the production gallery with the preview controls hidden and all actual chart layers present.
- (JHChart *)example:(NSInteger)index {
    _demo = [JHShowController new];
    _demo.index = index;
    _demo.capturesPreview = YES;
    _demo.previewFinancialHeight = 255;
    _demo.view.frame = CGRectMake(0,0,400,800);
    [_demo.view setNeedsLayout];
    [_demo.view layoutIfNeeded];
    return _demo.exampleChart ?: _demo.financialChart;
}

/// Validate both sides of the anchor API across every chart and every UIKit configuration.
- (void)testCatalogBindings {
    NSMutableSet *classes = [NSMutableSet set];
    NSUInteger count = 0;
    for (NSInteger index = 0; index < 78; index++) @autoreleasepool {
        JHChart *chart = [self example:index];
        NSArray *plots = _demo.trendOverview ? @[_demo.trendOverview,_demo.trendDetail] : @[chart];
        for (JHChart *plot in plots) {
            count++;
            [classes addObject:plot.class];
            [self checkBindings:plot index:index];
        }
    }
    XCTAssertEqual(count,79u);
    XCTAssertEqual(classes.count,41u);
}

/// A provider's first visible mark should also work as an individual persistent anchor.
- (void)checkBindings:(JHChart *)chart index:(NSInteger)index {
    NSString *name = [NSString stringWithFormat:@"%@ / %ld",chart.class,(long)index];
    [chart removeAllOverlays];
    chart.animationDuration = 0;
    UIView *fixed = JHBadge();
    [chart addOverlayView:fixed position:JHChartPositionTopRight];
    __block JHChartElement *first = nil;
    chart.maximumVisibleOverlays = 4;
    chart.overlayViewProvider = ^UIView *(JHChartElement *element, UIView *reusable) {
        if (!first) first = element;
        return reusable ?: JHBadge();
    };
    [chart showAnimation];
    [chart layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(fixed,chart),@"%@",name);
    XCTAssertNotNil(first,@"%@",name);
    if (!first) return;
    XCTAssertTrue(isfinite(first.point.x) && isfinite(first.point.y),@"%@",name);
    UIView *mark = JHBadge();
    [chart addOverlayView:mark atIndex:first.index secondaryIndex:first.secondaryIndex];
    [chart layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(mark,chart),@"%@",name);
    CGRect frame = JHBadgeRect(mark,chart);
    XCTAssertTrue(CGRectContainsPoint(CGRectInset(frame,-1,-1),first.point),@"%@ %@ %@",name,
                  NSStringFromCGRect(frame),NSStringFromCGPoint(first.point));
    if (chart.dataInspectionEnabled) {
        CGPoint point = first.point;
        JHChartDataSelection *hit = [chart dataSelectionAtPoint:point];
        if (!hit) {
            for (CGFloat dy = -2; !hit && dy <= 2; dy++) for (CGFloat dx = -2; !hit && dx <= 2; dx++) {
                point = CGPointMake(first.point.x+dx,first.point.y+dy);
                hit = [chart dataSelectionAtPoint:point];
            }
        }
        XCTAssertNotNil(hit,@"%@ mark %@",name,NSStringFromCGPoint(first.point));
        __block JHChartElement *selected;
        chart.tooltipViewProvider = ^UIView *(JHChartElement *element, UIView *reuse) {
            selected = element;
            return JHBadge();
        };
        XCTAssertTrue([chart selectDataAtPoint:point],@"%@",name);
        [chart layoutIfNeeded];
        XCTAssertNotNil(selected,@"%@ tooltip %lu/%lu",name,(unsigned long)hit.index,(unsigned long)hit.secondaryIndex);
        XCTAssertEqual(selected.index,hit.index,@"%@",name);
        XCTAssertEqual(selected.secondaryIndex,hit.secondaryIndex,@"%@",name);
        XCTAssertEqual(first.details.count,0u,@"%@",name);
    }
    // Line and wave clear their input arrays. Resubmit those values without re-registering the overlay.
    JHLineChart *line = chart.class == JHLineChart.class ? (id)chart : nil;
    JHWaveChart *wave = chart.class == JHWaveChart.class ? (id)chart : nil;
    NSArray *x = line.xValues, *left = line.valueArr, *right = line.valueBaseRightYLineArray, *samples = wave.valueDataArr;
    [chart clear];
    [chart layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(mark,chart),@"%@",name);
    XCTAssertTrue(JHBadgeVisible(fixed,chart),@"%@",name);
    line.xValues = x;
    line.valueArr = left;
    line.valueBaseRightYLineArray = right;
    wave.valueDataArr = samples;
    [chart showAnimation];
    [chart layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(mark,chart),@"%@",name);
    [chart removeAllOverlays];
    XCTAssertNil(fixed.superview);
    XCTAssertNil(mark.superview);
    XCTAssertNil(chart.overlayViewProvider);
}

/// Nonzero bounds, all nine positions, resize, duplicate identifiers and independent removal.
- (void)testFixedPositionsAndLifetime {
    JHChart *chart = [[JHChart alloc] initWithFrame:CGRectMake(0,0,320,220)];
    chart.bounds = CGRectMake(8,12,320,220);
    XCTAssertEqual(chart.subviews.count,0u);
    NSMutableArray *items = [NSMutableArray array];
    for (NSInteger position = 0; position < 9; position++) {
        JHChartOverlay *item = [chart addOverlayView:JHBadge() position:position];
        item.identifier = @"item";
        [items addObject:item];
    }
    for (NSUInteger pass = 0; pass < 2; pass++) {
        [chart layoutIfNeeded];
        [items enumerateObjectsUsingBlock:^(JHChartOverlay *item, NSUInteger i, BOOL *stop) {
            CGRect frame = JHBadgeRect(item.view,chart);
            XCTAssertEqualWithAccuracy(frame.origin.x,8+(chart.bounds.size.width-12)*(i%3)/2,0.01);
            XCTAssertEqualWithAccuracy(frame.origin.y,12+(chart.bounds.size.height-10)*(i/3)/2,0.01);
        }];
        chart.bounds = CGRectMake(8,12,380,250);
    }
    JHChartOverlay *item = [chart overlayForIdentifier:@"item"];
    XCTAssertEqual(item,items.lastObject);
    item.hidden = YES;
    [chart layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(item.view,chart));
    [item remove];
    [item remove];
    XCTAssertNil(item.view.superview);
    XCTAssertEqual([chart overlayForIdentifier:@"item"],items[7]);
    [chart removeAllOverlays];
    XCTAssertEqual(chart.subviews.count,0u);
}

/// Check a projected label, a fixed corner button and both touch policies.
- (void)testInteractionOrderingAndLogging {
    JHChart *chart = [[JHChart alloc] initWithFrame:CGRectMake(0,0,240,160)];
    NSMutableArray *messages = [NSMutableArray array];
    chart.debugLogHandler = ^(NSString *line) { [messages addObject:line]; };
    chart.debugEnabled = YES;
    JHChartOverlay *button = [chart addOverlayView:[UIButton buttonWithType:UIButtonTypeSystem] position:JHChartPositionCenter];
    button.view.bounds = CGRectMake(0,0,90,44);
    [chart layoutIfNeeded];
    CGPoint p = CGPointMake(120,80);
    XCTAssertEqual([chart hitTest:p withEvent:nil],chart);
    button.interactionEnabled = YES;
    JHChartOverlay *other = [chart addOverlayView:JHBadge() position:JHChartPositionCenter];
    other.interactionEnabled = YES;
    button.zIndex = 4;
    [chart layoutIfNeeded];
    XCTAssertEqual([chart hitTest:p withEvent:nil],button.view);
    [button remove];
    XCTAssertEqual([chart hitTest:p withEvent:nil],other.view);
    NSString *text = [messages componentsJoinedByString:@" "];
    for (NSString *action in @[@"add",@"layout",@"remove"])
        XCTAssertTrue([text containsString:[@"overlay ended source=" stringByAppendingString:action]]);
}

/// Prefer the higher-priority overlay, avoid overlaps and keep offsets within chart bounds.
- (void)testCollisionAndClamping {
    JHChart *chart = [[JHChart alloc] initWithFrame:CGRectMake(0,0,160,100)];
    JHChartOverlay *a = [chart addOverlayView:JHBadge() position:JHChartPositionTopLeft];
    JHChartOverlay *b = [chart addOverlayView:JHBadge() position:JHChartPositionTopLeft];
    a.offset = CGPointMake(-50,-40);
    a.zIndex = 2;
    b.avoidsCollisions = YES;
    [chart layoutIfNeeded];
    CGRect x = JHBadgeRect(a.view,chart), y = JHBadgeRect(b.view,chart);
    XCTAssertTrue(CGPointEqualToPoint(x.origin,CGPointZero));
    XCTAssertTrue(CGRectContainsRect(chart.bounds,y));
    XCTAssertFalse(CGRectIntersectsRect(x,y));
    XCTAssertTrue(JHBadgeVisible(b.view,chart));
}

/// Test real chart PNG and JPEG renderers, and verify PDF export restores excluded content too.
- (void)testExportVisibility {
    JHChart *chart = [[JHChart alloc] initWithFrame:CGRectMake(0,0,80,80)];
    chart.backgroundColor = UIColor.whiteColor;
    NSData *empty = [chart chartPNGDataWithScale:1];
    NSData *jpeg = [chart chartJPEGDataWithScale:1 quality:0.95];
    JHChartOverlay *item = [chart addOverlayView:JHBadge() position:JHChartPositionCenter];
    NSData *image = [chart chartPNGDataWithScale:1];
    XCTAssertNotEqualObjects(empty,image);
    item.includedInExport = NO;
    XCTAssertEqualObjects([chart chartPNGDataWithScale:1],empty);
    XCTAssertEqualObjects([chart chartJPEGDataWithScale:1 quality:0.95],jpeg);
    XCTAssertGreaterThan([chart chartPDFData].length,0u);
    XCTAssertTrue(JHBadgeVisible(item.view,chart));
    item.includedInExport = YES;
    XCTAssertEqualObjects([chart chartPNGDataWithScale:1],image);
    chart.includesOverlaysInExport = NO;
    XCTAssertEqualObjects([chart chartPNGDataWithScale:1],empty);
    XCTAssertTrue(JHBadgeVisible(item.view,chart));
}

/// Keep fixed views at screen size and data views at their true coordinates inside UIScrollView zooming.
- (void)testWrappedViewport {
    JHHeatmapChart *chart = [JHHeatmapChart new];
    chart.values = @[@[@1,@2,@3,@4],@[@5,@6,@7,@8]];
    chart.animationDuration = 0;
    JHChartViewportView *viewport = [[JHChartViewportView alloc] initWithChart:chart];
    viewport.frame = CGRectMake(0,0,320,200);
    viewport.chartSize = CGSizeMake(640,200);
    [viewport layoutIfNeeded];
    JHChartOverlay *logo = [chart addOverlayView:JHBadge() position:JHChartPositionTopRight];
    UIView *mark = JHBadge();
    [chart addOverlayView:mark atIndex:0 secondaryIndex:0];
    [chart showAnimation];
    [viewport layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(mark,chart));
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(JHBadgeRect(logo.view,viewport)),320,0.5);
    viewport.contentOffset = CGPointMake(320,0);
    [viewport layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(mark,chart));
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(JHBadgeRect(logo.view,viewport)),320,0.5);
    XCTAssertTrue([viewport setZoomScale:2 anchoredAtPoint:CGPointMake(150,90) animated:NO]);
    [viewport layoutIfNeeded];
    XCTAssertEqualWithAccuracy(JHBadgeRect(logo.view,viewport).size.width,12,0.5);
    logo.scalesWithChart = YES;
    [viewport layoutIfNeeded];
    XCTAssertEqualWithAccuracy(JHBadgeRect(logo.view,viewport).size.width,24,0.5);
    [viewport resetViewportAnimated:NO];
    [viewport layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(mark,chart));
}

/// Exercise original series indexes, viewport clipping and restoring a hidden series.
- (void)testLineZoomAndLegend {
    JHLineChart *line = (id)[self example:0];
    UIView *mark = JHBadge();
    [line addOverlayView:mark series:0 index:1];
    [line layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(mark,line));
    CGPoint center = JHOverlayCenter(JHBadgeRect(mark,line));
    XCTAssertTrue([line selectSampleNearPoint:center]);
    XCTAssertTrue([line setViewportFromFraction:0.5 toFraction:1]);
    [line layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(mark,line));
    XCTAssertTrue([line setViewportFromFraction:0 toFraction:0.5]);
    [line layoutIfNeeded];
    XCTAssertGreaterThan(CGRectGetMidX(JHBadgeRect(mark,line)),center.x);
    line.hiddenSeriesIndexes = [NSIndexSet indexSetWithIndex:0];
    [line layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(mark,line));
    line.hiddenSeriesIndexes = [NSIndexSet indexSet];
    [line layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(mark,line));
}

/// Bind by exact opening time across a history load and reject off-axis prices.
- (void)testFinancialDateAndPrice {
    JHFinancialChart *chart = (id)[self example:21];
    // Pin a window with no look-back indicators so prepending does not change automatic price bounds.
    chart.priceMovingAveragePeriods = @[];
    chart.visibleRange = NSMakeRange(2,10);
    JHFinancialSample *sample = chart.samples[6];
    UIView *mark = JHBadge(), *missing = JHBadge();
    [chart addOverlayView:mark date:sample.date price:sample.close];
    [chart addOverlayView:missing date:[sample.date dateByAddingTimeInterval:0.1] price:sample.close];
    [chart layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(mark,chart));
    XCTAssertFalse(JHBadgeVisible(missing,chart));
    CGRect before = JHBadgeRect(mark,chart);
    NSDate *when = [chart.samples.firstObject.date dateByAddingTimeInterval:-86400];
    JHFinancialSample *early = [[JHFinancialSample alloc] initWithDate:when open:1 high:2 low:1 close:2 volume:1];
    XCTAssertEqual([chart prependSamples:@[early]],1u);
    [chart layoutIfNeeded];
    CGRect after = JHBadgeRect(mark,chart);
    XCTAssertEqualWithAccuracy(before.origin.x,after.origin.x,0.01);
    XCTAssertEqualWithAccuracy(before.origin.y,after.origin.y,0.01);
    XCTAssertTrue(JHBadgeVisible(mark,chart));
    XCTAssertTrue([chart setPriceRangeFrom:sample.close+5 to:sample.close+10]);
    [chart layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(mark,chart));
    [chart resetPriceRange];
    [chart layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(mark,chart));
}

/// Selecting twice after an explicit dismissal should reconfigure the same tooltip and preserve data callbacks.
- (void)testTooltipReuseAndDismissal {
    JHHeatmapChart *chart = (id)[self example:15];
    __block NSInteger hits = 0, requests = 0;
    __block UIView *tip;
    chart.dataSelectionHandler = ^(JHChart *sender,JHChartDataSelection *hit) { hits++; };
    chart.tooltipViewProvider = ^UIView *(JHChartElement *element, UIView *reuse) {
        XCTAssertNotNil(element.details[@"selection"]);
        if (requests++) XCTAssertEqual(tip,reuse);
        tip = reuse ?: [[UIView alloc] initWithFrame:CGRectMake(0,0,125,42)];
        return tip;
    };
    CGPoint hit = CGPointMake(chart.bounds.size.width*0.2,chart.bounds.size.height*0.12);
    XCTAssertTrue([chart selectDataAtPoint:hit]);
    [chart layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(tip,chart));
    XCTAssertTrue(CGRectContainsRect(chart.bounds,JHBadgeRect(tip,chart)));
    [chart dismissTooltip];
    XCTAssertFalse(JHBadgeVisible(tip,chart));
    XCTAssertTrue([chart selectDataAtPoint:hit]);
    [chart layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(tip,chart));
    XCTAssertEqual(hits,1);
    XCTAssertEqual(requests,2);
    XCTAssertFalse([chart selectDataAtPoint:CGPointMake(-10,-10)]);
    XCTAssertFalse(JHBadgeVisible(tip,chart));
    chart.tooltipViewProvider = nil;
    XCTAssertNil(tip.superview);
}

/// A pin beyond the batch budget still resolves against the original dense input.
- (void)testDenseLineBindings {
    JHLineChart *line = (id)[self example:0];
    NSMutableArray *samples = [NSMutableArray array], *dates = [NSMutableArray array];
    for (NSUInteger i = 0; i < 10000; i++) {
        [dates addObject:@(i)];
        [samples addObject:@(10 + i % 27)];
    }
    line.xValues = dates;
    line.xLineDataArr = @[];
    line.valueArr = @[samples];
    UIView *pin = JHBadge();
    [line addOverlayView:pin series:0 index:8000];
    __block NSUInteger calls = 0;
    line.maximumVisibleOverlays = 24;
    line.overlayViewProvider = ^UIView *(JHChartElement *mark, UIView *reuse) {
        calls++;
        return reuse ?: JHBadge();
    };
    [line showAnimation];
    [line layoutIfNeeded];
    XCTAssertEqual(calls,24u);
    XCTAssertTrue(JHBadgeVisible(pin,line));
    [line setViewportFromFraction:0 toFraction:0.5];
    [line layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(pin,line));
    [line setViewportFromFraction:0.75 toFraction:0.85];
    [line layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(pin,line));
    __block NSInteger selected = -1;
    line.selectionHandler = ^(JHLineChart *chart,NSUInteger series,NSUInteger index,double value) { selected = index; };
    [line selectSampleNearPoint:JHOverlayCenter(JHBadgeRect(pin,line))];
    XCTAssertEqual(selected,8000);
}

/// Traverse disjoint pages so a failure to recycle would allocate thousands of labels.
- (void)testDenseGridReuse {
    JHHeatmapChart *grid = [JHHeatmapChart new];
    NSMutableArray *row = [NSMutableArray array], *matrix = [NSMutableArray array];
    for (NSUInteger i = 0; i < 100; i++) [row addObject:@(i)];
    for (NSUInteger i = 0; i < 100; i++) [matrix addObject:row];
    grid.values = matrix;
    grid.animationDuration = 0;
    JHChartViewportView *viewport = [[JHChartViewportView alloc] initWithChart:grid];
    viewport.frame = CGRectMake(0,0,320,200);
    viewport.chartSize = CGSizeMake(3200,2000);
    [viewport layoutIfNeeded];
    [grid showAnimation];
    __block NSUInteger requests = 0, created = 0, outside = 0;
    __block CGRect visible = viewport.bounds;
    grid.maximumVisibleOverlays = 24;
    grid.overlayViewProvider = ^UIView *(JHChartElement *cell, UIView *reuse) {
        if (!CGRectContainsPoint(visible,cell.point)) outside++;
        requests++;
        if (!reuse) created++;
        UILabel *label = (UILabel *)reuse ?: [UILabel new];
        label.text = cell.formattedValue;
        return label;
    };
    [viewport layoutIfNeeded];
    XCTAssertEqual(requests,24u);
    CFTimeInterval start = CACurrentMediaTime();
    for (NSUInteger i = 1; i <= 100; i++) @autoreleasepool {
        visible = CGRectMake((i%10)*320,((i/10)%10)*200,320,200);
        viewport.contentOffset = visible.origin;
        [viewport layoutIfNeeded];
    }
    CFTimeInterval elapsed = CACurrentMediaTime()-start;
    NSLog(@"Overlay benchmark: 10000 cells, 100 page layouts, %.3f ms/layout, %lu requests, %lu labels created",
          elapsed*10,(unsigned long)requests,(unsigned long)created);
    XCTAssertEqual(requests,24u*101);
    XCTAssertEqual(outside,0u);
    XCTAssertLessThanOrEqual(created,48u);
    NSUInteger previous = created;
    [grid reloadOverlays];
    [grid layoutIfNeeded];
    XCTAssertEqual(created,previous);
    XCTAssertEqual(requests,24u*102);
    grid.maximumVisibleOverlays = 0;
    [grid layoutIfNeeded];
    XCTAssertEqual(requests,24u*102);
}

/// A revision to the current candle must not recreate all the earlier labels.
- (void)testLiveCandleReuse {
    JHFinancialChart *chart = (id)[self example:21];
    NSUInteger index = chart.samples.count - 1;
    chart.visibleRange = NSMakeRange(index-9,10);
    JHFinancialSample *last = chart.samples.lastObject;
    __block NSUInteger calls = 0;
    __block JHChartElement *selected;
    chart.overlayViewProvider = ^UIView *(JHChartElement *mark, UIView *reuse) {
        calls++;
        return reuse ?: JHBadge();
    };
    chart.tooltipViewProvider = ^UIView *(JHChartElement *mark, UIView *reuse) {
        selected = mark;
        return reuse ?: JHBadge();
    };
    [chart selectSampleAtIndex:index];
    [chart layoutIfNeeded];
    XCTAssertEqual(selected.details[@"sample"],last);
    XCTAssertEqual(calls,10u);
    JHFinancialSample *updated = [[JHFinancialSample alloc] initWithDate:last.date open:last.open high:last.high
        low:last.low close:last.high volume:last.volume];
    XCTAssertTrue([chart upsertSample:updated]);
    [chart layoutIfNeeded];
    XCTAssertEqual(calls,11u);
    XCTAssertEqual(selected.details[@"sample"],updated);
    XCTAssertEqualWithAccuracy(selected.value,updated.close,0.001);
    [chart dismissTooltip];
    selected = nil;
    [chart selectSampleAtIndex:index];
    [chart layoutIfNeeded];
    XCTAssertEqual(selected.details[@"sample"],updated);
}

/// Title, column and body use different anchors even when their index is zero.
- (void)testTableTooltipGeometry {
    JHTableChart *table = (id)[self example:7];
    table.tableTitleString = @"Inventory";
    table.tableChartTitleItemsHeight = 36;
    [table showAnimation];
    __block JHChartElement *selected;
    table.tooltipViewProvider = ^UIView *(JHChartElement *mark, UIView *reuse) {
        selected = mark;
        return reuse ?: JHBadge();
    };
    CGFloat top = table.beginSpace;
    for (NSString *source in @[@"title",@"column",@"cell"]) {
        [table selectCellAtPoint:CGPointMake(table.beginSpace+14,top+10)];
        [table layoutIfNeeded];
        XCTAssertEqualObjects(selected.details[@"source"],source);
        XCTAssertEqualWithAccuracy(CGRectGetMinY(selected.frame),top,0.5);
        top = CGRectGetMaxY(selected.frame);
    }
}

/// The mixed chart line and bar can share an index while following different Y coordinates.
- (void)testMixedColumnTooltip {
    JHColumnChart *chart = (id)[self example:6];
    __block JHChartElement *selected;
    chart.tooltipViewProvider = ^UIView *(JHChartElement *mark, UIView *reuse) {
        selected = mark;
        return reuse ?: JHBadge();
    };
    [chart emitChartEvent:JHChartEventSelection details:@{@"source":@"overlay",@"index":@0,@"value":chart.lineValueArray[0]}];
    [chart layoutIfNeeded];
    XCTAssertNotNil(selected);
    XCTAssertEqual([chart lineGroupAtPoint:selected.point],0u);
    [chart emitChartEvent:JHChartEventSelection details:@{@"source":@"bar",@"index":@0,@"secondaryIndex":@0}];
    UIView *pin = JHBadge();
    [chart addOverlayView:pin group:0 row:0 position:JHChartPositionTopCenter];
    [chart layoutIfNeeded];
    XCTAssertEqualObjects(selected.details[@"source"],@"bar");
    XCTAssertEqualWithAccuracy(CGRectGetMidY(JHBadgeRect(pin,chart)),CGRectGetMinY(selected.frame),0.5);
}

/// Adding a control must keep the spoken chart and its adjustable actions reachable.
- (void)testAccessibleChartWithOverlay {
    JHLineChart *line = (id)[self example:0];
    XCTAssertTrue(line.isAccessibilityElement);
    JHChartOverlay *button = [line addOverlayView:[UIButton buttonWithType:UIButtonTypeSystem] position:JHChartPositionTopLeft];
    button.interactionEnabled = YES;
    [line layoutIfNeeded];
    XCTAssertFalse(line.isAccessibilityElement);
    UIAccessibilityElement *browser = line.accessibilityElements.lastObject;
    XCTAssertEqualObjects(browser.accessibilityLabel,line.accessibilityLabel);
    XCTAssertTrue(browser.accessibilityTraits & UIAccessibilityTraitAdjustable);
    [browser accessibilityIncrement];
    XCTAssertTrue(browser.accessibilityValue.length > 0);
    XCTAssertEqualObjects(browser.accessibilityValue,line.accessibilityValue);
    [button remove];
    XCTAssertTrue(line.isAccessibilityElement);
}

/// A stale handle cannot remove a label that has moved to another chart.
- (void)testMovingViewBetweenCharts {
    JHChart *a = [[JHChart alloc] initWithFrame:CGRectMake(0,0,200,160)];
    JHChart *b = [[JHChart alloc] initWithFrame:a.bounds];
    UILabel *label = [UILabel new];
    label.text = @"Old";
    JHChartOverlay *old = [a addOverlayView:label position:JHChartPositionCenter];
    old.identifier = @"tag";
    [a layoutIfNeeded];
    CGFloat width = label.bounds.size.width;
    label.text = @"New content";
    [b addOverlayView:label position:JHChartPositionBottomCenter];
    [old remove];
    [b layoutIfNeeded];
    XCTAssertNil([a overlayForIdentifier:@"tag"]);
    XCTAssertTrue(JHBadgeVisible(label,b));
    XCTAssertGreaterThan(label.bounds.size.width,width);
}

/// Programmatic selection should show the custom readout without feeding selection events back to a linked chart.
- (void)testLinkedTooltipKeepsSelectionSilent {
    JHLineChart *line = (id)[self example:0];
    line.xValues = @[@0,@1,@2,@3,@4,@5,@6];
    line.xLineDataArr = @[];
    [line showAnimation];
    __block NSUInteger events = 0;
    __block JHChartElement *sample;
    UIView *tip = JHBadge();
    line.eventHandler = ^(JHChart *sender, JHChartEvent *event) {
        if ([event.type isEqual:JHChartEventSelection]) events++;
    };
    line.tooltipViewProvider = ^UIView *(JHChartElement *element, UIView *reuse) {
        sample = element;
        return tip;
    };
    XCTAssertTrue([line selectXValue:@3]);
    [line layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(tip,line));
    XCTAssertEqualObjects(sample.details[@"x"],@3);
    XCTAssertEqual(sample.index,3u);
    XCTAssertEqualWithAccuracy(sample.value,24,0.001);
    XCTAssertEqual(events,0u);
    XCTAssertFalse([line selectXValue:@9]);
    [line layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(tip,line));
}

/// A history load shifts indexes without cancelling an active candle inspection.
- (void)testHistoryKeepsCandleTooltip {
    JHFinancialChart *chart = (id)[self example:21];
    chart.visibleRange = NSMakeRange(2,10);
    JHFinancialSample *sample = chart.samples[6];
    __block JHChartElement *selected;
    __block NSUInteger events = 0;
    UIView *tip = JHBadge();
    chart.tooltipViewProvider = ^UIView *(JHChartElement *mark,UIView *reuse) {
        selected = mark;
        return tip;
    };
    chart.eventHandler = ^(JHChart *sender, JHChartEvent *event) {
        if ([event.type isEqual:JHChartEventSelection]) events++;
    };
    [chart selectSampleAtIndex:6];
    [chart layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(tip,chart));
    NSDate *date = [chart.samples.firstObject.date dateByAddingTimeInterval:-86400];
    JHFinancialSample *prior = [[JHFinancialSample alloc] initWithDate:date open:1 high:2 low:1 close:2 volume:1];
    XCTAssertEqual([chart prependSamples:@[prior]],1u);
    [chart layoutIfNeeded];
    XCTAssertEqual(chart.selectedSampleIndex,7u);
    XCTAssertTrue(JHBadgeVisible(tip,chart));
    XCTAssertEqual(selected.index,7u);
    XCTAssertEqualObjects(selected.details[@"index"],@7);
    XCTAssertEqual(selected.details[@"sample"],sample);
    [chart showAnimation];
    [chart layoutIfNeeded];
    XCTAssertEqual(chart.selectedSampleIndex,7u);
    XCTAssertTrue(JHBadgeVisible(tip,chart));
    XCTAssertEqual(events,1u);
    [chart dismissTooltip];
    [chart showAnimation];
    [chart layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(tip,chart));
}

/// The status cover must block buttons even when the first overlay is installed while loading.
- (void)testStatusBlocksLateControls {
    JHLineChart *chart = (id)[self example:0];
    [chart showStatusMessage:@"Loading" loading:YES];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(0,0,70,40);
    JHChartOverlay *control = [chart addOverlayView:button position:JHChartPositionCenter];
    control.interactionEnabled = YES;
    [chart layoutIfNeeded];
    CGPoint center = JHOverlayCenter(chart.bounds);
    XCTAssertNotEqual([chart hitTest:center withEvent:nil],button);
    UIView *cover = [chart valueForKey:@"statusOverlay"];
    XCTAssertTrue([chart.accessibilityElements containsObject:cover]);
    [chart hideStatusMessage];
    [chart layoutIfNeeded];
    XCTAssertEqual([chart hitTest:center withEvent:nil],button);
}

/// A multi-line label fits the available width after rotation. A clipped fixed view keeps its intended size.
- (void)testOverlayResizeAndReload {
    JHChart *chart = [[JHChart alloc] initWithFrame:CGRectMake(0,0,90,240)];
    UILabel *label = [UILabel new];
    label.numberOfLines = 0;
    label.text = @"Revenue grew in April and June.";
    [chart addOverlayView:label position:JHChartPositionTopCenter];
    UIView *wide = [[UIView alloc] initWithFrame:CGRectMake(0,0,200,40)];
    [chart addOverlayView:wide position:JHChartPositionBottomCenter];
    [chart layoutIfNeeded];
    CGFloat narrowHeight = label.bounds.size.height;
    [chart reloadOverlays];
    [chart layoutIfNeeded];
    chart.frame = CGRectMake(0,0,360,240);
    [chart layoutIfNeeded];
    CGSize expected = [label sizeThatFits:chart.bounds.size];
    XCTAssertLessThan(expected.height,narrowHeight);
    XCTAssertEqualWithAccuracy(label.bounds.size.height,expected.height,0.5);
    XCTAssertEqualWithAccuracy(label.bounds.size.width,expected.width,0.5);
    XCTAssertEqualWithAccuracy(wide.bounds.size.width,200,0.5);
}

/// The anchor row may be above the viewport even though the merged cell center is visible.
- (void)testMergedAnchorAcrossViewport {
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0,0,320,130)];
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0,0,320,1630)];
    scroll.contentSize = table.bounds.size;
    [scroll addSubview:table];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < 40; i++) [rows addObject:@[@(i),@"Count"]];
    table.dataArr = rows;
    table.cellSpans = @[[[JHTableCellSpan alloc] initWithRows:NSMakeRange(0,6) columns:NSMakeRange(0,1)]];
    table.animationDuration = 0;
    UIView *pin = JHBadge();
    [table addOverlayView:pin atIndex:0 secondaryIndex:0];
    __block JHChartElement *cell;
    table.tooltipViewProvider = ^UIView *(JHChartElement *mark, UIView *reusable) {
        cell = mark;
        return reusable ?: JHBadge();
    };
    [table showAnimation];
    [scroll layoutIfNeeded];
    scroll.contentOffset = CGPointMake(0,80);
    [table selectCellAtPoint:CGPointMake(25,135)];
    [scroll layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(pin,table));
    XCTAssertEqualWithAccuracy(CGRectGetMidY(JHBadgeRect(pin,table)),135,0.5);
    XCTAssertEqualWithAccuracy(CGRectGetHeight(cell.frame),240,0.5);
    XCTAssertEqual(cell.index,0u);
    scroll.contentOffset = CGPointMake(0,400);
    [scroll layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(pin,table));
}

/// A tap in a subrow should locate that subrow and expose its numeric value.
- (void)testSubrowTooltip {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0,0,240,190)];
    table.dataArr = @[@[@[@10,@20,@30],@"Total"]];
    [table showAnimation];
    __block JHChartElement *cell;
    table.tooltipViewProvider = ^UIView *(JHChartElement *element, UIView *reuse) {
        cell = element;
        return reuse ?: JHBadge();
    };
    [table selectCellAtPoint:CGPointMake(30,115)];
    [table layoutIfNeeded];
    XCTAssertEqualObjects(cell.details[@"subRow"],@2);
    XCTAssertEqualWithAccuracy(CGRectGetMidY(cell.frame),115,0.5);
    XCTAssertEqualWithAccuracy(CGRectGetHeight(cell.frame),40,0.5);
    XCTAssertEqualWithAccuracy(cell.value,30,0.001);
}

/// A label and its tap target must disappear with the bar when scrolled under a pinned category axis.
- (void)testPinnedAxisOccludesBarAndLine {
    JHColumnChart *bars = [[JHColumnChart alloc] initWithFrame:CGRectMake(0,0,180,180)];
    bars.animationDuration = 0;
    bars.pinsValueAxis = YES;
    bars.isShowLineChart = YES;
    bars.columnWidth = 32;
    bars.valueArr = @[@[@2],@[@3],@[@2],@[@4],@[@5],@[@3],@[@4],@[@5]];
    bars.lineValueArray = @[@2,@3,@2,@4,@5,@3,@4,@5];
    UIView *badge = JHBadge(), *tip = JHBadge();
    [bars addOverlayView:badge group:0 row:0 position:JHChartPositionCenter];
    bars.tooltipViewProvider = ^UIView *(JHChartElement *mark,UIView *reuse) { return tip; };
    [bars showAnimation];
    [bars emitChartEvent:JHChartEventSelection details:@{@"source":@"overlay", @"index":@0, @"value":@2}];
    [bars layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(badge,bars));
    XCTAssertTrue(JHBadgeVisible(tip,bars));
    UIScrollView *scroll = [bars valueForKey:@"BGScrollView"];
    CALayer *axis = [bars valueForKey:@"pinnedAxis"];
    CGPoint position = JHOverlayCenter(JHBadgeRect(badge,bars));
    position.x = CGRectGetMidX(axis.frame);
    scroll.contentOffset = CGPointMake(CGRectGetMidX(JHBadgeRect(badge,bars))-position.x,0);
    [bars layoutIfNeeded];
    XCTAssertTrue(CGRectContainsPoint(axis.frame,position));
    XCTAssertFalse(JHBadgeVisible(badge,bars));
    XCTAssertFalse(JHBadgeVisible(tip,bars));
    XCTAssertEqual([bars hitTest:position withEvent:nil],scroll);
    scroll.contentOffset = CGPointZero;
    [bars layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(badge,bars));
    XCTAssertTrue(JHBadgeVisible(tip,bars));
}

/// Dismissal inside the synchronous event callback must win over a pending layout.
- (void)testDismissFromTooltipEvent {
    JHHeatmapChart *chart = (id)[self example:15];
    UIView *tip = JHBadge();
    __block NSUInteger dismissals = 0;
    chart.tooltipViewProvider = ^UIView *(JHChartElement *mark, UIView *reuse) { return tip; };
    chart.eventHandler = ^(JHChart *sender,JHChartEvent *event) {
        if (![event.type isEqual:JHChartEventOverlay]) return;
        if ([event.details[@"source"] isEqual:@"tooltip"]) [sender dismissTooltip];
        if ([event.details[@"source"] isEqual:@"tooltipDismiss"]) dismissals++;
    };
    XCTAssertTrue([chart selectDataAtPoint:CGPointMake(80,40)]);
    [chart layoutIfNeeded];
    XCTAssertEqual(dismissals,1u);
    XCTAssertFalse(JHBadgeVisible(tip,chart));
}

/// An interactive view that UIKit considers invisible must not absorb touches at its old frame.
- (void)testHiddenButtonDoesNotBlockChart {
    JHChart *chart = [[JHChart alloc] initWithFrame:CGRectMake(0,0,200,120)];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(0,0,70,44);
    JHChartOverlay *overlay = [chart addOverlayView:button position:JHChartPositionCenter];
    overlay.interactionEnabled = YES;
    [chart layoutIfNeeded];
    CGPoint point = JHOverlayCenter(chart.bounds);
    XCTAssertEqual([chart hitTest:point withEvent:nil],button);
    button.hidden = YES;
    XCTAssertEqual([chart hitTest:point withEvent:nil],chart);
    button.hidden = NO;
    button.alpha = 0;
    XCTAssertEqual([chart hitTest:point withEvent:nil],chart);
    button.alpha = 1;
    overlay.hidden = YES;
    XCTAssertEqual([chart hitTest:point withEvent:nil],chart);
}

/// Panning a line should move an active custom tooltip without firing a second selection event.
- (void)testSelectedLineTooltipFollowsViewport {
    JHLineChart *line = (id)[self example:0];
    UIView *pin = JHBadge(), *tip = JHBadge();
    [line addOverlayView:pin series:0 index:2];
    __block NSUInteger selections = 0;
    line.selectionHandler = ^(JHLineChart *sender, NSUInteger series, NSUInteger index, double value) { selections++; };
    line.tooltipViewProvider = ^UIView *(JHChartElement *mark,UIView *reuse) { return tip; };
    [line layoutIfNeeded];
    XCTAssertTrue([line selectSampleNearPoint:JHOverlayCenter(JHBadgeRect(pin,line))]);
    [line layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(tip,line));
    XCTAssertTrue([line setViewportFromFraction:0 toFraction:0.6]);
    [line layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(tip,line));
    XCTAssertEqualWithAccuracy(CGRectGetMidX(JHBadgeRect(tip,line)),CGRectGetMidX(JHBadgeRect(pin,line)),0.5);
    XCTAssertTrue([line setViewportFromFraction:0.55 toFraction:1]);
    [line layoutIfNeeded];
    XCTAssertFalse(JHBadgeVisible(tip,line));
    XCTAssertTrue([line setViewportFromFraction:0 toFraction:1]);
    [line layoutIfNeeded];
    XCTAssertTrue(JHBadgeVisible(tip,line));
    XCTAssertEqual(selections,1u);
    [line dismissTooltip];
    XCTAssertFalse(JHBadgeVisible(tip,line));
}

/// Attaching a control must preserve cached plot readings and expose the control until removal.
- (void)testExplicitAccessibilityElementsKeepControls {
    JHChart *chart = [self example:54];
    UIAccessibilityElement *reading = [[UIAccessibilityElement alloc] initWithAccessibilityContainer:chart];
    chart.accessibilityElements = @[reading];
    JHChartOverlay *button = [chart addOverlayView:[UIButton buttonWithType:UIButtonTypeSystem] position:JHChartPositionRight];
    button.interactionEnabled = YES;
    [chart layoutIfNeeded];
    XCTAssertTrue([chart.accessibilityElements containsObject:reading]);
    XCTAssertTrue([chart.accessibilityElements containsObject:button.view.superview.superview]);
    [button remove];
    XCTAssertEqualObjects(chart.accessibilityElements,@[reading]);
}

/// Repeated overlay projection must be read-only. Previously every pass appended another legend.
- (void)testStreamgraphOverlayLayoutDoesNotAccumulateCaptions {
    JHChart *chart = [self example:59];
    NSUInteger count = [[chart valueForKey:@"marks"] count];
    UIView *badge = JHBadge();
    JHChartOverlay *item = [chart addOverlayView:badge atIndex:2 secondaryIndex:0];
    for (NSUInteger i = 0; i < 30; i++) {
        item.offset = CGPointMake(i % 3,0);
        [chart layoutIfNeeded];
    }
    XCTAssertTrue(JHBadgeVisible(badge,chart));
    XCTAssertEqual([[chart valueForKey:@"marks"] count],count);
}

/// Skipping a category should skip all of its decoration paths and repeated waffle tiles in the same pass.
- (void)testSkippedCategoryIsRequestedOnlyOnce {
    for (NSNumber *index in @[@50,@52,@56,@57]) {
        JHChart *chart = [self example:index.integerValue];
        NSMutableIndexSet *categories = [NSMutableIndexSet indexSet];
        __block NSUInteger calls = 0;
        chart.overlayViewProvider = ^UIView *(JHChartElement *mark, UIView *reuse) {
            calls++;
            [categories addIndex:mark.index];
            return nil;
        };
        [chart layoutIfNeeded];
        XCTAssertGreaterThan(calls,0u);
        XCTAssertEqual(calls,categories.count,@"%@",chart.class);
    }
}

/// Variwide's two dimensions describe the height and width of one bar.
- (void)testVariwideUsesHeightAsScalar {
    JHChart *chart = [self example:48];
    __block JHChartElement *first;
    chart.overlayViewProvider = ^UIView *(JHChartElement *element, UIView *reuse) {
        if (!first) first = element;
        return nil;
    };
    [chart layoutIfNeeded];
    XCTAssertEqualWithAccuracy(first.value,18,0.001);
    XCTAssertEqualObjects(first.formattedValue,@"18");
}

/// Releasing a provider synchronously must not resurrect labels after the callback returns.
- (void)testProviderCanWithdrawDuringConfiguration {
    JHChart *chart = [self example:15];
    __weak JHChart *weakChart = chart;
    UIView *first = JHBadge(), *second = JHBadge();
    __block NSUInteger calls = 0;
    chart.overlayViewProvider = ^UIView *(JHChartElement *mark, UIView *reuse) {
        if (++calls == 1) return first;
        weakChart.overlayViewProvider = nil;
        return second;
    };
    [chart layoutIfNeeded];
    XCTAssertEqual(calls,2u);
    XCTAssertNil(chart.overlayViewProvider);
    XCTAssertNil(first.superview);
    XCTAssertNil(second.superview);
}

/// Source indexes can be unsigned sentinel values supplied by application code.
- (void)testInvalidUnsignedIndexDoesNotCrashLayout {
    JHChart *chart = [self example:15];
    UIView *badRow = JHBadge(), *badColumn = JHBadge();
    [chart addOverlayView:badRow atIndex:NSUIntegerMax];
    [chart addOverlayView:badColumn atIndex:0 secondaryIndex:NSUIntegerMax];
    XCTAssertNoThrow([chart layoutIfNeeded]);
    XCTAssertFalse(JHBadgeVisible(badRow,chart));
    XCTAssertFalse(JHBadgeVisible(badColumn,chart));
}

/// Looking up a span inside the provider must not invalidate later rows or the selected subrow.
- (void)testTableProviderCanInspectSpans {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0,0,260,260)];
    table.dataArr = @[@[@1,@2], @[@3,@4], @[@[@5,@6],@7]];
    table.cellSpans = @[[[JHTableCellSpan alloc] initWithRows:NSMakeRange(0,2) columns:NSMakeRange(1,1)]];
    [table showAnimation];
    __weak JHTableChart *source = table;
    __block NSUInteger calls = 0, merged = 0;
    table.overlayViewProvider = ^UIView *(JHChartElement *element, UIView *reuse) {
        calls++;
        if (calls == 1) [source heightFromThisDataSource];
        if ([source cellSpanAtRow:element.index column:element.secondaryIndex]) merged++;
        return nil;
    };
    __block JHChartElement *selected;
    table.tooltipViewProvider = ^UIView *(JHChartElement *element, UIView *reuse) {
        selected = element;
        return reuse ?: JHBadge();
    };
    [table selectCellAtPoint:CGPointMake(30,155)];
    [table layoutIfNeeded];
    XCTAssertEqual(calls,5u);
    XCTAssertEqual(merged,1u);
    XCTAssertEqualWithAccuracy(selected.value,6,0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMidY(selected.frame),155,0.5);
}

/// Directional zoom adjusts layout dimensions without stretching fixed viewport controls.
- (void)testSingleAxisViewportKeepsOverlayAtNativeSize {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0,0,320,200)];
    chart.values = @[@[@1,@2,@3,@4],@[@5,@6,@7,@8]];
    chart.animationDuration = 0;
    JHChartViewportView *viewport = [[JHChartViewportView alloc] initWithChart:chart];
    viewport.zoomAxis = JHChartZoomAxisHorizontal;
    JHChartOverlay *badge = [chart addOverlayView:JHBadge() position:JHChartPositionTopRight];
    [chart showAnimation];
    XCTAssertTrue([viewport setZoomScale:2 anchoredAtPoint:CGPointMake(100,80) animated:NO]);
    [viewport layoutIfNeeded];
    CGRect frame = JHBadgeRect(badge.view, viewport);
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(frame),320,0.5);
    XCTAssertEqualWithAccuracy(frame.size.width,12,0.5);
    [viewport resetViewportAnimated:NO];
    [viewport layoutIfNeeded];
    XCTAssertTrue(CGSizeEqualToSize(viewport.bounds.size,chart.bounds.size));
}
@end
