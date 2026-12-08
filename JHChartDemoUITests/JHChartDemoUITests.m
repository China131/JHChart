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
    XCTAssertTrue([self.app.buttons[@"价格轴"] waitForExistenceWithTimeout:5]);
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

@end
