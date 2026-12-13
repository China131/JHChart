#import <XCTest/XCTest.h>
#import "../JHChartDemo/JHChart/JHChartHeader.h"
#import "../JHChartDemo/JHChart/JHChartRenderingInternal.h"
#import "../JHChartDemo/JHChart/JHPieForeBGView.h"
#import "../JHChartDemo/JHChart/JHColumnItem.h"
#import "../JHChartDemo/JHShowController.h"

/// Expose the demo's real chart instances to the regression suite.
@interface JHShowController (EventTests)
@property (nonatomic) BOOL capturesPreview;
@property (nonatomic) CGFloat previewFinancialHeight;
@property (nonatomic, readonly) JHChart *exampleChart;
@property (nonatomic, readonly) JHFinancialChart *financialChart;
@property (nonatomic, readonly) JHLineChart *trendOverview;
@property (nonatomic, readonly) JHLineChart *trendDetail;
@end

@interface JHChartEventObserver (EventTests)
- (void)observeGesture:(UIGestureRecognizer *)recognizer;
@end
@interface JHChart (EventTests)
@property (nonatomic, readonly) JHChartEventObserver *eventObserver;
- (void)inspectChartData:(UIGestureRecognizer *)recognizer;
@end

/// Supply deterministic coordinates and states for individual gesture actions.
@interface JHEventTap : UITapGestureRecognizer
@property (nonatomic) CGPoint point;
@end
@implementation JHEventTap
/// Use the chart-local location provided by the test.
- (CGPoint)locationInView:(UIView *)view { return _point; }
/// A recognized tap has the same state as the end of a continuous gesture.
- (UIGestureRecognizerState)state { return UIGestureRecognizerStateEnded; }
@end

@interface JHEventPan : UIPanGestureRecognizer
@property (nonatomic) CGPoint point;
@property (nonatomic) CGPoint movement;
@property (nonatomic) UIGestureRecognizerState phase;
@end
@implementation JHEventPan
/// Return the current sample rather than a synthetic UITouch.
- (CGPoint)locationInView:(UIView *)view { return _point; }
/// Emulate cumulative translation.
- (CGPoint)translationInView:(UIView *)view { return _movement; }
/// Allow a drag to end normally or be cancelled.
- (UIGestureRecognizerState)state { return _phase; }
@end

/// Find a visible mark from the public hit-test API without assuming undocumented geometry.
static CGPoint JHEventPoint(JHChart *chart, BOOL (^hit)(CGPoint)) {
    for (CGFloat y = 3; y < chart.bounds.size.height; y += 3) {
        for (CGFloat x = 3; x < chart.bounds.size.width; x += 3) {
            if (hit(CGPointMake(x,y))) return CGPointMake(x,y);
        }
    }
    return CGPointMake(-1,-1);
}

/// Return the relevant events in the order delivered.
static NSArray<JHChartEvent *> *JHEvents(NSArray *events, JHChartEventType type) {
    return [events filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"type == %@", type]];
}

@interface JHLineChart (EventTests)
- (void)handleLinePan:(UIPanGestureRecognizer *)gesture;
- (void)handleLinePinch:(UIPinchGestureRecognizer *)gesture;
@end
@interface JHPieForeBGView (EventTests)
- (void)selectSlice:(UITapGestureRecognizer *)tap;
@end
@interface JHRadarChart (EventTests)
- (void)handleAxisTap:(UITapGestureRecognizer *)tap;
@end
@interface JHColumnChart (EventTests)
- (void)selectOverlayPoint:(UITapGestureRecognizer *)tap;
@end
@interface JHColumnItem (EventTests)
- (void)itemsClick:(UITapGestureRecognizer *)tap;
@end
@interface JHTableChart (EventTests)
- (void)selectCellAtPoint:(CGPoint)point;
@end
@interface JHNetworkChart (EventTests)
- (void)tapNetwork:(UITapGestureRecognizer *)tap;
- (void)panNetwork:(UIPanGestureRecognizer *)gesture;
- (void)pinchNetwork:(UIPinchGestureRecognizer *)gesture;
@end
@interface JHFinancialChart (EventTests)
- (void)handleTap:(UITapGestureRecognizer *)tap;
- (void)requestOlderSamples;
@end
@interface JHParetoChart (EventTests)
- (void)selectCategory:(UITapGestureRecognizer *)tap;
@end
@interface JHDumbbellChart (EventTests)
- (void)selectRow:(UITapGestureRecognizer *)tap;
@end
@interface JHTreeChart (EventTests)
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath;
@end
@interface JHMapChart (EventTests)
- (void)handleTap:(UITapGestureRecognizer *)tap;
@end
@interface JHGanttChart (EventTests)
- (void)handleTap:(UITapGestureRecognizer *)tap;
@end
@interface JHHierarchyChart (EventTests)
- (void)handleTap:(UITapGestureRecognizer *)tap;
@end
@interface JHSankeyChart (EventTests)
- (void)handleTap:(UITapGestureRecognizer *)tap;
@end

/// Traverse the real chart view tree, including tiled bar hosts and embedded controls.
static UIView *JHDescendant(UIView *view, Class type) {
    if ([view isKindOfClass:type]) return view;
    for (UIView *child in view.subviews) {
        UIView *match = JHDescendant(child,type);
        if (match) return match;
    }
    return nil;
}

@interface JHEventPinch : UIPinchGestureRecognizer
@property (nonatomic) UIGestureRecognizerState phase;
@property (nonatomic) CGPoint point;
@end
@implementation JHEventPinch
/// Keep the zoom anchor fixed during a deterministic pinch.
- (CGPoint)locationInView:(UIView *)view { return _point; }
/// Drive the native begin, change and finish paths.
- (UIGestureRecognizerState)state { return _phase; }
@end

@interface JHChartEventTests : XCTestCase <JHGanttChartDelegate, JHHierarchyChartDelegate, JHMapChartDelegate,
                                          JHSankeyChartDelegate, JHFinancialChartDelegate>
@property (nonatomic, strong) id legacyValue;
@property (nonatomic, copy) JHFinancialHistoryCompletion completion;
@property (nonatomic, strong) JHShowController *demo;
@end

@implementation JHChartEventTests

/// Load the actual example, including its snapshot, delegate, labels and viewport.
- (JHChart *)openExample:(NSInteger)index {
    _demo = [JHShowController new];
    _demo.capturesPreview = YES;
    _demo.previewFinancialHeight = 255;
    _demo.index = index;
    _demo.view.frame = CGRectMake(0,0,400,800);
    [_demo.view setNeedsLayout];
    [_demo.view layoutIfNeeded];
    return _demo.exampleChart ?: _demo.financialChart;
}

/// Record public events without retaining the chart in either callback.
- (NSMutableArray<JHChartEvent *> *)record:(JHChart *)chart {
    NSMutableArray *events = [NSMutableArray array];
    chart.eventHandler = ^(JHChart *sender, JHChartEvent *event) {
        XCTAssertTrue(NSThread.isMainThread);
        [events addObject:event];
    };
    return events;
}

/// Exercise every example using the rendering and interaction code shipped in the demo.
- (void)checkExamples:(NSArray<NSNumber *> *)indexes type:(Class)type {
    for (NSNumber *number in indexes) @autoreleasepool {
        JHChart *main = [self openExample:number.integerValue];
        NSArray *charts = _demo.trendOverview ? @[_demo.trendOverview, _demo.trendDetail] : @[main];
        for (JHChart *chart in charts) {
            XCTAssertEqual(chart.class, type, @"Demo %@",number);
            [self checkChart:chart];
        }
    }
}

/// Check submission, a real draw or layer rebuild, interaction, clearing and one log per callback.
- (void)checkChart:(JHChart *)chart {
    chart.animationDuration = 0;
    XCTAssertFalse(chart.debugEnabled);
    XCTAssertNil(chart.eventHandler);
    NSArray *native = [chart.gestureRecognizers copy] ?: @[];
    NSMutableArray *logs = [NSMutableArray array];
    chart.debugLogHandler = ^(NSString *text) { [logs addObject:text]; };
    NSMutableArray *events = [self record:chart];
    chart.debugEnabled = YES;
    chart.debugEnabled = YES;
    XCTAssertTrue(chart.observesChartEvents);
    [chart showAnimation];
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    [chart setNeedsDisplay];
    XCTAssertNotNil([chart chartImageWithScale:1]);
    NSArray<JHChartEvent *> *submits = JHEvents(events, JHChartEventSubmit);
    XCTAssertEqual(submits.count,2u);
    XCTAssertEqual(submits.firstObject.phase,UIGestureRecognizerStateBegan);
    XCTAssertEqual(submits.lastObject.phase,UIGestureRecognizerStateEnded);
    NSArray<JHChartEvent *> *renders = JHEvents(events, JHChartEventRender);
    XCTAssertGreaterThan(renders.count,0u);
    XCTAssertEqual(renders.count%2,0u);
    for (NSUInteger i = 0; i+1 < renders.count; i += 2) {
        XCTAssertEqual(renders[i].phase,UIGestureRecognizerStateBegan);
        XCTAssertEqual(renders[i+1].phase,UIGestureRecognizerStateEnded);
        XCTAssertEqualObjects(renders[i].details,renders[i+1].details);
    }
    XCTAssertGreaterThan(JHEvents(events, JHChartEventLayout).count,0u);
    XCTAssertEqual(JHEvents(events, JHChartEventClear).count,0u);
    [self checkGestures:chart events:events];
    SEL hitTest = @selector(dataSelectionAtPoint:);
    if ([chart methodForSelector:hitTest] != [JHChart instanceMethodForSelector:hitTest]) {
        XCTAssertTrue(chart.dataInspectionEnabled, @"%@ readout is disabled", chart.class);
        [self checkInspection:chart events:events];
    }
    if ([chart isKindOfClass:JHLineChart.class]) [self checkLinePoint:(id)chart events:events];
    if ([chart isKindOfClass:JHFinancialChart.class]) [self checkCandle:(id)chart events:events];
    [chart clear];
    XCTAssertEqual(JHEvents(events, JHChartEventClear).count,1u);
    XCTAssertEqual(logs.count,events.count);
    for (NSUInteger i = 0; i < MIN(logs.count,events.count); i++) {
        XCTAssertTrue([logs[i] containsString:NSStringFromClass(chart.class)]);
        XCTAssertTrue([logs[i] hasSuffix:[events[i] description]]);
    }
    NSUInteger logged = logs.count;
    chart.debugEnabled = NO;
    [chart clear];
    XCTAssertEqual(logs.count,logged);
    XCTAssertGreaterThan(events.count,logged);
    chart.eventHandler = nil;
    XCTAssertFalse(chart.observesChartEvents);
    XCTAssertEqualObjects(chart.gestureRecognizers ?: @[],native);
}

/// Confirm the observer is attached to this particular chart and leaves its native actions intact.
- (void)checkGestures:(JHChart *)chart events:(NSMutableArray<JHChartEvent *> *)events {
    JHChartEventObserver *observer = chart.eventObserver;
    NSCountedSet *installed = [NSCountedSet set];
    NSMutableIndexSet *taps = [NSMutableIndexSet indexSet];
    UISwipeGestureRecognizerDirection directions = 0;
    NSUInteger previous = events.count;
    for (UIGestureRecognizer *gesture in chart.gestureRecognizers) {
        if (gesture.delegate != (id)observer) continue;
        XCTAssertFalse(gesture.cancelsTouchesInView);
        XCTAssertFalse(gesture.delaysTouchesBegan);
        XCTAssertFalse(gesture.delaysTouchesEnded);
        XCTAssertTrue(gesture.enabled);
        [installed addObject:gesture.class];
        if ([gesture isKindOfClass:UITapGestureRecognizer.class])
            [taps addIndex:((UITapGestureRecognizer *)gesture).numberOfTapsRequired];
        if ([gesture isKindOfClass:UISwipeGestureRecognizer.class])
            directions |= ((UISwipeGestureRecognizer *)gesture).direction;
        [observer observeGesture:gesture];
    }
    XCTAssertEqual(events.count,previous,@"An unrecognized gesture emitted an event");
    XCTAssertEqual([installed countForObject:UITapGestureRecognizer.class],2u);
    XCTAssertTrue([taps containsIndexesInRange:NSMakeRange(1,2)]);
    XCTAssertEqual([installed countForObject:UISwipeGestureRecognizer.class],4u);
    XCTAssertEqual(directions,UISwipeGestureRecognizerDirectionLeft | UISwipeGestureRecognizerDirectionRight |
                              UISwipeGestureRecognizerDirectionUp | UISwipeGestureRecognizerDirectionDown);
    for (Class type in @[UIPanGestureRecognizer.class,UILongPressGestureRecognizer.class,
                         UIPinchGestureRecognizer.class,UIRotationGestureRecognizer.class]) {
        XCTAssertEqual([installed countForObject:type],1u,@"%@",type);
    }
    JHEventTap *tap = [JHEventTap new];
    tap.point = CGPointMake(36,42);
    [observer observeGesture:tap];
    JHChartEvent *event = events.lastObject;
    XCTAssertEqualObjects(event.type,JHChartEventTap);
    XCTAssertEqual(event.phase,UIGestureRecognizerStateEnded);
    XCTAssertTrue(CGPointEqualToPoint(event.location,tap.point));
    JHEventPan *pan = [JHEventPan new];
    for (NSNumber *phase in @[@(UIGestureRecognizerStateBegan),@(UIGestureRecognizerStateChanged),@(UIGestureRecognizerStateEnded),
                              @(UIGestureRecognizerStateBegan),@(UIGestureRecognizerStateCancelled)]) {
        pan.phase = phase.integerValue;
        pan.movement = CGPointMake(7*phase.integerValue,-12);
        [observer observeGesture:pan];
        event = events.lastObject;
        XCTAssertEqualObjects(event.type,JHChartEventPan);
        XCTAssertEqual(event.phase,pan.phase);
        XCTAssertTrue(CGPointEqualToPoint(event.translation,pan.movement));
    }
}

/// A hit reports the actual input indexes once. A miss dismisses that reading exactly once.
- (void)checkInspection:(JHChart *)chart events:(NSMutableArray *)events {
    CGPoint point = JHEventPoint(chart, ^BOOL(CGPoint p) { return [chart dataSelectionAtPoint:p] != nil; });
    XCTAssertGreaterThanOrEqual(point.x,0,@"%@", chart.class);
    if (point.x < 0) return;
    JHChartDataSelection *expected = [chart dataSelectionAtPoint:point];
    __block NSUInteger calls = 0;
    chart.dataSelectionHandler = ^(JHChart *sender, JHChartDataSelection *hit) {
        calls++;
        XCTAssertEqual(hit.index,expected.index);
        XCTAssertEqual(hit.secondaryIndex,expected.secondaryIndex);
    };
    JHEventTap *tap = [JHEventTap new];
    tap.point = point;
    [chart inspectChartData:tap];
    [chart inspectChartData:tap];
    XCTAssertEqual(calls,1u);
    NSArray<JHChartEvent *> *hits = JHEvents(events,JHChartEventSelection);
    XCTAssertEqual(hits.count,1u);
    JHChartDataSelection *selection = hits.firstObject.details[@"selection"];
    XCTAssertEqualObjects(selection.readings,expected.readings);
    XCTAssertEqualObjects(hits.firstObject.details[@"index"],@(expected.index));
    XCTAssertEqualObjects(hits.firstObject.details[@"secondaryIndex"],@(expected.secondaryIndex));
    XCTAssertFalse([chart selectDataAtPoint:CGPointMake(-5,-5)]);
    [chart clearDataSelection];
    XCTAssertEqual(JHEvents(events,JHChartEventDeselection).count,1u);
}

/// Check all Line configurations in the catalog.
- (void)testLineEvents { [self checkExamples:@[@0, @1, @2, @3, @12, @13, @35, @41, @74] type:JHLineChart.class]; }
/// Check all Pie configurations in the catalog.
- (void)testPieEvents { [self checkExamples:@[@4, @77] type:JHPieChart.class]; }
/// Check all Ring configurations in the catalog.
- (void)testRingEvents { [self checkExamples:@[@5] type:JHRingChart.class]; }
/// Check all Column configurations in the catalog.
- (void)testColumnEvents { [self checkExamples:@[@6, @10, @31, @32, @75] type:JHColumnChart.class]; }
/// Check all Table configurations in the catalog.
- (void)testTableEvents { [self checkExamples:@[@7, @40] type:JHTableChart.class]; }
/// Check all Radar configurations in the catalog.
- (void)testRadarEvents { [self checkExamples:@[@8] type:JHRadarChart.class]; }
/// Check all Scatter configurations in the catalog.
- (void)testScatterEvents { [self checkExamples:@[@9, @11, @65, @76] type:JHScatterChart.class]; }
/// Check all Histogram configurations in the catalog.
- (void)testHistogramEvents { [self checkExamples:@[@14] type:JHHistogramChart.class]; }
/// Check all Heatmap configurations in the catalog.
- (void)testHeatmapEvents { [self checkExamples:@[@15, @16, @66] type:JHHeatmapChart.class]; }
/// Check all Interval configurations in the catalog.
- (void)testIntervalEvents { [self checkExamples:@[@17, @18, @19, @20] type:JHIntervalChart.class]; }
/// Check all Financial configurations in the catalog.
- (void)testFinancialEvents { [self checkExamples:@[@21, @22, @67, @68] type:JHFinancialChart.class]; }
/// Check all Waterfall configurations in the catalog.
- (void)testWaterfallEvents { [self checkExamples:@[@23] type:JHWaterfallChart.class]; }
/// Check all Funnel configurations in the catalog.
- (void)testFunnelEvents { [self checkExamples:@[@24] type:JHFunnelChart.class]; }
/// Check all Gauge configurations in the catalog.
- (void)testGaugeEvents { [self checkExamples:@[@25] type:JHGaugeChart.class]; }
/// Check all Gantt configurations in the catalog.
- (void)testGanttEvents { [self checkExamples:@[@26] type:JHGanttChart.class]; }
/// Check all Hierarchy configurations in the catalog.
- (void)testHierarchyEvents { [self checkExamples:@[@27, @28] type:JHHierarchyChart.class]; }
/// Check all Sankey configurations in the catalog.
- (void)testSankeyEvents { [self checkExamples:@[@29] type:JHSankeyChart.class]; }
/// Check all Map configurations in the catalog.
- (void)testMapEvents { [self checkExamples:@[@30] type:JHMapChart.class]; }
/// Check all Wave configurations in the catalog.
- (void)testWaveEvents { [self checkExamples:@[@33, @34] type:JHWaveChart.class]; }
/// Check all Bullet configurations in the catalog.
- (void)testBulletEvents { [self checkExamples:@[@36] type:JHBulletChart.class]; }
/// Check all Violin configurations in the catalog.
- (void)testViolinEvents { [self checkExamples:@[@37] type:JHViolinChart.class]; }
/// Check all VolumeProfile configurations in the catalog.
- (void)testVolumeProfileEvents { [self checkExamples:@[@38] type:JHVolumeProfileChart.class]; }
/// Check all Network configurations in the catalog.
- (void)testNetworkEvents { [self checkExamples:@[@39] type:JHNetworkChart.class]; }
/// Check all Pareto configurations in the catalog.
- (void)testParetoEvents { [self checkExamples:@[@42] type:JHParetoChart.class]; }
/// Check all OrderBookDepth configurations in the catalog.
- (void)testOrderBookDepthEvents { [self checkExamples:@[@43] type:JHOrderBookDepthChart.class]; }
/// Check all Dumbbell configurations in the catalog.
- (void)testDumbbellEvents { [self checkExamples:@[@44] type:JHDumbbellChart.class]; }
/// Check all Tree configurations in the catalog.
- (void)testTreeEvents { [self checkExamples:@[@45] type:JHTreeChart.class]; }
/// Check all Mekko configurations in the catalog.
- (void)testMekkoEvents { [self checkExamples:@[@46, @47, @48] type:JHMekkoChart.class]; }
/// Check all Rose configurations in the catalog.
- (void)testRoseEvents { [self checkExamples:@[@49] type:JHRoseChart.class]; }
/// Check all RadialBar configurations in the catalog.
- (void)testRadialBarEvents { [self checkExamples:@[@50, @73] type:JHRadialBarChart.class]; }
/// Inspect the shared-axis example through the standard submission and interaction hooks.
- (void)testCombinedEvents { [self checkExamples:@[@72] type:JHCombinedChart.class]; }
/// Check all Pyramid configurations in the catalog.
- (void)testPyramidEvents { [self checkExamples:@[@51] type:JHPyramidChart.class]; }
/// Check all Waffle configurations in the catalog.
- (void)testWaffleEvents { [self checkExamples:@[@52] type:JHWaffleChart.class]; }
/// Check all PackedBubble configurations in the catalog.
- (void)testPackedBubbleEvents { [self checkExamples:@[@53] type:JHPackedBubbleChart.class]; }
/// Check all WordCloud configurations in the catalog.
- (void)testWordCloudEvents { [self checkExamples:@[@54] type:JHWordCloudChart.class]; }
/// Check all Venn configurations in the catalog.
- (void)testVennEvents { [self checkExamples:@[@55] type:JHVennChart.class]; }
/// Check all Parallel configurations in the catalog.
- (void)testParallelEvents { [self checkExamples:@[@56] type:JHParallelChart.class]; }
/// Check all Ternary configurations in the catalog.
- (void)testTernaryEvents { [self checkExamples:@[@57] type:JHTernaryChart.class]; }
/// Check all Chord configurations in the catalog.
- (void)testChordEvents { [self checkExamples:@[@58] type:JHChordChart.class]; }
/// Check all Streamgraph configurations in the catalog.
- (void)testStreamgraphEvents { [self checkExamples:@[@59] type:JHStreamgraphChart.class]; }
/// Check all Sparkline configurations in the catalog.
- (void)testSparklineEvents { [self checkExamples:@[@60, @61, @62, @63, @64] type:JHSparklineChart.class]; }

/// Capture existing delegate payloads and compare them with the event pipeline.
- (void)ganttChart:(JHGanttChart *)chart didSelectTask:(JHGanttTask *)task index:(NSUInteger)index {
    self.legacyValue = task;
}

/// Capture the selected model object, including nested nodes.
- (void)hierarchyChart:(JHHierarchyChart *)chart didSelectNode:(JHHierarchyNode *)node { self.legacyValue = node; }

/// Capture the selected region by identity.
- (void)mapChart:(JHMapChart *)chart didSelectRegion:(JHMapRegion *)region { self.legacyValue = region; }

/// Keep flow nodes and links distinct.
- (void)sankeyChart:(JHSankeyChart *)chart didSelectNodeAtIndex:(NSUInteger)index { self.legacyValue = @(index); }

/// Retain the original link object for comparison.
- (void)sankeyChart:(JHSankeyChart *)chart didSelectLink:(JHSankeyLink *)link index:(NSUInteger)index { self.legacyValue = link; }

/// Record the immutable source quote.
- (void)financialChart:(JHFinancialChart *)chart didSelectSample:(JHFinancialSample *)sample index:(NSUInteger)index {
    self.legacyValue = sample;
}

/// Hold the completion to test both asynchronous success and an invalidated request.
- (void)financialChart:(JHFinancialChart *)chart loadHistoryBeforeDate:(NSDate *)date
            completion:(JHFinancialHistoryCompletion)completion {
    self.completion = completion;
}

/// Test a real hit and a miss against both an optional delegate and an event-only subscriber.
- (void)testTaskRegionAndHierarchyDelegates {
    for (NSNumber *number in @[@26,@27,@28,@30]) {
        JHChart *chart = [self openExample:number.integerValue];
        NSArray *events = [self record:chart];
        JHEventTap *tap = [JHEventTap new];
        NSString *key;
        if ([chart isKindOfClass:JHGanttChart.class]) {
            JHGanttChart *gantt = (id)chart;
            gantt.delegate = self;
            key = @"task";
            tap.point = JHEventPoint(chart, ^BOOL(CGPoint p){ return [gantt taskIndexAtPoint:p] != NSNotFound; });
        } else if ([chart isKindOfClass:JHMapChart.class]) {
            JHMapChart *map = (id)chart;
            map.delegate = self;
            key = @"region";
            tap.point = JHEventPoint(chart, ^BOOL(CGPoint p){ return [map regionAtPoint:p] != nil; });
        } else {
            JHHierarchyChart *hierarchy = (id)chart;
            hierarchy.delegate = self;
            key = @"node";
            tap.point = JHEventPoint(chart, ^BOOL(CGPoint p){ return [hierarchy nodeAtPoint:p] != nil; });
        }
        self.legacyValue = nil;
        [(id)chart handleTap:tap];
        XCTAssertNotNil(self.legacyValue);
        XCTAssertEqual(JHEvents(events,JHChartEventSelection).lastObject.details[key],self.legacyValue);
        [(id)chart setDelegate:nil];
        [(id)chart handleTap:tap];
        tap.point = CGPointMake(-2,-2);
        [(id)chart handleTap:tap];
        XCTAssertEqual(JHEvents(events,JHChartEventSelection).count,2u,@"%@", chart.class);
    }
}

/// Hit nodes before ribbons, retaining the source link even with no delegate.
- (void)testSankeySelectionEvents {
    JHSankeyChart *chart = (id)[self openExample:29];
    chart.delegate = self;
    NSArray *events = [self record:chart];
    JHEventTap *tap = [JHEventTap new];
    tap.point = JHEventPoint(chart,^BOOL(CGPoint p){ return [chart nodeIndexAtPoint:p] != NSNotFound; });
    [chart handleTap:tap];
    XCTAssertNotNil(self.legacyValue);
    XCTAssertEqualObjects(JHEvents(events,JHChartEventSelection).lastObject.details[@"index"],self.legacyValue);
    tap.point = JHEventPoint(chart,^BOOL(CGPoint p){
        return [chart linkIndexAtPoint:p] != NSNotFound && [chart nodeIndexAtPoint:p] == NSNotFound;
    });
    [chart handleTap:tap];
    XCTAssertTrue([self.legacyValue isKindOfClass:JHSankeyLink.class]);
    XCTAssertEqual(JHEvents(events,JHChartEventSelection).lastObject.details[@"link"],self.legacyValue);
    chart.delegate = nil;
    [chart handleTap:tap];
    XCTAssertEqual(JHEvents(events,JHChartEventSelection).count,3u);
}

/// Confirm selection and explicit dismissal for a pie slice and the original radar label index.
- (void)testPieAndRadarCallbacks {
    JHPieChart *pie = (id)[self openExample:4];
    NSArray *events = [self record:pie];
    JHPieForeBGView *overlay = (id)JHDescendant(pie,JHPieForeBGView.class);
    XCTAssertNotNil(overlay);
    JHEventTap *tap = [JHEventTap new];
    tap.point = CGPointMake(CGRectGetMidX(overlay.bounds)+20,CGRectGetMidY(overlay.bounds)+2);
    [overlay selectSlice:tap];
    [overlay selectSlice:tap];
    XCTAssertEqualObjects(JHEvents(events,JHChartEventSelection).firstObject.details[@"index"],@0);
    XCTAssertEqualObjects(JHEvents(events,JHChartEventDeselection).firstObject.details[@"index"],@0);
    tap.point = CGPointZero;
    [overlay selectSlice:tap];
    XCTAssertEqual(JHEvents(events,JHChartEventSelection).count,1u);

    JHRadarChart *radar = (id)[self openExample:8];
    events = [self record:radar];
    UIView *axis = radar.subviews[1];
    [radar handleAxisTap:(id)axis.gestureRecognizers.firstObject];
    JHChartEvent *selection = JHEvents(events,JHChartEventSelection).lastObject;
    XCTAssertEqualObjects(selection.details[@"index"],@(axis.tag));
    XCTAssertGreaterThan([selection.details[@"values"] count],0u);
}

/// Route original bar, stack and overlay indexes with no delegate installed.
- (void)testBarAndOverlayCallbacks {
    for (NSNumber *number in @[@6,@10,@31,@32]) {
        JHColumnChart *chart = (id)[self openExample:number.integerValue];
        chart.delegate = nil;
        NSArray *events = [self record:chart];
        JHColumnItem *item = (id)JHDescendant(chart,JHColumnItem.class);
        UIView *segment = item.subviews.lastObject ?: item;
        XCTAssertNotNil(item);
        [item itemsClick:(id)segment.gestureRecognizers.firstObject];
        NSDictionary *hit = JHEvents(events,JHChartEventSelection).lastObject.details;
        XCTAssertEqualObjects(hit[@"index"],@(item.index.section));
        XCTAssertEqualObjects(hit[@"secondaryIndex"],@(item.index.row));
        XCTAssertEqualObjects(hit[@"segment"],@(segment.tag));
        if (number.integerValue == 6) {
            JHEventTap *tap = [JHEventTap new];
            tap.point = JHEventPoint(chart,^BOOL(CGPoint p){ return [chart lineGroupAtPoint:p] != NSNotFound; });
            NSUInteger group = [chart lineGroupAtPoint:tap.point];
            [chart selectOverlayPoint:tap];
            hit = JHEvents(events,JHChartEventSelection).lastObject.details;
            XCTAssertEqualObjects(hit[@"source"],@"overlay");
            XCTAssertEqualObjects(hit[@"index"],@(group));
        }
        [chart setCategoryScale:2 anchoredAtPoint:CGPointMake(40,50)];
        [chart layoutIfNeeded];
        XCTAssertEqualObjects(JHEvents(events,JHChartEventViewport).lastObject.details[@"scale"],@2);
    }
}

/// Logging alone must observe line markers and restore the original recognizers when disabled.
- (void)testColumnOverlayDebugWithoutDelegateOrHandler {
    JHColumnChart *chart = (id)[self openExample:6];
    chart.delegate = nil;
    NSArray *native = chart.gestureRecognizers ?: @[];
    NSMutableArray *logs = [NSMutableArray array];
    chart.debugLogHandler = ^(NSString *message) { [logs addObject:message]; };
    chart.debugEnabled = YES;
    NSUInteger markers = 0;
    for (UIGestureRecognizer *gesture in chart.gestureRecognizers) {
        if (gesture.delegate == (id)chart && [gesture isKindOfClass:UITapGestureRecognizer.class] && gesture.enabled)
            markers++;
    }
    XCTAssertEqual(markers,1u);
    JHEventTap *tap = [JHEventTap new];
    tap.point = JHEventPoint(chart,^BOOL(CGPoint p){ return [chart lineGroupAtPoint:p] != NSNotFound; });
    [chart selectOverlayPoint:tap];
    XCTAssertTrue([logs.lastObject containsString:@"selection ended source=overlay"]);
    chart.debugEnabled = NO;
    XCTAssertEqualObjects(chart.gestureRecognizers ?: @[],native);
}

/// Headers and ordinary or merged cell taps also work with a nil table delegate.
- (void)testTableSelectionWithoutDelegate {
    for (NSNumber *example in @[@7,@40]) {
        JHTableChart *table = (id)[self openExample:example.integerValue];
        table.delegate = nil;
        NSArray *events = [self record:table];
        CGFloat x = table.beginSpace + 8, top = table.beginSpace;
        BOOL merged = example.integerValue == 40;
        if (merged) {
            [table selectCellAtPoint:CGPointMake(x,top+table.minHeightItems+12)];
            [table selectCellAtPoint:CGPointMake(x,top+2*table.minHeightItems+12)];
            XCTAssertEqualObjects(JHEvents(events,JHChartEventSelection).firstObject.details[@"value"],@"East");
            XCTAssertEqualObjects(JHEvents(events,JHChartEventSelection).lastObject.details[@"value"],@"East");
        } else {
            [table selectCellAtPoint:CGPointMake(x,top+8)];
            XCTAssertEqualObjects(JHEvents(events,JHChartEventSelection).lastObject.details[@"source"],@"column");
            [table selectCellAtPoint:CGPointMake(x,top+table.colTitleHeight+12)];
        }
        NSDictionary *details = JHEvents(events,JHChartEventSelection).lastObject.details;
        XCTAssertEqualObjects(details[@"source"],@"cell");
        XCTAssertEqualObjects(details[@"index"],@(merged ? 1 : 0));
        XCTAssertEqualObjects(details[@"secondaryIndex"],@0);
        [table clear];
        [table selectCellAtPoint:CGPointMake(x,top+8)];
        XCTAssertEqual(JHEvents(events,JHChartEventSelection).count,2u);
    }
}

/// Check the original category and item after sorting or filtering.
- (void)testParetoAndDumbbellCallbacks {
    JHParetoChart *pareto = (id)[self openExample:42];
    NSArray *events = [self record:pareto];
    JHEventTap *tap = [JHEventTap new];
    tap.point = JHEventPoint(pareto, ^BOOL(CGPoint p){ return [pareto categoryIndexAtPoint:p] != NSNotFound; });
    __block NSUInteger selected = NSNotFound;
    pareto.categorySelectionHandler = ^(JHParetoChart *chart, NSUInteger index, double value, double percent) { selected = index; };
    [pareto selectCategory:tap];
    XCTAssertNotEqual(selected,NSNotFound);
    XCTAssertEqualObjects(JHEvents(events,JHChartEventSelection).lastObject.details[@"index"],@(selected));
    pareto.categorySelectionHandler = nil;
    [pareto selectCategory:tap];
    XCTAssertEqual(JHEvents(events,JHChartEventSelection).count,2u);
    JHDumbbellChart *dumbbell = (id)[self openExample:44];
    events = [self record:dumbbell];
    tap.point = JHEventPoint(dumbbell, ^BOOL(CGPoint p){ return [dumbbell itemIndexAtPoint:p] != NSNotFound; });
    selected = NSNotFound;
    dumbbell.itemSelectionHandler = ^(JHDumbbellChart *chart, NSUInteger index, JHDumbbellItem *item){ selected = index; };
    [dumbbell selectRow:tap];
    XCTAssertNotEqual(selected,NSNotFound);
    XCTAssertEqualObjects(JHEvents(events,JHChartEventSelection).lastObject.details[@"index"],@(selected));
    tap.point = CGPointMake(-1,-1);
    [dumbbell selectRow:tap];
    XCTAssertEqual(JHEvents(events,JHChartEventDeselection).count,1u);
}

/// All quadrant, stacked, depth and linked charts must report the original domain and value.
- (void)checkLinePoint:(JHLineChart *)chart events:(NSArray *)events {
    __block NSUInteger selected = NSNotFound, series = NSNotFound;
    __block id domain = nil;
    __block double amount = 0;
    chart.selectionHandler = ^(JHLineChart *sender, NSUInteger line, NSUInteger index, double value) {
        selected = index;
        series = line;
        amount = value;
    };
    chart.domainSelectionHandler = ^(JHLineChart *sender, id x, NSDictionary *values) { domain = x; };
    XCTAssertTrue([chart selectSampleNearPoint:CGPointMake(CGRectGetMidX(chart.bounds),CGRectGetMidY(chart.bounds))],@"Demo %ld",(long)_demo.index);
    NSDictionary *hit = JHEvents(events,JHChartEventSelection).lastObject.details;
    XCTAssertNotEqual(selected,NSNotFound);
    XCTAssertEqualObjects(hit[@"index"],@(selected));
    XCTAssertEqualObjects(hit[@"secondaryIndex"],@(series));
    XCTAssertEqualObjects(hit[@"value"],@(amount));
    XCTAssertEqualObjects(hit[@"x"],domain);
    XCTAssertFalse([chart selectSampleNearPoint:CGPointMake(-2,-2)]);
    XCTAssertEqual(JHEvents(events,JHChartEventSelection).count,1u);
}

/// Crosshair selection is deduplicated and returns the original quote for all four candle configurations.
- (void)checkCandle:(JHFinancialChart *)chart events:(NSArray *)events {
    chart.delegate = self;
    self.legacyValue = nil;
    JHEventTap *tap = [JHEventTap new];
    tap.point = CGPointMake(CGRectGetMidX(chart.bounds),CGRectGetMidY(chart.bounds));
    [chart handleTap:tap];
    [chart handleTap:tap];
    NSArray<JHChartEvent *> *selection = JHEvents(events,JHChartEventSelection);
    XCTAssertEqual(selection.count,1u);
    XCTAssertNotNil(self.legacyValue);
    XCTAssertEqual(selection.lastObject.details[@"sample"],self.legacyValue);
    XCTAssertEqualObjects(selection.lastObject.details[@"index"],@(chart.selectedSampleIndex));
    [chart selectSampleAtIndex:NSNotFound];
    XCTAssertEqual(JHEvents(events,JHChartEventDeselection).count,1u);
}

/// A range has its own continuous phases. Linked updates must not feed back into the sender.
- (void)testLineNavigationRangeAndLegend {
    JHLineChart *chart = (id)[self openExample:35];
    XCTAssertTrue([chart setViewportFromFraction:0 toFraction:1]);
    [chart layoutIfNeeded];
    NSArray *events = [self record:chart];
    JHEventPinch *pinch = [JHEventPinch new];
    pinch.point = CGPointMake(170,100);
    pinch.phase = UIGestureRecognizerStateBegan;
    [chart handleLinePinch:pinch];
    pinch.phase = UIGestureRecognizerStateChanged;
    pinch.scale = 2;
    [chart handleLinePinch:pinch];
    NSDictionary *bounds = JHEvents(events,JHChartEventViewport).lastObject.details;
    XCTAssertEqualWithAccuracy([bounds[@"end"] doubleValue]-[bounds[@"start"] doubleValue],0.5,0.0001);
    JHEventPan *pan = [JHEventPan new];
    pan.point = CGPointMake(100,100);
    pan.phase = UIGestureRecognizerStateBegan;
    [chart handleLinePan:pan];
    pan.movement = CGPointMake(-24,0);
    pan.phase = UIGestureRecognizerStateChanged;
    [chart handleLinePan:pan];
    XCTAssertGreaterThan([JHEvents(events,JHChartEventViewport).lastObject.details[@"start"] doubleValue],[bounds[@"start"] doubleValue]);
    [chart layoutIfNeeded];
    chart.enablesRangeSelection = YES;
    __block NSUInteger calls = 0;
    chart.rangeSelectionHandler = ^(JHLineChart *sender, id lower, id upper) { calls++; };
    for (NSNumber *terminal in @[@(UIGestureRecognizerStateEnded),@(UIGestureRecognizerStateCancelled)]) {
        pan.point = CGPointMake(100,110);
        pan.phase = UIGestureRecognizerStateBegan;
        [chart handleLinePan:pan];
        pan.point = CGPointMake(245,110);
        pan.phase = UIGestureRecognizerStateChanged;
        [chart handleLinePan:pan];
        pan.phase = terminal.integerValue;
        [chart handleLinePan:pan];
        XCTAssertEqual(JHEvents(events,JHChartEventRange).lastObject.phase,pan.phase);
    }
    NSArray<JHChartEvent *> *ranges = JHEvents(events,JHChartEventRange);
    XCTAssertEqual(ranges.count,6u);
    XCTAssertEqual(calls,1u);
    if (ranges.count < 3) return;
    NSDictionary *range = ranges[2].details;
    XCTAssertTrue([chart selectXRangeFrom:range[@"lower"] to:range[@"upper"]]);
    XCTAssertTrue([chart selectXValue:range[@"lower"]]);
    XCTAssertEqual(JHEvents(events,JHChartEventRange).count,6u);
    XCTAssertEqual(JHEvents(events,JHChartEventSelection).count,0u);
    UIButton *series = (id)JHDescendant(chart.seriesLegendView,UIButton.class);
    [series sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertEqualObjects(JHEvents(events,JHChartEventLegend).lastObject.details[@"hidden"],@YES);
}

/// Interactions update the selected node independently of zoom and translation.
- (void)testNetworkCallbacks {
    JHNetworkChart *chart = (id)[self openExample:39];
    NSArray *events = [self record:chart];
    JHEventTap *tap = [JHEventTap new];
    tap.point = JHEventPoint(chart,^BOOL(CGPoint p){ return [chart nodeIndexAtPoint:p]!=NSNotFound; });
    __block NSUInteger selected = NSNotFound;
    chart.selectionHandler = ^(JHNetworkChart *sender, NSUInteger index){ selected = index; };
    [chart tapNetwork:tap];
    XCTAssertNotEqual(selected,NSNotFound);
    XCTAssertEqualObjects(JHEvents(events,JHChartEventSelection).lastObject.details[@"index"],@(selected));
    tap.point = CGPointMake(-30,-30);
    [chart tapNetwork:tap];
    XCTAssertEqualObjects(JHEvents(events,JHChartEventDeselection).lastObject.details[@"index"],@(selected));
    JHEventPan *pan = [JHEventPan new];
    pan.phase = UIGestureRecognizerStateBegan;
    [chart panNetwork:pan];
    pan.movement = CGPointMake(9,-3);
    pan.phase = UIGestureRecognizerStateChanged;
    [chart panNetwork:pan];
    XCTAssertEqualObjects(JHEvents(events,JHChartEventViewport).lastObject.details[@"offset"],[NSValue valueWithCGPoint:pan.movement]);
    pan.phase = UIGestureRecognizerStateCancelled;
    [chart panNetwork:pan];
    JHEventPinch *pinch = [JHEventPinch new];
    pinch.phase = UIGestureRecognizerStateBegan;
    pinch.point = CGPointMake(150,90);
    [chart pinchNetwork:pinch];
    pinch.scale = 2;
    pinch.phase = UIGestureRecognizerStateChanged;
    [chart pinchNetwork:pinch];
    XCTAssertEqualObjects(JHEvents(events,JHChartEventViewport).lastObject.details[@"scale"],@2);
    [chart resetViewport];
    XCTAssertEqualObjects(JHEvents(events,JHChartEventViewport).lastObject.details[@"scale"],@1);
}

/// Rows return the tapped model and the expansion state after the visible list is rebuilt.
- (void)testBranchCallbacksAndParallelFilter {
    JHTreeChart *tree = (id)[self openExample:45];
    NSArray *events = [self record:tree];
    __block JHHierarchyNode *selected = nil;
    __block NSUInteger expanded = 0;
    tree.nodeSelectionHandler = ^(JHTreeChart *sender,JHHierarchyNode *node){ selected = node; };
    tree.nodeExpansionHandler = ^(JHTreeChart *sender,JHHierarchyNode *node,BOOL open){ expanded++; };
    JHHierarchyNode *root = tree.visibleNodes.firstObject;
    BOOL initial = [tree isNodeExpanded:root];
    [tree tableView:(id)JHDescendant(tree,UITableView.class) didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
    XCTAssertEqual(selected,root);
    XCTAssertEqual(expanded,1u);
    XCTAssertEqual(JHEvents(events,JHChartEventSelection).lastObject.details[@"node"],root);
    XCTAssertEqualObjects(JHEvents(events,JHChartEventExpansion).lastObject.details[@"expanded"],@(!initial));
    JHParallelChart *parallel = (id)[self openExample:56];
    events = [self record:parallel];
    XCTAssertFalse([parallel filterColumn:NSNotFound minimum:0 maximum:1]);
    XCTAssertTrue([parallel filterColumn:0 minimum:10 maximum:50]);
    [parallel clearFilter];
    [parallel clearFilter];
    XCTAssertEqual(JHEvents(events,JHChartEventFilter).count,2u);
    XCTAssertEqualObjects(JHEvents(events,JHChartEventFilter).lastObject.details[@"source"],@"reset");
}

/// Debugging, callbacks and gesture ownership must be scoped to one view and switch independently.
- (void)testObservationLifetimeAndIsolation {
    JHRoseChart *other = [JHRoseChart new];
    NSMutableArray *messages = [NSMutableArray array];
    JHChartDebugLogHandler sink = ^(NSString *text) { [messages addObject:text]; };
    other.debugLogHandler = sink;
    __weak JHRoseChart *released;
    @autoreleasepool {
        JHRoseChart *chart = [[JHRoseChart alloc] initWithFrame:CGRectMake(0,0,240,220)];
        released = chart;
        chart.debugLogHandler = sink;
        chart.debugEnabled = YES;
        [chart showAnimation];
        XCTAssertEqual(messages.count,2u);
        [other showAnimation];
        XCTAssertEqual(messages.count,2u);
        XCTAssertFalse(other.observesChartEvents);
        NSArray *observers = chart.gestureRecognizers;
        __block NSUInteger calls = 0;
        chart.eventHandler = ^(JHChart *sender,JHChartEvent *event){ calls++; sender.eventHandler = nil; };
        [chart clear];
        XCTAssertEqual(calls,1u);
        XCTAssertEqual(messages.count,3u);
        XCTAssertEqualObjects(chart.gestureRecognizers,observers);
        [chart clear];
        XCTAssertEqual(calls,1u);
        XCTAssertEqual(messages.count,4u);
        chart.debugEnabled = NO;
        XCTAssertEqual(chart.gestureRecognizers.count,0u);
        [chart showAnimation];
        XCTAssertEqual(messages.count,4u);
        chart.debugEnabled = YES;
    }
    XCTAssertNil(released);
}

/// Programmatic viewport callbacks use the effective scroll coordinates of the embedded chart.
- (void)testViewportAndStatusEvents {
    JHHeatmapChart *chart = (id)[self openExample:15];
    JHChartViewportView *view = (id)JHDescendant(_demo.view,JHChartViewportView.class);
    NSArray *events = [self record:chart];
    XCTAssertTrue([view setZoomScale:2 anchoredAtPoint:CGPointMake(85,70) animated:NO]);
    view.contentOffset = CGPointMake(14,17);
    NSDictionary *last = JHEvents(events,JHChartEventViewport).lastObject.details;
    XCTAssertEqualObjects(last[@"offset"],[NSValue valueWithCGPoint:view.contentOffset]);
    XCTAssertEqualObjects(last[@"scale"],@2);
    [chart showStatusMessage:@"Loading" loading:YES];
    [chart showStatusMessage:@"Empty" loading:NO];
    [chart hideStatusMessage];
    [chart hideStatusMessage];
    NSArray *states = [JHEvents(events,JHChartEventStatus) valueForKeyPath:@"details.source"];
    XCTAssertEqualObjects(states,(@[@"loading",@"message",@"hidden"]));
    XCTAssertNotNil([chart chartPNGDataWithScale:1]);
    XCTAssertNotNil([chart chartJPEGDataWithScale:1 quality:0.75]);
    XCTAssertNil([chart chartImageWithScale:NAN]);
    XCTAssertNotNil([chart chartPDFData]);
    NSArray<JHChartEvent *> *exported = JHEvents(events,JHChartEventExport);
    XCTAssertEqualObjects([exported valueForKeyPath:@"details.source"],(@[@"png",@"jpeg",@"image",@"pdf"]));
    XCTAssertEqualObjects([exported valueForKeyPath:@"details.success"],(@[@YES,@YES,@NO,@YES]));
}

/// Price and study gestures report effective changes and avoid repeating identical state.
- (void)testFinancialAxisAndStudyEvents {
    JHFinancialChart *chart = (id)[self openExample:21];
    NSArray *events = [self record:chart];
    chart.visibleRange = NSMakeRange(2,10);
    chart.visibleRange = NSMakeRange(2,10);
    XCTAssertTrue([chart setPriceRangeFrom:4 to:20]);
    [chart resetPriceRange];
    XCTAssertTrue([chart setPanelHeight:45 forIndicator:JHFinancialIndicatorMACD]);
    NSArray *sources = [JHEvents(events,JHChartEventViewport) valueForKeyPath:@"details.source"];
    XCTAssertEqualObjects(sources,(@[@"candles",@"price",@"automaticPrice",@"panel"]));
}

/// A history request receives exactly one terminal phase, including cancellation and a late response.
- (void)testFinancialHistoryLifecycle {
    for (NSNumber *phase in @[@(UIGestureRecognizerStateEnded),@(UIGestureRecognizerStateFailed),@(UIGestureRecognizerStateCancelled)]) {
        JHFinancialChart *chart = (id)[self openExample:21];
        chart.delegate = self;
        self.completion = nil;
        chart.hasMoreHistory = YES;
        NSArray *events = [self record:chart];
        [chart requestOlderSamples];
        [chart requestOlderSamples];
        XCTAssertNotNil(self.completion);
        if (!self.completion) return;
        if (phase.integerValue == UIGestureRecognizerStateCancelled) [chart clear];
        JHFinancialHistoryCompletion completion = self.completion;
        NSArray *page = phase.integerValue == UIGestureRecognizerStateFailed ? nil : @[];
        XCTestExpectation *done = [self expectationWithDescription:@"Main-thread history update"];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0), ^{
            completion(page,NO);
            dispatch_async(dispatch_get_main_queue(), ^{ [done fulfill]; });
        });
        [self waitForExpectations:@[done] timeout:5];
        completion(@[],NO);
        NSArray<JHChartEvent *> *history = JHEvents(events,JHChartEventHistory);
        XCTAssertEqual(history.count,2u);
        XCTAssertEqual(history.firstObject.phase,UIGestureRecognizerStateBegan);
        XCTAssertEqual(history.lastObject.phase,phase.integerValue);
    }
}
@end
