//
//  JHChartDemoUITests.m
//  JHChartDemoUITests
//
//  Created by cjatech-Jian Hao on 16/4/10.
//  Copyright © 2016 JH. All rights reserved.
//

#import <XCTest/XCTest.h>

@interface JHChartDemoUITests : XCTestCase
@property (nonatomic, strong) XCUIApplication *app;
@end

@implementation JHChartDemoUITests

/// Start each scenario from the portrait demo list.
- (void)setUp {
    [super setUp];
    self.continueAfterFailure = NO;
    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationPortrait;
    self.app = [XCUIApplication new];
    [self.app launch];
}

/// Restore portrait orientation after the rotation test.
- (void)tearDown {
    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationPortrait;
    [super tearDown];
}

/// Open the actual demo through the list and its navigation bar.
- (void)openDemo:(NSString *)name {
    XCUIElement *table = self.app.tables.firstMatch;
    XCTAssertTrue([table waitForExistenceWithTimeout:10]);
    XCUIElement *cell = [table.cells containingType:XCUIElementTypeStaticText identifier:name].firstMatch;
    for (NSUInteger pass = 0; pass < 15 && !cell.hittable; pass++) [table swipeUp];
    XCTAssertTrue(cell.hittable);
    [cell tap];
    XCTAssertTrue([self.app.navigationBars[name] waitForExistenceWithTimeout:5]);
}

/// Open an English search result, exercise its data filter, then inspect available local export formats.
- (void)testPlotFilterAndExportMenu {
    XCUIElement *search = self.app.searchFields.firstMatch;
    XCTAssertTrue([search waitForExistenceWithTimeout:5]);
    [search tap];
    [search typeText:@"parallel"];
    XCUIElement *cell = self.app.tables.cells.staticTexts[@"平行坐标图"];
    XCTAssertTrue([cell waitForExistenceWithTimeout:5]);
    [cell tap];
    XCUIElement *filter = self.app.navigationBars.buttons[@"筛选"];
    XCTAssertTrue([filter waitForExistenceWithTimeout:5]);
    [filter tap];
    [self.app.navigationBars.buttons[@"清除"] tap];
    [self.app.navigationBars.buttons[@"chart-export"] tap];
    for (NSString *name in @[@"PNG",@"JPEG",@"PDF",@"CSV"]) XCTAssertTrue([self.app.buttons[name] waitForExistenceWithTimeout:3]);
    // On iOS 26 a bar-button popover can omit the explicit cancel action.
    XCUIElement *cancel = self.app.buttons[@"取消"];
    if (cancel.exists && cancel.hittable) [cancel tap];
    else [[self.app.windows.firstMatch coordinateWithNormalizedOffset:CGVectorMake(0.1,0.8)] tap];
    NSPredicate *gone = [NSPredicate predicateWithFormat:@"exists == NO"];
    XCTNSPredicateExpectation *closed = [[XCTNSPredicateExpectation alloc] initWithPredicate:gone object:self.app.buttons[@"PNG"]];
    XCTAssertEqual([XCTWaiter waitForExpectations:@[closed] timeout:5],XCTWaiterResultCompleted);
    XCTAssertTrue(filter.hittable);
}

/// Turn on per-instance logging through the same action sheet as a developer running the app.
- (void)enableChartLogging {
    [self.app.navigationBars.buttons[@"chart-export"] tap];
    [self.app.buttons[@"开启调试日志"] tap];
}

/// Inspect the distinct event names recorded by the demo for this chart only.
- (NSArray<NSString *> *)recordedChartEvents {
    [self.app.navigationBars.buttons[@"chart-export"] tap];
    XCTAssertTrue([self.app.buttons[@"关闭调试日志"] waitForExistenceWithTimeout:5]);
    NSArray *labels = [self.app.staticTexts.allElementsBoundByIndex valueForKey:@"label"];
    return [[labels componentsJoinedByString:@" · "] componentsSeparatedByString:@" · "];
}

/// A drag through the pie must not select a slice. A tap and a second tap select and dismiss it.
- (void)testPieDragAndTapCallbacks {
    [self openDemo:@"饼图"];
    [self enableChartLogging];
    XCUIElement *chart = [self.app descendantsMatchingType:XCUIElementTypeAny][@"pie-chart"].firstMatch;
    XCTAssertTrue([chart waitForExistenceWithTimeout:5]);
    XCUICoordinate *start = [chart coordinateWithNormalizedOffset:CGVectorMake(0.62,0.56)];
    XCUICoordinate *end = [chart coordinateWithNormalizedOffset:CGVectorMake(0.33,0.56)];
    [start pressForDuration:0.05 thenDragToCoordinate:end];
    NSArray *events = [self recordedChartEvents];
    XCTAssertTrue([events containsObject:@"pan"],@"%@",events);
    XCTAssertFalse([events containsObject:@"selection"]);
    [self.app.buttons[@"关闭调试日志"] tap];
    [self enableChartLogging];
    [start tap];
    [start tap];
    events = [self recordedChartEvents];
    XCTAssertTrue([events containsObject:@"selection"],@"%@",events);
    XCTAssertTrue([events containsObject:@"deselection"]);
    XCTAssertTrue([events containsObject:@"render"]);
}

/// Tap the center of the one-minute segment and confirm the interval control receives the touch.
- (void)testMinutePeriodReceivesCenterTap {
    [self openDemo:@"K 线图"];
    XCUIElement *minute = self.app.segmentedControls.buttons[@"1m"];
    XCTAssertTrue([minute waitForExistenceWithTimeout:5]);
    [[minute coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.5)] tap];
    XCTAssertTrue(minute.exists && minute.selected);
}

/// After rotating to landscape, the hint below the chart remains fully inside the window.
- (void)testOHLCFitsLandscape {
    [self openDemo:@"OHLC 图"];
    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationLandscapeLeft;
    XCUIElement *window = self.app.windows.firstMatch;
    NSPredicate *landscape = [NSPredicate predicateWithBlock:^BOOL(XCUIElement *element, NSDictionary *bindings) {
        return element.frame.size.width > element.frame.size.height;
    }];
    XCTNSPredicateExpectation *rotated = [[XCTNSPredicateExpectation alloc] initWithPredicate:landscape object:window];
    XCTAssertEqual([XCTWaiter waitForExpectations:@[rotated] timeout:10], XCTWaiterResultCompleted);
    XCUIElement *hint = self.app.staticTexts[@"模拟行情 · 拖动左侧价格轴缩放 · 双击复位"];
    XCTAssertTrue([hint waitForExistenceWithTimeout:5]);
    XCTAssertTrue(!CGRectIsEmpty(hint.frame) && CGRectContainsRect(window.frame, hint.frame));
    XCTAssertTrue(self.app.buttons[@"价格轴"].hittable);
    XCTAssertTrue(self.app.buttons[@"定位时间"].hittable);
}


/// Use a real long press to show an original inventory value on the line chart demo page.
- (void)testStepLineLongPressReportsOriginalValue {
    [self openDemo:@"阶梯折线与时间轴"];
    [self enableChartLogging];
    XCUIElement *chart = self.app.otherElements[@"step-time-series"];
    if (!chart.exists) chart = [self.app descendantsMatchingType:XCUIElementTypeAny][@"step-time-series"].firstMatch;
    XCTAssertTrue([chart waitForExistenceWithTimeout:5]);
    [[chart coordinateWithNormalizedOffset:CGVectorMake(0.55, 0.5)] pressForDuration:0.8];
    NSPredicate *valueTitle = [NSPredicate predicateWithFormat:@"label BEGINSWITH %@", @"库存 "];
    XCUIElement *value = [self.app.navigationBars.staticTexts matchingPredicate:valueTitle].firstMatch;
    XCTAssertTrue([value waitForExistenceWithTimeout:5]);
    NSArray *events = [self recordedChartEvents];
    XCTAssertTrue([events containsObject:@"longPress"]);
    XCTAssertTrue([events containsObject:@"selection"]);
    XCTAssertFalse([events containsObject:@"tap"],@"A held touch also emitted a tap: %@",events);
}

/// Changing SwiftUI state renders the new data and shows selection feedback.
- (void)testSwiftUIExampleUpdatesData {
    [self openDemo:@"SwiftUI 趋势图"];
    XCUIElement *button = self.app.buttons[@"Change data"];
    XCTAssertTrue([button waitForExistenceWithTimeout:5]);
    [button pressForDuration:0.8];
    XCUIElement *enable = self.app.buttons[@"Enable debug logging"];
    XCTAssertTrue([enable waitForExistenceWithTimeout:5]);
    [enable tap];
    [button tap];
    XCTAssertTrue([self.app.staticTexts[@"Deploy"] waitForExistenceWithTimeout:3]);
    XCTAssertTrue(self.app.staticTexts[@"Touch and hold a sample to read its value."].exists);
    [button pressForDuration:0.8];
    XCUIElement *disable = self.app.buttons[@"Disable debug logging"];
    XCTAssertTrue([disable waitForExistenceWithTimeout:5]);
    [disable tap];
}

/// A real control consumes its tap. A display-only badge lets the underlying chart select its sample.
- (void)testOverlay {
    XCUIElement *search = self.app.searchFields.firstMatch;
    XCTAssertTrue([search waitForExistenceWithTimeout:5]);
    [search tap];
    [search typeText:@"overlay"];
    [self openDemo:@"自定义视图 · 标记与提示框"];
    [self enableChartLogging];
    XCUIElement *button = self.app.buttons[@"Hide tag"];
    XCTAssertTrue([button waitForExistenceWithTimeout:5]);
    [button tap];
    XCUIElement *show = self.app.buttons[@"Show tag"];
    XCTAssertTrue([show waitForExistenceWithTimeout:3]);
    XCUIElement *tip = self.app.staticTexts[@"overlay-tooltip"];
    XCTAssertFalse(tip.exists);
    [show tap];
    XCUIElement *badge = self.app.staticTexts[@"Launch"];
    XCTAssertTrue([badge waitForExistenceWithTimeout:3]);
    [[badge coordinateWithNormalizedOffset:CGVectorMake(0.5,0.5)] tap];
    XCTAssertTrue([tip waitForExistenceWithTimeout:3]);
    XCTAssertEqualObjects(tip.label,@"Apr · $26k");
    NSArray *events = [self recordedChartEvents];
    XCTAssertTrue([events containsObject:@"overlay"]);
    XCTAssertTrue([events containsObject:@"selection"]);
}

/// A line marker inside a bar and empty space in the same bar produce different events.
- (void)testMixedChartSelectsLineAndBarIndependently {
    [self openDemo:@"柱线组合图"];
    [self enableChartLogging];
    XCUIElement *chart = [self.app descendantsMatchingType:XCUIElementTypeAny][@"mixed-column-chart"].firstMatch;
    XCTAssertTrue([chart waitForExistenceWithTimeout:5]);
    XCUICoordinate *origin = [chart coordinateWithNormalizedOffset:CGVectorMake(0, 0)];
    [[origin coordinateWithOffset:CGVectorMake(66, 169)] tap];
    NSPredicate *lineTitle = [NSPredicate predicateWithFormat:@"label BEGINSWITH %@", @"线 ·"];
    XCTAssertTrue([[self.app.navigationBars.staticTexts matchingPredicate:lineTitle].firstMatch waitForExistenceWithTimeout:5]);
    [[origin coordinateWithOffset:CGVectorMake(66, 195)] tap];
    NSPredicate *barTitle = [NSPredicate predicateWithFormat:@"label BEGINSWITH %@", @"柱 ·"];
    XCTAssertTrue([[self.app.navigationBars.staticTexts matchingPredicate:barTitle].firstMatch waitForExistenceWithTimeout:5]);
    XCTAssertTrue([[self recordedChartEvents] containsObject:@"selection"]);
}

/// On the actual demo page, users can toggle the legend, switch selection modes, and submit the next minute's sample.
- (void)testLinkedTrendLegendAndAppendInDemo {
    [self openDemo:@"图例与联动趋势"];
    [self.app.navigationBars.buttons[@"chart-export"] tap];
    [self.app.buttons[@"概览 · 开启调试日志"] tap];
    XCUIElement *series = self.app.buttons[@"Service A"];
    XCTAssertTrue([series waitForExistenceWithTimeout:5]);
    [series tap];
    XCTAssertEqualObjects(series.value, @"Hidden");
    [series tap];
    XCTAssertEqualObjects(series.value, @"Visible");
    [self.app.segmentedControls.buttons[@"选区"] tap];
    XCUIElement *overview = [self.app descendantsMatchingType:XCUIElementTypeAny][@"linked-overview"].firstMatch;
    XCTAssertTrue(overview.exists);
    XCUICoordinate *first = [overview coordinateWithNormalizedOffset:CGVectorMake(0.35, 0.55)];
    XCUICoordinate *last = [overview coordinateWithNormalizedOffset:CGVectorMake(0.75, 0.55)];
    [first pressForDuration:0.03 thenDragToCoordinate:last];
    NSPredicate *linked = [NSPredicate predicateWithFormat:@"label BEGINSWITH %@", @"已联动"];
    XCTAssertTrue([[self.app.navigationBars.staticTexts matchingPredicate:linked].firstMatch waitForExistenceWithTimeout:5]);
    [self.app.buttons[@"追加一分钟"] tap];
    NSPredicate *title = [NSPredicate predicateWithFormat:@"label BEGINSWITH %@", @"已追加"];
    XCTAssertTrue([[self.app.navigationBars.staticTexts matchingPredicate:title].firstMatch waitForExistenceWithTimeout:5]);
}

/// Open the tree chart from the public demo menu and check that expanding a branch reveals child nodes.
- (void)testTreeExpandsFromTheDemo {
    [self openDemo:@"可折叠树图"];
    [self enableChartLogging];
    XCUIElement *branch = self.app.cells[@"Engineering"].firstMatch;
    XCTAssertTrue([branch waitForExistenceWithTimeout:5]);
    [branch tap];
    XCTAssertTrue([self.app.cells[@"Mobile"].firstMatch waitForExistenceWithTimeout:5]);
    [branch tap];
    XCTAssertFalse(self.app.cells[@"Mobile"].firstMatch.exists);
    NSArray *events = [self recordedChartEvents];
    XCTAssertTrue([events containsObject:@"expansion"]);
    XCTAssertTrue([events containsObject:@"selection"]);
}


/// Exercise UIKit recognition and the chart-specific callbacks together while logging is enabled.
- (void)testChartEvents {
    [self openDemo:@"热力图"];
    XCUIElement *menu = self.app.navigationBars.buttons[@"chart-export"];
    [self enableChartLogging];
    XCUIElement *view = [self.app descendantsMatchingType:XCUIElementTypeAny][@"chart-viewport"].firstMatch;
    XCTAssertTrue([view waitForExistenceWithTimeout:5]);
    XCUICoordinate *sample = [view coordinateWithNormalizedOffset:CGVectorMake(0.20, 0.12)];
    [sample tap];
    XCTAssertTrue([self.app.staticTexts[@"chart-data-readout"] waitForExistenceWithTimeout:5]);
    [sample doubleTap];
    [view pressForDuration:0.8];
    [view pinchWithScale:1.6 velocity:1.2];
    [view swipeLeft];
    [view rotate:0.7 withVelocity:1.5];
    NSArray *summary = [self recordedChartEvents];
    for (NSString *event in @[@"tap", @"doubleTap", @"pan", @"swipe", @"longPress", @"pinch", @"rotation",
                              @"render", @"selection", @"viewport"]) {
        XCTAssertTrue([summary containsObject:event],@"Missing %@ in %@", event,summary);
    }
    [self.app.buttons[@"关闭调试日志"] tap];
    [menu tap];
    XCTAssertTrue([self.app.buttons[@"开启调试日志"] waitForExistenceWithTimeout:5]);
}

/// Taps, pinches, and long presses use actual UIKit hit testing and viewport behavior.
- (void)testHeatmapReadsDataThroughPinchAndLongPress {
    [self openDemo:@"热力图"];
    XCUIElement *viewport = [self.app descendantsMatchingType:XCUIElementTypeAny][@"chart-viewport"].firstMatch;
    XCTAssertTrue([viewport waitForExistenceWithTimeout:5]);
    XCUICoordinate *first = [viewport coordinateWithNormalizedOffset:CGVectorMake(0.20, 0.12)];
    [first tap];
    XCUIElement *readout = self.app.staticTexts[@"chart-data-readout"];
    XCTAssertTrue([readout waitForExistenceWithTimeout:5]);
    NSString *firstReading = readout.label;
    XCTAssertTrue([firstReading containsString:@"Mon"], @"Unexpected cell readout: %@", firstReading);
    [viewport pinchWithScale:1.6 velocity:1.2];
    XCUICoordinate *other = [viewport coordinateWithNormalizedOffset:CGVectorMake(0.60, 0.66)];
    [other pressForDuration:0.6];
    XCTAssertTrue([readout waitForExistenceWithTimeout:5]);
    XCTAssertNotEqualObjects(readout.label, firstReading);
}

@end
