#import <XCTest/XCTest.h>
#import "../JHChartDemo/JHChart/JHChartHeader.h"
#import "../JHChartDemo/JHChart/JHColumnItem.h"
#import "../JHChartDemo/JHChart/JHIndexPath.h"
#import "../JHChartDemo/JHChart/JHPieForeBGView.h"
#import "../JHChartDemo/JHChart/JHPieItemsView.h"
#import "../JHChartDemo/JHChart/JHShowInfoView.h"

/// 将 UIKit 绘制到位图，触发与页面重绘相同的 drawRect: 路径。
static void DrawChart(JHChart *chart) {
    UIGraphicsBeginImageContextWithOptions(chart.bounds.size, NO, 1);
    @try { [chart drawRect:chart.bounds]; }
    @finally { UIGraphicsEndImageContext(); }
}

/// 用 UIKit 的归档路径重建自定义视图，同时覆盖仍受支持的旧系统。
static id DecodeChart(JHChart *chart) {
    if (@available(iOS 11.0, *)) {
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:chart requiringSecureCoding:NO error:NULL];
        NSKeyedUnarchiver *decoder = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL];
        decoder.requiresSecureCoding = NO;
        id restored = [decoder decodeObjectForKey:NSKeyedArchiveRootObjectKey];
        [decoder finishDecoding];
        return restored;
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:chart]];
#pragma clang diagnostic pop
}

/// 返回视图直接拥有的某种子视图；不假定 UIKit 的内部子视图排列。
static NSArray *SubviewsOfClass(UIView *parent, Class cls) {
    return [parent.subviews filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id view, NSDictionary *bindings) {
        return [view isKindOfClass:cls];
    }]];
}

@interface JHObservedLine : JHLineChart
@property (nonatomic, strong) NSMutableArray<NSString *> *texts;
@property (nonatomic) BOOL drewRightTick;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *gridDashStyles;
@property (nonatomic, strong) NSNumber *referenceY;
@property (nonatomic, copy) void (^displayRequested)(JHObservedLine *line);
@end
@implementation JHObservedLine
/// 动画结束时由组件发起重绘，测试可等待这一可观察事件。
- (void)setNeedsDisplay {
    [super setNeedsDisplay];
    void (^callback)(JHObservedLine *) = self.displayRequested;
    if (callback) callback(self);
}
/// 记录对外可见的刻度和点说明。
- (void)drawText:(NSString *)text andContext:(CGContextRef)context atPoint:(CGPoint)p WithColor:(UIColor *)color andFontSize:(CGFloat)size {
    [self.texts addObject:text];
    [super drawText:text andContext:context atPoint:p WithColor:color andFontSize:size];
}
/// 记录在矩形内绘制的说明文字。
- (void)drawText:(NSString *)text context:(CGContextRef)context atPoint:(CGRect)rect WithColor:(UIColor *)color font:(UIFont *)font {
    [self.texts addObject:text];
    [super drawText:text context:context atPoint:rect WithColor:color font:font];
}
/// 记录右轴、参考线和横跨整个绘图区的网格。
- (void)drawLineWithContext:(CGContextRef)context andStarPoint:(CGPoint)start andEndPoint:(CGPoint)end andIsDottedLine:(BOOL)dotted andColor:(UIColor *)color {
    CGFloat right = CGRectGetWidth(self.bounds) - self.contentInsets.right;
    if (start.x == right && end.x == right - 3 && start.y == end.y) self.drewRightTick = YES;
    if (start.x == self.contentInsets.left && end.x == right && start.y == end.y && start.y != self.chartOrigin.y) {
        if ([color isEqual:UIColor.magentaColor]) self.referenceY = @(start.y);
        else [self.gridDashStyles addObject:@(dotted)];
    }
    [super drawLineWithContext:context andStarPoint:start andEndPoint:end andIsDottedLine:dotted andColor:color];
}
@end

@interface JHRingChart (TestLegend)
- (NSString *)textForSegment:(NSUInteger)index;
@end

@interface JHObservedRing : JHRingChart
@property (nonatomic, strong) NSMutableArray<NSValue *> *labelFrames;
@property (nonatomic, strong) NSMutableArray<NSString *> *labelTexts;
@property (nonatomic, strong) NSMutableArray<NSString *> *segmentTexts;
@property (nonatomic, copy) NSString *drawnCenter;
@property (nonatomic) CGRect centerTextFrame;
@end
@implementation JHObservedRing
/// 记录每个百分比文字占用的区域，验证同侧间距。
- (void)drawText:(NSString *)text andContext:(CGContextRef)context atPoint:(CGPoint)p WithColor:(UIColor *)color andFontSize:(CGFloat)size {
    [self.labelTexts addObject:text];
    CGSize extent = [text sizeWithAttributes:@{NSFontAttributeName:[UIFont systemFontOfSize:size]}];
    [self.labelFrames addObject:[NSValue valueWithCGRect:(CGRect){p, extent}]];
    [super drawText:text andContext:context atPoint:p WithColor:color andFontSize:size];
}
/// 记录下方图例与环外引线实际请求的名称。
- (NSString *)textForSegment:(NSUInteger)index {
    NSString *text = [super textForSegment:index];
    [self.segmentTexts addObject:text];
    return text;
}
/// 记录中心文字的实际绘制范围。
- (void)drawText:(NSString *)text context:(CGContextRef)context atPoint:(CGRect)rect WithColor:(UIColor *)color font:(UIFont *)font {
    self.drawnCenter = text;
    self.centerTextFrame = rect;
    [super drawText:text context:context atPoint:rect WithColor:color font:font];
}
@end

@interface JHObservedScatter : JHScatterChart
@property (nonatomic, strong) NSMutableArray<NSString *> *yLabels;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *xTicks;
@end
@implementation JHObservedScatter

/// 记录 X 轴刻度的位置，用来对照散点的真实路径。
- (void)drawLineWithContext:(CGContextRef)context andStarPoint:(CGPoint)start andEndPoint:(CGPoint)end
           andIsDottedLine:(BOOL)dotted andColor:(UIColor *)color {
    if (start.y == self.chartOrigin.y && start.x == end.x && start.y - end.y == 3) {
        [self.xTicks addObject:@(start.x)];
    }
    [super drawLineWithContext:context andStarPoint:start andEndPoint:end andIsDottedLine:dotted andColor:color];
}

/// 记录 Y 轴绘制的文字。
- (void)drawText:(NSString *)text andContext:(CGContextRef)context atPoint:(CGPoint)point
       WithColor:(UIColor *)color andFontSize:(CGFloat)fontSize {
    if (point.x < self.chartOrigin.x && point.y < self.chartOrigin.y) [self.yLabels addObject:text];
    [super drawText:text andContext:context atPoint:point WithColor:color andFontSize:fontSize];
}
@end

@interface JHPieDelegateWithoutCompletion : NSObject <JHPieChartDelegate>
@end
@implementation JHPieDelegateWithoutCompletion
@end

@interface JHPieItemsView (TestAnimationDelegate)
- (void)animationDidStop:(CAAnimation *)animation finished:(BOOL)finished;
@end

@interface JHObservedTable : JHTableChart
@property (nonatomic, strong) NSMutableDictionary *colors;
@end
@implementation JHObservedTable
/// 记录普通正文及子行的最终绘制颜色。
- (void)drawText:(NSString *)text context:(CGContextRef)context atPoint:(CGRect)rect WithColor:(UIColor *)color font:(UIFont *)font {
    self.colors[text] = color;
    [super drawText:text context:context atPoint:rect WithColor:color font:font];
}
@end

@interface JHColumnItem (TestAction)
- (void)itemsClick:(UITapGestureRecognizer *)recognizer;
@end

@interface JHTableChart (TestSelection)
- (void)selectCellAtPoint:(CGPoint)point;
@end

@interface JHRadarChart (TestSelection)
- (void)handleAxisTap:(UITapGestureRecognizer *)tap;
@end

@interface JHChartDemoTests : XCTestCase <JHTableChartDelegate, JHColumnChartDelegate>
@property (nonatomic, strong) JHIndexPath *selectedIndex;
@property (nonatomic, strong) NSIndexPath *legacyIndex;
@property (nonatomic, copy) NSArray *selectedTableLocation;
@property (nonatomic, strong) id selectedTableValue;
@end

@implementation JHChartDemoTests

/// 创建与 Demo 使用相同入口的折线图，并令测试同步绘制。
- (JHObservedLine *)lineChart {
    JHObservedLine *line = [[JHObservedLine alloc] initWithFrame:CGRectMake(0, 0, 320, 240)
                                                andLineChartType:JHChartLineEveryValueForEveryX];
    line.texts = [NSMutableArray array];
    line.animationDuration = 0;
    line.xLineDataArr = @[@"A", @"B", @"C"];
    return line;
}

/// #63 单点和单月数据的坐标必须有限，且落在对应的 X 刻度上。
- (void)testSinglePointHasFinitePosition {
    JHObservedLine *line = [self lineChart];
    line.xLineDataArr = @[@"一月"];
    line.valueArr = @[@[@3]];
    [line showAnimation];
    CALayer *point = line.layer.sublayers.lastObject;
    XCTAssertNotNil(point);
    XCTAssertEqualWithAccuracy(point.position.x, line.chartOrigin.x, 0.001);
    XCTAssertTrue(isfinite(point.position.y));
    DrawChart(line);
    XCTAssertTrue([line.texts containsObject:@"(一月,3)"]);
}

/// #16、#69 验证配置顺序、右轴独立比例和右侧短刻线。
- (void)testDualAxisSurvivesUpdatingValues {
    JHObservedLine *line = [self lineChart];
    NSArray *ticks = @[@[@2,@4,@6], @[@10,@20,@30]];
    line.yLineDataArr = ticks;
    line.showDoubleYLevelLine = YES;
    line.valueArr = @[@[@2,@4]];
    line.valueBaseRightYLineArray = @[@[@10,@20]];
    [line showAnimation];
    line.valueArr = @[@[@4,@2]];
    [line showAnimation];
    XCTAssertEqualObjects(line.yLineDataArr, ticks);
    DrawChart(line);
    XCTAssertTrue(line.drewRightTick);
    XCTAssertTrue([line.texts containsObject:@"(A,4)"]);
    XCTAssertTrue([line.texts containsObject:@"(B,20)"]);
    NSArray<CALayer *> *layers = line.layer.sublayers;
    XCTAssertEqualWithAccuracy(layers[2].position.y, layers[5].position.y, 0.001);
}

/// #67 普通折线及曲线都应生成有面积的填充轮廓。
- (void)testFillPathContainsAreaBelowStroke {
    for (NSNumber *curved in @[@NO,@YES]) {
        JHObservedLine *line = [self lineChart];
        line.pathCurve = curved.boolValue;
        line.contentFill = YES;
        line.valueArr = @[@[@3,@3,@3]];
        [line showAnimation];
        CAShapeLayer *fill = (CAShapeLayer *)line.layer.sublayers.firstObject;
        XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, CGPointMake(150, line.chartOrigin.y - 2), false));
        XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, CGPointMake(150, line.chartOrigin.y + 2), false));
    }
}

/// #35、#66 重绘必须保留点说明，旋转文字和曲线不会叠加旧内容。
- (void)testStaticRedrawKeepsOffsetLabelsAndStableLayerCount {
    JHObservedLine *line = [self lineChart];
    line.drawPathFromXIndex = 1;
    line.showXDescVertical = YES;
    line.valueArr = @[@[@3,@5,@7]];
    [line showAnimation];
    for (NSInteger i = 0; i < 2; i++) {
        [line.texts removeAllObjects];
        DrawChart(line);
        XCTAssertTrue([line.texts containsObject:@"(B,5)"]);
        XCTAssertTrue([line.texts containsObject:@"(C,7)"]);
        XCTAssertFalse([line.texts containsObject:@"(A,3)"]);
    }
    XCTAssertEqual(line.subviews.count, 0u);
    NSUInteger count = line.layer.sublayers.count;
    [line showAnimation];
    XCTAssertEqual(line.layer.sublayers.count, count);
    [line clear];
    XCTAssertEqual(line.layer.sublayers.count, 0u);
}

/// 动画中把两条曲线替换成一条，旧回调不能再加点或用新颜色数组越界。
- (void)testReplacingAnAnimatingSeriesDoesNotRestoreOldLayers {
    JHObservedLine *line = [self lineChart];
    line.animationDuration = 0.02;
    line.contentFill = YES;
    line.valueArr = @[@[@1,@2], @[@3,@4]];
    line.contentFillColorArr = @[UIColor.redColor, UIColor.blueColor];
    [line showAnimation];
    line.contentFillColorArr = @[UIColor.greenColor];
    line.valueArr = @[@[@4,@5]];
    line.animationDuration = 0;
    [line showAnimation];
    [CATransaction flush];
    XCTestExpectation *settled = [self expectationWithDescription:@"上次动画已结束"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        XCTAssertEqual(line.layer.sublayers.count, 4u);
        CAShapeLayer *fill = (CAShapeLayer *)line.layer.sublayers.firstObject;
        XCTAssertTrue(CGColorEqualToColor(fill.fillColor, UIColor.greenColor.CGColor));
        [settled fulfill];
    });
    [self waitForExpectationsWithTimeout:2 handler:nil];
}

/// 跨零的小范围数据只生成单调的五组正负刻度。
- (void)testSmallSignedRangesInBothQuadrants {
    for (NSNumber *mode in @[@(JHLineChartQuadrantTypeFirstAndFouthQuardrant), @(JHLineChartQuadrantTypeAllQuardrant)]) {
        JHObservedLine *line = [self lineChart];
        line.lineChartQuadrantType = mode.integerValue;
        if (mode.integerValue == JHLineChartQuadrantTypeAllQuardrant) line.xLineDataArr = @[@[@"-1"], @[@"0",@"1"]];
        line.valueArr = @[@[@-2,@3]];
        [line showAnimation];
        XCTAssertEqualObjects(line.yLineDataArr[0], (@[@"1",@"2",@"3",@"4",@"5"]));
        XCTAssertEqualObjects(line.yLineDataArr[1], (@[@"-1",@"-2",@"-3",@"-4",@"-5"]));
        DrawChart(line);
    }
}

/// 空数组应清除上一次成功绘制的柱项，保留调用方视图。
- (void)testEmptyColumnRefresh {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0,0,320,240)];
    chart.animationDuration = 0;
    chart.valueArr = @[@[@3]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    XCTAssertEqual(SubviewsOfClass(scroll, JHColumnItem.class).count, 1u);
    chart.valueArr = @[];
    [chart showAnimation];
    XCTAssertEqual(SubviewsOfClass(scroll, JHColumnItem.class).count, 0u);
    XCTAssertTrue(CGSizeEqualToSize(scroll.contentSize, CGSizeZero));
}

/// 实际点击回调需兼容旧版分组索引。
- (void)columnChart:(JHColumnChart *)chart columnItem:(UIView *)item didClickAtIndexRow:(NSIndexPath *)indexPath {
    self.legacyIndex = indexPath;
}

/// 记录新版回调的组、列和堆叠段。
- (void)columnChart:(JHColumnChart *)chart columnItem:(JHColumnItem *)item didClickAtIndexPath:(JHIndexPath *)indexPath {
    self.selectedIndex = indexPath;
}

/// #15、#61 每段紧接前一段，点击非首组、非首列也能返回原始索引。
- (void)testStackedColumnGeometryAndClick {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0,0,320,240)];
    chart.delegate = self;
    chart.animationDuration = 0;
    chart.valueArr = @[@[@1,@2], @[@4,@[@1,@2,@3]]];
    chart.columnBGcolorsArr = @[UIColor.blueColor, @[UIColor.redColor,UIColor.greenColor,UIColor.blueColor]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    JHColumnItem *bar = SubviewsOfClass(scroll, JHColumnItem.class).lastObject;
    XCTAssertEqual(bar.subviews.count, 3u);
    for (NSUInteger i = 1; i < bar.subviews.count; i++) {
        XCTAssertEqualWithAccuracy(CGRectGetMaxY(bar.subviews[i].frame), CGRectGetMinY(bar.subviews[i-1].frame), 0.001);
    }
    XCTAssertEqualWithAccuracy(CGRectGetMinY(bar.subviews.lastObject.frame), 0, 0.001);
    [bar itemsClick:(UITapGestureRecognizer *)bar.subviews.lastObject.gestureRecognizers.firstObject];
    XCTAssertNotNil(self.selectedIndex);
    XCTAssertEqual(self.selectedIndex.section, 1);
    XCTAssertEqual(self.selectedIndex.row, 1);
    XCTAssertEqual(self.selectedIndex.index, 2);
    XCTAssertEqualObjects(self.legacyIndex, [NSIndexPath indexPathForRow:1 inSection:1]);
}

/// #75 与混合图刷新：字号、顶边距、折线点和颜色均随本轮配置生效。
- (void)testColumnOverlayRefreshAndValueFont {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0,0,320,240)];
    chart.animationDuration = 0;
    chart.lineValueArray = @[@20,@1];
    chart.isShowLineChart = YES;
    chart.valueArr = @[@[@1,@2], @[@4,@3]];
    [chart showAnimation];
    chart.valueArr = @[@[@3],@[@7]];
    chart.columnBGcolorsArr = @[UIColor.redColor, UIColor.blueColor];
    chart.contentInsets = UIEdgeInsetsMake(40, 5, 0, 0);
    chart.lineValueArray = @[@1,@20];
    chart.yDescTextFontSize = 17;
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    NSArray<JHColumnItem *> *bars = SubviewsOfClass(scroll, JHColumnItem.class);
    XCTAssertEqual(bars.count, 2u);
    XCTAssertEqualObjects(bars.lastObject.backgroundColor, UIColor.blueColor);
    CATextLayer *number = nil;
    CAShapeLayer *overlay = nil;
    for (CALayer *layer in scroll.layer.sublayers) {
        if ([layer isKindOfClass:CATextLayer.class] && [[(CATextLayer *)layer string] isEqual:@"7.00"]) number = (CATextLayer *)layer;
        if ([layer isKindOfClass:CAShapeLayer.class] && [(CAShapeLayer *)layer lineWidth] == 2.5) overlay = (CAShapeLayer *)layer;
    }
    XCTAssertNotNil(number);
    XCTAssertEqual(number.fontSize, 17);
    XCTAssertNotNil(overlay);
    CGPoint end = CGPathGetCurrentPoint(overlay.path);
    XCTAssertEqualWithAccuracy(end.x, CGRectGetMidX(bars.lastObject.frame), 0.01);
    XCTAssertTrue(end.y < CGRectGetMinY(bars.lastObject.frame) && end.y >= 40);
}

/// 小数扇区共享浮点总量，顺序模式仍覆盖完整圆周。
- (void)testFractionalPieAnglesAndLegend {
    JHPieChart *chart = [[JHPieChart alloc] initWithFrame:CGRectMake(0,0,320,420)];
    chart.animationDuration = 0;
    chart.descArr = @[@"甲",@"乙"];
    for (NSArray *values in @[@[@0.2,@0.8], @[@1.5,@2.5]]) {
        chart.valueArr = values;
        [chart showAnimation];
        NSArray<JHPieItemsView *> *slices = SubviewsOfClass(chart, JHPieItemsView.class);
        XCTAssertEqual(slices.count, 2u);
        double first = [values[0] doubleValue] / ([values[0] doubleValue] + [values[1] doubleValue]);
        XCTAssertEqualWithAccuracy([[slices[0] valueForKey:@"endAngle"] doubleValue], 2*M_PI*first, 0.00001);
        XCTAssertEqualWithAccuracy([[slices[1] valueForKey:@"endAngle"] doubleValue], 2*M_PI, 0.00001);
        JHPieForeBGView *front = SubviewsOfClass(chart, JHPieForeBGView.class).firstObject;
        front.select(0.1, CGPointMake(40,40));
        JHShowInfoView *tip = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
        XCTAssertFalse(tip.hidden);
        XCTAssertTrue([tip.showContentString containsString:[values[0] description]]);
    }
}

/// #32、#59、#60 选中最后一块再缩减数据和清空，触摸区域、提示与视图同步。
- (void)testPieResizeReselectAndClear {
    JHPieChart *chart = [[JHPieChart alloc] initWithFrame:CGRectMake(0,0,321,421)];
    chart.animationDuration = 0;
    chart.didClickType = JHPieChartDidClickTranslateToBig;
    chart.valueArr = @[@1,@1,@1,@1];
    chart.descArr = @[@"A",@"B",@"C",@"D"];
    UIView *external = [UIView new];
    [chart addSubview:external];
    [chart showAnimation];
    JHPieForeBGView *front = SubviewsOfClass(chart, JHPieForeBGView.class).firstObject;
    XCTAssertTrue(CGRectContainsRect(chart.bounds, front.frame));
    front.select(5.8, CGPointMake(10,10));
    chart.valueArr = @[@3];
    chart.descArr = @[@"新值"];
    [chart showAnimation];
    XCTAssertNil(front.superview);
    front = SubviewsOfClass(chart, JHPieForeBGView.class).firstObject;
    front.select(0.1, CGPointMake(10,10));
    XCTAssertEqual(SubviewsOfClass(chart, JHPieItemsView.class).count, 1u);
    JHShowInfoView *tip = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
    XCTAssertFalse(tip.hidden);
    XCTAssertTrue([tip.showContentString containsString:@"新值"]);
    for (NSArray *empty in @[@[@0,@0], @[]]) {
        chart.valueArr = empty;
        [chart showAnimation];
        DrawChart(chart);
        XCTAssertEqualObjects(chart.subviews, (@[external]));
    }
}

/// #6 与 #57 反复刷新不会修改正在遍历的集合，密集百分比也能分别阅读。
- (void)testRingRefreshZeroDataAndLabelSpacing {
    JHObservedRing *ring = [[JHObservedRing alloc] initWithFrame:CGRectMake(0,0,320,300)];
    ring.labelFrames = [NSMutableArray array];
    ring.animationDuration = 0;
    CALayer *external = [CALayer layer];
    [ring.layer addSublayer:external];
    ring.valueDataArr = @[@1,@1,@1,@1,@1,@95];
    [ring showAnimation];
    [ring showAnimation];
    DrawChart(ring);
    XCTAssertEqual(ring.labelFrames.count, 6u);
    for (NSUInteger i = 0; i < ring.labelFrames.count; i++) {
        for (NSUInteger j = i + 1; j < ring.labelFrames.count; j++) {
            XCTAssertFalse(CGRectIntersectsRect(ring.labelFrames[i].CGRectValue, ring.labelFrames[j].CGRectValue));
        }
    }
    ring.valueDataArr = @[@0,@0];
    [ring showAnimation];
    [ring.labelFrames removeAllObjects];
    DrawChart(ring);
    XCTAssertEqualObjects(ring.layer.sublayers, (@[external]));
    XCTAssertEqual(ring.labelFrames.count, 0u);
}

/// #44 刷新雷达图时，连背景网格也只能保留一份。
- (void)testRadarRefreshReplacesGridLabelsAndValues {
    JHRadarChart *radar = [[JHRadarChart alloc] initWithFrame:CGRectMake(0,0,320,320)];
    radar.valueDescArray = @[@"A",@"B",@"C"];
    radar.valueDataArray = @[@[@1,@2,@3]];
    [radar showAnimation];
    NSUInteger layers = radar.layer.sublayers.count;
    NSArray *oldLabels = [radar.subviews copy];
    radar.valueDataArray = @[@[@4,@5,@6]];
    [radar showAnimation];
    XCTAssertEqual(radar.layer.sublayers.count, layers);
    XCTAssertEqual(radar.subviews.count, 3u);
    for (UIView *old in oldLabels) XCTAssertNil(old.superview);
    [radar clear];
    XCTAssertEqual(radar.layer.sublayers.count, 0u);
}

/// 散点图的大值换成小数时缩放恢复正常，空数据移除旧点。
- (void)testScatterRecomputesFractionalRange {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:CGRectMake(0,0,320,200)];
    chart.xLineDataArray = @[@0,@1];
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(1,100)]];
    [chart showAnimation];
    CALayer *old = chart.layer.sublayers.lastObject;
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(1,0.8)]];
    [chart showAnimation];
    XCTAssertNil(old.superlayer);
    CAShapeLayer *dot = (CAShapeLayer *)chart.layer.sublayers.lastObject.sublayers.firstObject;
    XCTAssertNotNil(dot);
    CGRect bounds = CGPathGetBoundingBox(dot.path);
    XCTAssertEqualWithAccuracy(CGRectGetWidth(bounds), 2 * chart.maxRadius, 0.001);
    XCTAssertTrue(isfinite(CGRectGetMidY(bounds)));
    chart.valueDataArray = @[];
    [chart showAnimation];
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
}

/// 按表格代理协议返回不同实例，模拟列表单元格重绘。
- (UIView *)tableChart:(JHTableChart *)chart viewForContentAtRow:(NSInteger)row column:(NSInteger)column subRow:(NSInteger)subRow contentSize:(CGSize)contentSize {
    return [UIView new];
}

/// #53 表格无表名时多次重绘，行位置固定，外部添加的视图保留。
- (void)testTableRedrawWithoutTitle {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0,0,300,200)];
    table.delegate = self;
    table.colTitleArr = @[@"列"];
    table.dataArr = @[@[@"内容"]];
    UIView *external = [UIView new];
    [table addSubview:external];
    [table showAnimation];
    DrawChart(table);
    UIView *first = table.subviews.lastObject;
    CGRect frame = first.frame;
    DrawChart(table);
    XCTAssertEqual(table.subviews.count, 2u);
    XCTAssertNil(first.superview);
    XCTAssertTrue(CGRectEqualToRect(table.subviews.lastObject.frame, frame));
    XCTAssertEqual(external.superview, table);
}

/// 正文列颜色同时适用于标量和嵌套单元格。
- (void)testTableBodyColorsApplyToSubrows {
    JHObservedTable *table = [[JHObservedTable alloc] initWithFrame:CGRectMake(0,0,300,200)];
    table.colors = [NSMutableDictionary dictionary];
    table.colTitleArr = @[@"甲",@"乙"];
    table.dataArr = @[@[@"一", @[@"二",@"三"]]];
    table.bodyTextColorArr = @[UIColor.redColor, UIColor.blueColor];
    [table showAnimation];
    DrawChart(table);
    XCTAssertEqualObjects(table.colors[@"一"], UIColor.redColor);
    XCTAssertEqualObjects(table.colors[@"二"], UIColor.blueColor);
    XCTAssertEqualObjects(table.colors[@"三"], UIColor.blueColor);
}
/// #16 显式零刻度与非等差刻度按各自的区间换算。
- (void)testNonUniformScaleStartingAtZero {
    JHObservedLine *line = [self lineChart];
    line.yLineDataArr = @[@0,@10,@30];
    line.valueArr = @[@[@0,@10,@20]];
    [line showAnimation];
    NSArray<CALayer *> *layers = line.layer.sublayers;
    CGFloat baseline = layers[1].position.y;
    CGFloat firstStep = baseline - layers[2].position.y;
    XCTAssertTrue(firstStep > 0);
    XCTAssertEqualWithAccuracy(baseline, line.chartOrigin.y, 0.001);
    XCTAssertEqualWithAccuracy(baseline - layers[3].position.y, 1.5 * firstStep, 0.001);
}

/// #7、#23 相邻月份太密时保留坐标点，仅抽取能放下的文字。
- (void)testDenseXAxisKeepsPointsAndSpacesLabels {
    JHObservedLine *line = [self lineChart];
    NSMutableArray *ticks = [NSMutableArray array], *values = [NSMutableArray array];
    for (NSUInteger i = 1; i <= 31; i++) {
        [ticks addObject:[NSString stringWithFormat:@"January %lu", (unsigned long)i]];
        [values addObject:@(i)];
    }
    line.xLineDataArr = ticks;
    line.valueArr = @[values];
    line.showPointDescription = NO;
    [line showAnimation];
    DrawChart(line);
    NSUInteger count = 0;
    for (NSString *text in line.texts) if ([text hasPrefix:@"January"]) count++;
    XCTAssertTrue(count > 1 && count < ticks.count);
    XCTAssertEqual(line.layer.sublayers.count, ticks.count + 1);
}

/// 多条线在相同位置相交时最多在该点上下各显示一条说明。
- (void)testCoincidentPointDescriptionsDoNotCoverOneAnother {
    JHObservedLine *line = [self lineChart];
    line.valueArr = @[@[@3], @[@3], @[@3]];
    [line showAnimation];
    DrawChart(line);
    NSUInteger count = 0;
    for (NSString *text in line.texts) if ([text isEqual:@"(A,3)"]) count++;
    XCTAssertEqual(count, 2u);
}

/// 不完整的跨象限系列和右边只有零刻度的 X 轴也能安全显示。
- (void)testPartialSeriesAcrossTheYAxis {
    JHObservedLine *line = [self lineChart];
    line.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndSecondQuardrant;
    line.xLineDataArr = @[@[@"-2",@"-1"], @[@"0"]];
    line.valueArr = @[@[@2]];
    [line showAnimation];
    DrawChart(line);
    XCTAssertTrue([line.texts containsObject:@"(-2,2)"]);
    XCTAssertEqual(line.layer.sublayers.count, 2u);
}

/// 只有零数据的散点图保持空白，即使 X 轴仅提供原点也不会产生非法半径。
- (void)testAllZeroScatterWithSingleTick {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:CGRectMake(0,0,300,180)];
    chart.xLineDataArray = @[@0];
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointZero]];
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
}

/// 无列标题的表格也能根据数据列数等分，不会给代理无穷大的宽度。
- (void)testTableWithoutColumnHeaders {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0,0,300,160)];
    table.delegate = self;
    table.dataArr = @[@[@"A",@"B"]];
    [table showAnimation];
    DrawChart(table);
    XCTAssertEqual(table.subviews.count, 2u);
    CGFloat expected = (300 - 2 * table.beginSpace) / 2 - 2;
    for (UIView *cell in table.subviews) XCTAssertEqualWithAccuracy(cell.bounds.size.width, expected, 0.001);
}

/// 多组宽度不同时每组仍紧接前一组，末组标签和柱项均在可滚动范围内。
- (void)testUnevenColumnGroupsDoNotOverlap {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0,0,240,200)];
    chart.animationDuration = 0;
    chart.columnWidth = 35;
    chart.typeSpace = 6;
    chart.xShowInfoText = @[@"第一组",@"第二组"];
    chart.valueArr = @[@[@1,@2,@3],@[@4]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    NSArray<JHColumnItem *> *bars = SubviewsOfClass(scroll, JHColumnItem.class);
    XCTAssertEqual(bars.count, 4u);
    XCTAssertEqualWithAccuracy(CGRectGetMinX(bars[3].frame) - CGRectGetMaxX(bars[2].frame), 6, 0.001);
    XCTAssertTrue(CGRectGetMaxX(bars[3].frame) <= scroll.contentSize.width);
}
/// 饼图透明覆盖层的四角应让触摸穿过，边缘仍可选择扇区。
- (void)testPieHitAreaMatchesTheCircle {
    JHPieForeBGView *front = [[JHPieForeBGView alloc] initWithFrame:CGRectMake(0,0,100,100)];
    XCTAssertFalse([front pointInside:CGPointMake(1,1) withEvent:nil]);
    XCTAssertTrue([front pointInside:CGPointMake(50,1) withEvent:nil]);
}

/// #20 同时完成的多条动画只绘制一轮顶点，随后的重绘仍保留说明。
- (void)testAnimatedSeriesFinishWithOneMarkerPerPoint {
    JHObservedLine *line = [self lineChart];
    line.valueArr = @[@[@1,@2],@[@4,@6]];
    line.animationDuration = 0.02;
    XCTestExpectation *settled = [self expectationWithDescription:@"折线顶点和说明已绘制"];
    line.displayRequested = ^(JHObservedLine *observed) {
        if (observed.layer.sublayers.count >= 6) {
            observed.displayRequested = nil;
            [settled fulfill];
        }
    };
    [line showAnimation];
    [CATransaction flush];
    [self waitForExpectationsWithTimeout:2 handler:nil];
    XCTAssertEqual(line.layer.sublayers.count, 6u);
    for (NSUInteger i = 0; i < 2; i++) {
        [line.texts removeAllObjects];
        DrawChart(line);
        XCTAssertTrue([line.texts containsObject:@"(A,1)"]);
    }
}
/// 模拟 Storyboard 走 initWithCoder: 后配置数据和绘制。
- (void)testDecodedLineCanDrawAndReplaceItsLayers {
    JHLineChart *original = [[JHLineChart alloc] initWithFrame:CGRectMake(0,0,300,200)];
    JHLineChart *line = DecodeChart(original);
    XCTAssertNotNil(line);
    XCTAssertNotNil(line.xAndYLineColor);
    line.animationDuration = 0;
    line.xLineDataArr = @[@0,@1];
    line.valueArr = @[@[@1,@2]];
    [line showAnimation];
    DrawChart(line);
    XCTAssertEqual(line.layer.sublayers.count, 3u);
    [line showAnimation];
    XCTAssertEqual(line.layer.sublayers.count, 3u);
}

/// 遵守可选协议的代理在静态和动画结束两条路径都能安全使用。
- (void)testPieSliceAcceptsDelegateWithoutOptionalCompletion {
    JHPieItemsView *slice = [[JHPieItemsView alloc] initWithFrame:CGRectMake(0,0,50,50)
                                                 andBeginAngle:0 andEndAngle:M_PI andFillColor:UIColor.redColor];
    JHPieDelegateWithoutCompletion *delegate = [JHPieDelegateWithoutCompletion new];
    slice.delegate = delegate;
    slice.animationDuration = 0;
    [slice showAnimation];
    XCTAssertEqual(slice.layer.sublayers.count, 1u);
    XCTAssertEqual(slice.delegate, delegate);
    [slice animationDidStop:[CAAnimation animation] finished:YES];
}

/// 容器放不下完整图例时，保留可绘制的扇区和可访问的提示。
- (void)testManyPieDescriptionsKeepChartVisible {
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectMake(0,0,240,140)];
    pie.animationDuration = 0;
    pie.valueArr = @[@1,@1,@1,@1,@1,@1,@1,@1,@1,@1,@1,@1];
    pie.descArr = @[@"A",@"B",@"C",@"D",@"E",@"F",@"G",@"H",@"I",@"J",@"K",@"L"];
    [pie showAnimation];
    DrawChart(pie);
    XCTAssertEqual(SubviewsOfClass(pie, JHPieItemsView.class).count, 12u);
    JHPieForeBGView *front = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
    XCTAssertTrue(CGRectContainsRect(pie.bounds, front.frame));
    XCTAssertTrue(CGRectGetWidth(front.frame) >= 64);
    front.select(6, CGPointMake(30,30));
    JHShowInfoView *tip = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
    XCTAssertTrue([tip.showContentString hasPrefix:@"L"]);
}

/// 正在绘制和未轮到的扇区都不能打断动画链，已完成的扇区可以点击。
- (void)testOrderedPieAllowsSelectionOnlyAfterSectorFinishes {
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectMake(0,0,240,180)];
    pie.animationType = JHPieChartAnimationByOrder;
    pie.didClickType = JHPieChartDidClickTranslateToBig;
    pie.animationDuration = 3;
    pie.valueArr = @[@1,@1,@1];
    [pie showAnimation];
    NSArray<JHPieItemsView *> *slices = SubviewsOfClass(pie, JHPieItemsView.class);
    JHPieForeBGView *front = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
    CALayer *firstLayer = slices[0].layer.sublayers.firstObject;
    front.select(0.3, CGPointMake(30,30));
    front.select(5, CGPointMake(30,30));
    XCTAssertEqual(slices[0].layer.sublayers.firstObject, firstLayer);
    XCTAssertEqual(slices[2].layer.sublayers.count, 0u);
    for (JHPieItemsView *slice in slices) {
        XCTAssertEqual(slice.layer.sublayers.count, 1u);
        [slice.delegate pieChart:slice animationDidEnd:YES];
    }
    front.select(5, CGPointMake(30,30));
    XCTAssertTrue(slices[2].hasClick);
    XCTAssertEqual(slices[2].layer.sublayers.count, 1u);
}

/// 非等距刻度的中间刻度和对应散点必须处在同一 X 坐标。
- (void)testScatterPointAlignsWithUnevenXTicks {
    JHObservedScatter *scatter = [[JHObservedScatter alloc] initWithFrame:CGRectMake(0,0,300,220)];
    scatter.xTicks = [NSMutableArray array];
    scatter.xLineDataArray = @[@-2,@1,@10];
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(1,3)]];
    [scatter showAnimation];
    DrawChart(scatter);
    XCTAssertEqual(scatter.xTicks.count, 3u);
    CAShapeLayer *dot = (CAShapeLayer *)scatter.layer.sublayers.lastObject.sublayers.firstObject;
    CGFloat x = CGRectGetMidX(CGPathGetBoundingBox(dot.path));
    XCTAssertEqualWithAccuracy(x, scatter.xTicks[1].doubleValue, 0.001);
    XCTAssertEqualWithAccuracy(x, scatter.xTicks[0].doubleValue + (scatter.xTicks[2].doubleValue - scatter.xTicks[0].doubleValue) / 4, 0.001);
}

/// 最大值为 0.01 的轴仍应给出不同的数值刻度。
- (void)testScatterYTicksKeepSmallFractions {
    JHObservedScatter *scatter = [[JHObservedScatter alloc] initWithFrame:CGRectMake(0,0,300,220)];
    scatter.yLabels = [NSMutableArray array];
    scatter.xLineDataArray = @[@0,@1];
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(0.5,0.01)]];
    [scatter showAnimation];
    DrawChart(scatter);
    NSMutableSet *values = [NSMutableSet set];
    for (NSString *text in scatter.yLabels) [values addObject:@(text.doubleValue)];
    XCTAssertEqual(values.count, 7u);
    XCTAssertTrue([values containsObject:@0.01]);
}

/// 分界值归入下方区间，超过最后分界的点使用末档颜色。
- (void)testScatterLevelColorsUseYThresholds {
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:CGRectMake(0,0,300,220)];
    scatter.levelEnable = YES;
    scatter.levelValueArray = @[@2,@5];
    NSArray<UIColor *> *colors = @[UIColor.redColor, UIColor.greenColor, UIColor.orangeColor];
    scatter.levelColorArray = colors;
    scatter.xLineDataArray = @[@0,@4];
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(1,2)],
                               [NSValue valueWithCGPoint:CGPointMake(2,4)],
                               [NSValue valueWithCGPoint:CGPointMake(3,6)]];
    [scatter showAnimation];
    NSArray<CAShapeLayer *> *dots = (id)scatter.layer.sublayers.lastObject.sublayers;
    XCTAssertEqual(dots.count, 3u);
    for (NSUInteger i = 0; i < dots.count; i++) XCTAssertTrue(CGColorEqualToColor(dots[i].fillColor, colors[i].CGColor));
    scatter.levelEnable = NO;
    [scatter showAnimation];
    dots = (id)scatter.layer.sublayers.lastObject.sublayers;
    XCTAssertTrue(CGColorEqualToColor(dots.lastObject.fillColor, UIColor.blueColor.CGColor));
}

/// 只赋值时重绘仍应与旧扇区一致，调用 showAnimation 后一起更新。
- (void)testRingLabelsAndArcsUseTheSameSnapshot {
    JHObservedRing *ring = [[JHObservedRing alloc] initWithFrame:CGRectMake(0,0,300,300)];
    ring.labelTexts = [NSMutableArray array];
    ring.animationDuration = 0;
    ring.valueDataArr = @[@1,@1];
    [ring showAnimation];
    CALayer *segments = ring.layer.sublayers.firstObject;
    ring.valueDataArr = @[@3,@1,@2];
    DrawChart(ring);
    XCTAssertEqual(segments.sublayers.count, 2u);
    XCTAssertEqualObjects(ring.labelTexts, (@[@"50.00%",@"50.00%"]));
    [ring.labelTexts removeAllObjects];
    [ring showAnimation];
    DrawChart(ring);
    XCTAssertEqual(ring.layer.sublayers.firstObject.sublayers.count, 3u);
    XCTAssertEqual(ring.labelTexts.count, 3u);
    XCTAssertTrue([ring.labelTexts containsObject:@"16.67%"]);
}

/// 零尺寸初始化后，布局应从已提交的数据生成有面积的扇区。
- (void)testRingLayoutRebuildsAfterZeroSizedInitialization {
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:CGRectZero];
    ring.animationDuration = 0;
    ring.valueDataArr = @[@1,@1];
    [ring showAnimation];
    ring.frame = CGRectMake(20,30,300,250);
    [ring setNeedsLayout];
    [ring layoutIfNeeded];
    CAShapeLayer *segment = (CAShapeLayer *)ring.layer.sublayers.firstObject.sublayers.firstObject;
    XCTAssertNotNil(segment);
    XCTAssertTrue(CGRectGetWidth(CGPathGetBoundingBox(segment.path)) > 1);
    XCTAssertEqualWithAccuracy(ring.chartOrigin.x, 150, 0.001);
    XCTAssertEqualWithAccuracy(ring.chartOrigin.y, 125, 0.001);
    ring.chartOrigin = CGPointMake(100,110);
    [ring showAnimation];
    XCTAssertTrue(CGPointEqualToPoint(ring.chartOrigin, CGPointMake(100,110)));
}

/// 空间紧张和恢复时分别验证安全宽度和持久配置。
- (void)testTableKeepsColumnConfigurationAcrossWidthChanges {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0,0,300,220)];
    table.delegate = self;
    table.colTitleArr = @[@"A",@"B"];
    table.colWidthArr = @[@270,@10];
    table.dataArr = @[@[@"a",@"b"]];
    [table showAnimation];
    DrawChart(table);
    XCTAssertEqualObjects(table.colWidthArr, (@[@270,@10]));
    XCTAssertEqualWithAccuracy(table.subviews.lastObject.frame.size.width, 133, 0.001);
    table.frame = CGRectMake(0,0,420,220);
    DrawChart(table);
    XCTAssertEqualWithAccuracy(table.subviews.firstObject.frame.size.width, 268, 0.001);
    XCTAssertEqualWithAccuracy(table.subviews.lastObject.frame.size.width, 118, 0.001);
}

/// 柱状图 Y 轴的标签层要能容纳实际字体高度。
- (void)testColumnYAxisTickRespectsLargeFont {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0,0,300,240)];
    chart.animationDuration = 0;
    chart.originSize = CGPointMake(80,25);
    chart.yDescTextFontSize = 32;
    chart.valueArr = @[@[@4]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    CATextLayer *tick = nil;
    for (CALayer *layer in scroll.layer.sublayers) {
        if ([layer isKindOfClass:CATextLayer.class] && [[(CATextLayer *)layer string] isEqual:@"1"]) tick = (id)layer;
    }
    XCTAssertNotNil(tick);
    XCTAssertEqual(tick.fontSize, 32);
    XCTAssertTrue(tick.bounds.size.height >= [UIFont systemFontOfSize:32].lineHeight);
}

/// 波形经过正负采样点，清图后不保留路径。
- (void)testSignedWavePlotsOnBothSidesOfZero {
    JHWaveChart *wave = [[JHWaveChart alloc] initWithFrame:CGRectMake(0,0,200,120) andType:JHWaveChartUpAndDownType];
    wave.animationDuration = 0;
    wave.xLineDataArr = @[@0,@1,@2];
    wave.valueDataArr = @[@2,@-2,@1];
    [wave showAnimation];
    DrawChart(wave);
    CAShapeLayer *shape = (CAShapeLayer *)wave.layer.sublayers.firstObject;
    XCTAssertNotNil(shape);
    CGRect bounds = CGPathGetBoundingBox(shape.path);
    XCTAssertTrue(CGRectGetMinY(bounds) < wave.chartOrigin.y);
    XCTAssertTrue(CGRectGetMaxY(bounds) > wave.chartOrigin.y);
    XCTAssertEqualWithAccuracy(CGPathGetCurrentPoint(shape.path).x, 190, 0.001);
    [wave clear];
    XCTAssertEqual(wave.layer.sublayers.count, 0u);
}

/// 正值模式以底部为基线，负值不会绘制在基线下方。
- (void)testUpWaveKeepsPolylineAboveBaseline {
    JHWaveChart *wave = [[JHWaveChart alloc] initWithFrame:CGRectMake(0,0,200,120) andType:JHWaveChartUpType];
    wave.xLineDataArr = @[@"A",@"B"];
    wave.valueDataArr = @[@-2,@3];
    CAShapeLayer *shape = (CAShapeLayer *)wave.layer.sublayers.firstObject;
    XCTAssertNotNil(shape);
    CGRect bounds = CGPathGetBoundingBox(shape.path);
    XCTAssertEqualWithAccuracy(CGRectGetMaxY(bounds), wave.chartOrigin.y, 0.001);
    XCTAssertTrue(CGRectGetMinY(bounds) < wave.chartOrigin.y);
}
/// 解档后的雷达图恢复网格尺度和自有图层的清理能力。
- (void)testDecodedRadarUsesDefaultScale {
    JHRadarChart *original = [[JHRadarChart alloc] initWithFrame:CGRectMake(0,0,320,320)];
    JHRadarChart *radar = DecodeChart(original);
    radar.valueDescArray = @[@"A",@"B",@"C"];
    radar.valueDataArray = @[@[@40,@50,@60]];
    [radar showAnimation];
    XCTAssertEqual(radar.perfectNumber, 100);
    XCTAssertEqual(radar.subviews.count, 3u);
    XCTAssertTrue(radar.layer.sublayers.count > 3);
    [radar clear];
    XCTAssertEqual(radar.layer.sublayers.count, 0u);
}

/// #38、#42、#51：非零下限、参考线和数据点采用同一条数值轴。
- (void)testLineBaselineGridAndReference {
    JHObservedLine *line = [self lineChart];
    line.gridDashStyles = [NSMutableArray array];
    line.contentInsets = UIEdgeInsetsMake(24, 30, 20, 10);
    line.minimumYValue = 50;
    line.valueArr = @[@[@45, @55, @60]];
    line.showYLevelLine = YES;
    line.yGridLineCount = 3;
    line.yGridLinesDashed = NO;
    line.referenceLineValue = @55;
    line.referenceLineTitle = @"Target";
    line.referenceLineColor = UIColor.magentaColor;
    line.topDescription = @"Heart rate";
    [line showAnimation];
    DrawChart(line);

    XCTAssertEqualObjects(line.yLineDataArr, (@[@"50", @"54", @"58", @"62"]));
    XCTAssertEqualObjects(line.gridDashStyles, (@[@NO, @NO, @NO]));
    XCTAssertTrue([line.texts containsObject:@"50"]);
    XCTAssertTrue([line.texts containsObject:@"Target"]);
    XCTAssertTrue([line.texts containsObject:@"Heart rate"]);
    NSArray<CALayer *> *layers = line.layer.sublayers;
    XCTAssertEqualWithAccuracy(layers[layers.count - 3].position.y, line.chartOrigin.y, 0.001);
    XCTAssertEqualWithAccuracy(layers[layers.count - 2].position.y, line.referenceY.doubleValue, 0.001);

    NSArray *manual = @[@10, @20];
    line.yLineDataArr = manual;
    line.yGridLinesDashed = YES;
    [line.gridDashStyles removeAllObjects];
    line.referenceY = nil;
    [line showAnimation];
    DrawChart(line);
    XCTAssertEqualObjects(line.yLineDataArr, manual);
    XCTAssertEqualObjects(line.gridDashStyles, (@[@YES, @YES]));
    XCTAssertNil(line.referenceY);
}

/// 负参考线与负半轴的数据点对齐，也参与自动范围计算。
- (void)testNegativeReferenceExtendsSignedScale {
    JHObservedLine *line = [self lineChart];
    line.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndFouthQuardrant;
    line.valueArr = @[@[@-2, @2]];
    line.referenceLineValue = @-9;
    line.referenceLineColor = UIColor.magentaColor;
    [line showAnimation];
    DrawChart(line);
    NSArray *lowerTicks = line.yLineDataArr[1];
    XCTAssertTrue([lowerTicks.lastObject doubleValue] <= -9);
    XCTAssertTrue(line.referenceY.doubleValue > line.chartOrigin.y);
    line.referenceLineValue = @-2;
    [line showAnimation];
    DrawChart(line);
    NSArray<CALayer *> *layers = line.layer.sublayers;
    XCTAssertEqualWithAccuracy(line.referenceY.doubleValue, layers[layers.count - 2].position.y, 0.001);
}

/// #36：横条共用零轴，正负分段分别累加，点击回传原始组、柱与段。
- (void)testHorizontalBarsShareZeroAndPreserveClickIndex {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 320, 200)];
    chart.orientation = JHColumnChartOrientationHorizontal;
    chart.animationDuration = 0;
    chart.delegate = self;
    chart.valueArr = @[@[@-5, @4], @[@[@2, @-3, @0, @4, @-1]]];
    chart.columnBGcolorsArr = @[@[UIColor.redColor, UIColor.blueColor], UIColor.greenColor];
    chart.xShowInfoText = @[@"First", @"Second"];
    chart.isShowLineChart = YES;
    chart.lineValueArray = @[@-2, @5];
    chart.gridLineCount = 3;
    [chart showAnimation];

    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    NSArray<JHColumnItem *> *bars = SubviewsOfClass(scroll, JHColumnItem.class);
    XCTAssertEqual(bars.count, 3u);
    JHColumnItem *stack = bars.lastObject;
    CGFloat zero = CGRectGetMaxX(bars[0].frame);
    XCTAssertEqualWithAccuracy(zero, CGRectGetMinX(bars[1].frame), 0.001);
    XCTAssertEqual(stack.subviews.count, 4u);
    CGFloat localZero = zero - CGRectGetMinX(stack.frame);
    XCTAssertEqualWithAccuracy(CGRectGetMinX(stack.subviews[0].frame), localZero, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(stack.subviews[1].frame), localZero, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(stack.subviews[0].frame), CGRectGetMinX(stack.subviews[2].frame), 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMinX(stack.subviews[1].frame), CGRectGetMaxX(stack.subviews[3].frame), 0.001);
    XCTAssertEqualObjects(stack.subviews[1].backgroundColor, UIColor.blueColor);
    [stack itemsClick:(UITapGestureRecognizer *)stack.subviews[3].gestureRecognizers.firstObject];
    XCTAssertEqual(self.selectedIndex.section, 1);
    XCTAssertEqual(self.selectedIndex.row, 0);
    XCTAssertEqual(self.selectedIndex.index, 4);
    XCTAssertEqualObjects(self.legacyIndex, [NSIndexPath indexPathForRow:0 inSection:1]);

    CAShapeLayer *overlay = nil;
    CATextLayer *categoryLabel = nil;
    CATextLayer *negativeStackLabel = nil;
    CATextLayer *positiveStackLabel = nil;
    NSUInteger axisLabels = 0;
    for (CALayer *layer in scroll.layer.sublayers) {
        if ([layer isKindOfClass:CAShapeLayer.class] && [(CAShapeLayer *)layer lineWidth] == 2.5) overlay = (CAShapeLayer *)layer;
        if (![layer isKindOfClass:CATextLayer.class]) continue;
        CATextLayer *label = (CATextLayer *)layer;
        if (CGRectGetMinY(label.frame) == 0) axisLabels++;
        if ([label.string isEqual:@"Second"]) categoryLabel = label;
        if ([label.string isEqual:@"-4.00"]) negativeStackLabel = label;
        if ([label.string isEqual:@"6.00"]) positiveStackLabel = label;
    }
    XCTAssertEqual(axisLabels, 4u);
    XCTAssertNotNil(overlay);
    XCTAssertEqualWithAccuracy(CGPathGetCurrentPoint(overlay.path).y, CGRectGetMidY(stack.frame), 0.001);
    XCTAssertEqualWithAccuracy(CGPathGetCurrentPoint(overlay.path).x, zero + (CGRectGetMaxX(stack.frame) - zero) * 5 / 6, 0.001);
    XCTAssertNotNil(negativeStackLabel);
    XCTAssertNotNil(positiveStackLabel);
    XCTAssertTrue(CGRectGetMaxX(categoryLabel.frame) < CGRectGetMinX(negativeStackLabel.frame));
    XCTAssertTrue(CGRectGetMinX(positiveStackLabel.frame) >= CGRectGetMaxX(stack.frame));

    chart.orientation = JHColumnChartOrientationVertical;
    chart.valueArr = @[@[@3, @4], @[@6]];
    [chart showAnimation];
    bars = SubviewsOfClass(scroll, JHColumnItem.class);
    XCTAssertNil(stack.superview);
    XCTAssertEqual(bars.count, 3u);
    XCTAssertEqualWithAccuracy(CGRectGetMaxY(bars[0].frame), CGRectGetMaxY(bars[1].frame), 0.001);
    XCTAssertTrue(CGRectGetMinX(bars[1].frame) > CGRectGetMinX(bars[0].frame));
}

/// Auto Layout 先给零宽再改变宽度时，横条和数值标签按当前宽度重新排版。
- (void)testHorizontalBarsRebuildAfterResize {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectZero];
    chart.orientation = JHColumnChartOrientationHorizontal;
    chart.animationDuration = 0;
    chart.yDescTextFontSize = 16;
    chart.gridLineCount = 20;
    chart.valueArr = @[@[@-8], @[@16]];
    [chart showAnimation];
    chart.frame = CGRectMake(0, 0, 320, 240);
    [chart layoutIfNeeded];

    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    NSArray<JHColumnItem *> *bars = SubviewsOfClass(scroll, JHColumnItem.class);
    XCTAssertEqual(bars.count, 2u);
    XCTAssertEqualWithAccuracy(scroll.contentSize.width, 320, 0.001);
    JHColumnItem *oldBar = bars.lastObject;
    chart.frame = CGRectMake(0, 0, 190, 240);
    [chart layoutIfNeeded];
    bars = SubviewsOfClass(scroll, JHColumnItem.class);
    XCTAssertNil(oldBar.superview);
    XCTAssertEqualWithAccuracy(scroll.contentSize.width, 190, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(bars.firstObject.frame), CGRectGetMinX(bars.lastObject.frame), 0.001);
    XCTAssertTrue(CGRectGetMaxX(bars.lastObject.frame) < CGRectGetMaxX(chart.bounds));
    CGFloat previousRight = 0;
    NSUInteger labels = 0;
    for (CALayer *layer in scroll.layer.sublayers) {
        if (![layer isKindOfClass:CATextLayer.class] || CGRectGetMinY(layer.frame) != 0) continue;
        XCTAssertTrue(CGRectGetMinX(layer.frame) >= previousRight);
        previousRight = CGRectGetMaxX(layer.frame);
        labels++;
    }
    XCTAssertTrue(labels > 0 && labels < 21);
    [chart clear];
    chart.frame = CGRectMake(0, 0, 250, 240);
    [chart layoutIfNeeded];
    XCTAssertEqual(SubviewsOfClass(scroll, JHColumnItem.class).count, 0u);
}

/// 记录表格标题点击。
- (void)tableChartDidSelectTitle:(JHTableChart *)chart {
    self.selectedTableLocation = @[@"title"];
}

/// 记录列标题的零基索引。
- (void)tableChart:(JHTableChart *)chart didSelectColumnTitleAtIndex:(NSInteger)column {
    self.selectedTableLocation = @[@"column", @(column)];
}

/// 记录表格正文的索引及原始值。
- (void)tableChart:(JHTableChart *)chart didSelectCellAtRow:(NSInteger)row column:(NSInteger)column
             subRow:(NSInteger)subRow value:(id)value {
    self.selectedTableLocation = @[@(row), @(column), @(subRow)];
    self.selectedTableValue = value;
}

/// #56：调整宽度会改变自动行高，需对照实际绘制的子行测试命中。
- (void)testTableAutomaticHeightAndSelection {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 170, 1000)];
    table.delegate = self;
    table.tableTitleString = @"Inventory";
    table.colTitleArr = @[@"Item", @"Count"];
    table.minHeightItems = 24;
    table.bodyTextFont = [UIFont boldSystemFontOfSize:17];
    NSString *notes = [@"Long description " stringByPaddingToLength:270 withString:@"about available items " startingAtIndex:0];
    table.dataArr = @[@[notes, @[@1, @2]], @[@"Small", @3]];
    CGFloat fixedHeight = [table heightFromThisDataSource];
    table.automaticallySizesRows = YES;
    CGFloat narrowHeight = [table heightFromThisDataSource];
    table.frame = CGRectMake(0, 0, 340, 1000);
    CGFloat wideHeight = [table heightFromThisDataSource];
    XCTAssertTrue(narrowHeight > wideHeight && wideHeight > fixedHeight);
    XCTAssertTrue(table.gestureRecognizers.firstObject.enabled);
    DrawChart(table);

    [table selectCellAtPoint:CGPointMake(table.beginSpace + 2, table.beginSpace + 2)];
    XCTAssertEqualObjects(self.selectedTableLocation, (@[@"title"]));
    UIView *subRowView = table.subviews[2];
    [table selectCellAtPoint:CGPointMake(subRowView.center.x, table.beginSpace + table.tableChartTitleItemsHeight + 2)];
    XCTAssertEqualObjects(self.selectedTableLocation, (@[@"column", @1]));
    [table selectCellAtPoint:subRowView.center];
    XCTAssertEqualObjects(self.selectedTableLocation, (@[@0, @1, @1]));
    XCTAssertEqualObjects(self.selectedTableValue, @2);
    [table selectCellAtPoint:table.subviews.lastObject.center];
    XCTAssertEqualObjects(self.selectedTableLocation, (@[@1, @1, @0]));
    XCTAssertEqualObjects(self.selectedTableValue, @3);
    [table selectCellAtPoint:CGPointMake(subRowView.center.x, wideHeight)];
    XCTAssertEqualObjects(self.selectedTableValue, @3);
    table.delegate = nil;
    XCTAssertFalse(table.gestureRecognizers.firstObject.enabled);
}

/// 测量和绘制使用相同的列宽，长文本的最后一行也能渲染。
- (void)testTableAutomaticHeightRendersLastWrappedLine {
    size_t width = 180, height = 150;
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, width, height)];
    table.lineColor = UIColor.clearColor;
    table.bodyTextFont = [UIFont systemFontOfSize:16];
    table.dataArr = @[@[@"Monthly report and reference data should wrap to another line at the width of the table."]];
    table.automaticallySizesRows = YES;

    NSMutableData *pixels = [NSMutableData dataWithLength:width * height * 4];
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(pixels.mutableBytes, width, height, 8, width * 4, rgb,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    UIGraphicsPushContext(bitmap);
    [table drawRect:table.bounds];
    UIGraphicsPopContext();
    CGContextRelease(bitmap);

    const uint8_t *bytes = pixels.bytes;
    NSUInteger lines = 0;
    BOOL previousRowHasInk = NO;
    for (NSUInteger y = 0; y < height; y++) {
        BOOL rowHasInk = NO;
        for (NSUInteger x = 0; x < width; x++) {
            if (bytes[(y * width + x) * 4 + 3] > 128) {
                rowHasInk = YES;
                break;
            }
        }
        if (rowHasInk && !previousRowHasInk) lines++;
        previousRowHasInk = rowHasInk;
    }
    XCTAssertEqual(lines, 5u);
}

/// #55：名称对应原始扇段，切换显示方式后中心文字仍独立绘制。
- (void)testRingLegendModesAndSpacing {
    JHObservedRing *ring = [[JHObservedRing alloc] initWithFrame:CGRectMake(0, 0, 320, 280)];
    ring.labelTexts = [NSMutableArray array];
    ring.segmentTexts = [NSMutableArray array];
    ring.animationDuration = 0;
    ring.ringWidth = 24;
    ring.valueDataArr = @[@1, @0, @3];
    ring.segmentTitles = @[@"Tea", @"Empty", @"Coffee"];
    ring.centerText = @"Total";
    ring.segmentSpacingDegrees = 0;
    [ring showAnimation];
    DrawChart(ring);
    XCTAssertTrue([ring.labelTexts containsObject:@"Tea 25.00%"]);
    XCTAssertTrue([ring.labelTexts containsObject:@"Coffee 75.00%"]);
    XCTAssertEqual(ring.labelTexts.count, 2u);
    XCTAssertEqualObjects(ring.drawnCenter, @"Total");
    XCTAssertEqualWithAccuracy(CGRectGetMidX(ring.centerTextFrame), ring.chartOrigin.x, 0.001);
    CAShapeLayer *lastSegment = (CAShapeLayer *)ring.layer.sublayers.firstObject.sublayers.lastObject;
    XCTAssertEqualWithAccuracy(CGPathGetCurrentPoint(lastSegment.path).x, ring.chartOrigin.x, 0.001);

    ring.segmentSpacingDegrees = 40;
    ring.labelPosition = JHRingChartLabelPositionBelow;
    [ring.labelTexts removeAllObjects];
    [ring.segmentTexts removeAllObjects];
    [ring showAnimation];
    DrawChart(ring);
    XCTAssertEqual(ring.labelTexts.count, 0u);
    XCTAssertEqualObjects(ring.segmentTexts, (@[@"Tea 25.00%", @"Coffee 75.00%"]));
    XCTAssertTrue(ring.chartOrigin.y < CGRectGetMidY(ring.bounds));
    lastSegment = (CAShapeLayer *)ring.layer.sublayers.firstObject.sublayers.lastObject;
    XCTAssertTrue(CGPathGetCurrentPoint(lastSegment.path).x < ring.chartOrigin.x);

    ring.labelPosition = JHRingChartLabelPositionHidden;
    [ring.segmentTexts removeAllObjects];
    ring.drawnCenter = nil;
    [ring showAnimation];
    DrawChart(ring);
    XCTAssertEqual(ring.segmentTexts.count, 0u);
    XCTAssertEqualObjects(ring.drawnCenter, @"Total");
}

/// #43：点击标签时使用已经绘制的系列数据，刷新后移除旧提示。
- (void)testRadarAxisValuesFollowRenderedSeries {
    JHRadarChart *radar = [[JHRadarChart alloc] initWithFrame:CGRectMake(0, 0, 320, 320)];
    radar.showsAxisValuesOnTap = YES;
    radar.valueDescArray = @[@"Speed", @"Power", @"Range"];
    radar.valueDataArray = @[@[@10, @20, @30], @[@40, @50, @60]];
    [radar showAnimation];
    UIView *axis = radar.subviews[1];
    UITapGestureRecognizer *tap = (UITapGestureRecognizer *)axis.gestureRecognizers.firstObject;
    XCTAssertNotNil(tap);
    radar.valueDataArray = @[@[@11, @22, @33]];
    [radar handleAxisTap:tap];
    UILabel *tooltip = (UILabel *)radar.subviews.lastObject;
    XCTAssertEqualObjects(tooltip.text, @"Power  20 / 50");
    XCTAssertTrue(CGRectContainsRect(radar.bounds, tooltip.frame));
    [radar showAnimation];
    XCTAssertNil(tooltip.superview);
    XCTAssertEqual(radar.subviews.count, 3u);
    [radar handleAxisTap:(UITapGestureRecognizer *)radar.subviews[1].gestureRecognizers.firstObject];
    XCTAssertEqualObjects([(UILabel *)radar.subviews.lastObject text], @"Power  22");
    [radar clear];
    XCTAssertEqual(radar.subviews.count, 0u);
}

/// 无数据的维度和从旧布局移除的标签都不能保留或恢复旧提示。
- (void)testRadarClearsTooltipForMissingAxisAndRelayout {
    JHRadarChart *radar = [[JHRadarChart alloc] initWithFrame:CGRectMake(0, 0, 320, 320)];
    radar.showsAxisValuesOnTap = YES;
    radar.valueDescArray = @[@"Speed", @"Power", @"Range", @"Handling"];
    radar.valueDataArray = @[@[@10, @20]];
    [radar showAnimation];
    UITapGestureRecognizer *oldTap = (UITapGestureRecognizer *)radar.subviews[1].gestureRecognizers.firstObject;
    [radar handleAxisTap:oldTap];
    XCTAssertEqualObjects([(UILabel *)radar.subviews.lastObject text], @"Power  20");
    [radar handleAxisTap:(UITapGestureRecognizer *)radar.subviews[2].gestureRecognizers.firstObject];
    XCTAssertEqual(radar.subviews.count, 4u);

    radar.frame = CGRectMake(0, 0, 140, 320);
    [radar layoutIfNeeded];
    XCTAssertEqualWithAccuracy(radar.chartOrigin.x, 70, 0.001);
    for (UIView *label in radar.subviews) XCTAssertTrue(CGRectContainsRect(radar.bounds, label.frame));
    [radar handleAxisTap:oldTap];
    XCTAssertEqual(radar.subviews.count, 4u);
    [radar handleAxisTap:(UITapGestureRecognizer *)radar.subviews[1].gestureRecognizers.firstObject];
    XCTAssertEqualObjects([(UILabel *)radar.subviews.lastObject text], @"Power  20");
    XCTAssertTrue(CGRectContainsRect(radar.bounds, radar.subviews.lastObject.frame));
}
@end
