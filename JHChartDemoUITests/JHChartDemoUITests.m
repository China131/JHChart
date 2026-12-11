//
//  JHChartDemoUITests.m
//  JHChartDemoUITests
//
//  Created by cjatech-简豪 on 16/4/10.
//  Copyright © 2016年 JH. All rights reserved.
//

#import <XCTest/XCTest.h>

@interface JHChartDemoUITests : XCTestCase
@property (nonatomic, strong) XCUIApplication *app;
@end

@implementation JHChartDemoUITests

/// 每个场景从竖屏示例列表启动。
- (void)setUp {
    [super setUp];
    self.continueAfterFailure = NO;
    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationPortrait;
    self.app = [XCUIApplication new];
    [self.app launch];
}

/// 旋转用例结束后恢复竖屏。
- (void)tearDown {
    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationPortrait;
    [super tearDown];
}

/// 打开真实的示例页面，沿用列表导航和导航栏。
- (void)openDemo:(NSString *)name {
    XCUIElement *table = self.app.tables.firstMatch;
    XCTAssertTrue([table waitForExistenceWithTimeout:10]);
    XCUIElement *cell = [table.cells containingType:XCUIElementTypeStaticText identifier:name].firstMatch;
    for (NSUInteger pass = 0; pass < 8 && !cell.hittable; pass++) [table swipeUp];
    XCTAssertTrue(cell.hittable);
    [cell tap];
    XCTAssertTrue([self.app.navigationBars[name] waitForExistenceWithTimeout:5]);
}

/// 点按 1 分钟分段中心，验证该触点由周期控件接收。
- (void)testMinutePeriodReceivesCenterTap {
    [self openDemo:@"K 线图"];
    XCUIElement *minute = self.app.segmentedControls.buttons[@"1m"];
    XCTAssertTrue([minute waitForExistenceWithTimeout:5]);
    [[minute coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.5)] tap];
    XCTAssertTrue(minute.exists && minute.selected);
}

/// 旋转到横屏后，图表下方的提示仍完整落在屏幕窗口内。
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


/// 通过真实长按把普通折线的原始库存值带到示例页面。
- (void)testStepLineLongPressReportsOriginalValue {
    [self openDemo:@"阶梯折线与时间轴"];
    XCUIElement *chart = self.app.otherElements[@"step-time-series"];
    if (!chart.exists) chart = [self.app descendantsMatchingType:XCUIElementTypeAny][@"step-time-series"].firstMatch;
    XCTAssertTrue([chart waitForExistenceWithTimeout:5]);
    [[chart coordinateWithNormalizedOffset:CGVectorMake(0.55, 0.5)] pressForDuration:0.8];
    NSPredicate *valueTitle = [NSPredicate predicateWithFormat:@"label BEGINSWITH %@", @"库存 "];
    XCUIElement *value = [self.app.navigationBars.staticTexts matchingPredicate:valueTitle].firstMatch;
    XCTAssertTrue([value waitForExistenceWithTimeout:5]);
}

/// SwiftUI 改变状态后以新数据继续渲染，展示对选择的反馈。
- (void)testSwiftUIExampleUpdatesData {
    [self openDemo:@"SwiftUI 趋势图"];
    XCUIElement *button = self.app.buttons[@"Change data"];
    XCTAssertTrue([button waitForExistenceWithTimeout:5]);
    [button tap];
    XCTAssertTrue(self.app.staticTexts[@"Touch and hold a sample to read its value."].exists);
}

/// 柱内的折线标记和同一柱的空白位置产生不同事件。
- (void)testMixedChartSelectsLineAndBarIndependently {
    [self openDemo:@"柱线组合图"];
    XCUIElement *chart = [self.app descendantsMatchingType:XCUIElementTypeAny][@"mixed-column-chart"].firstMatch;
    XCTAssertTrue([chart waitForExistenceWithTimeout:5]);
    XCUICoordinate *origin = [chart coordinateWithNormalizedOffset:CGVectorMake(0, 0)];
    [[origin coordinateWithOffset:CGVectorMake(66, 169)] tap];
    NSPredicate *lineTitle = [NSPredicate predicateWithFormat:@"label BEGINSWITH %@", @"线 ·"];
    XCTAssertTrue([[self.app.navigationBars.staticTexts matchingPredicate:lineTitle].firstMatch waitForExistenceWithTimeout:5]);
    [[origin coordinateWithOffset:CGVectorMake(66, 195)] tap];
    NSPredicate *barTitle = [NSPredicate predicateWithFormat:@"label BEGINSWITH %@", @"柱 ·"];
    XCTAssertTrue([[self.app.navigationBars.staticTexts matchingPredicate:barTitle].firstMatch waitForExistenceWithTimeout:5]);
}

/// 用户能在真实页面切换图例和选区模式，并提交下一分钟的样本。
- (void)testLinkedTrendLegendAndAppendInDemo {
    [self openDemo:@"图例与联动趋势"];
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

/// 从公开 Demo 菜单打开树图，分支展开后应多出子节点。
- (void)testTreeExpandsFromTheDemo {
    [self openDemo:@"可折叠树图"];
    XCUIElement *branch = self.app.cells[@"Engineering"].firstMatch;
    XCTAssertTrue([branch waitForExistenceWithTimeout:5]);
    [branch tap];
    XCTAssertTrue([self.app.cells[@"Mobile"].firstMatch waitForExistenceWithTimeout:5]);
    [branch tap];
    XCTAssertFalse(self.app.cells[@"Mobile"].firstMatch.exists);
}


/// 点击、捏合和长按使用真实的 UIKit 命中与视口。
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
