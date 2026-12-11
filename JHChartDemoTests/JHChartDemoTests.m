#import <XCTest/XCTest.h>
#import <Accessibility/AXAudiograph.h>
#import "../JHChartDemo/JHChart/JHChartHeader.h"
#import "../JHChartDemo/JHChart/JHFinancialIndicatorsInternal.h"
#import "../JHChartDemo/JHChart/JHChartRenderingInternal.h"
#import "../JHChartDemo/JHChart/JHMarkerPixels.h"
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

/// 仪表盘的固定表盘与透明读数视图都通过实际图层完成绘制。
static void DisplayGauge(JHGaugeChart *chart) {
    [chart layoutIfNeeded];
    [chart.layer displayIfNeeded];
    for (UIView *view in chart.subviews) [view.layer displayIfNeeded];
}

/// 将测试输入的类别索引和数值投影到区间图使用的坐标轴。
static CGPoint IntervalPoint(JHIntervalChart *chart, NSUInteger index, double value, double minimum, double maximum) {
    UIEdgeInsets insets = chart.contentInsets;
    CGFloat width = chart.bounds.size.width - insets.left - insets.right;
    CGFloat height = chart.bounds.size.height - insets.top - insets.bottom;
    return CGPointMake(insets.left + (index + 0.5) * width / chart.samples.count,
                       insets.top + (maximum - value) / (maximum - minimum) * height);
}

/// 根据已知的日期比例获取测试用的甘特图位置。
static CGPoint GanttPoint(JHGanttChart *chart, double fraction, double row) {
    CGRect content = UIEdgeInsetsInsetRect(chart.bounds, chart.contentInsets);
    CGFloat labelWidth = MIN(112, content.size.width * 0.32);
    return CGPointMake(content.origin.x + labelWidth + 6 + fraction * (content.size.width - labelWidth - 12),
                       content.origin.y + (row + 0.5) * content.size.height / chart.tasks.count);
}

/// 生成闭合的测试地理边界，以经度在前、纬度在后的 GeoJSON 顺序存储。
static NSArray *MapTestRing(double west, double south, double east, double north) {
    return @[@[@(west), @(south)], @[@(east), @(south)], @[@(east), @(north)],
             @[@(west), @(north)], @[@(west), @(south)]];
}

/// 在一条直边增加顶点，保持测试区域形状不变。
static NSArray *MapTestDenseRing(void) {
    NSMutableArray *ring = [NSMutableArray array];
    for (NSUInteger i = 0; i < 8200; i++) [ring addObject:@[@(8.0 * i / 8200), @0]];
    [ring addObjectsFromArray:@[@[@8, @0], @[@8, @8], @[@0, @8], @[@0, @0]]];
    return ring;
}

/// 为地图解析与投影测试生成同样的 FeatureCollection 输入。
static NSDictionary *MapTestFeature(id identifier, NSString *type, NSArray *coordinates) {
    return @{@"type": @"Feature", @"id": identifier,
             @"properties": @{@"code": [identifier description], @"name": [identifier description]},
             @"geometry": @{@"type": type, @"coordinates": coordinates}};
}

/// 将对应形状转为调用方会传入的 GeoJSON 数据。
static NSData *MapTestData(NSArray *features) {
    return [NSJSONSerialization dataWithJSONObject:@{@"type": @"FeatureCollection", @"features": features}
                                           options:0 error:NULL];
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

typedef struct { uint8_t red, green, blue, alpha; } ChartPixel;

/// 实际合成一个像素，读取图层坐标处的颜色与透明度。
static ChartPixel PixelInChartLayerAtScale(CALayer *layer, CGPoint point, CGFloat scale) {
    ChartPixel pixel = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(&pixel, 1, 1, 8, 4, rgb,
                                                kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(rgb);
    if (!bitmap) return pixel;
    CGContextTranslateCTM(bitmap, 0, 1);
    CGContextScaleCTM(bitmap, scale, -scale);
    CGContextTranslateCTM(bitmap, -floor(point.x * scale) / scale, -floor(point.y * scale) / scale);
    [layer renderInContext:bitmap];
    CGContextRelease(bitmap);
    return pixel;
}

/// 保留其他绘制测试的 1 倍采样坐标。
static ChartPixel PixelInChartLayer(CALayer *layer, CGPoint point) {
    return PixelInChartLayerAtScale(layer, point, 1);
}

/// 验证细线与子图层在指定倍率的实际颜色。
static BOOL LayerDrawsBlueAtScale(CALayer *layer, CGPoint point, CGFloat scale) {
    ChartPixel pixel = PixelInChartLayerAtScale(layer, point, scale);
    return pixel.blue > 175 && pixel.red < 80 && pixel.green < 80 && pixel.alpha > 200;
}

/// 验证子图层经过滚动坐标转换后仍绘制预期颜色。
static BOOL LayerDrawsBlueAtPoint(CALayer *layer, CGPoint point) {
    return LayerDrawsBlueAtScale(layer, point, 1);
}

/// 创建指定时区中某一天的测试样本。
static NSDate *ChartDate(NSCalendar *calendar, NSInteger year, NSInteger month, NSInteger day, NSInteger hour) {
    NSDateComponents *components = [NSDateComponents new];
    components.year = year;
    components.month = month;
    components.day = day;
    components.hour = hour;
    return [calendar dateFromComponents:components];
}

/// 生成带稳定时间戳、严格符合 OHLC 约束的一组行情数据。
static NSArray<JHFinancialSample *> *FinancialSamples(NSUInteger count) {
    NSMutableArray *samples = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) {
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:i * 86400];
        [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:10 + i high:14 + i
                                                              low:8 + i close:12 + i volume:50 + i]];
    }
    return samples;
}

@interface JHFinancialChart (GestureTesting)
- (void)selectSampleAtPoint:(CGPoint)point;
- (void)handlePan:(UIPanGestureRecognizer *)recognizer;
- (void)handlePinch:(UIPinchGestureRecognizer *)recognizer;
- (void)handleResetAxisTap:(UITapGestureRecognizer *)recognizer;
- (CGRect)plotRect;
- (NSUInteger)panelHandleAtPoint:(CGPoint)point;
- (void)drawMarker:(JHFinancialMarker *)marker atPoint:(CGPoint)point pricePlot:(CGRect)plot
        showsTitle:(BOOL)showsTitle context:(CGContextRef)context;
- (CGFloat)priceY:(double)price plot:(CGRect)plot;
- (void)drawAxisLabel:(NSString *)text x:(CGFloat)x y:(CGFloat)y context:(CGContextRef)context;
- (void)handleLongPress:(UILongPressGestureRecognizer *)recognizer;
- (void)applyRebuiltIndicatorValues:(JHFinancialIndicatorValues *)values
                            snapshot:(NSArray<JHFinancialSample *> *)snapshot;
- (void)drawLatestPriceInPlot:(CGRect)plot context:(CGContextRef)context;
- (void)strokeIndicator:(JHFinancialIndicatorSeries *)series color:(UIColor *)color inPlot:(CGRect)plot
               slotWidth:(CGFloat)slotWidth stride:(NSUInteger)stride minimum:(double)minimum maximum:(double)maximum
             logarithmic:(BOOL)logarithmic context:(CGContextRef)context;
@end

@interface JHObservedWaterfall : JHWaterfallChart
@property (nonatomic, strong) NSMutableArray<NSNumber *> *connectorY;
@end

@interface JHObservedMap : JHMapChart
@property (nonatomic, strong) NSMutableDictionary<NSString *, UIColor *> *drawnTextColors;
@end

@implementation JHObservedMap
/// 记录分区标题颜色和实际绘制的图例端点。
- (void)drawText:(NSString *)text andContext:(CGContextRef)context atPoint:(CGPoint)point
       WithColor:(UIColor *)color andFontSize:(CGFloat)fontSize {
    self.drawnTextColors[text] = color;
    [super drawText:text andContext:context atPoint:point WithColor:color andFontSize:fontSize];
}
@end

@interface JHSankeyChart (TileTesting)
- (BOOL)drawRibbonTilesWithPalette:(NSArray *)palette context:(CGContextRef)context;
@end

@interface JHObservedSankey : JHSankeyChart
@property (nonatomic) BOOL usesVectorReference;
@property (nonatomic) BOOL paintedTiles;
@end

@implementation JHObservedSankey
/// 在相同数据和绘制条件下对照矢量连带与密集分块。
- (BOOL)drawRibbonTilesWithPalette:(NSArray *)palette context:(CGContextRef)context {
    _paintedTiles = !_usesVectorReference && [super drawRibbonTilesWithPalette:palette context:context];
    return _paintedTiles;
}
@end

@implementation JHObservedWaterfall
/// 检查连线对应的累计值，不受线段的抗锯齿像素影响。
- (void)drawLineWithContext:(CGContextRef)context andStarPoint:(CGPoint)start andEndPoint:(CGPoint)end
               andIsDottedLine:(BOOL)dotted andColor:(UIColor *)color {
    if (dotted) [self.connectorY addObject:@(start.y)];
    [super drawLineWithContext:context andStarPoint:start andEndPoint:end andIsDottedLine:dotted andColor:color];
}
@end

@interface JHObservedFunnel : JHFunnelChart
@property (nonatomic, strong) NSMutableArray<NSString *> *drawnLabels;
@end

@implementation JHObservedFunnel
/// 记录实际投放到图面的阶段名称、数据与比例。
- (void)drawText:(NSString *)text context:(CGContextRef)context atPoint:(CGRect)rect
       WithColor:(UIColor *)color font:(UIFont *)font {
    [self.drawnLabels addObject:text];
    [super drawText:text context:context atPoint:rect WithColor:color font:font];
}
@end

@interface JHObservedGauge : JHGaugeChart
@property (nonatomic, strong) NSMutableArray<NSString *> *drawnLabels;
@end

@implementation JHObservedGauge
/// 捕捉实际绘制的端点刻度和仪表读数。
- (void)drawText:(NSString *)text andContext:(CGContextRef)context atPoint:(CGPoint)point
       WithColor:(UIColor *)color andFontSize:(CGFloat)size {
    [self.drawnLabels addObject:text];
    [super drawText:text andContext:context atPoint:point WithColor:color andFontSize:size];
}
@end

@interface JHFinancialTestPan : UIPanGestureRecognizer
@property (nonatomic) UIGestureRecognizerState reportedState;
@property (nonatomic) CGPoint translation;
@property (nonatomic) CGPoint focalPoint;
@property (nonatomic) CGPoint velocity;
@end

@implementation JHFinancialTestPan
/// 将实际手势处理器置于可重复的阶段。
- (UIGestureRecognizerState)state { return self.reportedState; }
/// 返回以图表坐标计的累计拖动距离。
- (CGPoint)translationInView:(UIView *)view { return self.translation; }
/// 模拟当前触点和手势方向，使同一个拖动入口能测试价格轴。
- (CGPoint)locationInView:(UIView *)view { return self.focalPoint; }
- (CGPoint)velocityInView:(UIView *)view { return self.velocity; }
@end

@interface JHFinancialTestPinch : UIPinchGestureRecognizer
@property (nonatomic) UIGestureRecognizerState reportedState;
@property (nonatomic) CGPoint focalPoint;
@end

@implementation JHFinancialTestPinch
/// 驱动与真实捏合相同的状态分支。
- (UIGestureRecognizerState)state { return self.reportedState; }
/// 固定双指中心，用于校验缩放锚点。
- (CGPoint)locationInView:(UIView *)view { return self.focalPoint; }
@end

@interface JHFinancialTestLongPress : UILongPressGestureRecognizer
@property (nonatomic) UIGestureRecognizerState reportedState;
@property (nonatomic) CGPoint focalPoint;
@end

@implementation JHFinancialTestLongPress
/// 提供与实际按住、拖动、抬手一致的手势状态。
- (UIGestureRecognizerState)state { return self.reportedState; }
/// 以图表坐标移动手指，覆盖副图及图外位置。
- (CGPoint)locationInView:(UIView *)view { return self.focalPoint; }
@end

@interface JHObservedFinancialChart : JHFinancialChart <JHFinancialChartDelegate>
@property (nonatomic) CGPoint crosshairTop;
@property (nonatomic) CGPoint crosshairBottom;
@property (nonatomic) NSUInteger reportedIndex;
@property (nonatomic, strong) JHFinancialSample *reportedSample;
@property (nonatomic) NSUInteger priceDraws;
@property (nonatomic) NSUInteger latestPriceDraws;
@property (nonatomic, strong) NSMutableArray<NSString *> *drawnText;
@property (nonatomic, strong) NSMutableArray<NSString *> *axisLabels;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSValue *> *textFrames;
@property (nonatomic, strong) NSMutableArray<NSValue *> *studyPlots;
@property (nonatomic) NSUInteger markerDraws;
@property (nonatomic) CGPoint lastMarkerPoint;
@property (nonatomic, copy) dispatch_block_t didApplyIndicators;
@end

@implementation JHObservedFinancialChart
/// 记录真正送到指标渲染器的面板边界。
- (void)strokeIndicator:(JHFinancialIndicatorSeries *)series color:(UIColor *)color inPlot:(CGRect)plot
               slotWidth:(CGFloat)slotWidth stride:(NSUInteger)stride minimum:(double)minimum maximum:(double)maximum
             logarithmic:(BOOL)logarithmic context:(CGContextRef)context {
    [self.studyPlots addObject:[NSValue valueWithCGRect:plot]];
    [super strokeIndicator:series color:color inPlot:plot slotWidth:slotWidth stride:stride minimum:minimum
                   maximum:maximum logarithmic:logarithmic context:context];
}

/// 在已重算的快照真正进入图表后通知测试。
- (void)applyRebuiltIndicatorValues:(JHFinancialIndicatorValues *)values
                            snapshot:(NSArray<JHFinancialSample *> *)snapshot {
    [super applyRebuiltIndicatorValues:values snapshot:snapshot];
    if (self.didApplyIndicators) self.didApplyIndicators();
}

/// 统计主图重绘，验证移动十字线不使底图失效。
- (void)drawRect:(CGRect)rect {
    self.priceDraws++;
    [super drawRect:rect];
}

/// 统计底图实际绘制最新价标签的次数。
- (void)drawLatestPriceInPlot:(CGRect)plot context:(CGContextRef)context {
    self.latestPriceDraws++;
    [super drawLatestPriceInPlot:plot context:context];
}
/// 记录轴标签、区间涨跌和指标副图的读数。
- (void)drawText:(NSString *)text context:(CGContextRef)context atPoint:(CGRect)rect
       WithColor:(UIColor *)color font:(UIFont *)font {
    [self.drawnText addObject:text];
    if (text) self.textFrames[text] = [NSValue valueWithCGRect:rect];
    [super drawText:text context:context atPoint:rect WithColor:color font:font];
}
/// 检查 marker 的真实投影位置和密集绘制数量。
- (void)drawMarker:(JHFinancialMarker *)marker atPoint:(CGPoint)point pricePlot:(CGRect)plot
        showsTitle:(BOOL)showsTitle context:(CGContextRef)context {
    self.markerDraws++;
    self.lastMarkerPoint = point;
    [super drawMarker:marker atPoint:point pricePlot:plot showsTitle:showsTitle context:context];
}
/// 记录实际绘制的价格轴与副图刻度。
- (void)drawAxisLabel:(NSString *)text x:(CGFloat)x y:(CGFloat)y context:(CGContextRef)context {
    [self.axisLabels addObject:text];
    [super drawAxisLabel:text x:x y:y context:context];
}
/// 记录贯穿价格及副图的垂直十字线。
- (void)drawLineWithContext:(CGContextRef)context andStarPoint:(CGPoint)start andEndPoint:(CGPoint)end
               andIsDottedLine:(BOOL)dotted andColor:(UIColor *)color {
    if (dotted && start.x == end.x) {
        self.crosshairTop = start;
        self.crosshairBottom = end;
    }
    [super drawLineWithContext:context andStarPoint:start andEndPoint:end andIsDottedLine:dotted andColor:color];
}
/// 记录回调是否对应数据源中的原始对象。
- (void)financialChart:(JHFinancialChart *)chart didSelectSample:(JHFinancialSample *)sample index:(NSUInteger)index {
    self.reportedIndex = index;
    self.reportedSample = sample;
}
@end

@interface JHFinancialHistoryProbe : NSObject <JHFinancialChartDelegate>
@property (nonatomic) NSUInteger requests;
@property (nonatomic, strong) NSDate *beforeDate;
@property (nonatomic, copy) JHFinancialHistoryCompletion completion;
@end

@implementation JHFinancialHistoryProbe
/// 暂存分页回调，测试拖动中返回、失败重试和晚到的旧周期数据。
- (void)financialChart:(JHFinancialChart *)chart loadHistoryBeforeDate:(NSDate *)date
             completion:(JHFinancialHistoryCompletion)completion {
    self.requests++;
    self.beforeDate = date;
    self.completion = completion;
}
@end

/// 读取一条滚动均线的缓存，核对实际绘制使用的索引和数值。
static double FinancialAverageValue(JHFinancialChart *chart, NSString *key, NSUInteger index) {
    NSArray *series = [chart valueForKey:key];
    NSData *data = [series.firstObject valueForKey:@"values"];
    if (index >= data.length / sizeof(double)) return NAN;
    return ((const double *)data.bytes)[index];
}

/// 测试用同一份渲染缓存核对指标计算结果。
static JHFinancialIndicatorValues *FinancialIndicators(JHFinancialChart *chart) {
    return [chart valueForKey:@"indicatorValues"];
}

/// 裁剪到指定蜡烛的中心像素列，读取指标路径是否穿过该位置。
static BOOL FinancialIndicatorCrossesIndex(JHFinancialChart *chart, JHFinancialIndicatorSeries *series,
                                            NSUInteger index, NSUInteger stride) {
    uint8_t pixels[120] = {0};
    CGContextRef context = CGBitmapContextCreate(pixels, 1, sizeof(pixels), 8, 1, NULL, kCGImageAlphaOnly);
    if (!context) return NO;
    CGContextTranslateCTM(context, -(CGFloat)(3 * index + 1), 0);
    CGRect plot = CGRectMake(0, 0, chart.visibleRange.length * 3, sizeof(pixels));
    [chart strokeIndicator:series color:UIColor.blackColor inPlot:plot slotWidth:3 stride:stride
                   minimum:90 maximum:120 logarithmic:NO context:context];
    CGContextFlush(context);
    CGContextRelease(context);
    for (NSUInteger i = 0; i < sizeof(pixels); i++) {
        if (pixels[i]) return YES;
    }
    return NO;
}

/// 读取真实指标序列，不用测试版公式代替。
static double FinancialIndicatorValue(JHFinancialChart *chart, JHFinancialLine line, NSUInteger index) {
    return [FinancialIndicators(chart) valueForLine:line atIndex:index];
}

static const JHFinancialIndicators AllFinancialIndicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI |
    JHFinancialIndicatorEMA | JHFinancialIndicatorBollingerBands | JHFinancialIndicatorKDJ | JHFinancialIndicatorVWAP |
    JHFinancialIndicatorATR | JHFinancialIndicatorOBV | JHFinancialIndicatorDMI | JHFinancialIndicatorSupertrend;

/// 触发 UIKit 正常的底图和透明读数层路径。
static void DrawFinancialLayers(JHFinancialChart *chart) {
    [chart layoutIfNeeded];
    [chart.layer displayIfNeeded];
    for (UIView *view in chart.subviews) [view.layer displayIfNeeded];
}

/// 以足够大的右拖距离触发历史边界分支。
static void StartFinancialHistoryPan(JHFinancialChart *chart, JHFinancialTestPan *pan) {
    pan.reportedState = UIGestureRecognizerStateBegan;
    [chart handlePan:pan];
    pan.reportedState = UIGestureRecognizerStateChanged;
    pan.translation = CGPointMake(chart.bounds.size.width * 2, 0);
    [chart handlePan:pan];
}

typedef struct { NSUInteger lines, curves; } LinePathElements;

/// 区分描边中的直线和三次曲线段。
static void CountLinePathElement(void *context, const CGPathElement *element) {
    LinePathElements *counts = context;
    if (element->type == kCGPathElementAddLineToPoint) counts->lines++;
    if (element->type == kCGPathElementAddCurveToPoint) counts->curves++;
}

/// 查找当前滚动视图已经挂载的分组柱。
static JHColumnItem *MountedBarInGroup(UIScrollView *scroll, NSUInteger group) {
    for (UIView *tile in scroll.subviews) {
        for (JHColumnItem *bar in SubviewsOfClass(tile, JHColumnItem.class)) {
            if (bar.indexPath.section == group) return bar;
        }
    }
    return nil;
}

@interface JHObservedLine : JHLineChart
@property (nonatomic, strong) NSMutableArray<NSString *> *texts;
@property (nonatomic, strong) NSMutableArray<NSValue *> *axisLabelFrames;
@property (nonatomic) BOOL drewRightTick;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *gridDashStyles;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *horizontalTicks;
@property (nonatomic, strong) NSNumber *referenceY;
@property (nonatomic, copy) void (^displayRequested)(JHObservedLine *line);
@end
@implementation JHObservedLine
/// 记录刻度的实际文字框，核对端点标签在小尺寸下仍完整留在图表内。
- (void)drawBoundedAxisLabel:(NSString *)text frame:(CGRect)frame color:(UIColor *)color
                        font:(UIFont *)font context:(CGContextRef)context {
    [self.axisLabelFrames addObject:[NSValue valueWithCGRect:frame]];
    [super drawBoundedAxisLabel:text frame:frame color:color font:font context:context];
}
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
    if (!dotted && start.y == self.chartOrigin.y && start.x == end.x && end.y == start.y - 3) {
        [self.horizontalTicks addObject:@(start.x)];
    }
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
@property (nonatomic, strong) NSMutableArray<NSString *> *xLabels;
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

/// 记录 X、Y 两轴各自绘制的文字。
- (void)drawText:(NSString *)text andContext:(CGContextRef)context atPoint:(CGPoint)point
       WithColor:(UIColor *)color andFontSize:(CGFloat)fontSize {
    if (point.x < self.chartOrigin.x && point.y < self.chartOrigin.y) [self.yLabels addObject:text];
    if (point.y >= self.chartOrigin.y) [self.xLabels addObject:text];
    [super drawText:text andContext:context atPoint:point WithColor:color andFontSize:fontSize];
}
@end

@interface JHObservedWave : JHWaveChart
@property (nonatomic, strong) NSMutableArray<NSString *> *labels;
@property (nonatomic, strong) NSMutableArray<NSValue *> *labelFrames;
@end

@implementation JHObservedWave
/// 记录波形刻度标签及其占用宽度。
- (void)drawText:(NSString *)text andContext:(CGContextRef)context atPoint:(CGPoint)point
       WithColor:(UIColor *)color andFontSize:(CGFloat)fontSize {
    [self.labels addObject:text];
    CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:fontSize aimString:text];
    [self.labelFrames addObject:[NSValue valueWithCGRect:(CGRect){point, size}]];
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
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSValue *> *textFrames;
@end
@implementation JHObservedTable
/// 记录普通正文及子行的最终绘制颜色。
- (void)drawText:(NSString *)text context:(CGContextRef)context atPoint:(CGRect)rect WithColor:(UIColor *)color font:(UIFont *)font {
    self.colors[text] = color;
    self.textFrames[text] = [NSValue valueWithCGRect:rect];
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

@interface JHColumnChart (OverlayTesting)
- (void)selectOverlayPoint:(UITapGestureRecognizer *)tap;
@end

@interface JHNetworkChart (SelectionTesting)
- (void)tapNetwork:(UITapGestureRecognizer *)gesture;
@end

@interface JHChartTestTap : UITapGestureRecognizer
@property (nonatomic) CGPoint point;
@end

@implementation JHChartTestTap
/// 将测试中的点击送入图表自身的命中和回调路径。
- (CGPoint)locationInView:(UIView *)view { return self.point; }
@end

/// 记录柱图实际发送给业务方的组号和原始值。
@interface JHOverlayRecorder : NSObject <JHColumnChartDelegate>
@property (nonatomic) double value;
@property (nonatomic) NSUInteger group;
@end

@implementation JHOverlayRecorder
/// 捕获命中后代理收到的值与组索引。
- (void)columnChart:(JHColumnChart *)chart didSelectLineValue:(double)value atGroup:(NSUInteger)group {
    self.value = value;
    self.group = group;
}
@end

@interface JHChartDemoTests : XCTestCase <JHTableChartDelegate, JHColumnChartDelegate>
@property (nonatomic, strong) JHIndexPath *selectedIndex;
@property (nonatomic, strong) NSIndexPath *legacyIndex;
@property (nonatomic, copy) NSArray *selectedTableLocation;
@property (nonatomic, strong) id selectedTableValue;
@property (nonatomic, strong) NSMutableIndexSet *requestedTableRows;
@end

@implementation JHChartDemoTests

/// 等到最后一个排队的指标任务把结果发布回主线程。
- (void)waitForFinancialRebuild:(JHFinancialChart *)chart {
    [self expectationForPredicate:[NSPredicate predicateWithBlock:^BOOL(id value, NSDictionary *bindings) {
        return ![[value valueForKey:@"indicatorRebuildRunning"] boolValue];
    }] evaluatedWithObject:chart handler:nil];
    [self waitForExpectationsWithTimeout:3 handler:nil];
}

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

/// 堆叠色带从前一系列的累计值开始，点说明仍保留原始数据。
- (void)testStackedAreaStartsAtThePreviousSeriesAndKeepsOriginalValues {
    JHObservedLine *chart = [self lineChart];
    chart.contentFill = YES;
    chart.areaStacking = JHLineChartAreaStackingAbsolute;
    chart.yLineDataArr = @[@0, @5, @10];
    chart.valueArr = @[@[@2, @2, @2], @[@3, @3, @3]];
    [chart showAnimation];
    CAShapeLayer *lower = (CAShapeLayer *)chart.layer.sublayers[0];
    CAShapeLayer *upper = (CAShapeLayer *)chart.layer.sublayers[2];
    CGRect first = CGPathGetBoundingBox(lower.path), second = CGPathGetBoundingBox(upper.path);
    XCTAssertEqualWithAccuracy(CGRectGetMaxY(second), CGRectGetMinY(first), 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetHeight(second) / CGRectGetHeight(first), 1.5, 0.001);
    XCTAssertFalse(CGPathContainsPoint(upper.path, NULL, CGPointMake(CGRectGetMidX(first), CGRectGetMidY(first)), NO));
    DrawChart(chart);
    XCTAssertTrue([chart.texts containsObject:@"(B,3)"]);

    chart.areaStacking = JHLineChartAreaStackingNone;
    [chart showAnimation];
    upper = (CAShapeLayer *)chart.layer.sublayers[2];
    XCTAssertNil(lower.superlayer);
    XCTAssertEqualWithAccuracy(CGPathGetBoundingBox(upper.path).size.height, first.size.height * 1.5, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMaxY(CGPathGetBoundingBox(upper.path)), chart.chartOrigin.y, 0.001);
}

/// 正负分别归一化，大数和全零列不会令百分比坐标失效。
- (void)testPercentStackedAreaUsesASeparateTotalForEachSide {
    JHObservedLine *chart = [self lineChart];
    chart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndFouthQuardrant;
    chart.contentFill = YES;
    chart.hasPoint = NO;
    chart.showPointDescription = NO;
    chart.areaStacking = JHLineChartAreaStackingPercent;
    chart.yGridLineCount = 3;
    chart.valueArr = @[@[@(DBL_MAX), @2, @0], @[@(DBL_MAX), @2, @0], @[@-1, @-1, @0], @[@-3, @-3, @0]];
    [chart showAnimation];
    NSArray<CAShapeLayer *> *layers = (id)chart.layer.sublayers;
    XCTAssertEqual(layers.count, 8u);
    CGFloat top = CGRectGetMinY(CGPathGetBoundingBox(layers[2].path));
    CGFloat bottom = CGRectGetMaxY(CGPathGetBoundingBox(layers[6].path));
    CGFloat half = CGRectGetMinY(CGPathGetBoundingBox(layers[0].path));
    CGFloat quarter = CGRectGetMaxY(CGPathGetBoundingBox(layers[4].path));
    XCTAssertEqualWithAccuracy(chart.chartOrigin.y - top, bottom - chart.chartOrigin.y, 0.001);
    XCTAssertEqualWithAccuracy((chart.chartOrigin.y - half) / (chart.chartOrigin.y - top), 0.5, 0.001);
    XCTAssertEqualWithAccuracy((quarter - chart.chartOrigin.y) / (bottom - chart.chartOrigin.y), 0.25, 0.001);
    XCTAssertEqualWithAccuracy(CGPathGetCurrentPoint(layers[3].path).y, chart.chartOrigin.y, 0.001);
    DrawChart(chart);
    XCTAssertTrue([chart.texts containsObject:@"100%"]);
    XCTAssertTrue([chart.texts containsObject:@"-100%"]);
}

/// 缺测破开色带，正负过渡只收拢到各自基底，调尺寸后刷新坐标。
- (void)testStackedAreaKeepsGapsAndSplitsAtSignChanges {
    JHObservedLine *chart = [self lineChart];
    chart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndFouthQuardrant;
    chart.xLineDataArr = @[@"A", @"B", @"C", @"D", @"E"];
    chart.yLineDataArr = @[@[@0, @5, @10], @[@0, @-5, @-10]];
    chart.contentFill = YES;
    chart.areaStacking = JHLineChartAreaStackingAbsolute;
    chart.pathCurve = YES;
    chart.valueArr = @[@[@2, @2, @2, @2, @2], @[@3, @-3, NSNull.null, @-2, @-2]];
    [chart showAnimation];
    CAShapeLayer *base = (CAShapeLayer *)chart.layer.sublayers[0];
    CAShapeLayer *fill = (CAShapeLayer *)chart.layer.sublayers[2];
    CGRect layout = CGPathGetBoundingBox(base.path);
    CGFloat x = CGRectGetMinX(layout), step = CGRectGetWidth(layout) / 4;
    CGFloat unit = CGRectGetHeight(layout) / 2;
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, CGPointMake(x + step / 4, CGRectGetMinY(layout) - unit / 2), NO));
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, CGPointMake(x + step / 2, chart.chartOrigin.y - unit), NO));
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, CGPointMake(x + step * 2, chart.chartOrigin.y + unit), NO));
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, CGPointMake(x + step * 3.5, chart.chartOrigin.y + unit), NO));
    chart.bounds = CGRectMake(0, 0, 500, 300);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    CAShapeLayer *resized = (CAShapeLayer *)chart.layer.sublayers[2];
    XCTAssertNil(fill.superlayer);
    XCTAssertTrue(CGPathGetBoundingBox(resized.path).size.width > layout.size.width);
    [chart clear];
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
}

/// 绝对堆叠按合计自动定标，覆盖换数据后累计范围增大的情况。
- (void)testStackedAreaScaleTracksTheCumulativeTotalAfterRefresh {
    JHObservedLine *chart = [self lineChart];
    chart.contentFill = YES;
    chart.areaStacking = JHLineChartAreaStackingAbsolute;
    chart.valueArr = @[@[@12, @18, @13], @[@10, @21, @15]];
    [chart showAnimation];
    XCTAssertTrue([chart.yLineDataArr.lastObject doubleValue] >= 39);
    CAShapeLayer *first = (CAShapeLayer *)chart.layer.sublayers[2];
    chart.valueArr = @[@[@23, @94, @113], @[@10, @1, @95]];
    [chart showAnimation];
    XCTAssertNil(first.superlayer);
    XCTAssertTrue([chart.yLineDataArr.lastObject doubleValue] >= 208);
    CAShapeLayer *top = (CAShapeLayer *)chart.layer.sublayers[2];
    XCTAssertTrue(CGRectContainsRect(chart.bounds, CGPathGetBoundingBox(top.path)));
}

/// 自动刻度的舍入不能令有限的堆叠总量生成无穷刻度。
- (void)testStackedAreaKeepsFiniteTicksAtLargeMagnitudes {
    JHObservedLine *chart = [self lineChart];
    chart.contentFill = YES;
    chart.hasPoint = NO;
    chart.areaStacking = JHLineChartAreaStackingAbsolute;
    chart.valueArr = @[@[@(DBL_MAX / 2), @(DBL_MAX / 2), @(DBL_MAX / 2)],
                       @[@(DBL_MAX / 2), @(DBL_MAX / 2), @(DBL_MAX / 2)]];
    [chart showAnimation];
    double previous = 0;
    for (id tick in chart.yLineDataArr) {
        double value = [tick doubleValue];
        XCTAssertTrue(isfinite(value));
        XCTAssertTrue(value > previous);
        previous = value;
    }
    XCTAssertTrue(previous >= DBL_MAX * 0.999);
    CAShapeLayer *top = (CAShapeLayer *)chart.layer.sublayers[2];
    XCTAssertTrue(CGPathGetBoundingBox(top.path).size.height > 10);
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

/// 普通竖柱在 Auto Layout 确定尺寸后出现，后续改变高度也更新柱体。
- (void)testSmallVerticalColumnsRebuildAfterInitialLayout {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectZero];
    chart.animationDuration = 0;
    chart.valueArr = @[@[@2], @[@5]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    chart.frame = CGRectMake(0, 0, 280, 180);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    XCTAssertTrue(CGSizeEqualToSize(scroll.frame.size, chart.bounds.size));
    JHColumnItem *column = SubviewsOfClass(scroll, JHColumnItem.class).lastObject;
    XCTAssertTrue(column.frame.size.height > 0);
    CGFloat original = column.frame.size.height;
    chart.bounds = CGRectMake(0, 0, 320, 280);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    XCTAssertTrue(CGSizeEqualToSize(scroll.frame.size, chart.bounds.size));
    column = SubviewsOfClass(scroll, JHColumnItem.class).lastObject;
    XCTAssertTrue(column.frame.size.height > original);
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
        NSArray<NSNumber *> *ends = [chart valueForKey:@"endAngles"];
        XCTAssertEqual(ends.count, 2u);
        double first = [values[0] doubleValue] / ([values[0] doubleValue] + [values[1] doubleValue]);
        XCTAssertEqualWithAccuracy(ends[0].doubleValue, 2*M_PI*first, 0.00001);
        XCTAssertEqualWithAccuracy(ends[1].doubleValue, 2*M_PI, 0.00001);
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
    XCTAssertEqual([[chart valueForKey:@"endAngles"] count], 1u);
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

/// 密集圆环验证自定义圆心、扇段颜色、中心留空和动画切回。
- (void)testDenseStaticRingKeepsSegmentColorsAndHole {
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:CGRectMake(0, 0, 320, 300)];
    ring.animationDuration = 0;
    ring.labelPosition = JHRingChartLabelPositionHidden;
    ring.chartOrigin = CGPointMake(147, 160);
    ring.ringWidth = 24;
    NSMutableArray *values = [NSMutableArray arrayWithObject:@0];
    NSMutableArray *colors = [NSMutableArray arrayWithObject:UIColor.greenColor];
    for (NSUInteger i = 1; i < 80; i++) {
        [values addObject:@1];
        [colors addObject:i == 1 ? UIColor.blueColor : UIColor.redColor];
    }
    ring.valueDataArr = values;
    ring.fillColorArray = colors;
    [ring showAnimation];
    CALayer *segments = [ring valueForKey:@"segmentsLayer"];
    XCTAssertEqual(segments.sublayers.count, 1u);
    [segments.sublayers.firstObject displayIfNeeded];
    CGFloat radius = [[ring valueForKey:@"radius"] doubleValue];
    CGFloat first = -M_PI_2 + (360 - ring.segmentSpacingDegrees) * M_PI / (360 * 79);
    CGPoint swatch = CGPointMake(ring.chartOrigin.x + cos(first) * radius, ring.chartOrigin.y + sin(first) * radius);
    XCTAssertTrue(LayerDrawsBlueAtPoint(ring.layer, swatch));
    ChartPixel hole = PixelInChartLayer(ring.layer, ring.chartOrigin);
    XCTAssertEqual(hole.red, hole.green);
    XCTAssertEqual(hole.green, hole.blue);

    ring.animationDuration = 1;
    [ring showAnimation];
    segments = [ring valueForKey:@"segmentsLayer"];
    XCTAssertEqual(segments.sublayers.count, 79u);
    XCTAssertNotNil([segments.sublayers.firstObject animationForKey:@"strokeEnd"]);
    [ring clear];
    XCTAssertNil(segments.superlayer);
}

/// 无尺寸变更时，布局和显式刷新均能显示新倍率下的圆环位图。
- (void)testDenseRingTracksDisplayScale {
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:CGRectMake(0, 0, 320, 320)];
    ring.animationDuration = 0;
    ring.contentScaleFactor = 1;
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:70];
    for (NSUInteger i = 0; i < 70; i++) [values addObject:@1];
    ring.valueDataArr = values;
    [ring showAnimation];
    for (NSNumber *scale in @[@1, @3, @2]) {
        ring.contentScaleFactor = scale.doubleValue;
        if (scale.doubleValue == 3) {
            [ring setNeedsLayout];
            [ring layoutIfNeeded];
        } else {
            [ring showAnimation];
        }
        CALayer *segments = [ring valueForKey:@"segmentsLayer"];
        CALayer *canvas = segments.sublayers.firstObject;
        [canvas displayIfNeeded];
        XCTAssertEqual(canvas.contentsScale, scale.doubleValue);
        XCTAssertNotNil(canvas.contents);
    }
}

/// #44 仅数值改变时复用一份网格，替换数据图层。
- (void)testRadarRefreshReusesGridAndReplacesValues {
    JHRadarChart *radar = [[JHRadarChart alloc] initWithFrame:CGRectMake(0,0,320,320)];
    radar.valueDescArray = @[@"A",@"B",@"C"];
    radar.valueDataArray = @[@[@1,@2,@3]];
    [radar showAnimation];
    NSUInteger layers = radar.layer.sublayers.count;
    NSArray *oldLabels = [radar.subviews copy];
    CALayer *oldGrid = radar.layer.sublayers.firstObject;
    CALayer *oldSeries = radar.layer.sublayers.lastObject;
    radar.valueDataArray = @[@[@4,@5,@6]];
    [radar showAnimation];
    XCTAssertEqual(radar.layer.sublayers.count, layers);
    XCTAssertEqualObjects(radar.subviews, oldLabels);
    XCTAssertEqual(radar.layer.sublayers.firstObject, oldGrid);
    XCTAssertNil(oldSeries.superlayer);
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
    UIView *view = [UIView new];
    if (self.requestedTableRows) {
        [self.requestedTableRows addIndex:row];
        if (subRow == 1) view.backgroundColor = UIColor.blueColor;
    }
    return view;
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

/// 不等距的正负字符串刻度分别插值，超出范围时延续最后一个区间。
- (void)testSignedLineInterpolatesAndExtrapolatesCustomTicks {
    JHObservedLine *line = [self lineChart];
    line.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndFouthQuardrant;
    line.xLineDataArr = @[@"A", @"B", @"C", @"D", @"E"];
    line.yLineDataArr = @[@[@"10", @"30"], @[@"0", @"-20", @"-60"]];
    line.valueArr = @[@[@"10", @"20", @"-20", @"-40", @"-80"]];
    [line showAnimation];

    NSArray<CALayer *> *layers = line.layer.sublayers;
    XCTAssertEqual(layers.count, 6u);
    CGFloat originY = line.chartOrigin.y;
    CGFloat step = originY - layers[1].position.y;
    XCTAssertTrue(step > 0);
    XCTAssertEqualWithAccuracy(layers[2].position.y, originY - 1.5 * step, 0.001);
    XCTAssertEqualWithAccuracy(layers[3].position.y, originY + step, 0.001);
    XCTAssertEqualWithAccuracy(layers[4].position.y, originY + 1.5 * step, 0.001);
    XCTAssertEqualWithAccuracy(layers[5].position.y, originY + 2.5 * step, 0.001);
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

/// 大量不透明标记共享图层，每个数据点仍落在标记路径内。
- (void)testDenseLineMarkersKeepAllCoordinates {
    JHObservedLine *line = [self lineChart];
    NSMutableArray *ticks = [NSMutableArray array], *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 150; i++) {
        [ticks addObject:@(i)];
        [values addObject:@3];
    }
    line.xLineDataArr = ticks;
    line.valueArr = @[values];
    [line showAnimation];
    XCTAssertEqual(line.layer.sublayers.count, 2u);
    CAShapeLayer *stroke = (CAShapeLayer *)line.layer.sublayers.firstObject;
    CAShapeLayer *markers = (CAShapeLayer *)line.layer.sublayers.lastObject;
    CGPoint last = CGPathGetCurrentPoint(stroke.path);
    CGFloat startX = line.chartOrigin.x;
    for (NSUInteger i = 0; i < ticks.count; i++) {
        CGPoint p = CGPointMake(startX + (last.x - startX) * i / (ticks.count - 1), last.y);
        XCTAssertTrue(CGPathContainsPoint(markers.path, NULL, p, NO));
    }
}

/// 密集半透明标记使用相同的绘制顺序，切换颜色与缩放时同步更新画布。
- (void)testDenseTranslucentLineMarkersCompositeInSeriesOrder {
    JHObservedLine *line = [self lineChart];
    line.contentScaleFactor = 2;
    line.showPointDescription = NO;
    line.showValueLeadingLine = NO;
    line.valueLineColorArr = @[UIColor.clearColor, UIColor.clearColor];
    line.pointColorArr = @[[UIColor.blueColor colorWithAlphaComponent:0.5],
                           [UIColor.redColor colorWithAlphaComponent:0.5]];
    NSMutableArray *ticks = [NSMutableArray array], *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 1400; i++) {
        [ticks addObject:@(i)];
        id value = NSNull.null;
        if ((i >= 30 && i < 610) || (i >= 790 && i < 1370)) value = @2;
        if (i == 0 || i == 1399) value = @10;
        [values addObject:value];
    }
    line.xLineDataArr = ticks;
    line.valueArr = @[values, values];
    [line showAnimation];

    XCTAssertEqual(line.layer.sublayers.count, 3u);
    CAShapeLayer *stroke = (CAShapeLayer *)line.layer.sublayers.firstObject;
    CALayer *canvas = line.layer.sublayers.lastObject;
    XCTAssertTrue(canvas.bounds.size.height < line.bounds.size.height);
    XCTAssertNotNil([canvas valueForKey:@"markerCache"]);
    [canvas displayIfNeeded];
    XCTAssertNotNil(canvas.contents);
    CGPoint last = CGPathGetCurrentPoint(stroke.path);
    ChartPixel end = PixelInChartLayer(line.layer, last);
    XCTAssertTrue(end.red > end.blue + 20 && end.blue > end.green + 20);
    XCTAssertTrue(end.green > 35 && end.green < 100);
    ChartPixel start = PixelInChartLayer(line.layer, CGPointMake(line.chartOrigin.x, last.y));
    XCTAssertTrue(start.red > start.blue + 20 && start.blue > start.green + 20);
    ChartPixel missing = PixelInChartLayer(line.layer, CGPointMake(CGRectGetMidX(line.bounds), last.y));
    XCTAssertTrue(missing.red > 240 && missing.green > 240 && missing.blue > 240);

    line.pointColorArr = @[[UIColor.greenColor colorWithAlphaComponent:0.5],
                           [UIColor.blueColor colorWithAlphaComponent:0.5]];
    line.contentScaleFactor = 3;
    [line showAnimation];
    CALayer *updated = line.layer.sublayers.lastObject;
    XCTAssertEqualWithAccuracy(updated.contentsScale, 3, 0.001);
    XCTAssertNotNil([updated valueForKey:@"markerCache"]);
    [updated displayIfNeeded];
    ChartPixel recolored = PixelInChartLayer(line.layer, last);
    XCTAssertTrue(recolored.blue > recolored.green + 20 && recolored.green > recolored.red + 20);
    XCTAssertNil(canvas.superlayer);

    if (@available(iOS 10, *)) {
        line.pointColorArr = @[[UIColor colorWithDisplayP3Red:0.7 green:0.12 blue:0.6 alpha:1]];
        [line showAnimation];
        XCTAssertNil([line.layer.sublayers.lastObject valueForKey:@"markerCache"]);
        [line.layer.sublayers.lastObject displayIfNeeded];
        XCTAssertNotNil(line.layer.sublayers.lastObject.contents);
    }

    line.hasPoint = NO;
    [line showAnimation];
    XCTAssertEqual(line.layer.sublayers.count, 2u);
    XCTAssertNil(updated.superlayer);
}

/// 平板宽度使用受限大小的标记画布，跨画布叠加和缩回单块时都保持正确。
- (void)testWideDenseLineMarkersCompositeAcrossTilesAndResize {
    JHObservedLine *line = [self lineChart];
    line.frame = CGRectMake(0, 0, 1180, 820);
    line.contentScaleFactor = 2;
    line.showPointDescription = NO;
    line.showValueLeadingLine = NO;
    line.yLineDataArr = @[@0, @100];
    line.valueLineColorArr = @[UIColor.clearColor, UIColor.clearColor, UIColor.clearColor];
    line.pointColorArr = @[[UIColor.blueColor colorWithAlphaComponent:0.5],
                           [UIColor.redColor colorWithAlphaComponent:0.5], UIColor.clearColor];
    NSMutableArray *ticks = [NSMutableArray array], *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 1200; i++) {
        [ticks addObject:@(i)];
        [values addObject:@50];
    }
    line.xLineDataArr = ticks;
    line.valueArr = @[values, values, @[@0, @100]];
    [line showAnimation];

    NSArray<CALayer *> *layers = line.layer.sublayers;
    XCTAssertEqual(layers.count, 5u);
    if (layers.count != 5) return;
    CALayer *left = layers[3], *right = layers[4];
    [left displayIfNeeded];
    [right displayIfNeeded];
    for (CALayer *tile in @[left, right]) {
        CGImageRef image = (__bridge CGImageRef)tile.contents;
        XCTAssertNotNil(tile.contents);
        if (image) XCTAssertTrue(CGImageGetWidth(image) * CGImageGetHeight(image) <= 2000000);
    }
    CGFloat boundary = CGRectGetMaxX(left.frame);
    XCTAssertEqualWithAccuracy(boundary, CGRectGetMinX(right.frame), 0.001);
    CAShapeLayer *stroke = (CAShapeLayer *)layers.firstObject;
    CGFloat y = CGPathGetCurrentPoint(stroke.path).y;
    ChartPixel a = PixelInChartLayer(line.layer, CGPointMake(boundary - 0.5, y));
    ChartPixel b = PixelInChartLayer(line.layer, CGPointMake(boundary + 0.5, y));
    XCTAssertTrue(a.red > a.blue + 20 && b.red > b.blue + 20);
    XCTAssertEqualWithAccuracy(a.blue, b.blue, 10);

    line.frame = CGRectMake(0, 0, 390, 320);
    [line layoutIfNeeded];
    XCTAssertEqual(line.layer.sublayers.count, 4u);
    XCTAssertNil(left.superlayer);
    XCTAssertNil(right.superlayer);
}

/// 平板尺寸的陡密曲线使用受控近似，稀疏曲线仍保留三次曲线路径。
- (void)testWideLineApproximatesSteepSegmentsAndPreservesEndpoints {
    JHObservedLine *line = [self lineChart];
    line.frame = CGRectMake(0, 0, 1180, 820);
    line.contentScaleFactor = 2;
    line.pathCurve = YES;
    line.hasPoint = NO;
    line.yLineDataArr = @[@0, @100];
    NSMutableArray *ticks = [NSMutableArray array], *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 1000; i++) {
        [ticks addObject:@(i)];
        [values addObject:i % 2 ? @90 : @10];
    }
    line.xLineDataArr = ticks;
    line.valueArr = @[values];
    [line showAnimation];
    CAShapeLayer *stroke = (CAShapeLayer *)line.layer.sublayers.firstObject;
    LinePathElements dense = {0};
    CGPathApply(stroke.path, &dense, CountLinePathElement);
    XCTAssertEqual(dense.lines, 999u);
    XCTAssertEqual(dense.curves, 0u);
    CGPoint endpoint = CGPathGetCurrentPoint(stroke.path);

    NSRange reduced = NSMakeRange(0, 500);
    line.xLineDataArr = [ticks subarrayWithRange:reduced];
    line.valueArr = @[[values subarrayWithRange:reduced]];
    [line showAnimation];
    stroke = (CAShapeLayer *)line.layer.sublayers.firstObject;
    LinePathElements subdivided = {0};
    CGPathApply(stroke.path, &subdivided, CountLinePathElement);
    XCTAssertEqual(subdivided.lines, 499u * 4);
    XCTAssertEqual(subdivided.curves, 0u);
    CGPoint nextEndpoint = CGPathGetCurrentPoint(stroke.path);
    XCTAssertEqualWithAccuracy(nextEndpoint.x, endpoint.x, 0.001);
    XCTAssertEqualWithAccuracy(nextEndpoint.y, endpoint.y, 0.001);

    line.xLineDataArr = @[@"A", @"B"];
    line.valueArr = @[@[@10, @90]];
    [line showAnimation];
    stroke = (CAShapeLayer *)line.layer.sublayers.firstObject;
    LinePathElements sparse = {0};
    CGPathApply(stroke.path, &sparse, CountLinePathElement);
    XCTAssertEqual(sparse.lines, 0u);
    XCTAssertEqual(sparse.curves, 1u);
}

/// 密集描边保留极值、首尾和缺测分段，原始数据坐标仍可供标记使用。
- (void)testDenseLineSamplesPathWithoutLosingExtremaOrMissingRun {
    JHObservedLine *line = [self lineChart];
    line.contentScaleFactor = 2;
    line.hasPoint = NO;
    line.yLineDataArr = @[@0, @100];
    NSMutableArray *ticks = [NSMutableArray array];
    NSMutableArray *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 4096; i++) {
        [ticks addObject:@(i)];
        [values addObject:i >= 1900 && i < 2100 ? NSNull.null : @50];
    }
    values[233] = @10;
    values[2982] = @90;
    line.xLineDataArr = ticks;
    line.valueArr = @[values];
    [line showAnimation];
    CAShapeLayer *stroke = (CAShapeLayer *)line.layer.sublayers.firstObject;
    NSData *data = [[line valueForKey:@"pointSeries"] firstObject];
    XCTAssertEqual(data.length, values.count * sizeof(CGPoint));
    const CGPoint *coordinates = data.bytes;
    LinePathElements elements = {0};
    CGPathApply(stroke.path, &elements, CountLinePathElement);
    XCTAssertLessThan(elements.lines + elements.curves, values.count / 2);
    CGRect bounds = CGPathGetPathBoundingBox(stroke.path);
    XCTAssertEqualWithAccuracy(CGRectGetMinY(bounds), coordinates[2982].y, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMaxY(bounds), coordinates[233].y, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMinX(bounds), coordinates[0].x, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(bounds), coordinates[values.count - 1].x, 0.001);
    CGPathRef hit = CGPathCreateCopyByStrokingPath(stroke.path, NULL, 1, kCGLineCapButt, kCGLineJoinMiter, 5);
    XCTAssertTrue(CGPathContainsPoint(hit, NULL, coordinates[100], NO));
    XCTAssertFalse(CGPathContainsPoint(hit, NULL, CGPointMake(coordinates[2000].x, coordinates[0].y), NO));
    CGPathRelease(hit);
}

/// 显式播放描边动画时，密集标记仍在动画结束后出现。
- (void)testAnimatedDenseLineAddsMarkersAfterStroke {
    JHObservedLine *line = [self lineChart];
    line.animationDuration = 0.03;
    NSMutableArray *ticks = [NSMutableArray array], *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 600; i++) {
        [ticks addObject:@(i)];
        [values addObject:@(i % 23 + 1)];
    }
    line.xLineDataArr = ticks;
    line.valueArr = @[values];
    XCTestExpectation *markerReady = [self expectationWithDescription:@"描边完成后绘制标记"];
    line.displayRequested = ^(JHObservedLine *animated) {
        if (animated.layer.sublayers.count == 2) [markerReady fulfill];
    };
    [line showAnimation];
    XCTAssertEqual(line.layer.sublayers.count, 1u);
    XCTAssertNotNil([line.layer.sublayers.firstObject animationForKey:@"strokeEnd"]);
    [CATransaction flush];
    [self waitForExpectationsWithTimeout:2 handler:nil];
    CALayer *markers = line.layer.sublayers.lastObject;
    XCTAssertTrue(![markers isKindOfClass:CAShapeLayer.class]);
    [markers displayIfNeeded];
    XCTAssertNotNil(markers.contents);
}

/// 刻线过密时不会重叠成黑条，分辨率变大后可见的标签和刻线重新排布。
- (void)testDenseLineTicksRemainSpacedWhenResizing {
    JHObservedLine *line = [self lineChart];
    NSMutableArray *ticks = [NSMutableArray array];
    for (NSUInteger i = 0; i < 1000; i++) [ticks addObject:@(i)];
    line.horizontalTicks = [NSMutableArray array];
    line.xLineDataArr = ticks;
    [line showAnimation];
    DrawChart(line);
    NSUInteger previousCount = line.horizontalTicks.count;
    XCTAssertTrue(previousCount > 0 && previousCount < 160);
    line.frame = CGRectMake(0, 0, 450, 240);
    [line layoutIfNeeded];
    [line.horizontalTicks removeAllObjects];
    DrawChart(line);
    XCTAssertTrue(line.horizontalTicks.count > previousCount);
}

/// 正负网格保留配置数量，密集轴标签减少且共用一个零点标签。
- (void)testDenseSignedYLabelsKeepZeroAndEndsWithoutCrowding {
    JHObservedLine *line = [self lineChart];
    line.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndFouthQuardrant;
    line.showYLevelLine = YES;
    line.gridDashStyles = [NSMutableArray array];
    NSMutableArray *positive = [NSMutableArray array], *negative = [NSMutableArray array];
    for (NSInteger i = 0; i <= 60; i++) {
        [positive addObject:@(i)];
        [negative addObject:@(-i)];
    }
    line.yLineDataArr = @[positive, negative];
    [line showAnimation];
    DrawChart(line);
    NSUInteger zeros = 0;
    for (NSString *text in line.texts) if ([text isEqualToString:@"0"]) zeros++;
    XCTAssertEqual(zeros, 1u);
    XCTAssertEqual(line.gridDashStyles.count, 120u);
    XCTAssertTrue([line.texts containsObject:@"-60"]);
    XCTAssertTrue([line.texts containsObject:@"60"]);
    XCTAssertTrue(line.texts.count < 25);
}

/// 缺测位置保留刻度，既不跨空连线和填充，也不会创建非法的标记图层。
- (void)testLineWithMissingValuesDrawsSeparateRuns {
    JHObservedLine *line = [self lineChart];
    line.xLineDataArr = @[@"A", @"B", @"C", @"D", @"E", @"F", @"G", @"H", @"I"];
    line.contentFill = YES;
    line.valueArr = @[@[@5, @6, NSNull.null, @7, @7, @(NAN), @8, @8, @(INFINITY)]];
    [line showAnimation];
    NSArray<CALayer *> *layers = line.layer.sublayers;
    XCTAssertEqual(layers.count, 8u);
    CAShapeLayer *fill = (CAShapeLayer *)layers.firstObject;
    CGFloat start = line.chartOrigin.x, y = line.chartOrigin.y - 4;
    CGFloat step = (layers.lastObject.position.x - start) / 7;
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, CGPointMake(start + step * 0.5, y), NO));
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, CGPointMake(start + step * 2, y), NO));
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, CGPointMake(start + step * 3.5, y), NO));
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, CGPointMake(start + step * 5, y), NO));
    DrawChart(line);
    XCTAssertTrue([line.texts containsObject:@"(D,7)"]);
    for (NSString *text in line.texts) {
        XCTAssertFalse([text hasPrefix:@"(C,"] || [text hasPrefix:@"(F,"] || [text hasPrefix:@"(I,"]);
    }
    line.valueArr = @[@[NSNull.null, @(NAN)]];
    [line showAnimation];
    XCTAssertEqual(line.layer.sublayers.count, 0u);
}

/// 布局从零尺寸变宽后，折线无需重新传数据即可重投影。
- (void)testLineReprojectsAfterInitialLayout {
    JHLineChart *line = [[JHLineChart alloc] initWithFrame:CGRectZero];
    line.animationDuration = 0;
    line.xLineDataArr = @[@"A", @"B"];
    line.valueArr = @[@[@3, @6]];
    [line showAnimation];
    line.frame = CGRectMake(0, 0, 300, 200);
    [line layoutIfNeeded];
    XCTAssertTrue(line.layer.sublayers.lastObject.position.x > 200);
    XCTAssertEqualWithAccuracy(line.chartOrigin.y, 190, 0.001);
    [line clear];
    line.frame = CGRectMake(0, 0, 360, 210);
    [line layoutIfNeeded];
    XCTAssertEqual(line.layer.sublayers.count, 0u);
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
    XCTAssertEqual([[pie valueForKey:@"endAngles"] count], 12u);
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
    UIWindow *window = UIApplication.sharedApplication.delegate.window;
    [window addSubview:pie];
    [self addTeardownBlock:^{ [pie removeFromSuperview]; }];
    [pie showAnimation];
    JHPieForeBGView *front = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
    JHShowInfoView *tip = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
    CALayer *sectors = [pie valueForKey:@"sectorsLayer"];
    CAShapeLayer *maskArc = (CAShapeLayer *)sectors.mask.sublayers.firstObject;
    XCTAssertNotNil([maskArc animationForKey:@"strokeEnd"]);
    front.select(5, CGPointMake(30,30));
    XCTAssertTrue(tip.hidden);
    NSPredicate *firstVisible = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        CAShapeLayer *presentation = maskArc.presentationLayer;
        return presentation && presentation.strokeEnd > 1.0 / 3 && presentation.strokeEnd < 1;
    }];
    XCTNSPredicateExpectation *first = [[XCTNSPredicateExpectation alloc] initWithPredicate:firstVisible object:maskArc];
    XCTAssertEqual([XCTWaiter waitForExpectations:@[first] timeout:5], XCTWaiterResultCompleted);
    front.select(5, CGPointMake(30,30));
    XCTAssertTrue(tip.hidden);
    front.select(0.3, CGPointMake(30,30));
    XCTAssertFalse(tip.hidden);
    XCTAssertEqual([[sectors valueForKey:@"selectedIndex"] unsignedIntegerValue], 0u);
    XCTNSPredicateExpectation *finished = [[XCTNSPredicateExpectation alloc]
        initWithPredicate:[NSPredicate predicateWithFormat:@"mask == nil"] object:sectors];
    XCTAssertEqual([XCTWaiter waitForExpectations:@[finished] timeout:5], XCTWaiterResultCompleted);
    front.select(5, CGPointMake(30,30));
    XCTAssertEqual([[sectors valueForKey:@"selectedIndex"] unsignedIntegerValue], 2u);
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

/// 密集乱序刻度按实际坐标排列，两端刻度与散点位置保持一致。
- (void)testDenseScatterAxisKeepsExtremaAndOriginalCoordinates {
    JHObservedScatter *scatter = [[JHObservedScatter alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    scatter.xLabels = [NSMutableArray array];
    scatter.xTicks = [NSMutableArray array];
    NSMutableArray *ticks = [NSMutableArray array];
    for (NSUInteger i = 1000; i > 0; i--) [ticks addObject:@(i / 10.0)];
    [ticks addObject:@0];
    scatter.xLineDataArray = ticks;
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(0, 1)],
                               [NSValue valueWithCGPoint:CGPointMake(100, 3)]];
    [scatter showAnimation];
    DrawChart(scatter);
    XCTAssertEqualObjects(scatter.xLabels.firstObject, @"0");
    XCTAssertEqualObjects(scatter.xLabels.lastObject, @"100");
    XCTAssertTrue(scatter.xLabels.count > 2 && scatter.xLabels.count < 40);
    XCTAssertTrue(scatter.xTicks.count < 150);
    for (NSUInteger i = 1; i < scatter.xTicks.count; i++) {
        XCTAssertTrue(scatter.xTicks[i].doubleValue > scatter.xTicks[i - 1].doubleValue);
    }
    CAShapeLayer *lastDot = (CAShapeLayer *)scatter.layer.sublayers.firstObject.sublayers.lastObject;
    XCTAssertEqualWithAccuracy(CGRectGetMidX(CGPathGetBoundingBox(lastDot.path)), scatter.xTicks.lastObject.doubleValue, 0.001);
}

/// 气泡的面积独立于 Y 坐标。无手动刻度时，负值端点也出现在范围内。
- (void)testBubbleSizesEncodeAreaAndSupportSignedAxes {
    JHObservedScatter *chart = [[JHObservedScatter alloc] initWithFrame:CGRectMake(0, 0, 340, 250)];
    chart.xLabels = [NSMutableArray array];
    chart.xTicks = [NSMutableArray array];
    chart.yLabels = [NSMutableArray array];
    chart.maxRadius = 18;
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(-3, -2)],
                             [NSValue valueWithCGPoint:CGPointMake(1, 4)],
                             [NSValue valueWithCGPoint:CGPointMake(6, 4)]];
    chart.bubbleSizeArray = @[@1, @4, @9];
    [chart showAnimation];
    DrawChart(chart);
    NSArray<CAShapeLayer *> *dots = (id)chart.layer.sublayers.lastObject.sublayers;
    XCTAssertEqual(dots.count, 3u);
    CGRect negative = CGPathGetBoundingBox(dots[0].path);
    CGRect small = CGPathGetBoundingBox(dots[1].path);
    CGRect large = CGPathGetBoundingBox(dots[2].path);
    XCTAssertEqualWithAccuracy(CGRectGetMidY(small), CGRectGetMidY(large), 0.001);
    XCTAssertTrue(CGRectGetMidY(negative) > CGRectGetMidY(small));
    XCTAssertEqualWithAccuracy(pow(small.size.width / large.size.width, 2), 4.0 / 9, 0.001);
    XCTAssertEqualWithAccuracy(large.size.width, 36, 0.001);
    XCTAssertTrue(CGRectContainsRect(chart.bounds, large));
    XCTAssertEqualObjects(chart.xLabels.firstObject, @"-3");
    XCTAssertEqualObjects(chart.xLabels.lastObject, @"6");
    XCTAssertEqualObjects(chart.yLabels.firstObject, @"-2");
    XCTAssertEqualObjects(chart.yLabels.lastObject, @"4");

    [chart.yLabels removeAllObjects];
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(0, -1)],
                             [NSValue valueWithCGPoint:CGPointMake(1, 5)]];
    chart.bubbleSizeArray = @[@1, @4];
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertEqualObjects(chart.yLabels[1], @"0");
}

/// 无效尺寸保留原始数据下标。换尺寸、换数据和退出气泡模式都重新投影。
- (void)testBubbleRefreshDropsInvalidSizesAndRestoresScatter {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 300, 200)];
    chart.xLineDataArray = @[@-1, @5];
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(-1, 0)],
                             [NSValue valueWithCGPoint:CGPointMake(1, 2)],
                             [NSValue valueWithCGPoint:CGPointMake(2, 3)],
                             [NSValue valueWithCGPoint:CGPointMake(3, 4)],
                             [NSValue valueWithCGPoint:CGPointMake(4, 5)],
                             [NSValue valueWithCGPoint:CGPointMake(5, 6)]];
    chart.bubbleSizeArray = @[@1, @0, @-2, @(INFINITY), @9];
    [chart showAnimation];
    CALayer *layer = chart.layer.sublayers.lastObject;
    XCTAssertEqual(layer.sublayers.count, 2u);
    [chart showAnimation];
    XCTAssertTrue(layer == chart.layer.sublayers.lastObject);
    CAShapeLayer *dot = (CAShapeLayer *)layer.sublayers.lastObject;
    CGFloat oldX = CGRectGetMidX(CGPathGetBoundingBox(dot.path));
    chart.bounds = CGRectMake(0, 0, 420, 250);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    dot = (CAShapeLayer *)chart.layer.sublayers.lastObject.sublayers.lastObject;
    XCTAssertTrue(CGRectGetMidX(CGPathGetBoundingBox(dot.path)) > oldX);

    chart.bubbleSizeArray = @[@16, @0, @0, @0, @1];
    [chart showAnimation];
    dot = (CAShapeLayer *)chart.layer.sublayers.lastObject.sublayers.lastObject;
    XCTAssertEqualWithAccuracy(CGPathGetBoundingBox(dot.path).size.width, chart.maxRadius / 2, 0.001);
    chart.bubbleSizeArray = @[];
    [chart showAnimation];
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
    chart.bubbleSizeArray = nil;
    [chart showAnimation];
    XCTAssertEqual(chart.layer.sublayers.lastObject.sublayers.count, 5u);
}

/// 密集气泡与矢量绘制共享相同坐标，负 Y 区域和圆边缘均有实际像素。
- (void)testDenseBubbleUsesSameGeometryAsSparseRendering {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 340, 250)];
    chart.xLineDataArray = @[@-2, @4];
    NSValue *negative = [NSValue valueWithCGPoint:CGPointMake(-1, -2)];
    NSValue *positive = [NSValue valueWithCGPoint:CGPointMake(3, 4)];
    chart.valueDataArray = @[negative, positive];
    chart.bubbleSizeArray = @[@4, @16];
    [chart showAnimation];
    CAShapeLayer *first = (CAShapeLayer *)chart.layer.sublayers.lastObject.sublayers.firstObject;
    CGRect bounds = CGPathGetBoundingBox(first.path);
    CGPoint inside = CGPointMake(CGRectGetMidX(bounds) + bounds.size.width / 4, CGRectGetMidY(bounds));
    CGPoint outside = CGPointMake(CGRectGetMaxX(bounds) + 2, CGRectGetMidY(bounds));

    NSMutableArray *values = [NSMutableArray array], *sizes = [NSMutableArray array];
    for (NSUInteger i = 0; i < 90; i++) {
        [values addObjectsFromArray:@[negative, positive]];
        [sizes addObjectsFromArray:@[@4, @16]];
    }
    chart.valueDataArray = values;
    chart.bubbleSizeArray = sizes;
    [chart showAnimation];
    CALayer *canvas = chart.layer.sublayers.lastObject;
    [canvas displayIfNeeded];
    XCTAssertEqual(canvas.sublayers.count, 0u);
    XCTAssertTrue(LayerDrawsBlueAtPoint(canvas, inside));
    XCTAssertFalse(LayerDrawsBlueAtPoint(canvas, outside));
}

/// 零值纵坐标和单个自动 X 刻度不产生 NaN，布局后最大圆仍完整显示。
- (void)testBubbleWithOneXCoordinateRendersAfterInitialLayout {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:CGRectZero];
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(-1, 0)]];
    chart.bubbleSizeArray = @[@8];
    [chart showAnimation];
    chart.frame = CGRectMake(0, 0, 280, 200);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    CAShapeLayer *circle = (CAShapeLayer *)chart.layer.sublayers.lastObject.sublayers.firstObject;
    XCTAssertNotNil(circle);
    CGRect bounds = CGPathGetBoundingBox(circle.path);
    XCTAssertTrue(CGRectContainsRect(chart.bounds, bounds));
    XCTAssertEqualWithAccuracy(bounds.size.width, 2 * chart.maxRadius, 0.001);
}

/// 分界值归入右侧，最后一个右端点计入。NaN、无穷及范围外样本跳过。
- (void)testHistogramExplicitBinsKeepBoundaryValues {
    JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
    chart.animationDuration = 0;
    chart.binEdges = @[@-2, @0, @2, @4];
    chart.samples = @[@-3, @-2, @-0.5, @0, @2, @2, @4, @5, @(NAN), @(INFINITY)];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.resolvedBinEdges, chart.binEdges);
    XCTAssertEqualObjects(chart.binCounts, (@[@2, @1, @3]));
    CAShapeLayer *bars = (CAShapeLayer *)chart.layer.sublayers.lastObject;
    XCTAssertEqualWithAccuracy(CGPathGetBoundingBox(bars.path).size.width,
                               chart.bounds.size.width - chart.contentInsets.left - chart.contentInsets.right, 0.001);
    chart.binEdges = @[@-2, @2, @2, @4];
    [chart showAnimation];
    XCTAssertEqual(chart.resolvedBinEdges.count, 0u);
    XCTAssertEqual(chart.binCounts.count, 0u);
    XCTAssertNil(bars.superlayer);
}

/// 自动边界覆盖样本范围，常量和相邻的可表示浮点数也能计数。
- (void)testHistogramAutomaticallyBinsConstantAndAdjacentSamples {
    JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
    chart.animationDuration = 0;
    chart.samples = @[@0, @2, @3, @4];
    [chart showAnimation];
    XCTAssertEqual(chart.resolvedBinEdges.count, 4u);
    XCTAssertEqualObjects(chart.binCounts, (@[@1, @1, @2]));
    chart.binCount = 2;
    [chart showAnimation];
    XCTAssertEqualObjects(chart.resolvedBinEdges, (@[@0, @2, @4]));
    XCTAssertEqualObjects(chart.binCounts, (@[@1, @3]));
    chart.samples = @[@(DBL_MAX), @(DBL_MAX)];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.binCounts, (@[@2]));
    XCTAssertTrue(chart.resolvedBinEdges.firstObject.doubleValue < DBL_MAX);
    XCTAssertEqualWithAccuracy(chart.resolvedBinEdges.lastObject.doubleValue, DBL_MAX, 0.001);
    chart.samples = @[@1, @(nextafter(1, 2))];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.binCounts, (@[@2]));
    chart.samples = @[];
    [chart showAnimation];
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
}

/// 自动分箱在双精度边界两侧的计数与使用同一显式边界时一致。
- (void)testHistogramAutomaticEstimatePreservesExactBinEdges {
    JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
    chart.animationDuration = 0;
    chart.binCount = 64;
    NSMutableArray *samples = [NSMutableArray arrayWithArray:@[@-512, @512]];
    for (NSUInteger i = 1; i < 64; i++) {
        double boundary = -512 + 16 * (double)i;
        [samples addObjectsFromArray:@[@(nextafter(boundary, -INFINITY)), @(boundary), @(nextafter(boundary, INFINITY))]];
    }
    chart.samples = samples;
    [chart showAnimation];
    XCTAssertEqual(chart.resolvedBinEdges.count, 65u);
    NSArray *expected = chart.binCounts;
    chart.binEdges = chart.resolvedBinEdges;
    [chart showAnimation];
    XCTAssertEqualObjects(chart.binCounts, expected);
}

/// 宽度不同且计数相同的区间密度反比于宽度，布局后复用同一份计数。
- (void)testHistogramDensityRepresentsAreaAndSurvivesResize {
    JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:CGRectZero];
    chart.animationDuration = 0;
    chart.binEdges = @[@0, @1, @4];
    chart.samples = @[@0.1, @0.8, @1, @4, @5];
    chart.showsProbabilityDensity = YES;
    [chart showAnimation];
    XCTAssertEqualObjects(chart.binCounts, (@[@2, @2]));
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
    chart.frame = CGRectMake(0, 0, 320, 240);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    CAShapeLayer *bars = (CAShapeLayer *)chart.layer.sublayers.lastObject;
    XCTAssertNotNil(bars);
    CGRect bounds = CGPathGetBoundingBox(bars.path);
    CGFloat left = CGRectGetMinX(bounds), bottom = CGRectGetMaxY(bounds);
    CGFloat height = CGRectGetHeight(bounds), width = CGRectGetWidth(bounds);
    XCTAssertTrue(CGPathContainsPoint(bars.path, NULL, CGPointMake(left + width / 8, bottom - height / 2), NO));
    XCTAssertFalse(CGPathContainsPoint(bars.path, NULL, CGPointMake(left + width / 2, bottom - height / 2), NO));
    XCTAssertTrue(CGPathContainsPoint(bars.path, NULL, CGPointMake(left + width / 2, bottom - height / 4), NO));
    chart.frame = CGRectMake(0, 0, 440, 250);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    XCTAssertTrue(bars == chart.layer.sublayers.lastObject);
    XCTAssertTrue(CGPathGetBoundingBox(bars.path).size.width > width);
    XCTAssertEqualObjects(chart.binCounts, (@[@2, @2]));
    [chart clear];
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
    XCTAssertEqual(chart.binCounts.count, 0u);
}

/// 色阶端点按数值映射，超出范围时钳制，短行和空值使用缺测色。
- (void)testHeatmapRendersValuesAndMissingCellsWithSharedScale {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 300, 200)];
    chart.contentInsets = UIEdgeInsetsMake(10, 10, 10, 10);
    chart.showsColorScale = NO;
    chart.minimumColor = UIColor.redColor;
    chart.maximumColor = UIColor.blueColor;
    chart.missingColor = UIColor.greenColor;
    chart.colorDomain = @[@-2, @2];
    chart.values = @[@[@-2, @2, NSNull.null], @[@100]];
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    ChartPixel minimum = PixelInChartLayer(chart.layer, CGPointMake(50, 50));
    ChartPixel missing = PixelInChartLayer(chart.layer, CGPointMake(245, 50));
    ChartPixel ragged = PixelInChartLayer(chart.layer, CGPointMake(145, 140));
    XCTAssertTrue(minimum.red > 210 && minimum.blue < 40);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(145, 50)));
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(50, 140)));
    XCTAssertTrue(missing.green > 210 && missing.red < 40);
    XCTAssertEqual(ragged.green, missing.green);
    XCTAssertEqual(ragged.red, missing.red);
    ChartPixel gutter = PixelInChartLayer(chart.layer, CGPointMake(289, 140));
    XCTAssertTrue(gutter.red > 210 && gutter.green > 210 && gutter.blue > 210);
    NSArray<NSData *> *renderedRows = [chart valueForKey:@"renderedRows"];
    XCTAssertEqual(renderedRows.lastObject.length, sizeof(double));

    chart.frame = CGRectMake(0, 0, 420, 260);
    [chart.layer displayIfNeeded];
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(210, 65)));
    chart.values = @[@[@(NAN), @0, @2]];
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    ChartPixel refreshed = PixelInChartLayer(chart.layer, CGPointMake(65, 65));
    XCTAssertTrue(refreshed.green > 210 && refreshed.red < 40);
    [chart clear];
    [chart.layer displayIfNeeded];
    ChartPixel cleared = PixelInChartLayer(chart.layer, CGPointMake(65, 65));
    XCTAssertTrue(cleared.red > 210 && cleared.green > 210 && cleared.blue > 210);
}

/// 同时反转色阶和数值后，亚像素网格的每个单元格仍应显示相同的颜色。
- (void)testSubpixelHeatmapPreservesColorOrder {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 180, 100)];
    chart.contentInsets = UIEdgeInsetsZero;
    chart.contentScaleFactor = 1;
    chart.showsColorScale = NO;
    ChartPixel pixels[2];
    for (NSUInteger pass = 0; pass < 2; pass++) {
        chart.minimumColor = pass ? UIColor.blueColor : UIColor.redColor;
        chart.maximumColor = pass ? UIColor.redColor : UIColor.blueColor;
        NSMutableArray *row = [NSMutableArray arrayWithCapacity:4096];
        for (NSUInteger i = 0; i < 4096; i++) [row addObject:@((i + pass) % 2)];
        chart.values = @[row];
        [chart showAnimation];
        [chart.layer displayIfNeeded];
        pixels[pass] = PixelInChartLayer(chart.layer, CGPointMake(90, 50));
    }
    XCTAssertGreaterThan(pixels[0].red, pixels[0].green);
    XCTAssertGreaterThan(pixels[0].blue, pixels[0].green);
    XCTAssertEqual(pixels[0].red, pixels[1].red);
    XCTAssertEqual(pixels[0].green, pixels[1].green);
    XCTAssertEqual(pixels[0].blue, pixels[1].blue);
}

/// 批量填色保留透明度、行末缺测颜色和单元格间距。
- (void)testDenseHeatmapKeepsCellColorsAndGutters {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 256, 240)];
    chart.contentInsets = UIEdgeInsetsZero;
    chart.contentScaleFactor = 2;
    chart.showsColorScale = NO;
    chart.minimumColor = [UIColor.redColor colorWithAlphaComponent:0.5];
    chart.maximumColor = UIColor.blueColor;
    chart.missingColor = UIColor.greenColor;
    chart.colorDomain = @[@0, @1];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger row = 0; row < 60; row++) {
        NSMutableArray *cells = [NSMutableArray array];
        for (NSUInteger column = 0; column < (row == 0 ? 63 : 64); column++) {
            [cells addObject:column % 2 == 0 ? @0 : @1];
        }
        [rows addObject:cells];
    }
    chart.values = rows;
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    ChartPixel translucent = PixelInChartLayerAtScale(chart.layer, CGPointMake(1.5, 1.5), 2);
    XCTAssertGreaterThan(translucent.red, 240);
    XCTAssertEqualWithAccuracy(translucent.green, 128, 2);
    XCTAssertTrue(LayerDrawsBlueAtScale(chart.layer, CGPointMake(5.5, 1.5), 2));
    ChartPixel missing = PixelInChartLayerAtScale(chart.layer, CGPointMake(253.5, 1.5), 2);
    XCTAssertTrue(missing.green > 230 && missing.red < 40);
    ChartPixel gutter = PixelInChartLayerAtScale(chart.layer, CGPointMake(3.5, 1.5), 2);
    XCTAssertTrue(gutter.red > 240 && gutter.green > 240 && gutter.blue > 240);
}

/// 日历按本地天数前进。夏令时切换后列仍然连续，同一天使用最新值。
- (void)testCalendarHeatmapUsesLocalDatesAcrossDaylightSavingTime {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 340, 250)];
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.firstWeekday = 2;
    calendar.timeZone = [NSTimeZone timeZoneWithName:@"America/New_York"];
    NSDate *start = ChartDate(calendar, 2024, 3, 8, 8), *end = ChartDate(calendar, 2024, 3, 12, 2);
    NSDate *sunday = ChartDate(calendar, 2024, 3, 10, 0);
    NSDate *monday = ChartDate(calendar, 2024, 3, 11, 0);
    [chart setCalendarValues:@{ChartDate(calendar, 2024, 3, 7, 12): @99,
                               ChartDate(calendar, 2024, 3, 10, 9): @5,
                               ChartDate(calendar, 2024, 3, 10, 19): @9,
                               ChartDate(calendar, 2024, 3, 11, 14): @3}
                    fromDate:start throughDate:end calendar:calendar];
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertEqual(chart.values.count, 7u);
    XCTAssertEqual(chart.values[0].count, 2u);
    XCTAssertEqualObjects(chart.values[6][0], @9);
    XCTAssertEqualObjects(chart.values[0][1], @3);
    XCTAssertEqualObjects(chart.values[3][0], NSNull.null);
    XCTAssertNil([chart dateForRow:3 column:0]);
    XCTAssertEqualObjects([chart dateForRow:4 column:0], [calendar startOfDayForDate:start]);
    XCTAssertEqualObjects([chart dateForRow:6 column:0], sunday);
    XCTAssertEqualObjects([chart dateForRow:0 column:1], monday);
    XCTAssertEqualWithAccuracy([monday timeIntervalSinceDate:sunday], 23 * 3600, 0.001);
    XCTAssertEqualObjects([chart dateForRow:1 column:1], [calendar startOfDayForDate:end]);
    XCTAssertNil([chart dateForRow:2 column:1]);
    chart.values = @[@[@2]];
    [chart showAnimation];
    XCTAssertNil([chart dateForRow:0 column:0]);
    XCTAssertNil(chart.xLabels);
    XCTAssertNil(chart.yLabels);
    XCTAssertEqualObjects([chart valueForKey:@"rowCount"], @1);
    XCTAssertEqualObjects([chart valueForKey:@"columnCount"], @1);

    [chart setCalendarValues:@{} fromDate:start throughDate:end calendar:calendar];
    NSArray *retainedLabels = chart.xLabels;
    chart.xLabels = retainedLabels;
    chart.values = @[@[@3]];
    XCTAssertEqualObjects(chart.xLabels, retainedLabels);
    XCTAssertNil(chart.yLabels);
}

/// 跨国际日期变更线跳过的一天应留空，周六和下一周的周一保持各自的行列。
- (void)testCalendarHeatmapKeepsWeekdaysWhenALocalDayIsSkipped {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.firstWeekday = 2;
    calendar.timeZone = [NSTimeZone timeZoneWithName:@"Pacific/Apia"];
    NSDate *start = ChartDate(calendar, 2011, 12, 26, 0);
    NSDate *saturday = ChartDate(calendar, 2011, 12, 31, 0);
    NSDate *sunday = ChartDate(calendar, 2012, 1, 1, 0);
    NSDate *monday = ChartDate(calendar, 2012, 1, 2, 0);
    [chart setCalendarValues:@{saturday: @6, sunday: @7, monday: @1}
                    fromDate:start throughDate:monday calendar:calendar];
    XCTAssertEqual(chart.values[0].count, 2u);
    XCTAssertEqualObjects(chart.values[4][0], NSNull.null);
    XCTAssertNil([chart dateForRow:4 column:0]);
    XCTAssertEqualObjects([chart dateForRow:5 column:0], saturday);
    XCTAssertEqualObjects([chart dateForRow:6 column:0], sunday);
    XCTAssertEqualObjects([chart dateForRow:0 column:1], monday);
    XCTAssertEqualObjects(chart.values[0][1], @1);
}

/// 相同的样本值使用渐变中点，换数据后自动按当前范围重定色阶。
- (void)testHeatmapUpdatesAutomaticColorRangeForConstantValues {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 240, 150)];
    chart.showsColorScale = NO;
    chart.minimumColor = UIColor.redColor;
    chart.maximumColor = UIColor.blueColor;
    chart.values = @[@[@7, @7]];
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    CGPoint leftCell = CGPointMake(80, 60);
    ChartPixel midpoint = PixelInChartLayer(chart.layer, leftCell);
    XCTAssertTrue(midpoint.red > 100 && midpoint.blue > 100 && midpoint.green < 40);
    chart.values = @[@[@7, @8]];
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    ChartPixel minimum = PixelInChartLayer(chart.layer, leftCell);
    XCTAssertTrue(minimum.red > 210 && minimum.blue < 40);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(180, 60)));
}

/// 闰日、跨月的月份标签以及倒置日期范围都使用同一套日历边界。
- (void)testCalendarHeatmapIncludesLeapDayAndRejectsReversedRange {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    calendar.firstWeekday = 6;
    NSDate *leap = ChartDate(calendar, 2024, 2, 29, 0);
    NSDate *march = ChartDate(calendar, 2024, 3, 1, 0);
    [chart setCalendarValues:@{leap: @1, march: @2} fromDate:leap throughDate:march calendar:calendar];
    XCTAssertEqualObjects(chart.xLabels, (@[@"Feb", @"Mar"]));
    XCTAssertEqualObjects(chart.values[6][0], @1);
    XCTAssertEqualObjects(chart.values[0][1], @2);
    XCTAssertEqualObjects([chart dateForRow:6 column:0], leap);
    XCTAssertEqualObjects([chart dateForRow:0 column:1], march);
    [chart setCalendarValues:@{} fromDate:march throughDate:leap calendar:calendar];
    [chart showAnimation];
    XCTAssertNil(chart.values);
    XCTAssertNil([chart dateForRow:0 column:0]);
    NSDate *invalid = [NSDate dateWithTimeIntervalSinceReferenceDate:INFINITY];
    [chart setCalendarValues:@{invalid:@3, leap:@1} fromDate:leap throughDate:march calendar:calendar];
    XCTAssertEqualObjects(chart.values[6][0], @1);
    [chart setCalendarValues:@{} fromDate:leap throughDate:invalid calendar:calendar];
    XCTAssertNil(chart.values);
}

/// 上下边界之间才有填充，NSNull 两侧分别闭合，区间带不跨缺测位置。
- (void)testIntervalAreaPreservesBandAndMissingCategory {
    JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:CGRectMake(0, 0, 340, 240)];
    chart.style = JHIntervalChartStyleRangeArea;
    chart.animationDuration = 0;
    chart.xLabels = @[@"A", @"B", @"C", @"D", @"E"];
    chart.samples = @[[JHIntervalSample rangeFrom:2 to:5 estimate:4],
                      [JHIntervalSample rangeFrom:2 to:5 estimate:3],
                      NSNull.null,
                      [JHIntervalSample rangeFrom:7 to:10],
                      [JHIntervalSample rangeFrom:7 to:10]];
    [chart showAnimation];
    CAShapeLayer *fill = (CAShapeLayer *)chart.layer.sublayers.firstObject;
    CGPoint a = IntervalPoint(chart, 0, 3, 2, 10), b = IntervalPoint(chart, 1, 3, 2, 10);
    CGPoint d = IntervalPoint(chart, 3, 8, 2, 10), e = IntervalPoint(chart, 4, 8, 2, 10);
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, CGPointMake((a.x + b.x) / 2, a.y), NO));
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, CGPointMake((d.x + e.x) / 2, d.y), NO));
    for (NSUInteger value = 3; value < 10; value++) {
        XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, IntervalPoint(chart, 2, value, 2, 10), NO));
    }
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, CGPointMake((a.x + b.x) / 2, d.y), NO));
    XCTAssertEqual(chart.layer.sublayers.count, 2u);
    DrawChart(chart);
}

/// 密集区间在分块边界连续，缺测区保持留白，换成少量数据后恢复普通图层。
- (void)testDenseIntervalAreaPreservesCoverageAndMissingRun {
    JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:CGRectMake(0, 0, 340, 240)];
    chart.style = JHIntervalChartStyleRangeArea;
    chart.animationDuration = 0;
    chart.contentScaleFactor = 2;
    chart.fillColor = UIColor.blueColor;
    chart.lineColor = UIColor.blueColor;
    JHIntervalSample *band = [JHIntervalSample rangeFrom:0 to:10];
    NSMutableArray *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 480; i++) {
        [values addObject:i >= 190 && i < 290 ? NSNull.null : band];
    }
    chart.samples = values;
    [chart showAnimation];
    XCTAssertEqual(chart.layer.sublayers.count, 2u);
    XCTAssertFalse([chart.layer.sublayers.firstObject isKindOfClass:CAShapeLayer.class]);
    for (CALayer *layer in chart.layer.sublayers) [layer displayIfNeeded];
    CGFloat y = IntervalPoint(chart, 0, 5, 0, 10).y;
    for (CGFloat x = 51; x < 150; x += 0.5) {
        XCTAssertTrue(LayerDrawsBlueAtScale(chart.layer, CGPointMake(x, y), 2), @"接缝位于 %.1f", x);
    }
    CGPoint missing = IntervalPoint(chart, 240, 5, 0, 10);
    XCTAssertFalse(LayerDrawsBlueAtScale(chart.layer, missing, 2));
    XCTAssertTrue(LayerDrawsBlueAtScale(chart.layer, IntervalPoint(chart, 350, 5, 0, 10), 2));

    chart.samples = @[band, band];
    [chart showAnimation];
    XCTAssertEqual(chart.layer.sublayers.count, 2u);
    XCTAssertTrue([chart.layer.sublayers.firstObject isKindOfClass:CAShapeLayer.class]);
}

/// 区间柱可位于零轴上下，不从零补齐。重复提交及旋转复用图层。
- (void)testIntervalColumnsKeepSeparateBoundsAndRefreshGeometry {
    JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:CGRectMake(0, 0, 350, 240)];
    chart.animationDuration = 0;
    chart.samples = @[[JHIntervalSample rangeFrom:-6 to:-2], [JHIntervalSample rangeFrom:4 to:9],
                      [JHIntervalSample rangeFrom:1 to:1]];
    [chart showAnimation];
    CAShapeLayer *fill = (CAShapeLayer *)chart.layer.sublayers.firstObject;
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, IntervalPoint(chart, 0, -4, -6, 9), NO));
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, IntervalPoint(chart, 1, 6, -6, 9), NO));
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, IntervalPoint(chart, 0, 0, -6, 9), NO));
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, IntervalPoint(chart, 1, 0, -6, 9), NO));
    CAShapeLayer *outline = (CAShapeLayer *)chart.layer.sublayers.lastObject;
    CGPoint zeroLength = IntervalPoint(chart, 2, 1, -6, 9);
    CGPathRef hit = CGPathCreateCopyByStrokingPath(outline.path, NULL, 1, kCGLineCapButt, kCGLineJoinMiter, 5);
    XCTAssertTrue(CGPathContainsPoint(hit, NULL, zeroLength, NO));
    CGPathRelease(hit);
    CGFloat width = CGPathGetBoundingBox(fill.path).size.width;
    chart.frame = CGRectMake(0, 0, 480, 270);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    XCTAssertTrue(fill == chart.layer.sublayers.firstObject);
    XCTAssertTrue(CGPathGetBoundingBox(fill.path).size.width > width);

    chart.samples = @[[JHIntervalSample rangeFrom:4 to:9]];
    [chart showAnimation];
    XCTAssertEqual(chart.layer.sublayers.count, 2u);
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, IntervalPoint(chart, 0, 6, 4, 9), NO));
    chart.samples = @[NSNull.null];
    [chart showAnimation];
    XCTAssertNil(fill.superlayer);
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
}

/// 误差棒的上下端独立于点估计，缺少点估计时仍绘制边界。
- (void)testIntervalErrorBarsDrawAsymmetricBoundsAndOptionalEstimate {
    JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:CGRectZero];
    chart.style = JHIntervalChartStyleErrorBar;
    chart.animationDuration = 0;
    chart.samples = @[[JHIntervalSample rangeFrom:-4 to:8 estimate:1], [JHIntervalSample rangeFrom:0 to:3]];
    [chart showAnimation];
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
    chart.frame = CGRectMake(0, 0, 320, 220);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    CAShapeLayer *markers = (CAShapeLayer *)chart.layer.sublayers.firstObject;
    CAShapeLayer *lines = (CAShapeLayer *)chart.layer.sublayers.lastObject;
    XCTAssertTrue(CGPathContainsPoint(markers.path, NULL, IntervalPoint(chart, 0, 1, -4, 8), NO));
    XCTAssertFalse(CGPathContainsPoint(markers.path, NULL, IntervalPoint(chart, 1, 1.5, -4, 8), NO));
    CGPathRef hit = CGPathCreateCopyByStrokingPath(lines.path, NULL, 1, kCGLineCapButt, kCGLineJoinMiter, 5);
    CGPoint top = IntervalPoint(chart, 0, 8, -4, 8);
    CGPoint bottom = IntervalPoint(chart, 0, -4, -4, 8);
    XCTAssertTrue(CGPathContainsPoint(hit, NULL, CGPointMake(top.x + 6, top.y), NO));
    XCTAssertTrue(CGPathContainsPoint(hit, NULL, CGPointMake(bottom.x - 6, bottom.y), NO));
    XCTAssertTrue(CGPathContainsPoint(hit, NULL, IntervalPoint(chart, 1, 1.5, -4, 8), NO));
    CGPathRelease(hit);
}

/// 箱线图按线性插值求四分位数，并将超出 1.5×IQR 的值保留为独立离群点。
- (void)testIntervalBoxComputesQuartilesAndWhiskers {
    JHIntervalSample *box = [JHIntervalSample boxWithValues:@[@30, @6, @1, @7, @2, @3, @4, @5, @(NAN)]];
    XCTAssertNotNil(box);
    XCTAssertEqualWithAccuracy(box.lowerValue, 1, 0.001);
    XCTAssertEqualWithAccuracy(box.lowerQuartile, 2.75, 0.001);
    XCTAssertEqualWithAccuracy(box.estimate, 4.5, 0.001);
    XCTAssertEqualWithAccuracy(box.upperQuartile, 6.25, 0.001);
    XCTAssertEqualWithAccuracy(box.upperValue, 7, 0.001);
    XCTAssertEqualObjects(box.outliers, (@[@30]));

    JHIntervalSample *skewed = [JHIntervalSample boxWithValues:@[@0, @0, @0, @100]];
    XCTAssertEqualWithAccuracy(skewed.upperQuartile, 25, 0.001);
    XCTAssertEqualWithAccuracy(skewed.upperValue, 25, 0.001);
    XCTAssertEqualObjects(skewed.outliers, (@[@100]));
    JHIntervalSample *single = [JHIntervalSample boxWithValues:@[@4]];
    XCTAssertEqualWithAccuracy(single.lowerValue, 4, 0.001);
    XCTAssertEqualWithAccuracy(single.upperValue, 4, 0.001);
    XCTAssertEqual(single.outliers.count, 0u);
    XCTAssertNil(([JHIntervalSample boxWithValues:@[@(INFINITY), @(NAN)]]));
}

/// 箱体与中位线使用统计值，离群值纳入轴范围但独立于箱体绘制。
- (void)testIntervalBoxPlotsOutliersAndRejectsInvalidStatistics {
    XCTAssertNil([JHIntervalSample rangeFrom:2 to:1]);
    XCTAssertNil([JHIntervalSample rangeFrom:1 to:2 estimate:3]);
    XCTAssertNil([JHIntervalSample boxFrom:0 lowerQuartile:2 median:1 upperQuartile:4 to:5 outliers:nil]);
    JHIntervalSample *box = [JHIntervalSample boxFrom:0 lowerQuartile:2 median:3 upperQuartile:4
                                                  to:6 outliers:@[@-2, @3, @12, @(INFINITY)]];
    XCTAssertEqualObjects(box.outliers, (@[@-2, @12]));
    JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
    chart.style = JHIntervalChartStyleBoxPlot;
    chart.animationDuration = 0;
    chart.samples = @[box, [JHIntervalSample rangeFrom:-10 to:20]];
    [chart showAnimation];
    CAShapeLayer *fill = (CAShapeLayer *)chart.layer.sublayers.firstObject;
    CAShapeLayer *lines = (CAShapeLayer *)chart.layer.sublayers.lastObject;
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, IntervalPoint(chart, 0, 3, -2, 12), NO));
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, IntervalPoint(chart, 0, 8, -2, 12), NO));
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, IntervalPoint(chart, 1, 3, -2, 12), NO));
    CGRect markBounds = CGPathGetBoundingBox(lines.path);
    XCTAssertTrue(CGRectGetMinY(markBounds) < IntervalPoint(chart, 0, 12, -2, 12).y);
    XCTAssertTrue(CGRectGetMaxY(markBounds) > IntervalPoint(chart, 0, -2, -2, 12).y);
    [chart clear];
    XCTAssertEqual(chart.layer.sublayers.count, 0u);
}

/// 确认不可形成 OHLC 区间的数据被拒绝，平盘和负价格仍可表达。
- (void)testFinancialSampleValidatesPriceAndVolume {
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:0];
    XCTAssertNil([[JHFinancialSample alloc] initWithDate:date open:5 high:4 low:1 close:3 volume:1]);
    XCTAssertNil([[JHFinancialSample alloc] initWithDate:date open:5 high:6 low:4 close:3 volume:1]);
    XCTAssertNil([[JHFinancialSample alloc] initWithDate:date open:5 high:6 low:1 close:3 volume:-1]);
    XCTAssertNil([[JHFinancialSample alloc] initWithDate:date open:5 high:INFINITY low:1 close:3 volume:1]);
    for (NSNumber *interval in @[@(NAN), @(INFINITY), @(-INFINITY)]) {
        NSDate *invalid = [NSDate dateWithTimeIntervalSinceReferenceDate:interval.doubleValue];
        XCTAssertNil([[JHFinancialSample alloc] initWithDate:invalid open:2 high:2 low:2 close:2 volume:1]);
    }
    JHFinancialSample *flat = [[JHFinancialSample alloc] initWithDate:date open:-5 high:-5 low:-5 close:-5 volume:0];
    XCTAssertNotNil(flat);
    XCTAssertEqualWithAccuracy(flat.close, -5, 0.001);
}

/// 默认窗口在追加后向右推进，设置历史窗口后继续保留原始范围。
- (void)testFinancialWindowFollowsLatestAndPreservesHistoricalSelection {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 340, 250)];
    chart.samples = FinancialSamples(80);
    [chart showAnimation];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(20, 60)));
    chart.samples = FinancialSamples(83);
    [chart showAnimation];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(23, 60)));
    chart.visibleRange = NSMakeRange(2, 12);
    [chart selectSampleAtIndex:5];
    XCTAssertEqual(chart.selectedSampleIndex, 5u);
    chart.samples = FinancialSamples(85);
    [chart showAnimation];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(2, 12)));
    XCTAssertEqual(chart.selectedSampleIndex, 5u);
    chart.samples = [chart.samples subarrayWithRange:NSMakeRange(1, 84)];
    [chart showAnimation];
    XCTAssertEqual(chart.selectedSampleIndex, NSNotFound);
    chart.visibleRange = NSMakeRange(NSUIntegerMax - 10, 50);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(34, 50)));
    chart.visibleRange = NSMakeRange(6, 0);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(0, 84)));
    [chart clear];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(0, 0)));
}

/// 通过实际手势处理器验证横向拖动、双指焦点缩放和右端跟随。
- (void)testFinancialGesturesPanAndZoomAroundTheVisibleFocus {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 340, 250)];
    chart.samples = FinancialSamples(42);
    [chart showAnimation];
    chart.visibleRange = NSMakeRange(12, 10);
    CGFloat width = chart.bounds.size.width - chart.contentInsets.left - chart.contentInsets.right;
    JHFinancialTestPan *pan = [JHFinancialTestPan new];
    pan.reportedState = UIGestureRecognizerStateBegan;
    [chart handlePan:pan];
    pan.reportedState = UIGestureRecognizerStateChanged;
    pan.translation = CGPointMake(width * 0.3, 0);
    [chart handlePan:pan];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(9, 10)));

    JHFinancialTestPinch *pinch = [JHFinancialTestPinch new];
    pinch.focalPoint = CGPointMake(chart.contentInsets.left + width / 2, 110);
    pinch.reportedState = UIGestureRecognizerStateBegan;
    [chart handlePinch:pinch];
    pinch.reportedState = UIGestureRecognizerStateChanged;
    pinch.scale = 2;
    [chart handlePinch:pinch];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(12, 5)));

    pan.reportedState = UIGestureRecognizerStateBegan;
    [chart handlePan:pan];
    pan.reportedState = UIGestureRecognizerStateChanged;
    pan.translation = CGPointMake(-10 * width, 0);
    [chart handlePan:pan];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(37, 5)));
    chart.samples = FinancialSamples(44);
    [chart showAnimation];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(39, 5)));
    chart.gesturesEnabled = NO;
    for (UIGestureRecognizer *recognizer in chart.gestureRecognizers) XCTAssertFalse(recognizer.enabled);
}

/// 蜡烛实体、OHLC 左开右收和成交量使用各自的高度及同一交易周期的横向中心。
- (void)testFinancialDrawsCandlesOHLCAndVolumeWithSharedX {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 320, 260)];
    chart.risingColor = UIColor.blueColor;
    chart.fallingColor = UIColor.redColor;
    NSDate *start = [NSDate dateWithTimeIntervalSince1970:0];
    chart.samples = @[[[JHFinancialSample alloc] initWithDate:start open:3 high:11 low:1 close:8 volume:100],
                      [[JHFinancialSample alloc] initWithDate:[start dateByAddingTimeInterval:86400]
                                                       open:8 high:10 low:2 close:4 volume:25]];
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    UIEdgeInsets insets = chart.contentInsets;
    CGFloat width = chart.bounds.size.width - insets.left - insets.right;
    CGFloat height = chart.bounds.size.height - insets.top - insets.bottom;
    CGFloat x = insets.left + width / 4, secondX = x + width / 2;
    CGFloat priceHeight = height * 0.76 - 10, volumeBottom = chart.bounds.size.height - insets.bottom;
    CGFloat bodyY = insets.top + priceHeight * 0.5;
    CGPoint body = CGPointMake(x + 6, bodyY);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, body));
    CGPoint blueVolume = CGPointMake(x + 6, volumeBottom - height * 0.24 / 2);
    ChartPixel blue = PixelInChartLayer(chart.layer, blueVolume);
    ChartPixel empty = PixelInChartLayer(chart.layer, CGPointMake(secondX + 6, blueVolume.y));
    ChartPixel red = PixelInChartLayer(chart.layer, CGPointMake(secondX + 6, volumeBottom - height * 0.024));
    XCTAssertTrue(blue.blue > blue.red + 100);
    XCTAssertTrue(empty.red > 240 && empty.green > 240 && empty.blue > 240);
    XCTAssertTrue(red.red > red.green + 100);

    chart.style = JHFinancialChartStyleOHLC;
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    XCTAssertFalse(LayerDrawsBlueAtPoint(chart.layer, body));
    CGFloat openY = insets.top + priceHeight * 0.8, closeY = insets.top + priceHeight * 0.3;
    ChartPixel openLeft = PixelInChartLayer(chart.layer, CGPointMake(x - 6, openY));
    ChartPixel openRight = PixelInChartLayer(chart.layer, CGPointMake(x + 6, openY));
    ChartPixel closeRight = PixelInChartLayer(chart.layer, CGPointMake(x + 6, closeY));
    XCTAssertTrue(openLeft.blue > openLeft.red + 40);
    XCTAssertTrue(openRight.red > 240 && openRight.green > 240);
    XCTAssertTrue(closeRight.blue > closeRight.red + 40);
}

/// 点击成交量区域返回对应的原始样本，十字光标位置随图表宽度更新。
- (void)testFinancialCrosshairUsesTheSameIndexInBothPanels {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 340, 240)];
    chart.delegate = chart;
    chart.samples = FinancialSamples(20);
    chart.visibleRange = NSMakeRange(8, 4);
    [chart showAnimation];
    CGFloat width = chart.bounds.size.width - chart.contentInsets.left - chart.contentInsets.right;
    CGFloat x = chart.contentInsets.left + width * 2.5 / 4;
    CGFloat bottom = chart.bounds.size.height - chart.contentInsets.bottom;
    [chart selectSampleAtPoint:CGPointMake(x, bottom - 5)];
    XCTAssertEqual(chart.selectedSampleIndex, 10u);
    XCTAssertEqual(chart.reportedIndex, 10u);
    XCTAssertTrue(chart.reportedSample == chart.samples[10]);
    DrawFinancialLayers(chart);
    XCTAssertEqualWithAccuracy(chart.crosshairTop.x, x, 0.001);
    XCTAssertEqualWithAccuracy(chart.crosshairBottom.y, bottom, 0.001);
    chart.bounds = CGRectMake(0, 0, 440, 300);
    DrawFinancialLayers(chart);
    XCTAssertTrue(chart.crosshairTop.x > x);
    chart.visibleRange = NSMakeRange(0, 4);
    XCTAssertEqual(chart.selectedSampleIndex, NSNotFound);
}

/// 验证 MACD 与 Wilder RSI 的起始索引、零变化和单边趋势。
- (void)testFinancialIndicatorsUseFullWindowsAndWilderRSI {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    chart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI;
    [chart resetWithSamples:FinancialSamples(45)];
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineMACD, 24)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineMACD, 25), 7.0, 0.000001);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineSignal, 32)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineSignal, 33), 7.0, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineHistogram, 44), 0.0, 0.000001);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineRSI, 13)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineRSI, 14), 100.0, 0.000001);

    NSMutableArray *samples = [NSMutableArray array];
    for (NSUInteger i = 0; i < 35; i++) {
        double close = i <= 14 ? 30 : 44 - i;
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:i];
        [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:close high:close low:close close:close volume:0]];
    }
    [chart resetWithSamples:samples];
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineRSI, 14), 50.0, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineRSI, 15), 0.0, 0.000001);
    chart.indicators = JHFinancialIndicatorRSI;
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineMACD, 34)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineRSI, 34), 0.0, 0.000001);
    XCTAssertEqual(chart.visibleRange.length, 35u);
}

/// 同周期频繁改价、下一周期和前插历史，与重新提交完整数据的结果一致。
- (void)testFinancialIndicatorsMatchCompleteDataAfterLiveEditsAndHistory {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    JHFinancialChart *reference = [[JHFinancialChart alloc] initWithFrame:chart.frame];
    chart.indicators = reference.indicators = AllFinancialIndicators;
    NSArray<JHFinancialSample *> *samples = FinancialSamples(90);
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(15, 60)]];
    for (NSUInteger i = 0; i < 20; i++) {
        double close = 80 + i * 0.2;
        JHFinancialSample *revision = [[JHFinancialSample alloc] initWithDate:samples[74].date open:82 high:88 low:76
                                                                       close:close volume:40 + i];
        XCTAssertTrue([chart upsertSample:revision]);
    }
    XCTAssertTrue([chart upsertSample:samples[75]]);
    [reference resetWithSamples:chart.samples];
    for (JHFinancialLine line = 0; line < JHFinancialLineEMA3; line++) {
        NSData *actual = [FinancialIndicators(chart) seriesForLine:line].values;
        XCTAssertNotNil(actual);
        XCTAssertEqualObjects(actual, [FinancialIndicators(reference) seriesForLine:line].values);
    }
    NSArray *page = [samples subarrayWithRange:NSMakeRange(0, 15)];
    XCTAssertEqual([chart prependSamples:page], 15u);
    [reference resetWithSamples:chart.samples];
    for (JHFinancialLine line = 0; line < JHFinancialLineEMA3; line++) {
        NSData *actual = [FinancialIndicators(chart) seriesForLine:line].values;
        XCTAssertNotNil(actual);
        XCTAssertEqualObjects(actual, [FinancialIndicators(reference) seriesForLine:line].values);
    }
}

/// 线性行情可核对自定义周期的首个有效索引、递推值和布林带宽度。
- (void)testFinancialCustomParametersAndIndependentCaches {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 360)];
    [chart resetWithSamples:FinancialSamples(64)];
    chart.indicators = AllFinancialIndicators;
    JHFinancialIndicatorValues *values = FinancialIndicators(chart);
    JHFinancialIndicatorSeries *atr = [values seriesForLine:JHFinancialLineATR];
    JHFinancialIndicatorSeries *oldMACD = [values seriesForLine:JHFinancialLineMACD];
    XCTAssertTrue([chart setMACDFastPeriod:3 slowPeriod:5 signalPeriod:2]);
    XCTAssertFalse([chart setMACDFastPeriod:5 slowPeriod:3 signalPeriod:2]);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineMACD, 3)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineMACD, 4), 1, 0.000001);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineSignal, 4)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineSignal, 5), 1, 0.000001);
    XCTAssertTrue([values seriesForLine:JHFinancialLineMACD] != oldMACD);

    chart.rsiPeriod = 3;
    chart.rsiPeriod = 0;
    XCTAssertEqual(chart.rsiPeriod, 3u);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineRSI, 2)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineRSI, 3), 100, 0.000001);
    chart.emaPeriods = @[@2, @4, @6, @6, @8, @10, @12, @14, @0, @1.5];
    XCTAssertEqualObjects(chart.emaPeriods, (@[@2, @4, @6, @8, @10, @12]));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineEMA3, 5), 14.5, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineEMA6, 11), 17.5, 0.000001);
    chart.emaPeriods = @[@3];
    XCTAssertNil([FinancialIndicators(chart) seriesForLine:JHFinancialLineEMA50]);
    XCTAssertNil([FinancialIndicators(chart) seriesForLine:JHFinancialLineEMA6]);

    XCTAssertTrue([chart setBollingerPeriod:4 deviationMultiplier:2.5]);
    XCTAssertFalse([chart setBollingerPeriod:513 deviationMultiplier:2]);
    XCTAssertFalse([chart setBollingerPeriod:4 deviationMultiplier:NAN]);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineBollingerUpper, 2)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineBollingerUpper, 3), 13.5 + 2.5 * sqrt(1.25), 0.000001);
    XCTAssertTrue([FinancialIndicators(chart) seriesForLine:JHFinancialLineATR] == atr);
    XCTAssertTrue(FinancialIndicators(chart) == values);
}

/// 长周期布林带按独立的逐窗总体标准差核对，覆盖重新归一化和跨出极端值。
- (void)testFinancialRollingBollingerMatchesReference {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 240)];
    NSUInteger period = 311;
    XCTAssertTrue([chart setBollingerPeriod:period deviationMultiplier:3.5]);
    chart.indicators = JHFinancialIndicatorBollingerBands;
    NSMutableArray<JHFinancialSample *> *samples = [NSMutableArray array];
    for (NSUInteger i = 0; i < 1400; i++) {
        double close = i == 450 ? 1e200 : 1200 + ((i * 6247) % 999) / 10.0;
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:i];
        [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:close high:close low:close close:close volume:0]];
    }
    [chart resetWithSamples:samples];
    for (NSUInteger end = period - 1; end < samples.count; end += 17) {
        NSUInteger start = end + 1 - period;
        double scale = start <= 450 && end >= 450 ? 1e200 : 1300;
        double mean = 0, variance = 0;
        for (NSUInteger i = start; i <= end; i++) mean += (samples[i].close / scale) / period;
        for (NSUInteger i = start; i <= end; i++) {
            double delta = samples[i].close / scale - mean;
            variance += delta * delta / period;
        }
        double expected = mean + 3.5 * sqrt(variance);
        XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineBollingerUpper, end) / scale, expected, 1e-11);
    }
    XCTAssertTrue([chart setBollingerPeriod:3 deviationMultiplier:2]);
    [samples removeAllObjects];
    for (NSUInteger i = 0; i < 3; i++) {
        double close = i < 2 ? 0 : 1e-180;
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:i];
        [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:close high:close low:close close:close volume:0]];
    }
    [chart resetWithSamples:samples];
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineBollingerUpper, 2) / 1e-180,
                               (1 + 2 * sqrt(2)) / 3, 1e-12);
}

/// 成交量缩放后，最后的指标面板必须恰好停在共享时间轴。
- (void)testFinancialResizedPanelsEndAtSharedAxis {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 320.5, 280.5)];
    chart.showsVolume = YES;
    chart.studyPlots = [NSMutableArray array];
    chart.indicators = JHFinancialIndicatorRSI;
    [chart resetWithSamples:FinancialSamples(100)];
    XCTAssertTrue([chart setPanelHeight:900 forIndicator:JHFinancialIndicatorRSI]);
    for (NSNumber *scale in @[@2, @3]) {
        chart.contentScaleFactor = scale.doubleValue;
        chart.bounds = CGRectMake(5.5, 7.25, 320.5, 280.5);
        [chart.studyPlots removeAllObjects];
        DrawFinancialLayers(chart);
        XCTAssertGreaterThan(chart.studyPlots.count, 0u);
        XCTAssertEqualWithAccuracy(CGRectGetMaxY(chart.studyPlots.lastObject.CGRectValue), CGRectGetMaxY(chart.plotRect), 0.001);
    }
}

/// 紧凑布局保留指标图形，仅在面板间距足够时绘制名称与实时数据。
- (void)testFinancialCompactLegendsDoNotCoverAnotherPanel {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 320, 125)];
    chart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI | JHFinancialIndicatorATR;
    chart.showsVolume = YES;
    chart.textFrames = [NSMutableDictionary dictionary];
    chart.studyPlots = [NSMutableArray array];
    [chart resetWithSamples:FinancialSamples(100)];
    DrawFinancialLayers(chart);
    XCTAssertNil(chart.textFrames[@"RSI14 100"]);
    XCTAssertGreaterThan(chart.studyPlots.count, 0u);
    chart.frame = CGRectMake(0, 0, 320, 500);
    [chart layoutIfNeeded];
    DrawFinancialLayers(chart);
    XCTAssertNotNil(chart.textFrames[@"RSI14 100"]);
}

/// 副图拖动和折叠仅修改布局，保留可见窗口、选中和连续指标缓存。
- (void)testFinancialStudyPanelResizeAndCollapseKeepData {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 480)];
    chart.textFrames = [NSMutableDictionary dictionary];
    chart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI;
    [chart resetWithSamples:FinancialSamples(100)];
    [chart selectSampleAtIndex:95];
    JHFinancialIndicatorSeries *series = [FinancialIndicators(chart) seriesForLine:JHFinancialLineRSI];
    NSRange range = chart.visibleRange;
    DrawFinancialLayers(chart);
    NSValue *label = chart.textFrames[@"RSI14 100"];
    XCTAssertNotNil(label);
    CGRect frame = label.CGRectValue;
    CGRect plot = [chart plotRect];
    JHFinancialTestPan *pan = [JHFinancialTestPan new];
    pan.focalPoint = CGPointMake(CGRectGetMaxX(plot) - 12,
        CGRectGetMaxY(frame) + 1);
    XCTAssertEqual([chart panelHandleAtPoint:pan.focalPoint], 1u);
    pan.translation = CGPointMake(0, -10);
    pan.focalPoint = CGPointMake(pan.focalPoint.x, pan.focalPoint.y + pan.translation.y);
    XCTAssertEqual([chart panelHandleAtPoint:pan.focalPoint], NSNotFound);
    pan.velocity = CGPointMake(0, -100);
    pan.reportedState = UIGestureRecognizerStateBegan;
    [chart handlePan:pan];
    pan.reportedState = UIGestureRecognizerStateChanged;
    pan.translation = CGPointMake(0, -20);
    [chart handlePan:pan];
    pan.reportedState = UIGestureRecognizerStateEnded;
    [chart handlePan:pan];
    DrawFinancialLayers(chart);
    XCTAssertTrue(CGRectGetMinY(chart.textFrames[@"RSI14 100"].CGRectValue) < CGRectGetMinY(frame) - 10);

    [chart.textFrames removeAllObjects];
    XCTAssertFalse([chart setPanelHeight:40 forIndicator:JHFinancialIndicatorEMA]);
    XCTAssertTrue([chart setPanelHeight:0 forIndicator:JHFinancialIndicatorRSI]);
    DrawFinancialLayers(chart);
    XCTAssertNil(chart.textFrames[@"RSI14 100"]);
    XCTAssertTrue([FinancialIndicators(chart) seriesForLine:JHFinancialLineRSI] == series);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, range));
    XCTAssertEqual(chart.selectedSampleIndex, 95u);
    [chart resetIndicatorPanelHeights];
    DrawFinancialLayers(chart);
    XCTAssertTrue(CGRectEqualToRect(chart.textFrames[@"RSI14 100"].CGRectValue, frame));
}

/// 多次修改后台参数并同时推送实时行情，与最新参数全量重算的结果一致。
- (void)testFinancialBackgroundParameterUpdateReusesUnaffectedSeries {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(4202);
    chart.indicators = AllFinancialIndicators;
    XCTestExpectation *initial = [self expectationWithDescription:@"Initial indicators"];
    chart.didApplyIndicators = ^{ [initial fulfill]; };
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(0, 4200)]];
    [self waitForExpectationsWithTimeout:3 handler:nil];
    JHFinancialIndicatorSeries *obv = [FinancialIndicators(chart) seriesForLine:JHFinancialLineOBV];
    JHFinancialIndicatorSeries *oldRSI = [FinancialIndicators(chart) seriesForLine:JHFinancialLineRSI];
    XCTAssertNotNil(obv);
    XCTestExpectation *ready = [self expectationWithDescription:@"Updated indicators"];
    chart.didApplyIndicators = ^{ [ready fulfill]; };
    chart.rsiPeriod = 8;
    chart.rsiPeriod = 28;
    chart.emaPeriods = @[@2, @4, @6];
    XCTAssertTrue([chart setBollingerPeriod:60 deviationMultiplier:1.8]);
    XCTAssertTrue([FinancialIndicators(chart) seriesForLine:JHFinancialLineRSI] == oldRSI);
    JHFinancialSample *revision = [[JHFinancialSample alloc] initWithDate:samples[4199].date
        open:4160 high:4220 low:4110 close:4190 volume:77];
    XCTAssertTrue([chart upsertSample:revision]);
    XCTAssertTrue([chart upsertSample:samples[4200]]);
    [self waitForExpectationsWithTimeout:3 handler:nil];
    XCTAssertTrue([chart upsertSample:samples[4201]]);
    JHFinancialIndicatorValues *current = FinancialIndicators(chart);
    XCTAssertEqual(current.parameters.rsi, 28u);
    XCTAssertTrue([current seriesForLine:JHFinancialLineOBV] == obv);
    XCTAssertTrue([current seriesForLine:JHFinancialLineRSI] != oldRSI);

    JHFinancialIndicatorValues *reference = [[JHFinancialIndicatorValues alloc] initWithIndicators:chart.indicators
        timeZone:chart.vwapTimeZone parameters:current.parameters];
    [reference rebuildWithSamples:chart.samples];
    for (JHFinancialLine line = 0; line <= JHFinancialLineEMA3; line++) {
        XCTAssertEqualObjects([current seriesForLine:line].values, [reference seriesForLine:line].values);
    }
}

/// 线性行情可手算 EMA、布林带、KDJ、波幅、方向指标和趋势切换的种子。
- (void)testFinancialNewIndicatorsMatchKnownLinearFixture {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 430)];
    chart.indicators = AllFinancialIndicators;
    [chart resetWithSamples:FinancialSamples(80)];
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineEMA20, 18)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineEMA20, 19), 21.5, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineEMA20, 20), 22.5, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineEMA50, 49), 36.5, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineBollingerMiddle, 19), 21.5, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineBollingerUpper, 19), 21.5 + 2 * sqrt(33.25), 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineBollingerLower, 19), 21.5 - 2 * sqrt(33.25), 0.000001);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineK, 7)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineK, 8), 61.9047619048, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineD, 8), 53.9682539683, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineJ, 8), 77.7777777778, 0.000001);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineATR, 12)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineATR, 13), 6, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineOBV, 2), 103, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLinePlusDI, 14), 100.0 / 6, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineMinusDI, 14), 0, 0.000001);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineADX, 26)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineADX, 27), 100, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineTrendDown, 9), 38, 0.000001);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineTrendDown, 27)));
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineTrendUp, 27), 20, 0.000001);
}

/// VWAP 按本地日界重置，跨夏令时与零成交量均保留正确语义。
- (void)testFinancialVWAPUsesTradingDayAndVolume {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    NSTimeZone *zone = [NSTimeZone timeZoneWithName:@"America/Los_Angeles"];
    calendar.timeZone = zone;
    NSDate *morning = ChartDate(calendar, 2026, 3, 8, 0);
    NSDate *evening = ChartDate(calendar, 2026, 3, 8, 23);
    NSDate *next = ChartDate(calendar, 2026, 3, 9, 0);
    NSArray *samples = @[
        [[JHFinancialSample alloc] initWithDate:morning open:10 high:10 low:10 close:10 volume:1],
        [[JHFinancialSample alloc] initWithDate:evening open:20 high:20 low:20 close:20 volume:3],
        [[JHFinancialSample alloc] initWithDate:next open:40 high:40 low:40 close:40 volume:0]
    ];
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 430)];
    chart.indicators = JHFinancialIndicatorVWAP;
    [chart resetWithSamples:samples];
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineVWAP, 1), 20, 0.000001);
    chart.vwapTimeZone = zone;
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineVWAP, 1), 17.5, 0.000001);
    XCTAssertTrue(isnan(FinancialIndicatorValue(chart, JHFinancialLineVWAP, 2)));
    JHFinancialSample *firstTrade = [[JHFinancialSample alloc] initWithDate:next open:42 high:56 low:40 close:48 volume:2];
    XCTAssertTrue([chart upsertSample:firstTrade]);
    XCTAssertEqualWithAccuracy(FinancialIndicatorValue(chart, JHFinancialLineVWAP, 2), 48, 0.000001);
}

/// 密集绘图的摘要包括首尾碎块，并在末根替换后立即更新最高值。
- (void)testFinancialIndicatorExtremaAcrossBlockBoundaries {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 430)];
    chart.indicators = JHFinancialIndicatorOBV;
    NSArray<JHFinancialSample *> *samples = FinancialSamples(130);
    [chart resetWithSamples:samples];
    JHFinancialIndicatorSeries *series = [FinancialIndicators(chart) seriesForLine:JHFinancialLineOBV];
    JHFinancialExtrema range = [series extremaInRange:NSMakeRange(3, 127)];
    XCTAssertEqual(range.lowIndex, 3u);
    XCTAssertEqual(range.highIndex, 129u);
    XCTAssertEqualWithAccuracy(range.high, FinancialIndicatorValue(chart, JHFinancialLineOBV, 129), 0.000001);
    const JHFinancialExtrema *cached = [series denseExtremaInRange:NSMakeRange(3, 127) stride:9];
    XCTAssertEqual(cached[14].highIndex, 129u);
    JHFinancialSample *newLast = [[JHFinancialSample alloc] initWithDate:samples.lastObject.date
                                                                  open:140 high:145 low:125 close:130 volume:200];
    XCTAssertTrue([chart upsertSample:newLast]);
    range = [series extremaInRange:NSMakeRange(3, 127)];
    XCTAssertEqual(range.highIndex, 128u);
    XCTAssertEqualWithAccuracy(range.high, FinancialIndicatorValue(chart, JHFinancialLineOBV, 128), 0.000001);
    JHFinancialSample *appended = FinancialSamples(131).lastObject;
    XCTAssertTrue([chart upsertSample:appended]);
    cached = [series denseExtremaInRange:NSMakeRange(3, 127) stride:9];
    // 末组按全量索引对齐，仍须保留窗口实际覆盖的 126～129。
    XCTAssertEqual(cached[14].valueCount, 4u);
    XCTAssertEqual(cached[14].highIndex, 128u);
    XCTAssertEqualWithAccuracy(cached[14].high, FinancialIndicatorValue(chart, JHFinancialLineOBV, 128), 0.000001);
}

/// 长按副图后跟随手指，保持视口并只刷新透明读数层。
- (void)testFinancialLongPressScrubsAcrossPanelsWithoutRedrawingPrice {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 340)];
    chart.delegate = chart;
    chart.drawnText = [NSMutableArray array];
    chart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI;
    chart.showsCrosshairLabels = YES;
    chart.priceDecimalPlaces = 2;
    [chart resetWithSamples:FinancialSamples(100)];
    chart.visibleRange = NSMakeRange(48, 10);
    DrawFinancialLayers(chart);
    NSUInteger paints = chart.priceDraws;
    CGFloat bottom = CGRectGetMaxY(chart.bounds) - chart.contentInsets.bottom;
    CGFloat slot = (chart.bounds.size.width - 46 - 64) / 10;
    JHFinancialTestLongPress *press = [JHFinancialTestLongPress new];
    press.reportedState = UIGestureRecognizerStateBegan;
    press.focalPoint = CGPointMake(46 + slot * 2.2, bottom - 5);
    [chart handleLongPress:press];
    DrawFinancialLayers(chart);
    XCTAssertEqual(chart.reportedIndex, 50u);
    XCTAssertEqualWithAccuracy(chart.crosshairTop.x, 46 + slot * 2.5, 0.001);
    XCTAssertEqualWithAccuracy(chart.crosshairBottom.y, bottom, 0.001);
    XCTAssertTrue([chart.drawnText containsObject:@"62.00"]);
    XCTAssertTrue([chart.drawnText containsObject:@"V 100  Δ +3.33%  Range 10.00%"]);
    press.reportedState = UIGestureRecognizerStateChanged;
    press.focalPoint = CGPointMake(420, bottom + 10);
    [chart handleLongPress:press];
    DrawFinancialLayers(chart);
    XCTAssertEqual(chart.reportedIndex, 57u);
    press.reportedState = UIGestureRecognizerStateEnded;
    [chart handleLongPress:press];
    XCTAssertEqual(chart.selectedSampleIndex, 57u);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(48, 10)));
    XCTAssertEqual(chart.priceDraws, paints);
}

/// UIKit 应放行轻点、捏合和外层手势，静止的单指拖动仍不启动。
- (void)testFinancialGestureGateOnlyChecksItsOwnPanDirection {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    [chart resetWithSamples:FinancialSamples(80)];
    for (UIGestureRecognizer *gesture in chart.gestureRecognizers) {
        if ([gesture isKindOfClass:UITapGestureRecognizer.class] || [gesture isKindOfClass:UIPinchGestureRecognizer.class]) {
            XCTAssertTrue([chart gestureRecognizerShouldBegin:gesture]);
        } else if ([gesture isKindOfClass:UIPanGestureRecognizer.class]) {
            XCTAssertFalse([chart gestureRecognizerShouldBegin:gesture]);
        }
    }
    UIScrollView *parent = [UIScrollView new];
    [parent addSubview:chart];
    XCTAssertTrue([chart gestureRecognizerShouldBegin:parent.panGestureRecognizer]);
}

/// 更新标注不重画底图，前插历史后标记仍留在原时间和同一坐标上。
- (void)testFinancialAnnotationsFollowTimeWithoutRedrawingPrice {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    chart.showsVolume = NO;
    chart.drawnText = [NSMutableArray array];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(100);
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(20, 80)]];
    chart.visibleRange = NSMakeRange(20, 20);
    chart.priceScaleMode = JHFinancialPriceScaleModeLogarithmic;
    chart.rightMargin = 34;
    DrawFinancialLayers(chart);
    NSUInteger draws = chart.priceDraws;
    JHFinancialSample *entry = samples[45];
    JHFinancialMarker *event = [[JHFinancialMarker alloc] initWithCandleDate:entry.date price:entry.close
        style:JHFinancialMarkerStyleEvent title:@"Event" color:UIColor.blueColor];
    JHFinancialPriceLine *line = [[JHFinancialPriceLine alloc] initWithPrice:entry.close title:@"Target" color:UIColor.redColor];
    chart.markers = @[event];
    chart.priceLines = @[line];
    DrawFinancialLayers(chart);
    XCTAssertEqual(chart.priceDraws, draws);
    XCTAssertEqual(chart.markerDraws, 1u);
    XCTAssertTrue([chart.drawnText containsObject:@"Event"]);
    XCTAssertTrue([chart.drawnText containsObject:@"Target  57"]);
    CGRect plot = [chart plotRect];
    CGPoint position = chart.lastMarkerPoint;
    CGFloat expected = CGRectGetMinX(plot) + (plot.size.width - chart.rightMargin) * 5.5 / 20;
    XCTAssertEqualWithAccuracy(position.x, expected, 0.001);
    XCTAssertEqualWithAccuracy(position.y, [chart priceY:entry.close plot:plot], 0.001);

    XCTAssertEqual([chart prependSamples:[samples subarrayWithRange:NSMakeRange(0, 20)]], 20u);
    DrawFinancialLayers(chart);
    XCTAssertEqualWithAccuracy(chart.lastMarkerPoint.x, position.x, 0.001);
    XCTAssertEqualWithAccuracy(chart.lastMarkerPoint.y, position.y, 0.001);
    [chart setPriceRangeFrom:80 to:110];
    [chart.drawnText removeAllObjects];
    chart.markerDraws = 0;
    DrawFinancialLayers(chart);
    XCTAssertEqual(chart.markerDraws, 0u);
    XCTAssertFalse([chart.drawnText containsObject:@"Target  57"]);
    chart.markers = @[];
    chart.priceLines = @[];
    XCTAssertNil([chart valueForKey:@"annotationView"]);
}

/// 密集行情每种样式按绘制分组采样，标注数量与屏幕宽度相关。
- (void)testFinancialDenseMarkersDrawOnePerStyleAndBucket {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(10000);
    NSMutableArray<JHFinancialMarker *> *markers = [NSMutableArray array];
    for (JHFinancialSample *sample in samples.reverseObjectEnumerator) {
        [markers addObject:[[JHFinancialMarker alloc] initWithCandleDate:sample.date price:sample.close
            style:JHFinancialMarkerStyleBuy title:nil color:UIColor.greenColor]];
    }
    [chart resetWithSamples:samples];
    chart.visibleRange = NSMakeRange(0, 0);
    chart.markers = markers;
    DrawFinancialLayers(chart);
    CGFloat width = [chart plotRect].size.width;
    XCTAssertTrue(chart.markerDraws > 100 && chart.markerDraws <= ceil(width / 1.2) + 1);
    XCTAssertNil([[JHFinancialMarker alloc] initWithCandleDate:samples[0].date price:NAN
        style:JHFinancialMarkerStyleBuy title:nil color:UIColor.greenColor]);
}

/// 乱序的同类型标记按时间定位，同一根 K 线保留最先提交的标记。
- (void)testFinancialUnorderedMarkersPreserveSameDateOrder {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(12);
    [chart resetWithSamples:samples];
    chart.drawnText = [NSMutableArray array];
    JHFinancialMarker *later = [[JHFinancialMarker alloc] initWithCandleDate:samples[9].date
        price:samples[9].close style:JHFinancialMarkerStyleEvent title:@"Later" color:UIColor.blueColor];
    JHFinancialMarker *first = [[JHFinancialMarker alloc] initWithCandleDate:samples[3].date
        price:samples[3].close style:JHFinancialMarkerStyleEvent title:@"First" color:UIColor.blueColor];
    JHFinancialMarker *second = [[JHFinancialMarker alloc] initWithCandleDate:samples[3].date
        price:samples[3].close style:JHFinancialMarkerStyleEvent title:@"Second" color:UIColor.blueColor];
    NSMutableArray *input = [NSMutableArray arrayWithArray:@[later, first, second]];
    chart.markers = input;
    DrawFinancialLayers(chart);
    XCTAssertTrue([chart.drawnText containsObject:@"First"]);
    XCTAssertTrue([chart.drawnText containsObject:@"Later"]);
    XCTAssertFalse([chart.drawnText containsObject:@"Second"]);

    [input exchangeObjectAtIndex:1 withObjectAtIndex:2];
    XCTAssertEqualObjects(chart.markers, (@[later, first, second]));
    chart.markers = input;
    [chart.drawnText removeAllObjects];
    DrawFinancialLayers(chart);
    XCTAssertTrue([chart.drawnText containsObject:@"Second"]);
    XCTAssertFalse([chart.drawnText containsObject:@"First"]);
}

/// 空位、精确端点、时间间隔和未提交的新数据都按已显示窗口处理。
- (void)testFinancialDateNavigationUsesCommittedSamples {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    NSArray<JHFinancialSample *> *series = FinancialSamples(120);
    NSMutableArray *sparse = [series mutableCopy];
    sparse[19] = NSNull.null;
    sparse[20] = NSNull.null;
    sparse[119] = NSNull.null;
    [chart resetWithSamples:sparse];
    chart.visibleRange = NSMakeRange(80, 20);
    XCTAssertTrue([chart scrollToDate:series[19].date]);
    XCTAssertEqual(chart.selectedSampleIndex, 21u);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(11, 20)));

    XCTAssertTrue([chart showDateRangeFrom:series[18].date through:series[23].date]);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(18, 6)));
    XCTAssertFalse([chart showDateRangeFrom:series[19].date through:series[20].date]);
    XCTAssertFalse([chart showDateRangeFrom:series[23].date through:series[18].date]);
    XCTAssertFalse([chart scrollToDate:[NSDate dateWithTimeIntervalSinceReferenceDate:NAN]]);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(18, 6)));

    chart.samples = [series subarrayWithRange:NSMakeRange(0, 2)];
    XCTAssertTrue([chart scrollToDate:series.lastObject.date]);
    XCTAssertEqual(chart.selectedSampleIndex, 118u);
    XCTAssertEqual(chart.visibleRange.length, 6u);
    [chart clear];
    XCTAssertFalse([chart scrollToDate:series.firstObject.date]);
}

/// 对数轴等距表示相同价格倍数，非正价格可回退到线性，百分比轴只改变读数。
- (void)testFinancialLogarithmicAndPercentageScales {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 400, 320)];
    chart.axisLabels = [NSMutableArray array];
    chart.showsVolume = NO;
    NSArray<JHFinancialSample *> *prices = @[
        [[JHFinancialSample alloc] initWithDate:[NSDate dateWithTimeIntervalSince1970:1] open:1 high:1 low:1 close:1 volume:1],
        [[JHFinancialSample alloc] initWithDate:[NSDate dateWithTimeIntervalSince1970:2] open:10 high:10 low:10 close:10 volume:1],
        [[JHFinancialSample alloc] initWithDate:[NSDate dateWithTimeIntervalSince1970:3] open:100 high:100 low:100 close:100 volume:1]
    ];
    [chart resetWithSamples:prices];
    CGRect plot = [chart plotRect];
    chart.priceScaleMode = JHFinancialPriceScaleModeLogarithmic;
    DrawChart(chart);
    XCTAssertEqualWithAccuracy([chart priceY:10 plot:plot], CGRectGetMidY(plot), 0.001);
    XCTAssertEqualWithAccuracy([chart priceY:1 plot:plot], CGRectGetMaxY(plot), 0.001);
    XCTAssertEqualWithAccuracy([chart priceY:100 plot:plot], CGRectGetMinY(plot), 0.001);

    [chart.axisLabels removeAllObjects];
    chart.priceScaleMode = JHFinancialPriceScaleModePercentage;
    DrawChart(chart);
    XCTAssertEqualObjects(chart.axisLabels.firstObject, @"+0.00%");
    XCTAssertEqualObjects(chart.axisLabels.lastObject, @"+9900.00%");
    chart.visibleRange = NSMakeRange(1, 2);
    [chart.axisLabels removeAllObjects];
    DrawChart(chart);
    XCTAssertEqualObjects(chart.axisLabels.lastObject, @"+900.00%");

    JHFinancialSample *negative = [[JHFinancialSample alloc] initWithDate:prices.lastObject.date
        open:-10 high:100 low:-10 close:10 volume:2];
    chart.priceScaleMode = JHFinancialPriceScaleModeLogarithmic;
    [chart resetWithSamples:@[negative]];
    DrawChart(chart);
    XCTAssertEqualWithAccuracy([chart priceY:45 plot:plot], CGRectGetMidY(plot), 0.001);

    JHFinancialSample *small = [[JHFinancialSample alloc] initWithDate:prices.lastObject.date
        open:1e-12 high:1e-12 low:1e-12 close:1e-12 volume:2];
    [chart resetWithSamples:@[small]];
    DrawChart(chart);
    XCTAssertTrue([[chart valueForKey:@"logarithmicPriceAxis"] boolValue]);
    XCTAssertTrue(isfinite([chart priceY:1e-12 plot:plot]));
}

/// 主图固定范围时，超界蜡烛不出现在图上，成交量仍按自身数值域绘制。
- (void)testFinancialManualPriceRangeClipsOnlyPriceAndRestoresAuto {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 360, 260)];
    chart.risingColor = UIColor.blueColor;
    chart.visibleRange = NSMakeRange(0, 1);
    chart.samples = FinancialSamples(4);
    [chart showAnimation];
    CGRect plot = [chart plotRect];
    CGPoint priceCenter = CGPointMake(CGRectGetMidX(plot), CGRectGetMinY(plot) + plot.size.height * 0.38);
    CGPoint volumeCenter = CGPointMake(CGRectGetMidX(plot), CGRectGetMaxY(plot) - 5);
    DrawFinancialLayers(chart);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, priceCenter));
    XCTAssertTrue(PixelInChartLayer(chart.layer, volumeCenter).blue > PixelInChartLayer(chart.layer, volumeCenter).red);
    XCTAssertFalse([chart setPriceRangeFrom:10 to:10]);
    XCTAssertFalse([chart setPriceRangeFrom:0 to:INFINITY]);
    XCTAssertTrue([chart setPriceRangeFrom:20 to:30]);
    DrawFinancialLayers(chart);
    ChartPixel cleared = PixelInChartLayer(chart.layer, priceCenter);
    XCTAssertTrue(cleared.red > 240 && cleared.blue > 240);
    ChartPixel volume = PixelInChartLayer(chart.layer, volumeCenter);
    XCTAssertTrue(volume.blue > volume.red);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(0, 1)));
    [chart handleResetAxisTap:nil];
    DrawFinancialLayers(chart);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, priceCenter));
}

/// 上拖价格轴收窄主图价格范围，十字光标和水平窗口仍然指向原来的样本。
- (void)testFinancialAxisDragPreservesViewportAndSelection {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    chart.showsVolume = NO;
    [chart resetWithSamples:FinancialSamples(120)];
    [chart selectSampleAtIndex:100];
    DrawChart(chart);
    CGRect plot = [chart plotRect];
    double low = [[chart valueForKey:@"priceMinimum"] doubleValue];
    double high = [[chart valueForKey:@"priceMaximum"] doubleValue];
    NSRange visible = chart.visibleRange;
    JHFinancialTestPan *pan = [JHFinancialTestPan new];
    pan.focalPoint = CGPointMake(CGRectGetMinX(plot) - 12, CGRectGetMidY(plot));
    pan.velocity = CGPointMake(0, -200);
    pan.reportedState = UIGestureRecognizerStateBegan;
    [chart handlePan:pan];
    pan.reportedState = UIGestureRecognizerStateChanged;
    pan.translation = CGPointMake(0, -plot.size.height / 2);
    [chart handlePan:pan];
    pan.reportedState = UIGestureRecognizerStateEnded;
    [chart handlePan:pan];
    double minimum = [[chart valueForKey:@"priceMinimum"] doubleValue];
    double maximum = [[chart valueForKey:@"priceMaximum"] doubleValue];
    XCTAssertEqualWithAccuracy(maximum - minimum, (high - low) / exp(1), 0.001);
    XCTAssertEqualWithAccuracy(minimum + maximum, low + high, 0.001);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, visible));
    XCTAssertEqual(chart.selectedSampleIndex, 100u);

    [chart resetWithSamples:FinancialSamples(60)];
    DrawChart(chart);
    XCTAssertFalse([[chart valueForKey:@"fixedPriceRange"] boolValue]);
}

/// 各面板、轻点位置和捏合焦点共用扣除右侧留白的时间轴。
- (void)testFinancialRightMarginSharesSelectionAndPinchCoordinates {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    [chart resetWithSamples:FinancialSamples(100)];
    chart.visibleRange = NSMakeRange(20, 20);
    chart.rightMargin = 48;
    CGRect plot = [chart plotRect];
    CGFloat width = plot.size.width - chart.rightMargin;
    CGFloat x = CGRectGetMinX(plot) + width * 0.475;
    [chart selectSampleAtPoint:CGPointMake(x, CGRectGetMidY(plot))];
    XCTAssertEqual(chart.selectedSampleIndex, 29u);
    DrawFinancialLayers(chart);
    XCTAssertEqualWithAccuracy(chart.crosshairTop.x, x, 0.001);
    [chart selectSampleAtPoint:CGPointMake(CGRectGetMaxX(plot) - 10, CGRectGetMidY(plot))];
    XCTAssertEqual(chart.selectedSampleIndex, NSNotFound);

    JHFinancialTestPinch *pinch = [JHFinancialTestPinch new];
    pinch.focalPoint = CGPointMake(CGRectGetMinX(plot) + width * 0.5, CGRectGetMidY(plot));
    pinch.reportedState = UIGestureRecognizerStateBegan;
    [chart handlePinch:pinch];
    pinch.reportedState = UIGestureRecognizerStateChanged;
    pinch.scale = 2;
    [chart handlePinch:pinch];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(25, 10)));
    chart.rightMargin = NAN;
    XCTAssertEqual(chart.rightMargin, 0);
}

/// 固定窗口离开最新端时只需重绘一次，后续窗口外的更新无需重绘。
- (void)testFinancialFixedWindowHidesLatestPriceAfterAppend {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(102);
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(0, 100)]];
    chart.showsLatestPrice = YES;
    chart.visibleRange = NSMakeRange(80, 20);
    DrawFinancialLayers(chart);
    XCTAssertEqual(chart.latestPriceDraws, 1u);
    NSUInteger paints = chart.priceDraws;
    XCTAssertTrue([chart upsertSample:samples[100]]);
    DrawFinancialLayers(chart);
    XCTAssertEqual(chart.priceDraws, paints + 1);
    XCTAssertEqual(chart.latestPriceDraws, 1u);
    XCTAssertTrue([chart upsertSample:samples[101]]);
    DrawFinancialLayers(chart);
    XCTAssertEqual(chart.priceDraws, paints + 1);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(80, 20)));
    [chart scrollToLatest];
    DrawFinancialLayers(chart);
    XCTAssertEqual(chart.latestPriceDraws, 2u);
}

/// 实时替换同周期，追加下一周期，浏览历史时保持原来的窗口。
- (void)testFinancialUpsertPreservesHistoricalWindowAndPublishedSnapshots {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(84);
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(0, 80)]];
    NSArray<JHFinancialSample *> *snapshot = chart.samples;
    JHFinancialSample *last = samples[79];
    JHFinancialSample *replacement = [[JHFinancialSample alloc] initWithDate:last.date open:80 high:120 low:75 close:100 volume:300];
    XCTAssertTrue([chart upsertSample:replacement]);
    XCTAssertEqual(chart.samples.count, 80u);
    XCTAssertTrue(chart.samples.lastObject == replacement);
    XCTAssertTrue(snapshot.lastObject == last);
    XCTAssertFalse([chart upsertSample:samples[78]]);
    XCTAssertTrue([chart upsertSample:samples[80]]);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(21, 60)));
    chart.visibleRange = NSMakeRange(4, 20);
    [chart selectSampleAtIndex:8];
    XCTAssertTrue([chart upsertSample:samples[81]]);
    XCTAssertEqual(chart.selectedSampleIndex, 8u);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(4, 20)));
    [chart scrollToLatest];
    XCTAssertTrue([chart upsertSample:samples[82]]);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(63, 20)));
    [chart resetWithSamples:nil];
    XCTAssertTrue([chart upsertSample:samples[83]]);
    XCTAssertEqual(chart.samples.count, 1u);
}

/// 分页只插入真正更早的部分并保持正在进行的拖动和选中下标。
- (void)testFinancialHistoryPrependsWithoutJumpWhileFingerStaysDown {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    JHFinancialHistoryProbe *probe = [JHFinancialHistoryProbe new];
    chart.delegate = probe;
    NSArray<JHFinancialSample *> *samples = FinancialSamples(30);
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(10, 20)]];
    chart.visibleRange = NSMakeRange(4, 5);
    JHFinancialTestPan *pan = [JHFinancialTestPan new];
    StartFinancialHistoryPan(chart, pan);
    XCTAssertEqual(probe.requests, 1u);
    XCTAssertEqualObjects(probe.beforeDate, samples[10].date);
    [chart selectSampleAtIndex:2];
    [chart handlePan:pan];
    XCTAssertEqual(probe.requests, 1u);
    probe.completion([samples subarrayWithRange:NSMakeRange(3, 9)], YES);
    XCTAssertEqual(chart.samples.count, 27u);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(7, 5)));
    XCTAssertEqual(chart.selectedSampleIndex, 9u);
    XCTAssertTrue(chart.samples[9] == samples[12]);
    [chart handlePan:pan];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(7, 5)));
    XCTAssertEqual(probe.requests, 1u);
    pan.translation = CGPointMake(pan.translation.x + (390 - 46 - 12) / 5.0, 0);
    [chart handlePan:pan];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(6, 5)));
    NSArray *outOfOrder = @[samples[2], samples[1]];
    XCTAssertEqual([chart prependSamples:outOfOrder], 0u);
    XCTAssertEqual(chart.samples.count, 27u);
}

/// 历史分页先保留屏幕里的蜡烛，恢复跟随时沿用最初配置的窗口。
- (void)testFinancialHistoryPreservesRequestedWindowLength {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(61);
    NSArray *initial = [samples subarrayWithRange:NSMakeRange(50, 10)];
    NSArray *history = [samples subarrayWithRange:NSMakeRange(0, 50)];
    [chart resetWithSamples:initial];
    [chart selectSampleAtIndex:4];
    XCTAssertEqual([chart prependSamples:history], 50u);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(50, 10)));
    XCTAssertEqual(chart.selectedSampleIndex, 54u);
    XCTAssertTrue([chart upsertSample:samples[59]]);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(50, 10)));
    XCTAssertTrue([chart upsertSample:samples.lastObject]);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(1, 60)));

    [chart resetWithSamples:initial];
    chart.visibleRange = NSMakeRange(NSNotFound, 0);
    [chart prependSamples:history];
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(50, 10)));
    [chart scrollToLatest];
    XCTAssertTrue([chart upsertSample:samples.lastObject]);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(0, 61)));
}

/// 后台重算期间的末根修订和新蜡烛均计入结果。
- (void)testFinancialBackgroundPrependReplaysLiveUpdates {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    NSUInteger originalEnd = 16400, pageSize = 10;
    NSArray<JHFinancialSample *> *samples = FinancialSamples(originalEnd + 1);
    chart.indicators = AllFinancialIndicators;
    chart.priceMovingAveragePeriods = @[@7];
    chart.volumeMovingAveragePeriods = @[@2];
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(pageSize, originalEnd - pageSize)]];
    [chart selectSampleAtIndex:originalEnd - pageSize - 10];
    XCTestExpectation *ready = [self expectationWithDescription:@"Latest history and feed indicators are ready"];
    chart.didApplyIndicators = ^{ [ready fulfill]; };
    XCTAssertEqual([chart prependSamples:[samples subarrayWithRange:NSMakeRange(0, pageSize)]], pageSize);
    XCTAssertEqual(chart.selectedSampleIndex, originalEnd - 10);
    XCTAssertNil(FinancialIndicators(chart));
    DrawFinancialLayers(chart);
    JHFinancialSample *revision = [[JHFinancialSample alloc] initWithDate:samples[originalEnd - 1].date
                                                                   open:20 high:45 low:10 close:30 volume:75];
    XCTAssertTrue([chart upsertSample:revision]);
    XCTAssertTrue([chart upsertSample:samples.lastObject]);
    [self waitForExpectationsWithTimeout:3 handler:nil];

    JHFinancialIndicatorValues *reference = [[JHFinancialIndicatorValues alloc] initWithIndicators:chart.indicators
                                                                                           timeZone:chart.vwapTimeZone];
    NSArray<JHFinancialSample *> *final = chart.samples;
    [reference rebuildWithSamples:final];
    for (JHFinancialLine line = 0; line < JHFinancialLineEMA3; line++) {
        NSData *actual = [FinancialIndicators(chart) seriesForLine:line].values;
        XCTAssertNotNil(actual);
        XCTAssertEqualObjects(actual, [reference seriesForLine:line].values);
    }
    double closeSum = 0;
    for (NSUInteger i = originalEnd - 6; i <= originalEnd; i++) closeSum += final[i].close;
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, @"priceAverages", originalEnd), closeSum / 7, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, @"volumeAverages", originalEnd),
                               (revision.volume + final.lastObject.volume) / 2, 0.000001);
}

/// 切换周期后，旧快照完成时不能覆盖新周期的指标和数据。
- (void)testFinancialBackgroundPrependDiscardsOldPeriod {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    NSArray *samples = FinancialSamples(4100);
    chart.indicators = AllFinancialIndicators;
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(10, 4090)]];
    [chart prependSamples:[samples subarrayWithRange:NSMakeRange(4, 6)]];
    [chart prependSamples:[samples subarrayWithRange:NSMakeRange(0, 4)]];
    XCTAssertTrue([[chart valueForKey:@"indicatorRebuildRunning"] boolValue]);
    NSArray *next = FinancialSamples(35);
    [chart resetWithSamples:next];
    JHFinancialIndicatorValues *expected = FinancialIndicators(chart);
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    while ([[chart valueForKey:@"indicatorRebuildRunning"] boolValue] && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];
    }
    XCTAssertFalse([[chart valueForKey:@"indicatorRebuildRunning"] boolValue]);
    XCTAssertEqualObjects(chart.samples, next);
    XCTAssertTrue(FinancialIndicators(chart) == expected);
}

/// 大批量切换周期和指标时，最终采用最新配置并包含后台计算期间的实时报价。
- (void)testFinancialBackgroundResetAndIndicatorSwitchUseLatestConfiguration {
    JHObservedFinancialChart *chart = [[JHObservedFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(4251);
    chart.indicators = JHFinancialIndicatorEMA;
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(0, 4200)]];
    XCTAssertNil(FinancialIndicators(chart));
    XCTAssertEqual(chart.visibleRange.length, 60u);
    chart.indicators = AllFinancialIndicators;
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(50, 4200)]];
    XCTAssertNil(FinancialIndicators(chart));
    DrawFinancialLayers(chart);
    XCTAssertTrue(chart.priceDraws > 0);
    XCTAssertTrue([chart upsertSample:samples.lastObject]);
    XCTestExpectation *ready = [self expectationWithDescription:@"Current indicator data applied"];
    chart.didApplyIndicators = ^{ [ready fulfill]; };
    [self waitForExpectationsWithTimeout:3 handler:nil];

    JHFinancialIndicatorValues *expected = [[JHFinancialIndicatorValues alloc] initWithIndicators:AllFinancialIndicators
                                                                                          timeZone:chart.vwapTimeZone];
    [expected rebuildWithSamples:chart.samples];
    for (JHFinancialLine line = 0; line < JHFinancialLineEMA3; line++) {
        XCTAssertEqualObjects([FinancialIndicators(chart) seriesForLine:line].values, [expected seriesForLine:line].values);
    }
    chart.indicators = JHFinancialIndicatorNone;
    XCTAssertNil(FinancialIndicators(chart));
}

/// 在分页等待期间主动插入同一页，回调仍允许继续加载更早的数据。
- (void)testFinancialHistoryKeepsLoadingAfterAnOverlappingManualPrepend {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    JHFinancialHistoryProbe *probe = [JHFinancialHistoryProbe new];
    chart.delegate = probe;
    NSArray<JHFinancialSample *> *samples = FinancialSamples(30);
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(20, 10)]];
    JHFinancialTestPan *pan = [JHFinancialTestPan new];
    StartFinancialHistoryPan(chart, pan);
    XCTAssertEqual(probe.requests, 1u);
    NSArray *page = [samples subarrayWithRange:NSMakeRange(10, 10)];
    XCTAssertEqual([chart prependSamples:page], 10u);
    probe.completion(page, YES);
    XCTAssertTrue(chart.hasMoreHistory);
    StartFinancialHistoryPan(chart, pan);
    XCTAssertEqual(probe.requests, 2u);
    probe.completion([samples subarrayWithRange:NSMakeRange(0, 10)], NO);
    XCTAssertEqualObjects(chart.samples, samples);
    XCTAssertFalse(chart.hasMoreHistory);
}

/// 失败可在下一次拖动重试，周期切换让旧请求失效，末页停止加载。
- (void)testFinancialHistoryRetriesAndDiscardsOldIntervalCompletion {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    JHFinancialHistoryProbe *probe = [JHFinancialHistoryProbe new];
    chart.delegate = probe;
    NSArray<JHFinancialSample *> *samples = FinancialSamples(30);
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(8, 22)]];
    JHFinancialTestPan *pan = [JHFinancialTestPan new];
    StartFinancialHistoryPan(chart, pan);
    XCTAssertEqual(probe.requests, 1u);
    probe.completion(nil, YES);
    StartFinancialHistoryPan(chart, pan);
    XCTAssertEqual(probe.requests, 2u);
    JHFinancialHistoryCompletion oldRequest = probe.completion;
    NSArray<JHFinancialSample *> *next = [samples subarrayWithRange:NSMakeRange(15, 15)];
    [chart resetWithSamples:next];
    StartFinancialHistoryPan(chart, pan);
    XCTAssertEqual(probe.requests, 3u);
    oldRequest([samples subarrayWithRange:NSMakeRange(0, 8)], NO);
    XCTAssertEqualObjects(chart.samples, next);
    XCTAssertTrue(chart.hasMoreHistory);
    probe.completion(@[], NO);
    XCTAssertFalse(chart.hasMoreHistory);
    StartFinancialHistoryPan(chart, pan);
    XCTAssertEqual(probe.requests, 3u);
}

/// 价格和成交量的滚动计算对齐各自窗口，历史前插只改变受影响的点。
- (void)testFinancialMovingAverageAcrossPrependReplaceAndAppend {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    chart.priceMovingAveragePeriods = @[@3, @3, @0];
    chart.volumeMovingAveragePeriods = @[@2];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(9);
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(2, 5)]];
    NSString *price = @"priceAverages", *volume = @"volumeAverages";
    XCTAssertEqual([[chart valueForKey:price] count], 1u);
    XCTAssertTrue(isnan(FinancialAverageValue(chart, price, 1)));
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, price, 2), 15, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, volume, 4), 55.5, 0.000001);
    XCTAssertEqual([chart prependSamples:[samples subarrayWithRange:NSMakeRange(0, 2)]], 2u);
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, price, 2), 13, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, price, 4), 15, 0.000001);
    JHFinancialSample *replacement = [[JHFinancialSample alloc] initWithDate:samples[6].date open:18 high:28 low:12 close:26 volume:66];
    XCTAssertTrue([chart upsertSample:replacement]);
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, price, 6), 59.0 / 3, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, volume, 6), 60.5, 0.000001);
    XCTAssertTrue([chart upsertSample:samples[7]]);
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, price, 7), 62.0 / 3, 0.000001);
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, volume, 7), 61.5, 0.000001);
    chart.priceMovingAveragePeriods = @[];
    XCTAssertEqual([[chart valueForKey:price] count], 0u);
}

/// 未启用技术指标时也后台计算均线，分页、改周期和末端更新只发布最新结果。
- (void)testFinancialBackgroundMovingAveragesKeepLatestPeriodsAndLiveTail {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(4119);
    chart.priceMovingAveragePeriods = @[@3];
    chart.volumeMovingAveragePeriods = @[@2];
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(10, 4090)]];
    XCTAssertEqual([chart prependSamples:[samples subarrayWithRange:NSMakeRange(0, 10)]], 10u);
    XCTAssertTrue([[chart valueForKey:@"indicatorRebuildRunning"] boolValue]);
    XCTAssertNil([chart valueForKey:@"priceAverages"]);
    chart.priceMovingAveragePeriods = @[@7];
    JHFinancialSample *revision = [[JHFinancialSample alloc] initWithDate:samples[4099].date open:20 high:45
                                                                      low:10 close:30 volume:75];
    XCTAssertTrue([chart upsertSample:revision]);
    for (NSUInteger i = 4100; i < samples.count; i++) XCTAssertTrue([chart upsertSample:samples[i]]);
    [self waitForFinancialRebuild:chart];
    NSArray<JHFinancialSample *> *result = chart.samples;
    XCTAssertNil(FinancialIndicators(chart));
    XCTAssertEqualObjects([[chart valueForKey:@"priceAverages"] valueForKey:@"period"], (@[@7]));
    XCTAssertTrue(isnan(FinancialAverageValue(chart, @"priceAverages", 5)));
    for (NSNumber *position in @[@6, @4099, @4100, @(result.count - 1)]) {
        NSUInteger i = position.unsignedIntegerValue;
        double close = 0;
        for (NSUInteger j = i - 6; j <= i; j++) close += result[j].close;
        XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, @"priceAverages", i), close / 7, 0.000001);
        XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, @"volumeAverages", i),
                                   (result[i - 1].volume + result[i].volume) / 2, 0.000001);
    }

    id priceAverage = [[chart valueForKey:@"priceAverages"] firstObject];
    id volumeAverage = [[chart valueForKey:@"volumeAverages"] firstObject];
    JHFinancialSample *older = [[JHFinancialSample alloc] initWithDate:[samples.firstObject.date dateByAddingTimeInterval:-86400]
                                                                 open:10 high:12 low:8 close:9 volume:40];
    XCTAssertEqual([chart prependSamples:@[older]], 1u);
    [self waitForFinancialRebuild:chart];
    XCTAssertEqual([[chart valueForKey:@"priceAverages"] firstObject], priceAverage);
    XCTAssertEqual([[chart valueForKey:@"volumeAverages"] firstObject], volumeAverage);
    XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, @"volumeAverages", 1), (40 + samples.firstObject.volume) / 2, 0.000001);
}

/// 前插排在指标重建之后时，均线仍包含入队期间的末根修订、追加及后续实时值。
- (void)testQueuedFinancialPrependIncludesLiveTail {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    NSArray<JHFinancialSample *> *samples = FinancialSamples(4203);
    chart.priceMovingAveragePeriods = @[@3];
    chart.volumeMovingAveragePeriods = @[@3];
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(1, 4200)]];
    [self waitForFinancialRebuild:chart];

    chart.indicators = JHFinancialIndicatorMACD;
    XCTAssertTrue([[chart valueForKey:@"indicatorRebuildRunning"] boolValue]);
    XCTAssertEqual([chart prependSamples:@[samples.firstObject]], 1u);
    JHFinancialSample *revision = [[JHFinancialSample alloc] initWithDate:samples[4200].date
        open:30 high:30 low:30 close:30 volume:75];
    XCTAssertTrue([chart upsertSample:revision]);
    XCTAssertTrue([chart upsertSample:samples[4201]]);
    [self waitForFinancialRebuild:chart];
    XCTAssertTrue([chart upsertSample:samples[4202]]);

    NSArray<JHFinancialSample *> *result = chart.samples;
    for (NSUInteger i = 4200; i <= 4202; i++) {
        double price = (result[i - 2].close + result[i - 1].close + result[i].close) / 3;
        double volume = (result[i - 2].volume + result[i - 1].volume + result[i].volume) / 3;
        XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, @"priceAverages", i), price, 0.000001);
        XCTAssertEqualWithAccuracy(FinancialAverageValue(chart, @"volumeAverages", i), volume, 0.000001);
    }
}

/// 缓存只在缺少完整数据时断开，有限极值的均值也保持有限。
- (void)testFinancialAveragesHandleGapsAndExtremeSamples {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    chart.priceMovingAveragePeriods = @[@2];
    chart.volumeMovingAveragePeriods = @[@2];
    NSMutableArray *samples = [NSMutableArray arrayWithObject:NSNull.null];
    for (NSUInteger i = 1; i <= 3; i++) {
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:i];
        [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:DBL_MAX high:DBL_MAX low:DBL_MAX
                                                           close:DBL_MAX volume:DBL_MAX]];
    }
    chart.samples = samples;
    [chart showAnimation];
    XCTAssertTrue(isnan(FinancialAverageValue(chart, @"priceAverages", 1)));
    XCTAssertTrue(isfinite(FinancialAverageValue(chart, @"priceAverages", 2)));
    XCTAssertTrue(FinancialAverageValue(chart, @"volumeAverages", 3) >= DBL_MAX * 0.999999);
}

/// 后台历史回调在主线程合并，仍保留请求时正在浏览的 K 线。
- (void)testFinancialHistoryAcceptsBackgroundCompletion {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 260)];
    JHFinancialHistoryProbe *probe = [JHFinancialHistoryProbe new];
    chart.delegate = probe;
    NSArray<JHFinancialSample *> *samples = FinancialSamples(20);
    [chart resetWithSamples:[samples subarrayWithRange:NSMakeRange(10, 10)]];
    chart.visibleRange = NSMakeRange(0, 5);
    StartFinancialHistoryPan(chart, [JHFinancialTestPan new]);
    XCTAssertEqual(probe.requests, 1u);
    JHFinancialHistoryCompletion completion = probe.completion;
    XCTestExpectation *merged = [self expectationWithDescription:@"History reply was applied on the main queue"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        completion([samples subarrayWithRange:NSMakeRange(0, 10)], NO);
        dispatch_async(dispatch_get_main_queue(), ^{ [merged fulfill]; });
    });
    [self waitForExpectationsWithTimeout:2 handler:nil];
    XCTAssertEqualObjects(chart.samples, samples);
    XCTAssertTrue(NSEqualRanges(chart.visibleRange, NSMakeRange(10, 5)));
}

/// 全量缩小后仍画出同一组内不同蜡烛的最高、最低与成交量峰值。
- (void)testFinancialDenseViewKeepsCandleAndVolumeExtrema {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 320, 260)];
    chart.flatColor = UIColor.blueColor;
    const NSUInteger count = 1000;
    NSMutableArray *samples = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) {
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:i];
        [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:10 high:i == 101 ? 20 : 11
                                                          low:i == 102 ? 0 : 9 close:10 volume:i == 103 ? 100 : 2]];
    }
    chart.samples = samples;
    chart.visibleRange = NSMakeRange(0, 0);
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    UIEdgeInsets insets = chart.contentInsets;
    CGFloat slot = (chart.bounds.size.width - insets.left - insets.right) / count;
    CGFloat x = insets.left + 102.5 * slot;
    CGFloat height = chart.bounds.size.height - insets.top - insets.bottom;
    CGFloat priceBottom = insets.top + height * 0.76 - 10;
    CGFloat volumeBottom = chart.bounds.size.height - insets.bottom;
    CGFloat scale = chart.contentScaleFactor;
    XCTAssertTrue(LayerDrawsBlueAtScale(chart.layer, CGPointMake(x, insets.top + 10), scale));
    XCTAssertTrue(LayerDrawsBlueAtScale(chart.layer, CGPointMake(x, priceBottom - 10), scale));
    ChartPixel peak = PixelInChartLayer(chart.layer, CGPointMake(x, volumeBottom - height * 0.12));
    XCTAssertTrue(peak.blue > peak.red + 20);

    // 保持视口不变，末根高点进入最后一组的聚合缓存。
    CGFloat tailX = insets.left + 997.5 * slot;
    CGFloat tailY = insets.top + (priceBottom - insets.top) * 0.2;
    CGPoint tailWick = CGPointMake(tailX, tailY);
    XCTAssertFalse(LayerDrawsBlueAtScale(chart.layer, tailWick, scale));
    JHFinancialSample *last = samples.lastObject;
    JHFinancialSample *revision = [[JHFinancialSample alloc] initWithDate:last.date open:10 high:18 low:9 close:10 volume:3];
    XCTAssertTrue([chart upsertSample:revision]);
    [chart.layer displayIfNeeded];
    XCTAssertTrue(LayerDrawsBlueAtScale(chart.layer, tailWick, scale));
}

/// 密集窗口平移后，离开视口的极值不会留在价格和成交量轴域。
- (void)testFinancialDenseCandlesUpdateExtremaAtPanEdges {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    NSMutableArray<JHFinancialSample *> *samples = [FinancialSamples(1200) mutableCopy];
    samples[17] = [[JHFinancialSample alloc] initWithDate:samples[17].date open:10 high:6000 low:5 close:15 volume:5000];
    samples[1117] = [[JHFinancialSample alloc] initWithDate:samples[1117].date open:10 high:25 low:-20 close:15 volume:4000];
    [chart resetWithSamples:samples];
    chart.visibleRange = NSMakeRange(17, 1100);
    DrawFinancialLayers(chart);
    XCTAssertEqual([[chart valueForKey:@"priceMaximum"] doubleValue], 6000);
    XCTAssertEqual([[chart valueForKey:@"volumeMaximum"] doubleValue], 5000);
    chart.visibleRange = NSMakeRange(18, 1100);
    DrawFinancialLayers(chart);
    XCTAssertTrue([[chart valueForKey:@"priceMaximum"] doubleValue] < 6000);
    XCTAssertEqual([[chart valueForKey:@"priceMinimum"] doubleValue], -20);
    XCTAssertEqual([[chart valueForKey:@"volumeMaximum"] doubleValue], 4000);
    chart.visibleRange = NSMakeRange(17, 1100);
    DrawFinancialLayers(chart);
    XCTAssertEqual([[chart valueForKey:@"priceMaximum"] doubleValue], 6000);
    XCTAssertEqual([[chart valueForKey:@"volumeMaximum"] doubleValue], 5000);
}

/// 长历史的蜡烛摘要与独立逐根扫描一致，缩放、缺测和末根修订均不改变聚合结果。
- (void)testFinancialLongHistorySummariesPreserveOHLCAtBucketEdges {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 190, 260)];
    chart.style = JHFinancialChartStyleOHLC;
    NSArray<JHFinancialSample *> *samples = FinancialSamples(4201);
    NSMutableArray *input = [[samples subarrayWithRange:NSMakeRange(0, 4200)] mutableCopy];
    for (NSUInteger i = 29; i < input.count; i += 29) input[i] = NSNull.null;
    [chart resetWithSamples:input];
    [self waitForFinancialRebuild:chart];
    XCTAssertNotNil([chart valueForKey:@"barSummaries"]);

    typedef struct { double open, high, low, close, volume; } Bar;
    NSRange windows[] = {NSMakeRange(7, 2541), NSMakeRange(151, 3587), NSMakeRange(59, 4142)};
    for (NSUInteger window = 0; window < sizeof(windows) / sizeof(windows[0]); window++) {
        if (window == 2) {
            JHFinancialSample *revision = [[JHFinancialSample alloc] initWithDate:samples[4199].date open:45 high:90
                                                                              low:-12 close:19 volume:99999];
            XCTAssertTrue([chart upsertSample:revision]);
            XCTAssertTrue([chart upsertSample:samples.lastObject]);
        }
        chart.visibleRange = windows[window];
        DrawFinancialLayers(chart);
        NSUInteger stride = [[chart valueForKey:@"denseBarStride"] unsignedIntegerValue];
        NSData *cache = [chart valueForKey:@"denseBars"];
        NSUInteger count = JHFinancialBucketCount(chart.visibleRange, stride);
        XCTAssertEqual(cache.length, count * sizeof(Bar));
        if (cache.length != count * sizeof(Bar)) return;
        const Bar *bars = cache.bytes;
        NSArray *current = chart.samples;
        for (NSUInteger i = 0; i < count; i++) {
            NSRange range = JHFinancialBucketRange(chart.visibleRange, stride, i);
            Bar expected = {NAN, -INFINITY, INFINITY, NAN, 0};
            for (NSUInteger j = range.location; j < NSMaxRange(range); j++) {
                id value = current[j];
                if (![value isKindOfClass:JHFinancialSample.class]) continue;
                JHFinancialSample *sample = value;
                if (isnan(expected.open)) expected.open = sample.open;
                expected.close = sample.close;
                expected.high = fmax(expected.high, sample.high);
                expected.low = fmin(expected.low, sample.low);
                expected.volume = fmax(expected.volume, sample.volume);
            }
            XCTAssertEqual(bars[i].open, expected.open);
            XCTAssertEqual(bars[i].close, expected.close);
            XCTAssertEqual(bars[i].high, expected.high);
            XCTAssertEqual(bars[i].low, expected.low);
            XCTAssertEqual(bars[i].volume, expected.volume);
        }
    }
}

/// 密集视口前后平移和变更步长时，边缘极值与有效样本数和独立计算一致。
- (void)testFinancialDenseIndicatorBucketsMatchExactRangesAfterPan {
    JHFinancialIndicatorSeries *series = [JHFinancialIndicatorSeries new];
    for (NSUInteger i = 0; i < 529; i++) {
        [series updateTail:i % 17 == 0 ? NAN : sin(i * 0.31) replacing:NO];
    }
    NSRange windows[] = {NSMakeRange(4, 520), NSMakeRange(5, 520), NSMakeRange(3, 519),
                         NSMakeRange(72, 457), NSMakeRange(71, 458), NSMakeRange(18, 511),
                         NSMakeRange(18, 511)};
    NSUInteger strides[] = {31, 31, 31, 31, 31, 42, 42};
    for (NSUInteger w = 0; w < sizeof(windows) / sizeof(windows[0]); w++) {
        NSRange window = windows[w];
        NSUInteger stride = strides[w];
        if (w == 4 || w == 6) [series updateTail:2 + w replacing:YES];
        const JHFinancialExtrema *cached = [series denseExtremaInRange:window stride:stride];
        NSUInteger end = NSMaxRange(window);
        for (NSUInteger start = window.location, bucket = 0; start < end; bucket++) {
            NSUInteger length = MIN(stride - start % stride, end - start);
            JHFinancialExtrema expected = [series extremaInRange:NSMakeRange(start, length)];
            XCTAssertEqual(cached[bucket].low, expected.low);
            XCTAssertEqual(cached[bucket].high, expected.high);
            XCTAssertEqual(cached[bucket].lowIndex, expected.lowIndex);
            XCTAssertEqual(cached[bucket].highIndex, expected.highIndex);
            XCTAssertEqual(cached[bucket].valueCount, expected.valueCount);
            start += length;
        }
    }
}

/// 平移一根时复用共同的完整分组，首尾碎组由调用方补算。
- (void)testFinancialDenseBucketCacheMovesOnlyOverlappingCompleteBuckets {
    NSUInteger oldBuckets[] = {10, 20, 30, 40};
    NSMutableData *data = [NSMutableData dataWithBytes:oldBuckets length:sizeof(oldBuckets)];
    NSRange reusable = JHFinancialReuseBuckets(data, sizeof(NSUInteger), NSMakeRange(1, 38), NSMakeRange(11, 38), 10, NSNotFound);
    XCTAssertTrue(NSEqualRanges(reusable, NSMakeRange(1, 1)));
    XCTAssertEqual(((const NSUInteger *)data.bytes)[1], 30u);
}

/// 相邻趋势落在同一个密集组时，短暂反向的区间仍然保持断线。
- (void)testFinancialDenseSupertrendKeepsDirectionChanges {
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 350, 240)];
    NSMutableArray *samples = [NSMutableArray arrayWithCapacity:1000];
    for (NSUInteger i = 0; i < 1000; i++) {
        double price = (i >= 501 && i <= 503) ? 110 : 100;
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:1700000000 + i * 60];
        [samples addObject:[[JHFinancialSample alloc] initWithDate:date open:price high:price + 0.4
                                                              low:price - 0.4 close:price volume:1]];
    }
    chart.indicators = JHFinancialIndicatorSupertrend;
    [chart resetWithSamples:samples];
    chart.visibleRange = NSMakeRange(0, 0);
    JHFinancialIndicatorSeries *down = [FinancialIndicators(chart) seriesForLine:JHFinancialLineTrendDown];
    XCTAssertTrue(FinancialIndicatorCrossesIndex(chart, down, 490, 12));
    XCTAssertFalse(FinancialIndicatorCrossesIndex(chart, down, 502, 1));
    XCTAssertFalse(FinancialIndicatorCrossesIndex(chart, down, 502, 12));
}

/// 瀑布图的合计覆盖当时的累计值，后续增减继续从该值出发。
- (void)testWaterfallCumulativeTotalsAndConnectorsAcrossZero {
    JHObservedWaterfall *chart = [[JHObservedWaterfall alloc] initWithFrame:CGRectMake(0, 0, 350, 240)];
    chart.connectorY = [NSMutableArray array];
    chart.values = @[@12, @-5, @99, @-10, NSNull.null, @2, NSNull.null];
    NSMutableIndexSet *totals = [NSMutableIndexSet indexSetWithIndex:2];
    [totals addIndex:6];
    chart.totalIndexes = totals;
    chart.increaseColor = UIColor.greenColor;
    chart.decreaseColor = UIColor.redColor;
    chart.totalColor = UIColor.blueColor;
    [chart showAnimation];
    XCTAssertEqualObjects(chart.runningTotals, (@[@12, @7, @7, @-3, @-3, @-1, @-1]));
    DrawChart(chart);
    CGRect plot = UIEdgeInsetsInsetRect(chart.bounds, chart.contentInsets);
    CGFloat yAtSeven = plot.origin.y + plot.size.height / 3;
    XCTAssertEqual(chart.connectorY.count, 4u);
    XCTAssertEqualWithAccuracy(chart.connectorY[0].doubleValue, plot.origin.y, 0.001);
    XCTAssertEqualWithAccuracy(chart.connectorY[1].doubleValue, yAtSeven, 0.001);
    XCTAssertEqualWithAccuracy(chart.connectorY[2].doubleValue, yAtSeven, 0.001);
    [chart.layer displayIfNeeded];
    CGFloat slot = plot.size.width / 7;
    CGPoint subtotal = CGPointMake(plot.origin.x + 2.5 * slot, plot.origin.y + plot.size.height * (12.0 - 4) / 15);
    CGPoint crossing = CGPointMake(plot.origin.x + 3.5 * slot, plot.origin.y + plot.size.height * (12.0 + 1) / 15);
    CGPoint gap = CGPointMake(plot.origin.x + 4.5 * slot, crossing.y);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, subtotal));
    ChartPixel red = PixelInChartLayer(chart.layer, crossing);
    ChartPixel white = PixelInChartLayer(chart.layer, gap);
    XCTAssertTrue(red.red > 210 && red.green < 40);
    XCTAssertTrue(white.red > 210 && white.green > 210 && white.blue > 210);
}

/// 跳过非有限数和溢出步骤，刷新与清空后没有旧累计值。
- (void)testWaterfallRefreshHandlesOverflowAndAllZero {
    JHWaterfallChart *chart = [[JHWaterfallChart alloc] initWithFrame:CGRectMake(0, 0, 280, 190)];
    chart.values = @[@(DBL_MAX), @(DBL_MAX), @(NAN), @(-DBL_MAX)];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.runningTotals, (@[@(DBL_MAX), @(DBL_MAX), @(DBL_MAX), @0]));
    DrawChart(chart);
    chart.bounds = CGRectMake(0, 0, 350, 220);
    chart.values = @[@0, @0];
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertEqualObjects(chart.runningTotals, (@[@0, @0]));
    [chart clear];
    XCTAssertEqual(chart.runningTotals.count, 0u);
}

/// 密集瀑布图的短虚线与常规绘制一致，缺测仍会截断连线。
- (void)testDenseWaterfallConnectorsKeepGapAndNormalStroke {
    JHWaterfallChart *chart = [[JHWaterfallChart alloc] initWithFrame:CGRectMake(0, 0, 360, 230)];
    JHObservedWaterfall *reference = [[JHObservedWaterfall alloc] initWithFrame:chart.frame];
    reference.connectorY = [NSMutableArray array];
    NSMutableArray *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 240; i++) [values addObject:@(i % 2 == 0 ? 3 : -1)];
    values[111] = NSNull.null;
    for (JHWaterfallChart *sample in @[chart, reference]) {
        sample.values = values;
        sample.contentScaleFactor = 2;
        sample.xAndYLineColor = [UIColor.blackColor colorWithAlphaComponent:0.7];
        [sample showAnimation];
        [sample.layer displayIfNeeded];
    }
    XCTAssertEqual(reference.connectorY.count, 237u);
    XCTAssertEqualObjects(chart.runningTotals, reference.runningTotals);
    CGRect plot = UIEdgeInsetsInsetRect(chart.bounds, chart.contentInsets);
    CGFloat slot = plot.size.width / values.count;
    for (NSUInteger i = 99; i <= 121; i++) {
        CGFloat y = CGRectGetMaxY(plot) - plot.size.height * [chart.runningTotals[i - 1] doubleValue] / chart.runningTotals.lastObject.doubleValue;
        CGPoint point = CGPointMake(plot.origin.x + i * slot, y);
        ChartPixel expected = PixelInChartLayerAtScale(reference.layer, point, 2);
        ChartPixel actual = PixelInChartLayerAtScale(chart.layer, point, 2);
        XCTAssertEqualWithAccuracy(actual.red, expected.red, 4);
        XCTAssertEqualWithAccuracy(actual.green, expected.green, 4);
        XCTAssertEqualWithAccuracy(actual.blue, expected.blue, 4);
    }
}

/// 漏斗允许后续阶段扩大，零值保留整行空白而不挤压其他阶段。
- (void)testFunnelDrawsStageWidthsAndKeepsEmptyStagePositions {
    JHFunnelChart *chart = [[JHFunnelChart alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    chart.showsLabels = NO;
    chart.values = @[@100, @40, @60, @0, @20];
    chart.stageColors = @[UIColor.redColor, UIColor.blueColor, UIColor.greenColor, UIColor.blackColor, UIColor.blueColor];
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    XCTAssertFalse(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(221, 60)));
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(221, 81)));
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(150, 185)));
    ChartPixel zero = PixelInChartLayer(chart.layer, CGPointMake(150, 150));
    XCTAssertTrue(zero.red > 210 && zero.green > 210 && zero.blue > 210);
    chart.bounds = CGRectMake(0, 0, 420, 220);
    [chart setNeedsDisplay];
    [chart.layer displayIfNeeded];
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(210, 185)));
    XCTAssertFalse(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(150, 185)));
}

/// 两个梯形共边处按像素覆盖率合成，等色边缘不应显出底色。
- (void)testFunnelStageSeamsPreserveOpacityAtRetinaScales {
    for (NSNumber *scale in @[@2, @3]) {
        CGFloat pixel = 1 / scale.doubleValue;
        JHFunnelChart *chart = [[JHFunnelChart alloc] initWithFrame:CGRectMake(0, 0, 102, 100 + pixel)];
        chart.contentScaleFactor = scale.doubleValue;
        chart.contentInsets = UIEdgeInsetsZero;
        chart.backgroundColor = UIColor.whiteColor;
        chart.animationDuration = 0;
        chart.showsLabels = NO;
        chart.values = @[@2, @1];
        for (NSNumber *alpha in @[@1, @0.5]) {
            UIColor *fill = [UIColor colorWithWhite:0 alpha:alpha.doubleValue];
            chart.stageColors = @[fill, fill];
            [chart showAnimation];
            [chart.layer displayIfNeeded];
            ChartPixel seam = PixelInChartLayerAtScale(chart.layer, CGPointMake(51, 50 + pixel / 2), scale.doubleValue);
            ChartPixel inside = PixelInChartLayerAtScale(chart.layer, CGPointMake(51, 48), scale.doubleValue);
            XCTAssertEqualWithAccuracy(seam.red, 255 * (1 - alpha.doubleValue), 2);
            XCTAssertEqualWithAccuracy(seam.red, inside.red, 1);
        }
    }
}

/// 标签以第一阶段为起点计算比例，第一阶段为零时不会生成无穷或 NaN 百分比。
- (void)testFunnelShowsConversionOnlyWithAValidBaseline {
    JHObservedFunnel *chart = [[JHObservedFunnel alloc] initWithFrame:CGRectMake(0, 0, 340, 240)];
    chart.drawnLabels = [NSMutableArray array];
    chart.stageLabels = @[@"访客", @"下单", @"付款"];
    chart.values = @[@100, @25, @0];
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertTrue([chart.drawnLabels containsObject:@"100 · 100%"]);
    XCTAssertTrue([chart.drawnLabels containsObject:@"25 · 25%"]);
    XCTAssertTrue([chart.drawnLabels containsObject:@"0 · 0%"]);
    chart.values = @[@0, @25, @(NAN)];
    [chart.drawnLabels removeAllObjects];
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertTrue([chart.drawnLabels containsObject:@"25"]);
    XCTAssertTrue([chart.drawnLabels containsObject:@"—"]);
    for (NSString *label in chart.drawnLabels) XCTAssertFalse([label containsString:@"%"]);
    [chart clear];
    [chart.drawnLabels removeAllObjects];
    DrawChart(chart);
    XCTAssertEqual(chart.drawnLabels.count, 0u);
}

/// 提交相同数值时，标签开关或配色变化仍重新绘制。
- (void)testFunnelRepeatedDataStillUpdatesAppearance {
    JHFunnelChart *chart = [[JHFunnelChart alloc] initWithFrame:CGRectMake(0, 0, 340, 240)];
    chart.values = @[@100, @100];
    chart.stageColors = @[UIColor.blueColor, UIColor.blueColor];
    CGPoint rightSide = CGPointMake(285, 45);
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    XCTAssertFalse(LayerDrawsBlueAtPoint(chart.layer, rightSide));
    chart.showsLabels = NO;
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, rightSide));
    chart.stageColors = @[UIColor.redColor, UIColor.redColor];
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    ChartPixel red = PixelInChartLayer(chart.layer, rightSide);
    XCTAssertTrue(red.red > 210 && red.blue < 40);
}

/// 色段边界与指针都采用真实数值，50 落在表盘正上方。
- (void)testGaugeDrawsBandsAndNeedleOnTheSameScale {
    JHObservedGauge *chart = [[JHObservedGauge alloc] initWithFrame:CGRectMake(0, 0, 340, 260)];
    chart.drawnLabels = [NSMutableArray array];
    chart.value = 50;
    chart.unit = @"%";
    chart.needleColor = UIColor.blueColor;
    chart.trackColor = UIColor.grayColor;
    chart.bands = @[[[JHGaugeBand alloc] initWithUpperBound:40 color:UIColor.redColor],
                    [[JHGaugeBand alloc] initWithUpperBound:80 color:UIColor.greenColor]];
    [chart showAnimation];
    DisplayGauge(chart);
    XCTAssertTrue([chart.drawnLabels containsObject:@"0"]);
    XCTAssertTrue([chart.drawnLabels containsObject:@"100"]);
    XCTAssertTrue([chart.drawnLabels containsObject:@"50%"]);
    CGPoint center = chart.chartOrigin;
    CGFloat radius = center.y - chart.contentInsets.top - MAX(11, chart.yDescTextFontSize * 1.6);
    ChartPixel first = PixelInChartLayer(chart.layer, CGPointMake(center.x - radius, center.y));
    ChartPixel middle = PixelInChartLayer(chart.layer, CGPointMake(center.x, center.y - radius));
    ChartPixel last = PixelInChartLayer(chart.layer, CGPointMake(center.x + radius, center.y));
    XCTAssertTrue(first.red > 210 && first.green < 40);
    XCTAssertTrue(middle.green > 210 && middle.red < 40);
    XCTAssertTrue(last.red > 80 && last.red < 180 && abs(last.red - last.green) < 10);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(center.x, center.y - radius * 0.50)));
    chart.bounds = CGRectMake(0, 0, 480, 290);
    DisplayGauge(chart);
    XCTAssertTrue(chart.chartOrigin.x > center.x);
}

/// 读数已拆到子视图后，局部重绘也会显示新单位。
- (void)testGaugePartialRedrawUpdatesUnit {
    JHObservedGauge *chart = [[JHObservedGauge alloc] initWithFrame:CGRectMake(0, 0, 320, 260)];
    chart.drawnLabels = [NSMutableArray array];
    chart.unit = @"m";
    chart.value = 17;
    [chart showAnimation];
    DisplayGauge(chart);
    chart.value = 23;
    [chart showAnimation];
    DisplayGauge(chart);
    XCTAssertTrue([chart.drawnLabels containsObject:@"23m"]);

    [chart.drawnLabels removeAllObjects];
    chart.unit = @"km";
    [chart setNeedsDisplayInRect:CGRectInset(chart.bounds, 20, 20)];
    DisplayGauge(chart);
    XCTAssertTrue([chart.drawnLabels containsObject:@"23km"]);
}

/// 越界读数裁到端点，无效轴域或非有限读数不会生成旧指针。
- (void)testGaugeClampsReadingsAndClearsInvalidScale {
    JHObservedGauge *chart = [[JHObservedGauge alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
    chart.drawnLabels = [NSMutableArray array];
    chart.minimumValue = -20;
    chart.maximumValue = 40;
    chart.unit = @"°";
    chart.value = -80;
    [chart showAnimation];
    XCTAssertEqualWithAccuracy(chart.displayedValue, -20, 0.001);
    DisplayGauge(chart);
    XCTAssertTrue([chart.drawnLabels containsObject:@"-20°"]);
    chart.value = 65;
    [chart showAnimation];
    XCTAssertEqualWithAccuracy(chart.displayedValue, 40, 0.001);
    chart.value = NAN;
    [chart showAnimation];
    [chart.drawnLabels removeAllObjects];
    DisplayGauge(chart);
    XCTAssertTrue(isnan(chart.displayedValue));
    for (NSString *label in chart.drawnLabels) XCTAssertFalse([label containsString:@"°"]);
    chart.maximumValue = -20;
    [chart showAnimation];
    [chart.drawnLabels removeAllObjects];
    DisplayGauge(chart);
    XCTAssertEqual(chart.drawnLabels.count, 0u);
    XCTAssertNil([[JHGaugeBand alloc] initWithUpperBound:INFINITY color:UIColor.redColor]);
}

/// 只更新读数时复用表盘，刻度或范围变化后重绘静态表盘。
- (void)testGaugeReadingUpdatesReuseDialUntilScaleChanges {
    JHObservedGauge *chart = [[JHObservedGauge alloc] initWithFrame:CGRectMake(0, 0, 360, 270)];
    chart.drawnLabels = [NSMutableArray array];
    chart.unit = @"%";
    chart.needleColor = UIColor.blueColor;
    chart.value = 50;
    [chart showAnimation];
    DisplayGauge(chart);
    XCTAssertTrue([chart.drawnLabels containsObject:@"100"]);
    XCTAssertNil(chart.subviews.firstObject);
    CGPoint oldNeedlePoint = CGPointMake(chart.chartOrigin.x, chart.chartOrigin.y - 30);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, oldNeedlePoint));

    [chart.drawnLabels removeAllObjects];
    chart.value = 75;
    [chart showAnimation];
    DisplayGauge(chart);
    UIView *readout = chart.subviews.firstObject;
    XCTAssertNotNil(readout);
    XCTAssertTrue([chart.drawnLabels containsObject:@"75%"]);
    XCTAssertFalse(LayerDrawsBlueAtPoint(chart.layer, oldNeedlePoint));

    [chart.drawnLabels removeAllObjects];
    chart.value = 80;
    [chart showAnimation];
    DisplayGauge(chart);
    XCTAssertEqual(chart.subviews.firstObject, readout);
    XCTAssertEqualObjects(chart.drawnLabels, (@[@"80%"]));

    chart.value = NAN;
    [chart showAnimation];
    XCTAssertTrue(readout.hidden);
    chart.value = 75;
    [chart showAnimation];
    XCTAssertFalse(readout.hidden);
    XCTAssertEqual(chart.subviews.firstObject, readout);

    [chart.drawnLabels removeAllObjects];
    chart.maximumValue = 120;
    [chart showAnimation];
    DisplayGauge(chart);
    XCTAssertTrue([chart.drawnLabels containsObject:@"120"]);
    XCTAssertTrue([chart.drawnLabels containsObject:@"75%"]);
}

/// 进度按时间宽度绘制，依赖线连接前置任务的实际结束位置与后置任务。
- (void)testGanttRendersProgressAndFinishToStartDependencies {
    JHGanttChart *chart = [[JHGanttChart alloc] initWithFrame:CGRectMake(0, 0, 360, 250)];
    chart.progressColor = UIColor.blueColor;
    chart.taskColor = UIColor.redColor;
    chart.dependencyColor = UIColor.greenColor;
    NSDate *zero = [NSDate dateWithTimeIntervalSince1970:0];
    NSDate *four = [zero dateByAddingTimeInterval:4 * 3600], *six = [zero dateByAddingTimeInterval:6 * 3600];
    NSDate *ten = [zero dateByAddingTimeInterval:10 * 3600];
    chart.tasks = @[[[JHGanttTask alloc] initWithTitle:@"A" startDate:zero endDate:four progress:0.5],
                    [[JHGanttTask alloc] initWithTitle:@"B" startDate:six endDate:ten progress:0.25],
                    [[JHGanttTask alloc] initWithTitle:@"Done" startDate:ten endDate:ten progress:1]];
    NSMutableIndexSet *sources = [NSMutableIndexSet indexSetWithIndex:0];
    [sources addIndex:1];
    [sources addIndex:9];
    chart.predecessorsByTaskIndex = @{@1: sources};
    [chart showAnimation];
    [sources removeAllIndexes]; // 已显示的依赖关系取自快照。
    [chart.layer displayIfNeeded];
    CGPoint completed = GanttPoint(chart, 0.10, 0), pending = GanttPoint(chart, 0.30, 0);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, completed));
    ChartPixel uncompleted = PixelInChartLayer(chart.layer, pending);
    XCTAssertTrue(uncompleted.red > 210 && uncompleted.blue < 40);
    ChartPixel connector = PixelInChartLayer(chart.layer, GanttPoint(chart, 0.5, 0.5));
    XCTAssertTrue(connector.green > connector.red + 35);
    XCTAssertEqual([chart taskIndexAtPoint:pending], 0u);
    XCTAssertEqual([chart taskIndexAtPoint:GanttPoint(chart, 0.5, 1)], NSNotFound);
    XCTAssertEqual([chart taskIndexAtPoint:GanttPoint(chart, 0.7, 1)], 1u);
    CGPoint milestone = GanttPoint(chart, 1, 2);
    XCTAssertEqual([chart taskIndexAtPoint:milestone], 2u);
    XCTAssertEqual([chart taskIndexAtPoint:CGPointMake(milestone.x - 4, milestone.y + 4)], NSNotFound);
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(milestone.x + 3, milestone.y)));
}

/// 单个里程碑有非零坐标域，尺寸变化更新命中位置，清空后不会命中旧任务。
- (void)testGanttMilestoneReprojectsAfterResizeAndClear {
    NSDate *day = [NSDate dateWithTimeIntervalSince1970:0];
    JHGanttChart *chart = [[JHGanttChart alloc] initWithFrame:CGRectZero];
    chart.tasks = @[[[JHGanttTask alloc] initWithTitle:@"Done" startDate:day endDate:day progress:1]];
    [chart showAnimation];
    XCTAssertEqual([chart taskIndexAtPoint:CGPointZero], NSNotFound);
    chart.frame = CGRectMake(0, 0, 320, 200);
    DrawChart(chart);
    CGPoint original = GanttPoint(chart, 0.5, 0);
    XCTAssertEqual([chart taskIndexAtPoint:original], 0u);
    chart.frame = CGRectMake(0, 0, 460, 240);
    DrawChart(chart);
    CGPoint resized = GanttPoint(chart, 0.5, 0);
    XCTAssertTrue(resized.x > original.x);
    XCTAssertEqual([chart taskIndexAtPoint:resized], 0u);
    XCTAssertEqual([chart taskIndexAtPoint:original], NSNotFound);
    [chart clear];
    XCTAssertEqual([chart taskIndexAtPoint:resized], NSNotFound);
}

/// 任务改变时刷新行与依赖的投影，复用范围未变的日期刻度。
- (void)testGanttSameDateRangeUpdatesTaskFramesAndReusesTicks {
    JHGanttChart *chart = [[JHGanttChart alloc] initWithFrame:CGRectMake(0, 0, 360, 220)];
    NSDate *first = [NSDate dateWithTimeIntervalSince1970:0];
    NSDate *middle = [first dateByAddingTimeInterval:3600];
    NSDate *last = [first dateByAddingTimeInterval:7200];
    JHGanttTask *early = [[JHGanttTask alloc] initWithTitle:@"Early" startDate:first endDate:middle progress:0];
    JHGanttTask *late = [[JHGanttTask alloc] initWithTitle:@"Late" startDate:middle endDate:last progress:0];
    chart.tasks = @[early, late];
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    NSArray *ticks = [chart valueForKey:@"renderedTicks"];
    CGPoint previous = GanttPoint(chart, 0.25, 0);
    XCTAssertEqual([chart taskIndexAtPoint:previous], 0u);

    chart.tasks = @[late, early];
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    XCTAssertEqual([chart valueForKey:@"renderedTicks"], ticks);
    XCTAssertEqual([chart taskIndexAtPoint:previous], NSNotFound);
    XCTAssertEqual([chart taskIndexAtPoint:GanttPoint(chart, 0.75, 0)], 0u);
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = @"'custom'HH";
    chart.dateFormatter = formatter;
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    XCTAssertTrue([[[chart valueForKey:@"renderedTicks"] firstObject] hasPrefix:@"custom"]);
}

/// 起止时间与进度校验使用同一个公开初始化入口。
- (void)testGanttTaskRejectsReversedDatesAndInvalidProgress {
    NSDate *start = [NSDate dateWithTimeIntervalSince1970:0], *end = [start dateByAddingTimeInterval:60];
    XCTAssertNil([[JHGanttTask alloc] initWithTitle:@"A" startDate:end endDate:start progress:0.5]);
    XCTAssertNil([[JHGanttTask alloc] initWithTitle:@"A" startDate:start endDate:end progress:1.01]);
    XCTAssertNil([[JHGanttTask alloc] initWithTitle:@"A" startDate:start endDate:end progress:NAN]);
    XCTAssertNotNil([[JHGanttTask alloc] initWithTitle:@"A" startDate:start endDate:end progress:0]);
}

/// 矩形面积由累计权重决定，命中返回叶子，限制深度后返回相应的父节点。
- (void)testHierarchyTreemapAllocatesAreasAndSelectsTheDeepestNode {
    JHHierarchyNode *large = [[JHHierarchyNode alloc] initWithTitle:@"Large" weight:2];
    JHHierarchyNode *small = [[JHHierarchyNode alloc] initWithTitle:@"Small" weight:1];
    JHHierarchyNode *branch = [[JHHierarchyNode alloc] initWithTitle:@"Branch" children:@[small, large]];
    JHHierarchyNode *leaf = [[JHHierarchyNode alloc] initWithTitle:@"Leaf" weight:1];
    JHHierarchyChart *chart = [[JHHierarchyChart alloc] initWithFrame:CGRectMake(0, 0, 312, 212)];
    chart.root = [[JHHierarchyNode alloc] initWithTitle:@"Root" children:@[leaf, branch]];
    chart.groupColors = @[UIColor.blueColor, UIColor.redColor];
    chart.showsLabels = NO;
    [chart showAnimation];
    XCTAssertEqualWithAccuracy(chart.root.weight, 4, 0.001);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(45, 90)] == large);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(190, 90)] == small);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(228, 90)] == small);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(235, 90)] == leaf);
    XCTAssertNil([chart nodeAtPoint:CGPointMake(2, 90)]);
    [chart.layer displayIfNeeded];
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(228, 90)));
    ChartPixel red = PixelInChartLayer(chart.layer, CGPointMake(235, 90));
    XCTAssertTrue(red.red > 210 && red.blue < 40);

    chart.maximumDepth = 1;
    [chart showAnimation];
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(45, 90)] == branch);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(190, 90)] == branch);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(270, 90)] == leaf);
}

/// 旭日图的后代扇区被限制在父节点范围内，单独的叶子不会占用外圈。
- (void)testHierarchySunburstSharesAngularRangesAndKeepsOuterRingGaps {
    JHHierarchyNode *large = [[JHHierarchyNode alloc] initWithTitle:@"Large" weight:2];
    JHHierarchyNode *small = [[JHHierarchyNode alloc] initWithTitle:@"Small" weight:1];
    JHHierarchyNode *branch = [[JHHierarchyNode alloc] initWithTitle:@"Branch" children:@[large, small]];
    JHHierarchyNode *leaf = [[JHHierarchyNode alloc] initWithTitle:@"Leaf" weight:1];
    JHHierarchyChart *chart = [[JHHierarchyChart alloc] initWithFrame:CGRectMake(0, 0, 250, 250)];
    chart.root = [[JHHierarchyNode alloc] initWithTitle:@"Root" children:@[branch, leaf]];
    chart.style = JHHierarchyChartStyleSunburst;
    chart.showsLabels = NO;
    chart.groupColors = @[UIColor.blueColor, UIColor.redColor];
    [chart showAnimation];
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(125, 125)] == chart.root);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(175, 125)] == branch);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(225, 125)] == large);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(55, 195)] == small);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(90, 90)] == leaf);
    XCTAssertNil([chart nodeAtPoint:CGPointMake(55, 55)]);
    [chart.layer displayIfNeeded];
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(225, 125)));
    ChartPixel empty = PixelInChartLayer(chart.layer, CGPointMake(55, 55));
    XCTAssertTrue(empty.red > 210 && empty.green > 210 && empty.blue > 210);
}

/// 零权重与无效输入不生成图形，布局变化后命中区域会更新。
- (void)testHierarchyHandlesInvalidWeightsAndRebuildsAfterResize {
    XCTAssertNil([[JHHierarchyNode alloc] initWithTitle:@"Negative" weight:-1]);
    XCTAssertNil([[JHHierarchyNode alloc] initWithTitle:@"Invalid" weight:INFINITY]);
    JHHierarchyNode *huge = [[JHHierarchyNode alloc] initWithTitle:@"Huge" weight:DBL_MAX];
    XCTAssertNil(([[JHHierarchyNode alloc] initWithTitle:@"Overflow" children:@[huge, huge]]));
    JHHierarchyNode *empty = [[JHHierarchyNode alloc] initWithTitle:@"Empty" weight:0];
    JHHierarchyNode *visible = [[JHHierarchyNode alloc] initWithTitle:@"Visible" weight:1];
    JHHierarchyChart *chart = [[JHHierarchyChart alloc] initWithFrame:CGRectZero];
    chart.root = [[JHHierarchyNode alloc] initWithTitle:@"Root" children:@[empty, visible]];
    [chart showAnimation];
    XCTAssertNil([chart nodeAtPoint:CGPointMake(20, 20)]);
    chart.frame = CGRectMake(0, 0, 240, 180);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(20, 20)] == visible);
    chart.bounds = CGRectMake(0, 0, 360, 260);
    XCTAssertTrue([chart nodeAtPoint:CGPointMake(300, 240)] == visible);
    chart.root = empty;
    [chart showAnimation];
    XCTAssertNil([chart nodeAtPoint:CGPointMake(20, 20)]);
    [chart clear];
    XCTAssertNil([chart nodeAtPoint:CGPointMake(300, 240)]);
}

/// 流带共享同一比例，极大的输入无需相加为一条无限宽的流带。
- (void)testSankeyWidthsStayProportionalAtBothEnds {
    JHSankeyChart *chart = [[JHSankeyChart alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
    chart.contentInsets = UIEdgeInsetsMake(10, 10, 10, 10);
    chart.nodeTitles = @[@"Larger", @"Smaller", @"Destination"];
    chart.links = @[[[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:2 value:DBL_MAX],
                    [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:2 value:DBL_MAX / 3]];
    chart.nodeColors = @[UIColor.blueColor, UIColor.redColor, UIColor.greenColor];
    [chart showAnimation];
    XCTAssertEqual(chart.layoutError, JHSankeyLayoutErrorNone);
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointMake(15, 75)], 0u);
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointMake(15, 185)], 1u);
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointMake(302, 110)], 2u);
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointMake(160, 75)], NSNotFound);

    for (NSNumber *column in @[@26, @160, @294]) {
        NSUInteger rows[2] = {0, 0};
        for (NSUInteger y = 0; y < 220; y++) {
            NSUInteger link = [chart linkIndexAtPoint:CGPointMake(column.doubleValue, y + 0.5)];
            if (link < 2) rows[link]++;
        }
        XCTAssertTrue(rows[1] > 0);
        XCTAssertEqualWithAccuracy(rows[0] / (double)rows[1], 3, 0.12);
    }
    [chart.layer displayIfNeeded];
    ChartPixel flow = PixelInChartLayer(chart.layer, CGPointMake(160, 80));
    XCTAssertTrue(flow.blue > flow.red + 60);
}

/// 验证分块后的半透明连带顺序、原始点击索引和仅改标签后的几何复用。
- (void)testDenseSankeyTilesMatchVectorRibbonsAndOriginalIndexes {
    NSMutableArray *titles = [NSMutableArray array], *links = [NSMutableArray array];
    NSUInteger columnCount = 25;
    for (NSUInteger i = 0; i < columnCount * 2; i++) [titles addObject:[NSString stringWithFormat:@"%lu", (unsigned long)i]];
    for (NSUInteger source = 0; source < columnCount; source++) {
        for (NSUInteger target = 0; target < columnCount; target++) {
            [links addObject:[[JHSankeyLink alloc] initWithSourceIndex:source targetIndex:target + columnCount
                                                               value:1 + (source + target) % 7]];
        }
    }
    NSMutableArray<JHObservedSankey *> *charts = [NSMutableArray array];
    for (NSNumber *reference in @[@YES, @NO]) {
        JHObservedSankey *chart = [[JHObservedSankey alloc] initWithFrame:CGRectMake(0, 0, 360, 300)];
        chart.contentScaleFactor = 2;
        chart.usesVectorReference = reference.boolValue;
        chart.nodeTitles = titles;
        chart.links = links;
        chart.nodeColors = @[UIColor.redColor, UIColor.blueColor, UIColor.greenColor];
        [chart showAnimation];
        [chart.layer displayIfNeeded];
        [charts addObject:chart];
    }
    JHObservedSankey *vector = charts[0], *tiled = charts[1];
    if (NSProcessInfo.processInfo.activeProcessorCount >= 2) XCTAssertTrue(tiled.paintedTiles);
    CGPoint points[] = {CGPointMake(120, 85), CGPointMake(120, 150), CGPointMake(180, 150),
                       CGPointMake(240, 150), CGPointMake(205, 190), CGPointMake(165, 118)};
    for (NSUInteger i = 0; i < sizeof(points) / sizeof(*points); i++) {
        ChartPixel expected = PixelInChartLayerAtScale(vector.layer, points[i], 2);
        ChartPixel actual = PixelInChartLayerAtScale(tiled.layer, points[i], 2);
        XCTAssertEqualWithAccuracy(actual.red, expected.red, 8);
        XCTAssertEqualWithAccuracy(actual.green, expected.green, 8);
        XCTAssertEqualWithAccuracy(actual.blue, expected.blue, 8);
        XCTAssertEqual([tiled linkIndexAtPoint:points[i]], [vector linkIndexAtPoint:points[i]]);
    }
    NSArray *geometry = [tiled valueForKey:@"ribbons"];
    titles[0] = @"Updated";
    tiled.nodeTitles = titles;
    [tiled showAnimation];
    XCTAssertEqual([tiled valueForKey:@"ribbons"], geometry);
}

/// 拓扑层次按连接方向确定，节点点击仍对应原始索引。
- (void)testSankeyTopologicalColumnsAndResizePreserveIndexes {
    JHSankeyChart *chart = [[JHSankeyChart alloc] initWithFrame:CGRectZero];
    chart.contentInsets = UIEdgeInsetsMake(10, 10, 10, 10);
    chart.nodeTitles = @[@"Terminal", @"Source", @"Relay", @"Unused"];
    chart.links = @[[[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:2 value:6],
                    [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:0 value:4]];
    [chart showAnimation];
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointZero], NSNotFound);
    chart.bounds = CGRectMake(0, 0, 320, 220);
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointMake(15, 110)], 1u);
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointMake(160, 110)], 2u);
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointMake(301, 110)], 0u);
    XCTAssertEqual([chart linkIndexAtPoint:CGPointMake(80, 110)], 0u);
    XCTAssertEqual([chart linkIndexAtPoint:CGPointMake(240, 110)], 1u);
    chart.bounds = CGRectMake(0, 0, 440, 220);
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointMake(220, 110)], 2u);
    XCTAssertEqual([chart nodeIndexAtPoint:CGPointMake(160, 110)], NSNotFound);
}

/// 有环图和越界连线不会保留之前的流带，提交有效数据后可以继续绘制。
- (void)testSankeyRejectsCyclesAndInvalidLinksThenRecovers {
    XCTAssertNil([[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:0 value:1]);
    XCTAssertNil([[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:1 value:0]);
    JHSankeyChart *chart = [[JHSankeyChart alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
    chart.nodeTitles = @[@"Source", @"Destination"];
    JHSankeyLink *forward = [[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:1 value:12];
    chart.links = @[forward];
    [chart showAnimation];
    CGPoint center = CGPointMake(160, 110);
    XCTAssertEqual([chart linkIndexAtPoint:center], 0u);
    chart.links = @[forward, [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:0 value:8]];
    [chart showAnimation];
    XCTAssertEqual(chart.layoutError, JHSankeyLayoutErrorCycle);
    XCTAssertEqual([chart linkIndexAtPoint:center], NSNotFound);
    chart.links = @[[[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:7 value:1]];
    [chart showAnimation];
    XCTAssertEqual(chart.layoutError, JHSankeyLayoutErrorInvalidLink);
    XCTAssertEqual([chart linkIndexAtPoint:center], NSNotFound);
    chart.links = @[forward];
    [chart showAnimation];
    XCTAssertEqual(chart.layoutError, JHSankeyLayoutErrorNone);
    XCTAssertEqual([chart linkIndexAtPoint:center], 0u);
}

/// GeoJSON 编号、孔洞和互不相邻的多边形部件同时参与绘制和选区。
- (void)testMapColorsAndHitTestingRespectHolesAndMultiPolygons {
    NSDictionary *a = MapTestFeature(@"A", @"Polygon", @[MapTestRing(0, 0, 4, 4), MapTestRing(1, 1, 3, 3)]);
    NSDictionary *b = MapTestFeature(@2, @"MultiPolygon", @[@[MapTestRing(4, 0, 6, 2)], @[MapTestRing(7, 0, 8, 1)]]);
    NSDictionary *missing = MapTestFeature(@"C", @"Polygon", @[MapTestRing(4, 2, 6, 4)]);
    NSError *error = nil;
    NSArray<JHMapRegion *> *regions = [JHMapRegion regionsFromGeoJSONData:MapTestData(@[a, b, missing])
                                                      identifierProperty:nil error:&error];
    XCTAssertNil(error);
    XCTAssertEqual(regions.count, 3u);
    XCTAssertEqualObjects(regions[1].identifier, @"2");
    JHMapChart *chart = [[JHMapChart alloc] initWithFrame:CGRectMake(0, 0, 400, 200)];
    chart.contentInsets = UIEdgeInsetsZero;
    chart.showsLegend = NO;
    chart.showsLabels = NO;
    chart.projection = JHMapChartProjectionEquirectangular;
    chart.regions = regions;
    chart.valuesByRegion = @{@"A": @1, @"2": @9, @"Unlisted": @1000};
    chart.minimumColor = UIColor.blueColor;
    chart.maximumColor = UIColor.redColor;
    chart.missingColor = UIColor.greenColor;
    [chart showAnimation];

    XCTAssertTrue([chart regionAtPoint:CGPointMake(25, 175)] == regions[0]);
    XCTAssertNil([chart regionAtPoint:CGPointMake(100, 100)]);
    XCTAssertTrue([chart regionAtPoint:CGPointMake(250, 160)] == regions[1]);
    XCTAssertTrue([chart regionAtPoint:CGPointMake(375, 175)] == regions[1]);
    XCTAssertNil([chart regionAtPoint:CGPointMake(325, 175)]);
    [chart.layer displayIfNeeded];
    XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(25, 175)));
    ChartPixel red = PixelInChartLayer(chart.layer, CGPointMake(375, 175));
    ChartPixel green = PixelInChartLayer(chart.layer, CGPointMake(250, 40));
    ChartPixel hole = PixelInChartLayer(chart.layer, CGPointMake(100, 100));
    XCTAssertTrue(red.red > 215 && red.blue < 40);
    XCTAssertTrue(green.green > 215 && green.red < 40);
    XCTAssertTrue(hole.red > 215 && hole.green > 215 && hole.blue > 215);
    chart.bounds = CGRectMake(0, 0, 500, 200);
    XCTAssertNil([chart regionAtPoint:CGPointMake(25, 175)]);
    XCTAssertTrue([chart regionAtPoint:CGPointMake(75, 175)] == regions[0]);
    [chart clear];
    XCTAssertNil([chart regionAtPoint:CGPointMake(75, 175)]);
}

/// 密集地图遮罩与同形状矢量地图的孔洞、边线、透明叠加和缩放结果一致。
- (void)testDenseMapCoverageMatchesVectorPainting {
    NSMutableArray<JHMapChart *> *maps = [NSMutableArray array];
    for (NSArray *ring in @[MapTestRing(0, 0, 8, 8), MapTestDenseRing()]) {
        NSDictionary *base = MapTestFeature(@"A", @"Polygon", @[ring, MapTestRing(2, 2, 5, 5)]);
        NSDictionary *overlap = MapTestFeature(@"B", @"Polygon", @[MapTestRing(4, 1, 7, 3)]);
        JHMapChart *map = [[JHMapChart alloc] initWithFrame:CGRectMake(0, 0, 200, 200)];
        map.contentScaleFactor = 2;
        map.contentInsets = UIEdgeInsetsZero;
        map.projection = JHMapChartProjectionEquirectangular;
        map.showsLegend = NO;
        map.showsLabels = NO;
        map.minimumColor = [UIColor.blueColor colorWithAlphaComponent:0.5];
        map.maximumColor = [UIColor.redColor colorWithAlphaComponent:0.5];
        map.borderColor = [UIColor.greenColor colorWithAlphaComponent:0.5];
        map.valuesByRegion = @{@"A": @0, @"B": @1};
        map.regions = [JHMapRegion regionsFromGeoJSONData:MapTestData(@[base, overlap]) identifierProperty:nil error:NULL];
        [map showAnimation];
        [map.layer displayIfNeeded];
        [maps addObject:map];
    }
    JHMapChart *vector = maps[0], *cached = maps[1];
    XCTAssertEqualWithAccuracy([[cached valueForKey:@"maskScale"] doubleValue], 2, 0.001);
    for (NSUInteger stage = 0; stage < 2; stage++) {
        CGFloat offset = stage * 20;
        CGPoint positions[] = {CGPointMake(25 + offset, 175), CGPointMake(75 + offset, 125),
                               CGPointMake(150 + offset, 150), CGPointMake(50 + offset, 125),
                               CGPointMake(145 + offset, 80)};
        for (NSUInteger i = 0; i < sizeof(positions) / sizeof(*positions); i++) {
            ChartPixel expected = PixelInChartLayerAtScale(vector.layer, positions[i], 2);
            ChartPixel actual = PixelInChartLayerAtScale(cached.layer, positions[i], 2);
            XCTAssertEqualWithAccuracy(actual.red, expected.red, 4);
            XCTAssertEqualWithAccuracy(actual.green, expected.green, 4);
            XCTAssertEqualWithAccuracy(actual.blue, expected.blue, 4);
        }
        XCTAssertNil([cached regionAtPoint:positions[1]]);
        XCTAssertEqualObjects([cached regionAtPoint:positions[2]].identifier, @"B");
        if (stage == 0) {
            for (JHMapChart *map in maps) {
                map.bounds = CGRectMake(0, 0, 240, 200);
                map.valuesByRegion = @{@"A": @1, @"B": @0};
                [map showAnimation];
                [map.layer displayIfNeeded];
            }
        }
    }
}

/// 明确报告错误的 GeoJSON 结构、标识冲突和无效坐标。
- (void)testMapParserRejectsInvalidFeaturesAndUsesCustomIdentifiers {
    NSError *error = nil;
    NSData *text = [@"{}" dataUsingEncoding:NSUTF8StringEncoding];
    XCTAssertNil([JHMapRegion regionsFromGeoJSONData:text identifierProperty:nil error:&error]);
    XCTAssertEqualObjects(error.domain, JHMapChartErrorDomain);
    XCTAssertEqual(error.code, JHMapChartErrorInvalidGeoJSON);

    NSDictionary *feature = MapTestFeature(@"A", @"Polygon", @[MapTestRing(1, 1, 2, 2)]);
    NSData *duplicate = MapTestData(@[feature, feature]);
    XCTAssertNil([JHMapRegion regionsFromGeoJSONData:duplicate identifierProperty:@"code" error:&error]);
    XCTAssertEqual(error.code, JHMapChartErrorInvalidIdentifier);
    NSData *valid = MapTestData(@[feature]);
    error = nil;
    NSArray<JHMapRegion *> *regions = [JHMapRegion regionsFromGeoJSONData:valid identifierProperty:@"code" error:&error];
    XCTAssertNil(error);
    XCTAssertEqualObjects(regions.firstObject.identifier, @"A");
    NSData *badRing = MapTestData(@[MapTestFeature(@"B", @"Polygon", @[@[@[@0, @0], @[@2, @0], @[@2, @3], @[@1, @1]]])]);
    XCTAssertNil([JHMapRegion regionsFromGeoJSONData:badRing identifierProperty:nil error:&error]);
    XCTAssertEqual(error.code, JHMapChartErrorInvalidGeometry);
    NSData *badLongitude = MapTestData(@[MapTestFeature(@"C", @"Polygon", @[MapTestRing(180, 0, 181, 2)])]);
    XCTAssertNil([JHMapRegion regionsFromGeoJSONData:badLongitude identifierProperty:nil error:&error]);
    XCTAssertEqual(error.code, JHMapChartErrorInvalidGeometry);
}

/// 低于或高于固定色域时使用端点颜色，分区文字随背景深浅使用反差色。
- (void)testMapClampsLegendDomainAndKeepsLabelsReadable {
    NSDictionary *a = MapTestFeature(@"A", @"Polygon", @[MapTestRing(0, 0, 4, 4)]);
    NSDictionary *b = MapTestFeature(@"B", @"Polygon", @[MapTestRing(4, 0, 8, 4)]);
    JHObservedMap *chart = [[JHObservedMap alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    chart.drawnTextColors = [NSMutableDictionary dictionary];
    chart.regions = [JHMapRegion regionsFromGeoJSONData:MapTestData(@[a, b]) identifierProperty:nil error:NULL];
    chart.projection = JHMapChartProjectionEquirectangular;
    chart.minimumColor = UIColor.whiteColor;
    chart.maximumColor = UIColor.blackColor;
    chart.colorDomain = @[@0, @100];
    chart.valuesByRegion = @{@"A": @-40, @"B": @150};
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertEqualObjects(chart.drawnTextColors[@"A"], UIColor.blackColor);
    XCTAssertEqualObjects(chart.drawnTextColors[@"B"], UIColor.whiteColor);
    XCTAssertNotNil(chart.drawnTextColors[@"0"]);
    XCTAssertNotNil(chart.drawnTextColors[@"100"]);
    XCTAssertNil(chart.drawnTextColors[@"150"]);
}

/// 更换投影会改变纬线位置，已拆分的跨日界线区域不会被错误连到地图中央。
- (void)testMapProjectionsAndSplitAntimeridianShapes {
    NSDictionary *south = MapTestFeature(@"South", @"Polygon", @[MapTestRing(0, 0, 20, 50)]);
    NSDictionary *north = MapTestFeature(@"North", @"Polygon", @[MapTestRing(0, 50, 20, 70)]);
    JHMapChart *chart = [[JHMapChart alloc] initWithFrame:CGRectMake(0, 0, 210, 350)];
    chart.contentInsets = UIEdgeInsetsZero;
    chart.showsLegend = NO;
    chart.regions = [JHMapRegion regionsFromGeoJSONData:MapTestData(@[south, north]) identifierProperty:nil error:NULL];
    chart.projection = JHMapChartProjectionEquirectangular;
    [chart showAnimation];
    CGPoint betweenProjections = CGPointMake(105, 120);
    XCTAssertEqualObjects([chart regionAtPoint:betweenProjections].identifier, @"South");
    chart.projection = JHMapChartProjectionMercator;
    [chart showAnimation];
    XCTAssertEqualObjects([chart regionAtPoint:betweenProjections].identifier, @"North");

    NSDictionary *islands = MapTestFeature(@"Split", @"MultiPolygon", @[@[MapTestRing(-180, -10, -170, 10)],
                                                                         @[MapTestRing(170, -10, 180, 10)]]);
    chart.bounds = CGRectMake(0, 0, 360, 180);
    chart.projection = JHMapChartProjectionEquirectangular;
    chart.regions = [JHMapRegion regionsFromGeoJSONData:MapTestData(@[islands]) identifierProperty:nil error:NULL];
    [chart showAnimation];
    XCTAssertEqualObjects([chart regionAtPoint:CGPointMake(5, 90)].identifier, @"Split");
    XCTAssertEqualObjects([chart regionAtPoint:CGPointMake(355, 90)].identifier, @"Split");
    XCTAssertNil([chart regionAtPoint:CGPointMake(180, 90)]);
}

/// X 无效的点既不绘制，也不改变其余点的尺寸与轴域。
- (void)testScatterInvalidXDoesNotAffectYAxisOrPointSize {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    chart.xLineDataArray = @[@0, @1, @2];
    NSArray *points = @[[NSValue valueWithCGPoint:CGPointMake(1, 1)], [NSValue valueWithCGPoint:CGPointMake(2, 2)]];
    chart.valueDataArray = points;
    [chart showAnimation];
    CALayer *layer = [chart valueForKey:@"pointsLayer"];
    CAShapeLayer *last = (CAShapeLayer *)layer.sublayers.lastObject;
    CGRect expected = CGPathGetPathBoundingBox(last.path);
    chart.valueDataArray = [points arrayByAddingObject:[NSValue valueWithCGPoint:CGPointMake(NAN, 1000000)]];
    [chart showAnimation];
    layer = [chart valueForKey:@"pointsLayer"];
    last = (CAShapeLayer *)layer.sublayers.lastObject;
    XCTAssertEqual(layer.sublayers.count, 2u);
    XCTAssertTrue(CGRectEqualToRect(CGPathGetPathBoundingBox(last.path), expected));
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

/// 大量散点仍有实际的绘制内容，刷新为空会移除画布。
- (void)testDenseScatterPaintsOneLayerAndClears {
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    scatter.xLineDataArray = @[@0, @4];
    NSMutableArray *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 180; i++) {
        [values addObject:[NSValue valueWithCGPoint:CGPointMake((i % 20) / 5.0, i % 10 + 1)]];
    }
    scatter.valueDataArray = values;
    [scatter showAnimation];
    CALayer *canvas = scatter.layer.sublayers.firstObject;
    XCTAssertEqual(scatter.layer.sublayers.count, 1u);
    XCTAssertEqual(canvas.sublayers.count, 0u);
    [canvas displayIfNeeded];
    XCTAssertNotNil(canvas.contents);
    scatter.valueDataArray = @[];
    [scatter showAnimation];
    XCTAssertNil(canvas.superlayer);
}

/// 完全重叠的点仍按输入顺序叠加，半透明覆盖必须保留底色。
- (void)testDenseScatterPreservesCoverageAndTranslucentOrder {
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 300, 34)];
    scatter.contentScaleFactor = 2;
    scatter.xAndYLineColor = UIColor.clearColor;
    scatter.xLineDataArray = @[@0, @100];
    scatter.levelEnable = YES;
    scatter.levelValueArray = @[@50, @92];
    scatter.levelColorArray = @[UIColor.redColor, [UIColor.blueColor colorWithAlphaComponent:0.5], UIColor.greenColor];
    NSMutableArray *values = [NSMutableArray array];
    NSValue *backgroundDot = [NSValue valueWithCGPoint:CGPointMake(98, 8)];
    for (NSUInteger i = 0; i < 1024; i++) [values addObject:backgroundDot];
    [values addObjectsFromArray:@[[NSValue valueWithCGPoint:CGPointMake(20, 20)],
                                  [NSValue valueWithCGPoint:CGPointMake(20, 90)],
                                  [NSValue valueWithCGPoint:CGPointMake(50, 90)],
                                  [NSValue valueWithCGPoint:CGPointMake(50, 20)],
                                  [NSValue valueWithCGPoint:CGPointMake(80, 20)],
                                  [NSValue valueWithCGPoint:CGPointMake(80, 100)]]];
    scatter.valueDataArray = values;
    [scatter showAnimation];
    [scatter.layer.sublayers.firstObject displayIfNeeded];

    ChartPixel mixed = PixelInChartLayer(scatter.layer, CGPointMake(72, 23));
    XCTAssertTrue(mixed.red > 90 && mixed.blue > 90 && mixed.green < 40);
    ChartPixel front = PixelInChartLayer(scatter.layer, CGPointMake(150, 23));
    XCTAssertTrue(front.red > 220 && front.green < 40 && front.blue < 40);
    ChartPixel covered = PixelInChartLayer(scatter.layer, CGPointMake(228, 23));
    XCTAssertTrue(covered.green > 220 && covered.red < 40 && covered.blue < 40);
}

/// 重复的半透明圆点按原顺序混合，数据刷新与调色板变化使用当前颜色。
- (void)testRepeatedTranslucentScatterKeepsOrderAndRefreshesColors {
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 300, 34)];
    scatter.contentScaleFactor = 2;
    scatter.xAndYLineColor = UIColor.clearColor;
    scatter.xLineDataArray = @[@0, @100];
    scatter.levelEnable = YES;
    scatter.levelValueArray = @[@50];
    UIColor *blue = [UIColor.blueColor colorWithAlphaComponent:0.5];
    scatter.levelColorArray = @[[UIColor.redColor colorWithAlphaComponent:0.5], blue];
    NSMutableArray *values = [NSMutableArray array];
    NSValue *repeated = [NSValue valueWithCGPoint:CGPointMake(98, 8)];
    for (NSUInteger i = 0; i < 2200; i++) [values addObject:repeated];
    [values addObjectsFromArray:@[[NSValue valueWithCGPoint:CGPointMake(20, 20)],
                                  [NSValue valueWithCGPoint:CGPointMake(20, 100)],
                                  [NSValue valueWithCGPoint:CGPointMake(50, 100)],
                                  [NSValue valueWithCGPoint:CGPointMake(50, 20)]]];
    scatter.valueDataArray = values;
    [scatter showAnimation];
    [scatter.layer.sublayers.firstObject displayIfNeeded];

    ChartPixel mixed = PixelInChartLayer(scatter.layer, CGPointMake(72, 23));
    XCTAssertTrue(mixed.blue > mixed.red + 25 && mixed.red > mixed.green + 25);
    ChartPixel reverse = PixelInChartLayer(scatter.layer, CGPointMake(150, 23));
    XCTAssertTrue(reverse.red > reverse.blue + 25 && reverse.blue > reverse.green + 25);

    scatter.levelColorArray = @[[UIColor.greenColor colorWithAlphaComponent:0.5], blue];
    [scatter showAnimation];
    [scatter.layer.sublayers.firstObject displayIfNeeded];
    ChartPixel refreshed = PixelInChartLayer(scatter.layer, CGPointMake(72, 23));
    XCTAssertTrue(refreshed.blue > refreshed.green + 25 && refreshed.green > refreshed.red + 25);

    scatter.contentScaleFactor = 3;
    [scatter showAnimation];
    CALayer *canvas = scatter.layer.sublayers.firstObject;
    [canvas displayIfNeeded];
    ChartPixel retina = PixelInChartLayer(scatter.layer, CGPointMake(72, 23));
    XCTAssertTrue(retina.blue > retina.green + 25 && retina.green > retina.red + 25);
    [scatter clear];
    XCTAssertNil(canvas.superlayer);
}

/// 圆点内部的分组混色与逐像素计算一致，覆盖未对齐的起点和不足一组的结尾。
- (void)testScatterSolidBandMatchesIndividualPixelBlending {
    uint32_t actual[14], expected[14];
    for (NSUInteger a = 0; a <= 255; a += 17) {
        uint8_t channels[] = {a, a / 2, a / 3, a};
        uint32_t front;
        memcpy(&front, channels, sizeof(front));
        for (NSUInteger i = 0; i < 14; i++) {
            const uint8_t base[] = {13 * i, 3 * i, 9 * i, 17 * i};
            memcpy(&actual[i], base, sizeof(actual[i]));
            expected[i] = i > 0 && i < 12 ? JHMarkerBlendPixel(front, actual[i], (uint8_t)a) : actual[i];
        }
        JHMarkerBlendSolidRow(actual + 1, 11, front, (uint8_t)a);
        for (NSUInteger i = 0; i < 14; i++) XCTAssertEqual(actual[i], expected[i]);
    }
}

/// 跨分段的连续散点保留半透明覆盖顺序、圆边缘和画布裁剪。
- (void)testWideContinuousScatterKeepsOrderAndClipsEdges {
    CGRect frame = CGRectMake(0, 0, 1180, 820);
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:frame];
    JHScatterChart *reference = [[JHScatterChart alloc] initWithFrame:frame];
    for (JHScatterChart *chart in @[scatter, reference]) {
        chart.contentInsets = UIEdgeInsetsZero;
        chart.contentScaleFactor = 2;
        chart.xLineDataArray = @[@0, @100];
        chart.xAndYLineColor = UIColor.clearColor;
        chart.levelEnable = YES;
        chart.levelValueArray = @[@37.95, @49.8];
        chart.levelColorArray = @[[UIColor.redColor colorWithAlphaComponent:0.5],
                                  [UIColor.blueColor colorWithAlphaComponent:0.5],
                                  [UIColor.redColor colorWithAlphaComponent:0.5]];
    }
    NSValue *blue = [NSValue valueWithCGPoint:CGPointMake(50, 49.6)];
    NSValue *red = [NSValue valueWithCGPoint:CGPointMake(50, 50)];
    NSMutableArray *points = [NSMutableArray arrayWithObjects:blue, red,
        [NSValue valueWithCGPoint:CGPointMake(70, 37.85)],
        [NSValue valueWithCGPoint:CGPointMake(70, 38.1)], nil];
    for (NSUInteger i = 0; i < 8200; i++) {
        CGFloat x = 1 + 14 * fmod(i * 0.61803398875, 1);
        CGFloat y = 35 + 6 * fmod(i * 0.75487766625, 1);
        [points addObject:[NSValue valueWithCGPoint:CGPointMake(x, y)]];
    }
    reference.valueDataArray = points;
    [reference showAnimation];
    CALayer *referenceCanvas = reference.layer.sublayers.firstObject;
    [referenceCanvas setValue:nil forKey:@"stampCache"];
    [referenceCanvas displayIfNeeded];
    scatter.valueDataArray = points;
    [scatter showAnimation];
    CALayer *canvas = scatter.layer.sublayers.firstObject;
    [canvas displayIfNeeded];
    XCTAssertNotNil(canvas.contents);

    CGPoint overlap = CGPointMake(585, 13), edge = CGPointMake(599, 13);
    ChartPixel mixed = PixelInChartLayer(scatter.layer, overlap);
    XCTAssertTrue(mixed.red > mixed.blue + 20 && mixed.blue > mixed.green + 20);
    ChartPixel denseEdge = PixelInChartLayer(scatter.layer, edge);
    ChartPixel vectorEdge = PixelInChartLayer(reference.layer, edge);
    XCTAssertEqualWithAccuracy(denseEdge.red, vectorEdge.red, 8);
    XCTAssertEqualWithAccuracy(denseEdge.blue, vectorEdge.blue, 8);
    ChartPixel top = PixelInChartLayer(scatter.layer, CGPointMake(585, 0));
    XCTAssertTrue(top.red > 245 && top.green > 100 && top.green < 150);

    ChartPixel aboveBand = PixelInChartLayer(scatter.layer, CGPointMake(819, 200));
    ChartPixel belowBand = PixelInChartLayer(scatter.layer, CGPointMake(819, 202));
    XCTAssertTrue(aboveBand.blue > aboveBand.red + 20);
    XCTAssertEqualWithAccuracy(aboveBand.blue, belowBand.blue, 2);
    XCTAssertEqualWithAccuracy(aboveBand.red, belowBand.red, 2);

    [points exchangeObjectAtIndex:0 withObjectAtIndex:1];
    [scatter showAnimation];
    CALayer *updated = scatter.layer.sublayers.firstObject;
    [updated displayIfNeeded];
    ChartPixel reverse = PixelInChartLayer(scatter.layer, overlap);
    XCTAssertTrue(reverse.blue > reverse.red + 20 && reverse.red > reverse.green + 20);
    XCTAssertNil(canvas.superlayer);
}

/// 调整散点图宽度时，已绘制的点跟随刻度移动。
- (void)testScatterReprojectsAfterLayoutChanges {
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 200, 190)];
    scatter.xLineDataArray = @[@0, @4];
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(4, 2)]];
    [scatter showAnimation];
    CAShapeLayer *before = (CAShapeLayer *)scatter.layer.sublayers.firstObject.sublayers.firstObject;
    CGFloat oldX = CGRectGetMidX(CGPathGetBoundingBox(before.path));
    scatter.frame = CGRectMake(0, 0, 300, 190);
    [scatter layoutIfNeeded];
    CAShapeLayer *after = (CAShapeLayer *)scatter.layer.sublayers.firstObject.sublayers.firstObject;
    XCTAssertEqualWithAccuracy(CGRectGetMidX(CGPathGetBoundingBox(after.path)), oldX + 100, 0.001);
}

/// 相同散点保持绘制结果，原地修改刻度、分级颜色或显式清理后刷新。
- (void)testScatterReusesOnlyIdenticalRenderingInputs {
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    NSMutableString *tick = [@"4" mutableCopy];
    scatter.xLineDataArray = @[@0, tick];
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(4, 2)]];
    scatter.levelEnable = YES;
    scatter.levelColorArray = @[UIColor.blueColor];
    [scatter showAnimation];
    CALayer *initial = scatter.layer.sublayers.firstObject;
    [scatter showAnimation];
    XCTAssertEqual(scatter.layer.sublayers.firstObject, initial);
    [tick setString:@"8"];
    scatter.levelColorArray = @[UIColor.orangeColor];
    [scatter showAnimation];
    CALayer *replaced = scatter.layer.sublayers.firstObject;
    XCTAssertTrue(replaced != initial);
    CAShapeLayer *dot = (CAShapeLayer *)replaced.sublayers.firstObject;
    XCTAssertTrue(CGColorEqualToColor(dot.fillColor, UIColor.orangeColor.CGColor));
    CAShapeLayer *oldDot = (CAShapeLayer *)initial.sublayers.firstObject;
    XCTAssertTrue(CGRectGetMidX(CGPathGetBoundingBox(dot.path)) < CGRectGetMidX(CGPathGetBoundingBox(oldDot.path)));
    [scatter clear];
    [scatter showAnimation];
    XCTAssertTrue(scatter.layer.sublayers.firstObject != replaced);
}

/// #58 半物理像素处的径向边界应与扇区内部同色，并保留半透明覆盖率。
- (void)testPieSectorsMeetWithoutHairlines {
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectMake(0, 0, 101, 101)];
    pie.backgroundColor = UIColor.whiteColor;
    pie.showDescripotion = NO;
    pie.animationDuration = 0;
    pie.contentScaleFactor = 3;
    for (NSNumber *count in @[@4, @64]) {
        for (NSNumber *alpha in @[@1, @0.5]) {
            NSMutableArray *values = [NSMutableArray array], *colors = [NSMutableArray array];
            UIColor *color = [UIColor colorWithWhite:0 alpha:alpha.doubleValue];
            for (NSUInteger i = 0; i < count.unsignedIntegerValue; i++) {
                [values addObject:@1];
                [colors addObject:color];
            }
            pie.valueArr = values;
            pie.colorArr = colors;
            [pie showAnimation];
            CGPoint edge = CGPointMake(50.5, 30);
            ChartPixel seam = PixelInChartLayerAtScale(pie.layer, edge, 3);
            ChartPixel inside = PixelInChartLayerAtScale(pie.layer, CGPointMake(51, 30), 3);
            XCTAssertEqualWithAccuracy(seam.red, 255 * (1 - alpha.doubleValue), 2);
            XCTAssertEqualWithAccuracy(seam.red, inside.red, 1);
            XCTAssertEqual(seam.alpha, 255);
        }
    }
    pie.valueArr = @[@1, @1, @1, @1];
    pie.colorArr = @[UIColor.redColor, UIColor.redColor, UIColor.blueColor, UIColor.redColor];
    [pie showAnimation];
    ChartPixel boundary = PixelInChartLayerAtScale(pie.layer, CGPointMake(50.5, 30), 3);
    XCTAssertLessThanOrEqual(boundary.green, 1);
    XCTAssertGreaterThan(boundary.red, 0);
    XCTAssertGreaterThan(boundary.blue, 0);
}

/// 负位移让两个半圆重叠时，后绘制的蓝色扇区仍应盖住红色扇区。
- (void)testInwardPieSelectionPreservesPaintOrder {
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
    pie.animationDuration = 0;
    pie.showDescripotion = NO;
    pie.positionChangeLengthWhenClick = -12;
    pie.valueArr = @[@1, @1];
    pie.colorArr = @[UIColor.redColor, UIColor.blueColor];
    [pie showAnimation];
    JHPieForeBGView *front = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
    for (NSNumber *angle in @[@(M_PI_2), @(3 * M_PI_2)]) {
        front.select(angle.doubleValue, CGPointMake(200, 200));
        CGFloat y = angle.doubleValue < M_PI ? 46 : 54;
        ChartPixel overlap = PixelInChartLayer(pie.layer, CGPointMake(50, y));
        XCTAssertEqual(overlap.red, 0);
        XCTAssertEqual(overlap.blue, 255);
    }
}

/// 超出饼图的选中扇区与提示都保留在实际图表内。
- (void)testPieSelectionStaysInsideFractionalBounds {
    JHPieChart *chart = [[JHPieChart alloc] initWithFrame:CGRectMake(0, 0, 100.5, 100.25)];
    chart.bounds = CGRectMake(6.25, 8.5, 100.5, 100.25);
    chart.animationDuration = 0;
    chart.valueArr = @[@1, @1];
    chart.positionChangeLengthWhenClick = 80;
    [chart showAnimation];
    JHPieForeBGView *front = SubviewsOfClass(chart, JHPieForeBGView.class).firstObject;
    front.select(M_PI_2, CGPointMake(CGRectGetMaxX(front.bounds), CGRectGetMaxY(front.bounds)));
    CALayer *art = [chart valueForKey:@"sectorsLayer"];
    JHShowInfoView *tip = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
    XCTAssertTrue(CGRectContainsRect(chart.bounds, art.frame));
    XCTAssertTrue(CGRectContainsRect(chart.bounds, [chart convertRect:tip.frame fromView:front]));
    XCTAssertFalse(tip.hidden);
}

/// 扇区和点击区域在初始 Auto Layout 后同步出现。
- (void)testPieAppearsAfterInitialLayout {
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectZero];
    pie.animationDuration = 0;
    pie.valueArr = @[@1, @3];
    [pie showAnimation];
    XCTAssertNil([pie valueForKey:@"sectorsLayer"]);
    pie.frame = CGRectMake(0, 0, 280, 220);
    [pie layoutIfNeeded];
    XCTAssertEqual([[pie valueForKey:@"endAngles"] count], 2u);
    JHPieForeBGView *touchArea = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
    XCTAssertNotNil(touchArea);
    XCTAssertEqualWithAccuracy(touchArea.center.x, 140, 0.001);
}

/// 静态饼图重复绘制可复用扇区，刷新仍处理数据变化、取消选中和显式动画。
- (void)testStaticPieReusesSectorsAndStillClearsSelection {
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectMake(0, 0, 280, 220)];
    NSMutableString *value = [@"1" mutableCopy];
    pie.valueArr = @[value, @1];
    pie.descArr = @[@"First", @"Second"];
    pie.animationDuration = 0;
    [pie showAnimation];
    CALayer *initial = [pie valueForKey:@"sectorsLayer"];
    XCTAssertNotNil(initial);
    [pie showAnimation];
    XCTAssertEqual([pie valueForKey:@"sectorsLayer"], initial);
    [value setString:@"3"];
    [pie showAnimation];
    CALayer *changed = [pie valueForKey:@"sectorsLayer"];
    XCTAssertTrue(changed != initial);

    JHPieForeBGView *front = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
    front.select(4, CGPointMake(35, 35));
    JHShowInfoView *tip = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
    XCTAssertFalse(tip.hidden);
    XCTAssertTrue([tip.showContentString hasPrefix:@"First"]);
    [pie showAnimation];
    front = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
    tip = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
    XCTAssertTrue(tip.hidden);

    pie.animationDuration = 2;
    [pie showAnimation];
    CALayer *animated = [pie valueForKey:@"sectorsLayer"];
    XCTAssertNotNil([animated.mask.sublayers.firstObject animationForKey:@"strokeEnd"]);
}

/// 密集静态饼图保留零值之后的原始索引、扇区颜色及两种选中方式。
- (void)testDenseStaticPieKeepsSelectionAndArcColors {
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectMake(0, 0, 280, 240)];
    pie.animationDuration = 0;
    pie.showDescripotion = NO;
    pie.positionChangeLengthWhenClick = 10;
    NSMutableArray *values = [NSMutableArray arrayWithObject:@0];
    NSMutableArray *colors = [NSMutableArray arrayWithObject:UIColor.greenColor];
    for (NSUInteger i = 1; i < 80; i++) {
        [values addObject:@1];
        [colors addObject:i == 1 ? UIColor.redColor : UIColor.blueColor];
    }
    pie.valueArr = values;
    pie.colorArr = colors;
    pie.descArr = @[@"Zero", @"First visible"];
    [pie showAnimation];
    XCTAssertEqual(SubviewsOfClass(pie, JHPieItemsView.class).count, 0u);
    JHPieForeBGView *front = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
    JHShowInfoView *tip = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
    CGFloat middle = M_PI / 79;
    CGPoint outer = CGPointMake(pie.chartOrigin.x + cos(middle) * 117, pie.chartOrigin.y + sin(middle) * 117);
    ChartPixel neutral = PixelInChartLayer(pie.layer, outer);
    XCTAssertLessThanOrEqual(neutral.red, neutral.green + 25);
    for (NSNumber *selection in @[@(JHPieChartDidClickNormalType), @(JHPieChartDidClickTranslateToBig)]) {
        pie.didClickType = selection.integerValue;
        front.select(middle, CGPointMake(5, 30));
        XCTAssertFalse(tip.hidden);
        XCTAssertTrue([tip.showContentString hasPrefix:@"First visible"]);
        ChartPixel selected = PixelInChartLayer(pie.layer, outer);
        XCTAssertGreaterThan(selected.red, selected.green + 100);
        front.select(middle, CGPointMake(5, 30));
        XCTAssertTrue(tip.hidden);
        ChartPixel restored = PixelInChartLayer(pie.layer, outer);
        XCTAssertEqual(restored.red, neutral.red);
        XCTAssertEqual(restored.green, neutral.green);
    }
    [pie clear];
    XCTAssertEqual(SubviewsOfClass(pie, JHPieForeBGView.class).count, 0u);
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

/// 宽度变化会使静态缓存失效，即使视口最终回到原来的尺寸。
- (void)testStaticRingReusesOnlySegmentsWithTheCurrentLayout {
    CGRect frame = CGRectMake(0, 0, 300, 250);
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:frame];
    ring.animationDuration = 0;
    ring.valueDataArr = @[@1, @2];
    ring.ringWidth = 24;
    [ring showAnimation];
    CALayer *initial = ring.layer.sublayers.firstObject;
    [ring showAnimation];
    XCTAssertEqual(ring.layer.sublayers.firstObject, initial);

    ring.ringWidth = 32;
    ring.frame = CGRectInset(frame, 20, 0);
    [ring layoutIfNeeded];
    ring.frame = frame;
    [ring layoutIfNeeded];
    CALayer *resized = ring.layer.sublayers.firstObject;
    CAShapeLayer *segment = (CAShapeLayer *)resized.sublayers.firstObject;
    XCTAssertEqualWithAccuracy(segment.lineWidth, 32, 0.01);
    ring.ringWidth = 24;
    [ring showAnimation];
    CALayer *latest = ring.layer.sublayers.firstObject;
    XCTAssertTrue(latest != resized);
    segment = (CAShapeLayer *)latest.sublayers.firstObject;
    XCTAssertEqualWithAccuracy(segment.lineWidth, 24, 0.01);
    [ring clear];
    [ring showAnimation];
    XCTAssertTrue(ring.layer.sublayers.firstObject != latest);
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

/// 默认留白必须同时容纳竖向柱图的分类名称和纵轴刻度。
- (void)testColumnDefaultMarginsKeepAxisLabelsVisible {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    chart.animationDuration = 0;
    chart.xShowInfoText = @[@"Jan", @"Feb"];
    chart.valueArr = @[@[@4], @[@6]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    NSMutableSet<NSString *> *visibleLabels = [NSMutableSet set];
    for (CALayer *layer in scroll.layer.sublayers) {
        if ([layer isKindOfClass:CATextLayer.class] && CGRectContainsRect(scroll.bounds, layer.frame)) {
            [visibleLabels addObject:((CATextLayer *)layer).string];
        }
    }
    XCTAssertTrue([visibleLabels containsObject:@"Jan"]);
    XCTAssertTrue([visibleLabels containsObject:@"Feb"]);
    XCTAssertTrue([visibleLabels containsObject:@"10"]);
}

/// 多行分类名应完整显示在滚动视图的底边以内。
- (void)testColumnDefaultBottomMarginFitsMultilineCategory {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    chart.animationDuration = 0;
    chart.columnWidth = 80;
    chart.xDescTextFontSize = 16;
    NSString *title = @"一月\n销量";
    chart.xShowInfoText = @[title];
    chart.valueArr = @[@[@4]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    CATextLayer *category = nil;
    for (CALayer *layer in scroll.layer.sublayers) {
        if ([layer isKindOfClass:CATextLayer.class] && [[(CATextLayer *)layer string] isEqual:title]) category = (id)layer;
    }
    XCTAssertNotNil(category);
    XCTAssertTrue(CGRectContainsRect(scroll.bounds, category.frame));
    XCTAssertTrue(category.bounds.size.height >= 2 * [UIFont systemFontOfSize:16].lineHeight);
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

/// 设置波形数据后开始动画复用路径，边距改变后使用新的坐标范围。
- (void)testWaveReusesPathUntilLayoutChanges {
    JHWaveChart *wave = [[JHWaveChart alloc] initWithFrame:CGRectMake(0, 0, 200, 120)];
    wave.animationDuration = 0;
    wave.valueDataArr = @[@1, @2, @3];
    CAShapeLayer *waveLayer = (CAShapeLayer *)wave.layer.sublayers.firstObject;
    CGPathRef path = CGPathCreateCopy(waveLayer.path);
    [wave showAnimation];
    XCTAssertEqual(waveLayer, wave.layer.sublayers.firstObject);
    XCTAssertTrue(CGPathEqualToPath(waveLayer.path, path));
    wave.contentInsets = UIEdgeInsetsMake(10, 25, 10, 10);
    [wave showAnimation];
    XCTAssertTrue(CGRectGetMinX(CGPathGetBoundingBox(waveLayer.path)) > CGRectGetMinX(CGPathGetBoundingBox(path)));
    CGPathRelease(path);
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

/// 逐点提供时间标签时，只显示能放下的标签，波形仍绘制到最后一个采样点。
- (void)testDenseWaveAxisKeepsTheFirstAndLastLabel {
    JHObservedWave *wave = [[JHObservedWave alloc] initWithFrame:CGRectMake(0, 0, 340, 230)];
    wave.labels = [NSMutableArray array];
    wave.labelFrames = [NSMutableArray array];
    NSMutableArray *ticks = [NSMutableArray array], *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 4000; i++) {
        [ticks addObject:[NSString stringWithFormat:@"T%lu s", (unsigned long)i]];
        [values addObject:@(i % 15)];
    }
    wave.xLineDataArr = ticks;
    wave.valueDataArr = values;
    [wave showAnimation];
    DrawChart(wave);
    XCTAssertEqualObjects(wave.labels.firstObject, @"T0 s");
    XCTAssertEqualObjects(wave.labels.lastObject, @"T3999 s");
    XCTAssertTrue(wave.labels.count > 2 && wave.labels.count < 32);
    XCTAssertTrue(CGRectGetMinX(wave.labelFrames.firstObject.CGRectValue) >= CGRectGetMinX(wave.bounds));
    XCTAssertTrue(CGRectGetMaxX(wave.labelFrames.lastObject.CGRectValue) <= CGRectGetMaxX(wave.bounds));
    XCTAssertTrue(CGRectGetMaxY(wave.labelFrames.lastObject.CGRectValue) <= CGRectGetMaxY(wave.bounds));
    for (NSUInteger i = 1; i < wave.labelFrames.count; i++) {
        XCTAssertTrue(!CGRectIntersectsRect(wave.labelFrames[i - 1].CGRectValue, wave.labelFrames[i].CGRectValue));
    }
    CAShapeLayer *stroke = (CAShapeLayer *)wave.layer.sublayers.firstObject;
    XCTAssertTrue([stroke isKindOfClass:CAShapeLayer.class]);
    XCTAssertEqualWithAccuracy(CGPathGetCurrentPoint(stroke.path).x, 330, 0.001);
    LinePathElements elements = {0};
    CGPathApply(stroke.path, &elements, CountLinePathElement);
    XCTAssertLessThan(elements.lines + elements.curves, 3000u);
}

/// 窄而陡的波段与原曲线相差不到半个像素，并在空间充足时恢复曲线。
- (void)testWaveApproximatesNarrowCurvesWithinHalfAPixel {
    JHWaveChart *wave = [[JHWaveChart alloc] initWithFrame:CGRectMake(0, 0, 160, 100) andType:JHWaveChartUpAndDownType];
    wave.contentInsets = UIEdgeInsetsZero;
    wave.contentScaleFactor = 1;
    NSMutableArray *values = [NSMutableArray array];
    for (NSUInteger i = 0; i <= 40; i++) [values addObject:i % 2 ? @10 : @(-10)];
    values[20] = NSNull.null;
    wave.valueDataArr = values;
    CAShapeLayer *stroke = (id)wave.layer.sublayers.firstObject;
    LinePathElements elements = {0};
    CGPathApply(stroke.path, &elements, CountLinePathElement);
    XCTAssertEqual(elements.curves, 0u);
    CGPathRef tolerance = CGPathCreateCopyByStrokingPath(stroke.path, NULL, 1, kCGLineCapRound, kCGLineJoinRound, 1);
    for (NSUInteger i = 1; i < 64; i++) {
        double t = i / 64.0;
        CGFloat x = 4 * t * (1.5 - 1.5 * t + t * t);
        CGFloat y = 100 * (1 - t * t * (3 - 2 * t));
        XCTAssertTrue(CGPathContainsPoint(tolerance, NULL, CGPointMake(x, y), NO));
    }
    XCTAssertFalse(CGPathContainsPoint(tolerance, NULL, CGPointMake(80, 50), NO));
    CGPathRelease(tolerance);
    wave.contentScaleFactor = 2;
    [wave showAnimation];
    elements = (LinePathElements){0};
    CGPathApply(stroke.path, &elements, CountLinePathElement);
    XCTAssertGreaterThan(elements.curves, 0u);
}

/// 密集波形的静态画布保留正负峰和缺测，并可切回原描边动画。
- (void)testDenseWaveCanvasPaintsPeaksAndKeepsAnimation {
    JHWaveChart *wave = [[JHWaveChart alloc] initWithFrame:CGRectMake(0, 0, 340, 230) andType:JHWaveChartUpAndDownType];
    wave.animationDuration = 0;
    wave.contentScaleFactor = 2;
    wave.xAndYLineColor = UIColor.blueColor;
    NSMutableArray *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 1100; i++) {
        [values addObject:i < 300 ? @10 : (i < 800 ? NSNull.null : @-10)];
    }
    wave.valueDataArr = values;
    [wave showAnimation];
    XCTAssertEqual(wave.layer.sublayers.count, 1u);
    CALayer *canvas = wave.layer.sublayers.firstObject;
    XCTAssertTrue(![canvas isKindOfClass:CAShapeLayer.class]);
    [canvas displayIfNeeded];
    XCTAssertTrue(LayerDrawsBlueAtPoint(wave.layer, CGPointMake(50, 10)));
    XCTAssertTrue(LayerDrawsBlueAtPoint(wave.layer, CGPointMake(290, 219)));
    XCTAssertFalse(LayerDrawsBlueAtPoint(wave.layer, CGPointMake(170, 10)));

    wave.valueDataArr = [[values reverseObjectEnumerator] allObjects];
    XCTAssertEqual(wave.layer.sublayers.firstObject, canvas);
    [canvas displayIfNeeded];
    XCTAssertTrue(LayerDrawsBlueAtPoint(wave.layer, CGPointMake(50, 219)));
    XCTAssertFalse(LayerDrawsBlueAtPoint(wave.layer, CGPointMake(50, 10)));

    wave.animationDuration = 0.3;
    [wave showAnimation];
    CAShapeLayer *stroke = (CAShapeLayer *)wave.layer.sublayers.firstObject;
    XCTAssertTrue([stroke isKindOfClass:CAShapeLayer.class]);
    XCTAssertNotNil([stroke animationForKey:@"strokeEnd"]);
    XCTAssertNil(canvas.superlayer);
    CAShapeLayer *retainedStroke = stroke;
    wave.animationDuration = 0;
    [wave showAnimation];
    XCTAssertNil(retainedStroke.superlayer);
    XCTAssertEqual(wave.layer.sublayers.count, 1u);
    [wave clear];
    XCTAssertEqual(wave.layer.sublayers.count, 0u);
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

/// 更新轴线宽度应立即重绘坐标轴，并与数据线宽度独立配置。
- (void)testLineWidthRedrawsAxesWithoutChangingDataStroke {
    JHLineChart *chart = [self lineChart];
    chart.xAndYLineColor = UIColor.blackColor;
    chart.valueArr = @[@[@12, @18, @15]];
    chart.animationPathWidth = 2;
    [chart showAnimation];
    [chart.layer displayIfNeeded];
    CGPoint point = CGPointMake(chart.bounds.size.width / 2, chart.chartOrigin.y + 2);
    ChartPixel thin = PixelInChartLayer(chart.layer, point);
    chart.lineWidth = 8;
    [chart.layer displayIfNeeded];
    ChartPixel thick = PixelInChartLayer(chart.layer, point);
    XCTAssertTrue(thin.red > 210);
    XCTAssertTrue(thick.red < 40);
    XCTAssertEqualWithAccuracy(chart.animationPathWidth, 2, 0.001);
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

/// 大数据滚到末组时创建可见柱，保持原始索引、分段和颜色。
- (void)testDenseColumnsKeepOriginalSelectionWhenTiled {
    for (NSNumber *orientation in @[@(JHColumnChartOrientationVertical), @(JHColumnChartOrientationHorizontal)]) {
        JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
        chart.orientation = orientation.integerValue;
        chart.animationDuration = 0;
        chart.delegate = self;
        NSMutableArray *groups = [NSMutableArray array];
        NSMutableArray *colors = [NSMutableArray array];
        NSMutableArray *lastStack = [@[@2, @3] mutableCopy];
        for (NSUInteger i = 0; i < 100; i++) {
            [groups addObject:@[i == 99 ? lastStack : @[@1, @2]]];
            [colors addObject:@[UIColor.redColor, UIColor.blueColor]];
        }
        chart.valueArr = groups;
        chart.columnBGcolorsArr = colors;
        [chart showAnimation];
        UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
        XCTAssertTrue(scroll.subviews.count > 0 && scroll.subviews.count < 25);
        UIView *firstTile = MountedBarInGroup(scroll, 0).superview;
        XCTAssertNotNil(firstTile);
        [lastStack removeLastObject];
        colors[99] = @[UIColor.blackColor];
        CGFloat x = MAX(0, scroll.contentSize.width - CGRectGetWidth(scroll.bounds));
        CGFloat y = MAX(0, scroll.contentSize.height - CGRectGetHeight(scroll.bounds));
        scroll.contentOffset = CGPointMake(x, y);
        [chart layoutIfNeeded];
        XCTAssertNil(firstTile.superview);
        JHColumnItem *lastBar = MountedBarInGroup(scroll, 99);
        XCTAssertNotNil(lastBar);
        XCTAssertTrue(CGRectIntersectsRect(scroll.bounds, [lastBar.superview convertRect:lastBar.frame toView:scroll]));
        XCTAssertEqual(lastBar.subviews.count, 2u);
        XCTAssertEqualObjects(lastBar.subviews.lastObject.backgroundColor, UIColor.blueColor);
        UIView *visibleSegment = lastBar.subviews.lastObject;
        CGPoint lastPixel = [lastBar convertPoint:visibleSegment.center toView:chart];
        XCTAssertTrue(CGRectContainsPoint(chart.bounds, lastPixel));
        XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, lastPixel));
        [lastBar itemsClick:(UITapGestureRecognizer *)visibleSegment.gestureRecognizers.firstObject];
        XCTAssertEqual(self.selectedIndex.section, 99);
        XCTAssertEqual(self.selectedIndex.row, 0);
        XCTAssertEqual(self.selectedIndex.index, 1);
        scroll.contentOffset = CGPointZero;
        JHColumnItem *firstBar = MountedBarInGroup(scroll, 0);
        XCTAssertNotNil(firstBar);
        XCTAssertEqual(firstBar.superview, firstTile);
        CGPoint firstPixel = [firstBar convertPoint:firstBar.subviews.lastObject.center toView:chart];
        XCTAssertTrue(CGRectContainsPoint(chart.bounds, firstPixel));
        XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, firstPixel));
        [chart clear];
        for (UIView *tile in scroll.subviews) XCTAssertEqual(SubviewsOfClass(tile, JHColumnItem.class).count, 0u);
        [chart showAnimation];
        XCTAssertNotEqual(MountedBarInGroup(scroll, 0).superview, firstTile);
    }
}

/// 横竖柱图的组合折点随视口移动，滚远后仍按原始颜色和坐标绘制。
- (void)testDenseColumnOverlayFollowsTheScrollViewport {
    for (NSNumber *orientation in @[@(JHColumnChartOrientationVertical), @(JHColumnChartOrientationHorizontal)]) {
        JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
        chart.orientation = orientation.integerValue;
        chart.animationDuration = 0;
        chart.isShowLineChart = YES;
        chart.lineChartPathColor = UIColor.redColor;
        chart.lineChartValuePointColor = UIColor.blueColor;
        NSMutableArray *groups = [NSMutableArray array];
        NSMutableArray *points = [NSMutableArray array];
        for (NSUInteger i = 0; i < 100; i++) {
            [groups addObject:@[@10]];
            [points addObject:@6];
        }
        chart.valueArr = groups;
        chart.lineValueArray = points;
        [chart showAnimation];
        UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
        CALayer *overlay = [chart valueForKey:@"overlayViewport"];
        XCTAssertNotNil(overlay);
        CGRect first = overlay.frame;
        CGPoint target = [[[overlay valueForKey:@"points"] objectAtIndex:75] CGPointValue];
        BOOL horizontal = chart.orientation == JHColumnChartOrientationHorizontal;
        scroll.contentOffset = horizontal ? CGPointMake(0, target.y - scroll.bounds.size.height / 2) :
                                            CGPointMake(target.x - scroll.bounds.size.width / 2, 0);
        [overlay displayIfNeeded];
        XCTAssertFalse(CGRectEqualToRect(overlay.frame, first));
        XCTAssertTrue(CGRectContainsPoint(overlay.frame, target));
        CGPoint chartPoint = [scroll convertPoint:target toView:chart];
        CGPoint overlayPoint = [overlay convertPoint:target fromLayer:scroll.layer];
        XCTAssertTrue(LayerDrawsBlueAtPoint(overlay, overlayPoint));
        XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, chartPoint));
        [chart clear];
        XCTAssertNil(overlay.superlayer);
    }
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

/// 清空普通画布和滚动视口后，旧单元格不可选，重新展示时恢复。
- (void)testTableClearRemovesRenderingAndDisablesSelectionUntilShow {
    for (NSNumber *height in @[@120, @1800]) {
        UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, 270, 120)];
        JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 270, height.doubleValue)];
        [scroll addSubview:table];
        table.delegate = self;
        table.dataArr = @[@[@"old"]];
        UIView *external = [UIView new];
        [table addSubview:external];
        [table showAnimation];
        CALayer *canvas = [table valueForKey:@"viewportView"] ? ((UIView *)table.subviews.firstObject).layer : table.layer;
        [canvas displayIfNeeded];
        XCTAssertNotNil(canvas.contents);
        CGPoint cell = CGPointMake(50, 30);
        [table selectCellAtPoint:cell];
        XCTAssertEqualObjects(self.selectedTableValue, @"old");

        [table clear];
        XCTAssertNil(canvas.contents);
        XCTAssertEqual(external.superview, table);
        XCTAssertFalse(table.gestureRecognizers.firstObject.enabled);
        self.selectedTableValue = nil;
        [table selectCellAtPoint:cell];
        XCTAssertNil(self.selectedTableValue);
        table.dataArr = @[@[@"new"]];
        [table showAnimation];
        [canvas displayIfNeeded];
        XCTAssertNotNil(canvas.contents);
        XCTAssertTrue(table.gestureRecognizers.firstObject.enabled);
        [table selectCellAtPoint:cell];
        XCTAssertEqualObjects(self.selectedTableValue, @"new");
    }
}

/// 小视口只绘制可见行，完整高度和边界处点击仍使用同一套行高。
- (void)testTableLimitedViewportPreservesFullHeightAndSelection {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 300, 110)];
    table.minHeightItems = 20;
    table.delegate = self;
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger row = 0; row < 100; row++) [rows addObject:@[@[@(row), @99]]];
    table.dataArr = rows;
    XCTAssertEqualWithAccuracy([table heightFromThisDataSource], 4030, 0.001);
    [table showAnimation];
    DrawChart(table);
    XCTAssertEqual(table.subviews.count, 5u);
    [table selectCellAtPoint:CGPointMake(table.beginSpace + 5, 55)];
    XCTAssertEqualObjects(self.selectedTableLocation, (@[@1, @0, @0]));
    XCTAssertEqualObjects(self.selectedTableValue, @1);
}

/// 完整高度嵌入滚动视图时验证首末绘制、原始索引和脱离容器后的普通绘制。
- (void)testEmbeddedTablePaintsAndSelectsLastRow {
    if (@available(iOS 11.0, *)) {
        CGRect viewport = CGRectMake(0, 0, 300, 120);
        UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:viewport];
        JHTableChart *table = [[JHTableChart alloc] initWithFrame:viewport];
        table.minHeightItems = 20;
        self.requestedTableRows = [NSMutableIndexSet indexSet];
        table.delegate = self;
        NSMutableArray *rows = [NSMutableArray array];
        for (NSUInteger row = 0; row < 500; row++) [rows addObject:@[@[@(row), @(-1 - (NSInteger)row)]]];
        table.dataArr = rows;
        CGFloat height = [table heightFromThisDataSource];
        table.frame = CGRectMake(0, 0, 300, height);
        scroll.contentSize = table.frame.size;
        [scroll addSubview:table];
        [table showAnimation];
        UIView *canvas = table.subviews.firstObject;
        [table.layer displayIfNeeded];
        [canvas.layer displayIfNeeded];
        XCTAssertNil(table.layer.contents);
        XCTAssertNotNil(canvas.layer.contents);
        XCTAssertTrue(canvas.bounds.size.height <= 2 * viewport.size.height);
        XCTAssertEqual(self.requestedTableRows.firstIndex, 0u);
        XCTAssertTrue(self.requestedTableRows.count < 10u);

        [self.requestedTableRows removeAllIndexes];
        scroll.contentOffset = CGPointMake(0, height - viewport.size.height);
        [canvas.layer displayIfNeeded];
        XCTAssertEqual(self.requestedTableRows.lastIndex, 499u);
        XCTAssertTrue(self.requestedTableRows.count < 10u);
        CGPoint last = CGPointMake(table.beginSpace + 5, height - table.beginSpace - 10);
        XCTAssertTrue(LayerDrawsBlueAtPoint(scroll.layer, [scroll convertPoint:last fromView:table]));
        [table selectCellAtPoint:last];
        XCTAssertEqualObjects(self.selectedTableLocation, (@[@499, @0, @1]));
        XCTAssertEqualObjects(self.selectedTableValue, @-500);

        [self.requestedTableRows removeAllIndexes];
        scroll.contentOffset = CGPointZero;
        [canvas.layer displayIfNeeded];
        XCTAssertEqual(self.requestedTableRows.firstIndex, 0u);
        XCTAssertTrue(LayerDrawsBlueAtPoint(scroll.layer, CGPointMake(last.x, table.beginSpace + 30)));

        [table removeFromSuperview];
        XCTAssertNil(canvas.superview);
        table.frame = viewport;
        [table showAnimation];
        scroll.contentOffset = CGPointMake(0, 50);
        [table.layer displayIfNeeded];
        XCTAssertNotNil(table.layer.contents);
    }
}

/// 清空自定义字体后，固定行高和自动行高都能继续测量和绘制正文。
- (void)testTableHeightAfterClearingBodyFont {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 180, 300)];
    table.dataArr = @[@[@"一行表格内容，用于验证默认字体下的自动换行和高度计算。"]];
    table.automaticallySizesRows = YES;
    CGFloat defaultHeight = [table heightFromThisDataSource];
    table.bodyTextFont = [UIFont systemFontOfSize:32];
    XCTAssertGreaterThan([table heightFromThisDataSource], defaultHeight);
    table.automaticallySizesRows = NO;
    table.bodyTextFont = nil;
    XCTAssertEqual([table heightFromThisDataSource], table.minHeightItems + 2 * table.beginSpace);
    table.automaticallySizesRows = YES;
    XCTAssertEqual([table heightFromThisDataSource], defaultHeight);
    [table showAnimation];
    XCTAssertNoThrow(DrawChart(table));
}

/// 固定行高的单元格应为粗体和等宽文字预留实际占用的宽度。
- (void)testTableMeasuresTheConfiguredBodyFont {
    JHObservedTable *table = [[JHObservedTable alloc] initWithFrame:CGRectMake(0, 0, 260, 130)];
    table.bodyTextFont = [UIFont fontWithName:@"CourierNewPS-BoldMT" size:20] ?: [UIFont boldSystemFontOfSize:20];
    table.textFrames = [NSMutableDictionary dictionary];
    NSString *text = @"1111111111";
    table.dataArr = @[@[text]];
    [table showAnimation];
    DrawChart(table);
    CGSize actual = [text sizeWithAttributes:@{NSFontAttributeName:table.bodyTextFont}];
    CGRect drawn = table.textFrames[text].CGRectValue;
    XCTAssertTrue(drawn.size.width >= actual.width);
    XCTAssertEqualWithAccuracy(CGRectGetMidX(drawn), 130, 0.01);
}

/// 完整高度查询重复命中缓存时，仍能响应文字、列宽和字体的变动。
- (void)testTableHeightUsesCurrentTextWidthAndFont {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 240, 180)];
    table.automaticallySizesRows = YES;
    table.minHeightItems = 20;
    NSMutableString *text = [@"open" mutableCopy];
    NSMutableArray *widths = [@[@140, @0] mutableCopy];
    table.dataArr = @[@[text, @"1"]];
    table.colWidthArr = widths;
    CGFloat shortHeight = [table heightFromThisDataSource];
    XCTAssertEqualWithAccuracy(shortHeight, [table heightFromThisDataSource], 0.001);

    [text appendString:@" release notes and verify all chart styles on the device"];
    CGFloat wrappedHeight = [table heightFromThisDataSource];
    XCTAssertTrue(wrappedHeight > shortHeight);
    widths[0] = @80;
    CGFloat narrowHeight = [table heightFromThisDataSource];
    XCTAssertTrue(narrowHeight > wrappedHeight);
    table.bodyTextFont = [UIFont systemFontOfSize:21];
    XCTAssertTrue([table heightFromThisDataSource] > narrowHeight);

    table.bodyTextFont = [UIFont systemFontOfSize:15];
    widths[0] = @140;
    [text setString:@"open"];
    XCTAssertEqualWithAccuracy([table heightFromThisDataSource], shortHeight, 0.001);
}

/// 高度命中缓存后替换数据行，仍按新行中的可变文字与子行重新测量。
- (void)testTableHeightRevalidatesReplacedRowsAfterCaching {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 160, 180)];
    table.automaticallySizesRows = YES;
    table.minHeightItems = 20;
    NSMutableArray *rows = [NSMutableArray arrayWithObject:@[@"Name"]];
    table.dataArr = rows;
    CGFloat height = [table heightFromThisDataSource];
    XCTAssertNotNil([table valueForKey:@"fullHeightRows"]);
    XCTAssertEqualWithAccuracy([table heightFromThisDataSource], height, 0.001);

    NSMutableString *mutableName = [@"Name" mutableCopy];
    rows[0] = @[mutableName];
    XCTAssertEqualWithAccuracy([table heightFromThisDataSource], height, 0.001);
    XCTAssertNil([table valueForKey:@"fullHeightRows"]);
    [mutableName appendString:@" with a long description that needs to wrap in this narrow table"];
    XCTAssertGreaterThan([table heightFromThisDataSource], height);
}

/// 原地添加表格行和子行，刷新后的高度和点击索引都能更新。
- (void)testTableRefreshUsesInPlaceRowAndSubrowChanges {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 240, 200)];
    table.beginSpace = 10;
    table.minHeightItems = 26;
    NSMutableArray *subrows = [@[@"A", @"B"] mutableCopy];
    NSMutableArray *rows = [NSMutableArray arrayWithObject:@[subrows]];
    table.dataArr = rows;
    table.delegate = self;
    [table showAnimation];
    XCTAssertEqualWithAccuracy([table heightFromThisDataSource], 72, 0.001);

    [subrows addObject:@"C"];
    [rows addObject:@[@"D"]];
    [table showAnimation];
    XCTAssertEqualWithAccuracy([table heightFromThisDataSource], 124, 0.001);
    [table selectCellAtPoint:CGPointMake(20, 70)];
    XCTAssertEqualObjects(self.selectedTableLocation, (@[@0, @0, @2]));
    XCTAssertEqualObjects(self.selectedTableValue, @"C");
    [table selectCellAtPoint:CGPointMake(20, 100)];
    XCTAssertEqualObjects(self.selectedTableLocation, (@[@1, @0, @0]));
    XCTAssertEqualObjects(self.selectedTableValue, @"D");
}

/// 表头未独立配置字体时，正文改用新字体后表头继续跟随。
- (void)testTableDefaultColumnHeaderFontFollowsBodyFontChanges {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 240, 180)];
    table.bodyTextFont = [UIFont systemFontOfSize:12];
    XCTAssertEqualObjects(table.colTitleFont, table.bodyTextFont);
    table.bodyTextFont = [UIFont boldSystemFontOfSize:19];
    XCTAssertEqualObjects(table.colTitleFont, table.bodyTextFont);
    UIFont *explicit = [UIFont systemFontOfSize:14];
    table.colTitleFont = explicit;
    table.bodyTextFont = [UIFont systemFontOfSize:18];
    XCTAssertEqualObjects(table.colTitleFont, explicit);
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
    ring.fillColorArray = @[UIColor.blueColor, UIColor.blueColor, UIColor.blueColor];
    ring.segmentSpacingDegrees = 0;
    [ring showAnimation];
    DrawChart(ring);
    XCTAssertTrue([ring.labelTexts containsObject:@"Tea 25.00%"]);
    XCTAssertTrue([ring.labelTexts containsObject:@"Coffee 75.00%"]);
    XCTAssertEqual(ring.labelTexts.count, 2u);
    XCTAssertEqualObjects(ring.drawnCenter, @"Total");
    XCTAssertEqualWithAccuracy(CGRectGetMidX(ring.centerTextFrame), ring.chartOrigin.x, 0.001);
    CGFloat radius = [[ring valueForKey:@"radius"] doubleValue];
    XCTAssertTrue(LayerDrawsBlueAtPoint(ring.layer, CGPointMake(ring.chartOrigin.x, ring.chartOrigin.y - radius)));

    ring.segmentSpacingDegrees = 40;
    ring.labelPosition = JHRingChartLabelPositionBelow;
    [ring.labelTexts removeAllObjects];
    [ring.segmentTexts removeAllObjects];
    [ring showAnimation];
    DrawChart(ring);
    XCTAssertEqual(ring.labelTexts.count, 0u);
    XCTAssertEqualObjects(ring.segmentTexts, (@[@"Tea 25.00%", @"Coffee 75.00%"]));
    XCTAssertTrue(ring.chartOrigin.y < CGRectGetMidY(ring.bounds));
    CAShapeLayer *lastSegment = (CAShapeLayer *)ring.layer.sublayers.firstObject.sublayers.lastObject;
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

/// 大字号的维度文字使用自己的行高，且标签仍位于图表内。
- (void)testRadarDimensionLabelFitsConfiguredLargeFont {
    JHRadarChart *chart = [[JHRadarChart alloc] initWithFrame:CGRectMake(0, 0, 390, 320)];
    chart.valueDescArray = @[@"甲", @"乙", @"丙"];
    chart.valueDataArray = @[@[@20, @30, @50]];
    chart.descTextFont = [UIFont boldSystemFontOfSize:32];
    [chart showAnimation];
    NSArray<UILabel *> *labels = SubviewsOfClass(chart, UILabel.class);
    XCTAssertEqual(labels.count, 3u);
    for (UILabel *label in labels) {
        XCTAssertEqualObjects(label.font, chart.descTextFont);
        XCTAssertTrue(label.bounds.size.height >= label.font.lineHeight);
        XCTAssertTrue(CGRectContainsRect(chart.bounds, label.frame));
    }
}

/// 滚动容器后，VoiceOver 已持有的同一个轴元素也返回新的屏幕位置。
- (void)testDenseRadarAccessibilityFrameFollowsScroll {
    UIWindow *window = UIApplication.sharedApplication.delegate.window;
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, 330, 300)];
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    scroll.contentSize = CGSizeMake(330, 600);
    [window addSubview:scroll];
    [self addTeardownBlock:^{ [scroll removeFromSuperview]; }];
    JHRadarChart *radar = [[JHRadarChart alloc] initWithFrame:CGRectMake(0, 100, 330, 300)];
    [scroll addSubview:radar];
    NSMutableArray *titles = [NSMutableArray arrayWithCapacity:48];
    for (NSUInteger i = 0; i < 48; i++) [titles addObject:[NSString stringWithFormat:@"轴 %lu", (unsigned long)i]];
    radar.valueDescArray = titles;
    [radar showAnimation];
    UIView *canvas = radar.subviews.firstObject;
    UIAccessibilityElement *axis = canvas.accessibilityElements.firstObject;
    XCTAssertNotNil(axis);
    XCTAssertEqual(axis.accessibilityContainer, canvas);
    XCTAssertEqual(canvas.window, window);
    CGRect before = axis.accessibilityFrame;
    XCTAssertFalse(CGRectIsEmpty(before));
    scroll.contentOffset = CGPointMake(0, 60);
    CGRect after = axis.accessibilityFrame;
    XCTAssertEqualWithAccuracy(CGRectGetMinY(after), CGRectGetMinY(before) - 60, 0.01,
                               @"滚动前 %@，滚动后 %@，当前偏移 %@", NSStringFromCGRect(before),
                               NSStringFromCGRect(after), NSStringFromCGPoint(scroll.contentOffset));
}

/// 密集雷达图保留每个轴的可访问名称，调整尺寸和启用点击时重建正确布局。
- (void)testDenseRadarAxisLabelsKeepAccessibilityAndTapIndexes {
    JHRadarChart *radar = [[JHRadarChart alloc] initWithFrame:CGRectMake(0, 0, 330, 300)];
    NSMutableArray *titles = [NSMutableArray array], *values = [NSMutableArray array];
    for (NSUInteger i = 0; i < 72; i++) {
        [titles addObject:[NSString stringWithFormat:@"轴 %lu", (unsigned long)i]];
        [values addObject:@(i)];
    }
    radar.valueDescArray = titles;
    radar.valueDataArray = @[values];
    [radar showAnimation];
    XCTAssertEqual(radar.subviews.count, 1u);
    UIView *canvas = radar.subviews.firstObject;
    [canvas.layer displayIfNeeded];
    XCTAssertNotNil(canvas.layer.contents);
    NSArray<UIAccessibilityElement *> *elements = canvas.accessibilityElements;
    XCTAssertEqual(elements.count, titles.count);
    XCTAssertEqualObjects(elements[61].accessibilityLabel, titles[61]);
    XCTAssertTrue(CGRectContainsRect(canvas.bounds, elements[61].accessibilityFrameInContainerSpace));

    radar.bounds = CGRectMake(0, 0, 270, 300);
    [radar layoutIfNeeded];
    XCTAssertNil(canvas.superview);
    XCTAssertEqual(radar.subviews.firstObject.accessibilityElements.count, titles.count);
    radar.showsAxisValuesOnTap = YES;
    [radar showAnimation];
    NSArray<UILabel *> *interactive = SubviewsOfClass(radar, UILabel.class);
    XCTAssertEqual(interactive.count, titles.count);
    [radar handleAxisTap:(UITapGestureRecognizer *)interactive[61].gestureRecognizers.firstObject];
    XCTAssertEqualObjects([(UILabel *)radar.subviews.lastObject text], @"轴 61  61");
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

/// 刷新前后分别核对饼图提示的名称、数值、颜色以及旋转后的扇区。
- (void)testPieTooltipUsesCommittedValuesTitlesAndColorsAcrossLayout {
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    pie.animationDuration = 0;
    NSMutableString *name = [@"First" mutableCopy], *value = [@"1" mutableCopy];
    pie.descArr = @[name, @"Other"];
    pie.valueArr = @[value, @1];
    pie.colorArr = @[UIColor.blueColor, UIColor.yellowColor];
    [pie showAnimation];
    [name setString:@"Next"];
    [value setString:@"3"];
    pie.colorArr = @[UIColor.redColor, UIColor.greenColor];
    for (NSUInteger i = 0; i < 3; i++) {
        if (i == 1) {
            pie.bounds = CGRectMake(0, 0, 300, 260);
            [pie layoutIfNeeded];
        }
        if (i == 2) [pie showAnimation];
        JHPieForeBGView *front = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
        front.select(1, CGPointMake(60, 60));
        JHShowInfoView *tip = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
        NSString *expected = [NSString localizedStringWithFormat:NSLocalizedString(@"%@, value %@, share %.1f%%", nil),
                              i < 2 ? @"First" : @"Next", i < 2 ? @"1" : @"3", i < 2 ? 50.0 : 75.0];
        XCTAssertEqualObjects(tip.showContentString, expected);
        UIColor *color = i < 2 ? UIColor.blueColor : UIColor.redColor;
        XCTAssertTrue(CGColorEqualToColor(tip.layer.borderColor, color.CGColor));
    }
}

/// 使用超出 float 范围的有限 double 时堆叠分段仍能填满父柱。
- (void)testStackedColumnKeepsDoublePrecision {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    chart.animationDuration = 0;
    chart.valueArr = @[@[@[@1e39, @"2e39"]]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    JHColumnItem *bar = SubviewsOfClass(scroll, JHColumnItem.class).firstObject;
    XCTAssertTrue(bar.bounds.size.height > 100);
    XCTAssertEqualWithAccuracy(bar.subviews.firstObject.frame.size.height, bar.bounds.size.height / 3, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMinY(bar.subviews.lastObject.frame), 0, 0.001);
}

/// 切换地图统计值时沿用投影路径；更换区域或投影时重新建立。
- (void)testMapReusesGeometryForValueChangesAndReplacesItForProjection {
    JHMapChart *map = [[JHMapChart alloc] initWithFrame:CGRectMake(0, 0, 300, 200)];
    NSArray *features = @[MapTestFeature(@"A", @"Polygon", @[MapTestRing(10, 20, 30, 55)])];
    map.regions = [JHMapRegion regionsFromGeoJSONData:MapTestData(features) identifierProperty:nil error:NULL];
    map.showsLegend = NO;
    map.showsLabels = NO;
    map.minimumColor = UIColor.blueColor;
    map.maximumColor = UIColor.redColor;
    map.colorDomain = @[@0, @1];
    map.valuesByRegion = @{@"A":@0};
    [map showAnimation];
    UIBezierPath *original = [[[map valueForKey:@"shapes"] firstObject] valueForKey:@"path"];
    [map.layer displayIfNeeded];
    CGPoint center = CGPointMake(150, 100);
    XCTAssertTrue(LayerDrawsBlueAtPoint(map.layer, center));
    map.valuesByRegion = @{@"A":@1};
    [map showAnimation];
    XCTAssertEqual(original, [[[map valueForKey:@"shapes"] firstObject] valueForKey:@"path"]);
    [map.layer displayIfNeeded];
    XCTAssertTrue(PixelInChartLayer(map.layer, center).red > 220);
    map.projection = JHMapChartProjectionEquirectangular;
    [map showAnimation];
    XCTAssertTrue(original != [[[map valueForKey:@"shapes"] firstObject] valueForKey:@"path"]);
    XCTAssertEqual([map regionAtPoint:center], map.regions.firstObject);
    map.regions = @[];
    [map showAnimation];
    XCTAssertNil([map regionAtPoint:center]);
}

/// 布局平移时，默认圆心和坐标轴都应移动相同距离。
- (void)testChartsFollowTranslatedBounds {
    CGRect frame = CGRectMake(0, 0, 320, 240), translated = CGRectMake(24, 36, 320, 240);
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:frame];
    pie.valueArr = @[@1, @2];
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:frame];
    ring.valueDataArr = @[@1, @2];
    JHLineChart *line = [self lineChart];
    line.frame = frame;
    line.valueArr = @[@[@1, @2]];
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:frame];
    scatter.xLineDataArray = @[@0, @1];
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(1, 2)]];
    for (JHChart *chart in @[pie, ring, line, scatter]) {
        chart.animationDuration = 0;
        [chart showAnimation];
        CGPoint original = chart.chartOrigin;
        chart.bounds = translated;
        [chart layoutIfNeeded];
        XCTAssertEqualWithAccuracy(chart.chartOrigin.x - original.x, 24, 0.001);
        XCTAssertEqualWithAccuracy(chart.chartOrigin.y - original.y, 36, 0.001);
    }
}

/// 横条同时含正负极值或亚正规数时，各段仍按比例分布在零点两侧。
- (void)testHorizontalBarsScaleExtremeFiniteSpans {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 420, 240)];
    chart.orientation = JHColumnChartOrientationHorizontal;
    chart.animationDuration = 0;
    for (NSNumber *unit in @[@(DBL_MAX), @1e-310]) {
        chart.valueArr = @[@[@[@(-unit.doubleValue), unit, @(unit.doubleValue / 2)]]];
        [chart showAnimation];
        UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
        JHColumnItem *bar = SubviewsOfClass(scroll, JHColumnItem.class).firstObject;
        XCTAssertTrue(CGRectGetWidth(bar.frame) > 180);
        XCTAssertEqualWithAccuracy(CGRectGetMaxX(bar.subviews[0].frame), CGRectGetMinX(bar.subviews[1].frame), 0.001);
        XCTAssertEqualWithAccuracy(bar.subviews[2].frame.size.width, bar.subviews[1].frame.size.width / 2, 0.001);
        XCTAssertEqualWithAccuracy(CGRectGetMaxX(bar.subviews[2].frame), bar.bounds.size.width, 0.001);
        for (CALayer *layer in scroll.layer.sublayers) {
            if (![layer isKindOfClass:CATextLayer.class]) continue;
            NSString *text = [(CATextLayer *)layer string];
            XCTAssertFalse([text.lowercaseString containsString:@"inf"] || [text.lowercaseString containsString:@"nan"]);
        }
    }
}

/// 缺测和无穷值不占空间，极大值的竖向堆叠仍绘出原始索引的色块。
- (void)testColumnMissingSegmentsAndOverflowingSum {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    chart.animationDuration = 0;
    chart.isShowLineChart = YES;
    chart.lineValueArray = @[NSNull.null];
    chart.valueArr = @[@[@[@(DBL_MAX), NSNull.null, @(INFINITY), @(DBL_MAX)]]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    JHColumnItem *bar = SubviewsOfClass(scroll, JHColumnItem.class).firstObject;
    XCTAssertTrue(bar.bounds.size.height > 120);
    XCTAssertEqual(bar.subviews.lastObject.tag, 3);
    XCTAssertEqualWithAccuracy(bar.subviews.firstObject.bounds.size.height, bar.bounds.size.height / 2, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMinY(bar.subviews.lastObject.frame), 0, 0.001);
}

/// 超大正负段相互抵消时，零高度父柱中的每个子图层也必须有有限坐标。
- (void)testVerticalColumnScalesCancellingExtremeSegments {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    chart.animationDuration = 0;
    chart.valueArr = @[@[@[@(-DBL_MAX), @(DBL_MAX)], @(-DBL_MAX)]];
    [chart showAnimation];
    UIScrollView *scroll = SubviewsOfClass(chart, UIScrollView.class).firstObject;
    NSArray<JHColumnItem *> *bars = SubviewsOfClass(scroll, JHColumnItem.class);
    XCTAssertEqualWithAccuracy(bars[0].bounds.size.height, 0, 0.001);
    for (UIView *view in [bars arrayByAddingObjectsFromArray:bars[0].subviews]) {
        XCTAssertTrue(isfinite(view.frame.origin.y) && isfinite(view.frame.size.height));
        XCTAssertTrue(CGRectGetHeight(view.frame) <= chart.bounds.size.height);
    }
}

/// 固定单值色域仍把域外数据钳制到两端，域内值使用中间色。
- (void)testDegenerateColorDomainClampsHeatmapAndMap {
    CGRect frame = CGRectMake(0, 0, 300, 100);
    JHHeatmapChart *heat = [[JHHeatmapChart alloc] initWithFrame:frame];
    heat.showsColorScale = NO;
    heat.values = @[@[@0, @5, @10]];
    heat.colorDomain = @[@5, @5];
    heat.minimumColor = UIColor.blueColor;
    heat.maximumColor = UIColor.redColor;
    JHMapChart *map = [[JHMapChart alloc] initWithFrame:frame];
    map.showsLegend = NO;
    map.showsLabels = NO;
    map.projection = JHMapChartProjectionEquirectangular;
    NSMutableArray *features = [NSMutableArray array];
    for (NSUInteger i = 0; i < 3; i++) {
        [features addObject:MapTestFeature(@(i), @"Polygon", @[MapTestRing(i * 10, 0, i * 10 + 10, 10)])];
    }
    map.regions = [JHMapRegion regionsFromGeoJSONData:MapTestData(features) identifierProperty:nil error:NULL];
    map.valuesByRegion = @{@"0":@0, @"1":@5, @"2":@10};
    map.colorDomain = heat.colorDomain;
    map.minimumColor = heat.minimumColor;
    map.maximumColor = heat.maximumColor;
    for (JHChart *chart in @[map, heat]) {
        chart.contentInsets = UIEdgeInsetsZero;
        [chart showAnimation];
        [chart.layer displayIfNeeded];
        XCTAssertTrue(LayerDrawsBlueAtPoint(chart.layer, CGPointMake(50, 50)));
        ChartPixel mid = PixelInChartLayer(chart.layer, CGPointMake(150, 50));
        ChartPixel high = PixelInChartLayer(chart.layer, CGPointMake(250, 50));
        XCTAssertTrue(mid.red > 100 && mid.blue > 100 && mid.green < 40);
        XCTAssertTrue(high.red > 210 && high.blue < 40);
    }
}

/// 无间隔的圆环在半物理像素处无透底，共享边缘保留配色的透明度。
- (void)testRingSeamsPreserveOpacityWithoutSpacing {
    for (NSNumber *scale in @[@2, @3]) {
        CGFloat pixel = 1 / scale.doubleValue;
        JHRingChart *ring = [[JHRingChart alloc] initWithFrame:CGRectMake(0, 0, 120 + pixel, 160)];
        ring.contentScaleFactor = scale.doubleValue;
        ring.backgroundColor = UIColor.whiteColor;
        ring.animationDuration = 0;
        ring.segmentSpacingDegrees = 0;
        ring.ringWidth = 20;
        ring.labelPosition = JHRingChartLabelPositionHidden;
        ring.valueDataArr = @[@1, @1, @1, @1];
        for (NSNumber *alpha in @[@1, @0.5]) {
            UIColor *fill = [UIColor colorWithWhite:0 alpha:alpha.doubleValue];
            ring.fillColorArray = @[fill, fill, fill, fill];
            [ring showAnimation];
            CGFloat radius = [[ring valueForKey:@"radius"] doubleValue];
            CGPoint seam = CGPointMake(ring.chartOrigin.x, ring.chartOrigin.y - radius);
            ChartPixel boundary = PixelInChartLayerAtScale(ring.layer, seam, scale.doubleValue);
            ChartPixel inside = PixelInChartLayerAtScale(ring.layer, CGPointMake(seam.x + 1, seam.y), scale.doubleValue);
            XCTAssertEqualWithAccuracy(boundary.red, 255 * (1 - alpha.doubleValue), 2);
            XCTAssertEqualWithAccuracy(boundary.red, inside.red, 1);
        }
        ring.fillColorArray = @[UIColor.redColor, UIColor.blueColor, UIColor.redColor, UIColor.blueColor];
        [ring showAnimation];
        CGFloat radius = [[ring valueForKey:@"radius"] doubleValue];
        ChartPixel mixed = PixelInChartLayerAtScale(ring.layer, CGPointMake(ring.chartOrigin.x, ring.chartOrigin.y - radius),
                                                  scale.doubleValue);
        XCTAssertEqualWithAccuracy(mixed.red, 128, 3);
        XCTAssertEqualWithAccuracy(mixed.blue, 128, 3);
        XCTAssertLessThanOrEqual(mixed.green, 2);
    }
}

/// 动画结束后移除临时弧段，颜色仍在同一张画布上按像素合成。
- (void)testRingAnimationFinishesWithJoinedEdges {
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:CGRectMake(0, 0, 120.5, 160)];
    UIWindow *window = UIApplication.sharedApplication.delegate.window;
    [window addSubview:ring];
    [self addTeardownBlock:^{ [ring removeFromSuperview]; }];
    ring.backgroundColor = UIColor.whiteColor;
    ring.contentScaleFactor = 2;
    ring.animationDuration = 0.1;
    ring.segmentSpacingDegrees = 0;
    ring.labelPosition = JHRingChartLabelPositionHidden;
    ring.ringWidth = 20;
    ring.valueDataArr = @[@1, @1, @1, @1];
    ring.fillColorArray = @[UIColor.blackColor, UIColor.blackColor, UIColor.blackColor, UIColor.blackColor];
    [ring showAnimation];
    CALayer *segments = [ring valueForKey:@"segmentsLayer"];
    XCTAssertNotNil([segments.sublayers.firstObject animationForKey:@"strokeEnd"]);
    NSPredicate *joined = [NSPredicate predicateWithBlock:^BOOL(id chart, NSDictionary *bindings) {
        CALayer *current = [chart valueForKey:@"segmentsLayer"];
        CALayer *canvas = current.sublayers.firstObject;
        return current.sublayers.count == 1 && ![canvas isKindOfClass:CAShapeLayer.class];
    }];
    XCTNSPredicateExpectation *finished = [[XCTNSPredicateExpectation alloc] initWithPredicate:joined object:ring];
    XCTAssertEqual([XCTWaiter waitForExpectations:@[finished] timeout:5], XCTWaiterResultCompleted,
                   @"Installed segments: %@, initial segments: %@",
                   [[ring valueForKey:@"segmentsLayer"] sublayers], segments.sublayers);
    CGFloat radius = [[ring valueForKey:@"radius"] doubleValue];
    ChartPixel boundary = PixelInChartLayerAtScale(ring.layer, CGPointMake(ring.chartOrigin.x, ring.chartOrigin.y - radius), 2);
    XCTAssertLessThanOrEqual(boundary.red, 2);
}

/// 圆环的内缘和外缘均满足可用空间，显式圆心靠近边缘时也保持布局。
- (void)testRingStrokeFitsNearCustomOrigin {
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:CGRectMake(0, 0, 100.5, 100)];
    ring.bounds = CGRectMake(6.5, 9.25, 100.5, 100);
    ring.animationDuration = 0;
    ring.chartOrigin = CGPointMake(17.5, 59.25);
    ring.ringWidth = 80;
    ring.labelPosition = JHRingChartLabelPositionHidden;
    ring.valueDataArr = @[@1, @1];
    [ring showAnimation];
    CALayer *segments = ring.layer.sublayers.firstObject;
    XCTAssertEqual(segments.sublayers.count, 2u);
    for (CAShapeLayer *segment in segments.sublayers) {
        CGFloat width = segment.lineWidth;
        XCTAssertGreaterThan(width, 0);
        CGRect painted = CGRectInset(CGPathGetPathBoundingBox(segment.path), -width / 2, -width / 2);
        XCTAssertTrue(CGRectContainsRect(ring.bounds, painted), @"%@", NSStringFromCGRect(painted));
    }
}

/// 第一行边框落在第一个物理像素，边框内侧没有多余的半透明像素。
- (void)testTableBorderOccupiesOnePhysicalPixel {
    for (NSNumber *scale in @[@2, @3]) {
        JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
        table.contentScaleFactor = scale.doubleValue;
        table.backgroundColor = UIColor.whiteColor;
        table.lineColor = UIColor.blueColor;
        table.beginSpace = 0;
        table.dataArr = @[@[@"A", @"B"], @[@"C", @"D"]];
        [table showAnimation];
        [table.layer displayIfNeeded];
        CGFloat pixel = 1 / scale.doubleValue;
        XCTAssertTrue(LayerDrawsBlueAtScale(table.layer, CGPointMake(18, pixel / 2), scale.doubleValue));
        ChartPixel inside = PixelInChartLayerAtScale(table.layer, CGPointMake(18, pixel * 1.5), scale.doubleValue);
        XCTAssertEqual(inside.red, 255);
        XCTAssertEqual(inside.green, 255);
    }
}

/// 长年月标签和低位时间轴都不使文字超出折线图的局部边界。
- (void)testLineAxisLabelsFitNarrowTranslatedBounds {
    JHObservedLine *chart = [self lineChart];
    chart.axisLabelFrames = [NSMutableArray array];
    chart.frame = CGRectMake(0, 0, 77.5, 53.25);
    chart.bounds = CGRectMake(8.25, 4.5, 77.5, 53.25);
    chart.contentInsets = UIEdgeInsetsMake(5, 10, 1, 2);
    chart.xLineDataArr = @[@"25 December 2026 09:45", @"27 December"];
    chart.xDescTextFontSize = 11;
    chart.valueArr = @[@[@1, @2]];
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertGreaterThan(chart.axisLabelFrames.count, 0u);
    for (NSValue *value in chart.axisLabelFrames) XCTAssertTrue(CGRectContainsRect(chart.bounds, value.CGRectValue));
}

/// 边距大过画布时 CGRect 的负尺寸不会产生反向绘图区或可点击数据。
- (void)testExhaustedInsetsDoNotPaintOrHitReversedPlots {
    CGRect frame = CGRectMake(0, 0, 61.5, 60.5);
    JHBulletChart *bullet = [[JHBulletChart alloc] initWithFrame:frame];
    bullet.items = @[[[JHBulletItem alloc] initWithTitle:@"A" value:5 target:8 rangeLimits:@[@10]]];
    JHParetoChart *pareto = [[JHParetoChart alloc] initWithFrame:frame];
    pareto.categoryTitles = @[@"A"];
    pareto.categoryValues = @[@3];
    JHFunnelChart *funnel = [[JHFunnelChart alloc] initWithFrame:frame];
    funnel.values = @[@2, @1];
    CGPoint reversedPlotPoint = CGPointMake(31, 30);
    for (JHChart *chart in @[bullet, pareto, funnel]) {
        chart.backgroundColor = UIColor.whiteColor;
        chart.contentInsets = UIEdgeInsetsMake(42, 40, 42, 40);
        chart.animationDuration = 0;
        [chart showAnimation];
        XCTAssertNil([chart dataSelectionAtPoint:reversedPlotPoint], @"%@", chart.class);
        [chart.layer displayIfNeeded];
        ChartPixel pixel = PixelInChartLayerAtScale(chart.layer, reversedPlotPoint, 3);
        XCTAssertEqual(pixel.red, 255);
        XCTAssertEqual(pixel.green, 255);
    }
    XCTAssertEqual([bullet itemIndexAtPoint:reversedPlotPoint], NSNotFound);
    XCTAssertEqual([pareto categoryIndexAtPoint:reversedPlotPoint], NSNotFound);

    JHTableChart *table = [[JHTableChart alloc] initWithFrame:frame];
    table.beginSpace = 40;
    table.backgroundColor = UIColor.whiteColor;
    table.lineColor = UIColor.blueColor;
    table.dataArr = @[@[@"A", @"B"]];
    [table showAnimation];
    [table.layer displayIfNeeded];
    ChartPixel border = PixelInChartLayerAtScale(table.layer, CGPointMake(31, 40.25), 3);
    XCTAssertEqual(border.red, 255);
    XCTAssertEqual(border.green, 255);
}

/// 平移表格后，正文自定义视图和点击命中使用相同的局部坐标。
- (void)testTranslatedTableSelectsRenderedSubview {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 280, 240)];
    table.delegate = self;
    table.colTitleArr = @[@"Left", @"Right"];
    table.dataArr = @[@[@1, @2], @[@3, @4]];
    [table showAnimation];
    DrawChart(table);
    CGPoint original = table.subviews.lastObject.center;
    table.bounds = CGRectOffset(table.bounds, 40, 54);
    [table layoutIfNeeded];
    DrawChart(table);
    CGPoint displayed = table.subviews.lastObject.center;
    XCTAssertEqualWithAccuracy(displayed.x, original.x + 40, 0.001);
    XCTAssertEqualWithAccuracy(displayed.y, original.y + 54, 0.001);
    [table selectCellAtPoint:displayed];
    XCTAssertEqualObjects(self.selectedTableLocation, (@[@1, @1, @0]));
    XCTAssertEqualObjects(self.selectedTableValue, @4);
}

/// 重复刻度截断后仍按有效前缀插值，不能跨越重复位置外推。
- (void)testLineInterpolatesOnlyThroughValidTickPrefix {
    JHObservedLine *line = [self lineChart];
    line.yLineDataArr = @[@0, @10, @30, @30, @50];
    line.valueArr = @[@[@10, @20, @40]];
    [line showAnimation];
    NSArray<CALayer *> *layers = line.layer.sublayers;
    CGFloat step = line.chartOrigin.y - layers[1].position.y;
    XCTAssertTrue(step > 0);
    XCTAssertEqualWithAccuracy(layers[2].position.y, line.chartOrigin.y - 1.5 * step, 0.001);
    XCTAssertEqualWithAccuracy(layers[3].position.y, line.chartOrigin.y, 0.001);
}

/// 各项都是有限数时，即使其和超过 double 上限，饼图和圆环仍按比例绘制。
- (void)testPieAndRingKeepProportionsWhenSumOverflows {
    NSArray *values = @[@(DBL_MAX), @(DBL_MAX)];
    CGRect frame = CGRectMake(0, 0, 320, 240);
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:frame];
    pie.valueArr = values;
    pie.descArr = @[@"One", @"Two"];
    pie.animationDuration = 0;
    [pie showAnimation];
    NSArray<NSNumber *> *ends = [pie valueForKey:@"endAngles"];
    XCTAssertEqual(ends.count, 2u);
    XCTAssertEqualWithAccuracy(ends[0].doubleValue, M_PI, 0.001);
    JHPieForeBGView *front = SubviewsOfClass(pie, JHPieForeBGView.class).firstObject;
    front.select(1, CGPointMake(60, 60));
    JHShowInfoView *info = SubviewsOfClass(front, JHShowInfoView.class).firstObject;
    XCTAssertTrue([info.showContentString hasSuffix:@"50.0%"]);
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:frame];
    ring.valueDataArr = values;
    ring.fillColorArray = @[UIColor.redColor, UIColor.blueColor];
    ring.segmentSpacingDegrees = 0;
    ring.animationDuration = 0;
    [ring showAnimation];
    CGFloat radius = [[ring valueForKey:@"radius"] doubleValue];
    CGPoint edge = CGPointMake(ring.chartOrigin.x + radius, ring.chartOrigin.y);
    ChartPixel right = PixelInChartLayer(ring.layer, edge);
    XCTAssertGreaterThan(right.red, 230);
    XCTAssertLessThan(right.blue, 12);
    XCTAssertTrue(LayerDrawsBlueAtPoint(ring.layer, CGPointMake(ring.chartOrigin.x - radius, ring.chartOrigin.y)));
}

/// 自动 Y 轴取到最大有限数时仍能把散点放到最高刻度。
- (void)testScatterDrawsMaximumFiniteY {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    chart.xLineDataArray = @[@0, @2];
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(1, DBL_MAX)]];
    [chart showAnimation];
    CAShapeLayer *dot = (CAShapeLayer *)chart.layer.sublayers.firstObject.sublayers.firstObject;
    XCTAssertNotNil(dot);
    CGRect circle = CGPathGetBoundingBox(dot.path);
    XCTAssertEqualWithAccuracy(circle.size.height, 2 * chart.maxRadius, 0.001);
    XCTAssertEqualWithAccuracy(CGRectGetMidY(circle), chart.contentInsets.top + 10, 0.001);
}

/// 用实际农历闰月的月名和各日期的星期交叉验证稀疏日历。
- (void)testCalendarHeatmapPlacesAndLabelsChineseLeapMonth {
    NSCalendar *gregorian = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    gregorian.timeZone = [NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierChinese];
    calendar.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    calendar.timeZone = gregorian.timeZone;
    calendar.firstWeekday = 2;
    NSDate *start = ChartDate(gregorian, 2023, 1, 1, 0);
    NSDate *leap = ChartDate(gregorian, 2023, 3, 22, 0), *end = ChartDate(gregorian, 2025, 1, 1, 0);
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    [chart setCalendarValues:@{start:@1, leap:@2, end:@3} fromDate:start throughDate:end calendar:calendar];
    NSUInteger column = (6 + [gregorian components:NSCalendarUnitDay fromDate:start toDate:leap options:0].day) / 7;
    XCTAssertEqualObjects(chart.values[2][column], @2);
    XCTAssertEqualObjects([chart dateForRow:2 column:column], leap);
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = calendar.locale;
    formatter.calendar = calendar;
    formatter.timeZone = calendar.timeZone;
    formatter.dateFormat = @"MMM";
    XCTAssertEqualObjects(chart.xLabels[column], [formatter stringFromDate:leap]);
}

/// 刻度字符串在提交后可被调用方修改；清空后的重绘也不能留下轴标签。
- (void)testScatterKeepsSubmittedTickTextAndClearsAxes {
    JHObservedScatter *chart = [[JHObservedScatter alloc] initWithFrame:CGRectMake(0, 0, 300, 200)];
    chart.xLabels = [NSMutableArray array];
    NSMutableString *last = [@"2" mutableCopy];
    chart.xLineDataArray = @[@0, last];
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(1, 10)]];
    [chart showAnimation];
    [last setString:@"3"];
    DrawChart(chart);
    XCTAssertTrue([chart.xLabels containsObject:@"2"]);
    [chart.xLabels removeAllObjects];
    [chart clear];
    DrawChart(chart);
    XCTAssertEqual(chart.xLabels.count, 0u);
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertTrue([chart.xLabels containsObject:@"3"]);
}

/// 平移 bounds 后，逐点图层和密集画布都应在父视图的同一像素显示。
- (void)testTranslatedScatterPaintsSamePixelInSparseAndDenseModes {
    CGRect frame = CGRectMake(0, 0, 300, 220);
    UIView *parent = [[UIView alloc] initWithFrame:frame];
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:frame];
    chart.contentInsets = UIEdgeInsetsZero;
    chart.xLineDataArray = @[@0, @2];
    [parent addSubview:chart];
    NSMutableArray *points = [NSMutableArray array];
    NSValue *middle = [NSValue valueWithCGPoint:CGPointMake(1, 5)];
    for (NSNumber *count in @[@2, @200]) {
        [points removeAllObjects];
        [points addObject:[NSValue valueWithCGPoint:CGPointMake(0, 10)]];
        while (points.count < count.unsignedIntegerValue) [points addObject:middle];
        chart.valueDataArray = points;
        for (NSValue *offset in @[[NSValue valueWithCGPoint:CGPointZero], [NSValue valueWithCGPoint:CGPointMake(24, 36)]]) {
            chart.bounds = (CGRect){offset.CGPointValue, frame.size};
            [chart showAnimation];
            [chart.layer displayIfNeeded];
            [chart.layer.sublayers.firstObject displayIfNeeded];
            XCTAssertTrue(LayerDrawsBlueAtPoint(parent.layer, CGPointMake(145, 115)));
        }
    }
}

/// 雷达只连接已定义维度的有限值，提示沿用提交时的文字。
- (void)testRadarUsesFiniteValuesOfDeclaredAxesOnly {
    JHRadarChart *chart = [[JHRadarChart alloc] initWithFrame:CGRectMake(0, 0, 320, 320)];
    chart.showsAxisValuesOnTap = YES;
    chart.valueDescArray = @[@"A", @"B", @"C"];
    NSMutableString *score = [@"20" mutableCopy];
    chart.valueDataArray = @[@[score, NSNull.null, @30, @100], @[@(NAN), @10]];
    [chart showAnimation];
    [score setString:@"90"];
    [chart handleAxisTap:(UITapGestureRecognizer *)chart.subviews[0].gestureRecognizers.firstObject];
    XCTAssertEqualObjects([(UILabel *)chart.subviews.lastObject text], @"A  20");
    [chart handleAxisTap:(UITapGestureRecognizer *)chart.subviews[1].gestureRecognizers.firstObject];
    XCTAssertEqualObjects([(UILabel *)chart.subviews.lastObject text], @"B  10");
    CAShapeLayer *series = [[chart valueForKey:@"seriesLayers"] firstObject];
    XCTAssertEqualWithAccuracy(CGRectGetMinY(CGPathGetBoundingBox(series.path)), chart.chartOrigin.y - 22, 0.001);
    chart.perfectNumber = NAN;
    [chart showAnimation];
    XCTAssertEqual(chart.subviews.count, 0u);
    chart.perfectNumber = 100;
    [chart showAnimation];
    XCTAssertEqual(chart.subviews.count, 3u);
}


/// 非等距时间轴保留真实比例，缩放后选中仍返回原始下标。
- (void)testContinuousLineViewportAndSelection {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:CGRectMake(0, 0, 320, 180)];
    chart.animationDuration = 0;
    chart.xValues = @[@0, @1, @60];
    chart.xLineDataArr = @[];
    chart.valueArr = @[@[@2, @4, @5]];
    chart.enablesViewportInteraction = YES;
    chart.stepMode = JHLineChartStepModeAfter;
    chart.hasPoint = NO;
    chart.showPointDescription = NO;
    chart.showValueLeadingLine = NO;
    __block NSUInteger picked = NSNotFound;
    __block double value = NAN;
    chart.selectionHandler = ^(JHLineChart *sender, NSUInteger series, NSUInteger index, double selected) {
        picked = index;
        value = selected;
    };
    [chart showAnimation];
    NSArray *geometry = [chart valueForKey:@"pointSeries"];
    const CGPoint *points = [geometry[0] bytes];
    XCTAssertEqualWithAccuracy((points[1].x - points[0].x) / (points[2].x - points[0].x), 1.0 / 60, 0.0001);
    XCTAssertFalse([chart setViewportFromFraction:0.9 toFraction:0.5]);
    XCTAssertTrue([chart setViewportFromFraction:0 toFraction:0.05]);
    [chart layoutIfNeeded];
    geometry = [chart valueForKey:@"pointSeries"];
    points = [geometry[0] bytes];
    XCTAssertTrue([chart selectSampleNearPoint:points[1]]);
    XCTAssertEqual(picked, 1u);
    XCTAssertEqualWithAccuracy(value, 4, 0.001);
    if (@available(iOS 15.0, *)) XCTAssertNotNil(chart.accessibilityChartDescriptor);
    [chart clear];
    XCTAssertFalse([chart selectSampleNearPoint:CGPointMake(40, 50)]);
}

/// 柱图滚动时固定轴位置，折线命中索引跳过空值且保留原始组号。
- (void)testPinnedColumnAxisAndOverlaySelection {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 180, 180)];
    chart.animationDuration = 0;
    chart.pinsValueAxis = YES;
    chart.isShowLineChart = YES;
    chart.columnWidth = 32;
    chart.valueArr = @[@[@1], @[@3], @[@2], @[@4], @[@5], @[@3], @[@4], @[@5]];
    chart.lineValueArray = @[@1, NSNull.null, @3, @4, @5, @3, @4, @5];
    [chart showAnimation];
    UIScrollView *scroll = [chart valueForKey:@"BGScrollView"];
    CALayer *axis = [chart valueForKey:@"pinnedAxis"];
    XCTAssertNotNil(axis);
    XCTAssertEqual(axis.superlayer, chart.layer);
    CGRect fixedFrame = axis.frame;
    scroll.contentOffset = CGPointMake(80, 0);
    XCTAssertTrue(CGRectEqualToRect(axis.frame, fixedFrame));
    NSArray<NSValue *> *line = [chart valueForKey:@"drawLineValue"];
    CGPoint sample = [chart convertPoint:line[1].CGPointValue fromView:scroll];
    XCTAssertEqual([chart lineGroupAtPoint:sample], 2u);
    [chart setCategoryScale:2 anchoredAtPoint:CGPointMake(100, 50)];
    [chart layoutIfNeeded];
    XCTAssertEqualWithAccuracy(chart.categoryScale, 2, 0.001);
    XCTAssertGreaterThan(scroll.contentOffset.x, 80);
}

/// 合并覆盖矩形，重叠和越界区域按文档处理。
- (void)testMergedTableBoundsAndOverlaps {
    JHTableChart *chart = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 320, 200)];
    chart.dataArr = @[@[@"Anchor", @"A", @"Independent"], @[@"B", @"C", @"Separate"]];
    JHTableCellSpan *span = [[JHTableCellSpan alloc] initWithRows:NSMakeRange(0, 2) columns:NSMakeRange(0, 2)];
    chart.cellSpans = @[span,
        [[JHTableCellSpan alloc] initWithRows:NSMakeRange(1, 1) columns:NSMakeRange(1, 2)],
        [[JHTableCellSpan alloc] initWithRows:NSMakeRange(0, 3) columns:NSMakeRange(2, 1)]];
    chart.delegate = self;
    [chart showAnimation];
    XCTAssertEqual([chart cellSpanAtRow:1 column:1], span);
    XCTAssertNil([chart cellSpanAtRow:1 column:2]);
    DrawChart(chart);
    [chart selectCellAtPoint:CGPointMake(150, 75)];
    XCTAssertEqualObjects(self.selectedTableLocation, (@[@0, @0, @0]));
    XCTAssertEqualObjects(self.selectedTableValue, @"Anchor");
    chart.cellSpans = @[];
    XCTAssertNil([chart cellSpanAtRow:1 column:1]);
}

/// 成交量比较按价位聚合，最后一个价位端点归入最后一箱。
- (void)testVolumeProfileBinsValueAreaAndUpperEndpoint {
    JHVolumeProfileChart *chart = [[JHVolumeProfileChart alloc] initWithFrame:CGRectMake(0, 0, 280, 180)];
    chart.minimumPrice = @0;
    chart.maximumPrice = @4;
    chart.binCount = 4;
    chart.samples = @[
        [[JHPriceVolumeSample alloc] initWithPrice:0 volume:2],
        [[JHPriceVolumeSample alloc] initWithPrice:1 volume:4],
        [[JHPriceVolumeSample alloc] initWithPrice:2 volume:8],
        [[JHPriceVolumeSample alloc] initWithPrice:4 volume:3],
        [[JHPriceVolumeSample alloc] initWithPrice:5 volume:50],
    ];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.binEdges, (@[@0, @1, @2, @3, @4]));
    XCTAssertEqualObjects(chart.binVolumes, (@[@2, @4, @8, @3]));
    XCTAssertEqual(chart.pointOfControlIndex, 2u);
    XCTAssertTrue(NSEqualRanges(chart.valueArea, NSMakeRange(1, 2)));
    XCTAssertEqual([chart binIndexAtPoint:CGPointMake(80, 20)], 3u);
    DrawChart(chart);
}

/// 统计图在密度网格之外保留精确分位数，并处理单样本与空分组。
- (void)testViolinQuartilesAndDegenerateGroups {
    JHViolinChart *chart = [[JHViolinChart alloc] initWithFrame:CGRectMake(0, 0, 280, 180)];
    chart.sampleGroups = @[@[@9, @1, @5, @3, @7], @[@2], @[]];
    chart.groupTitles = @[@"Five", @"Single", @"Empty"];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.quartiles, (@[@[@3, @5, @7], @[@2, @2, @2], @[]]));
    DrawChart(chart);
}

/// 子弹图和带环网络能绘制、命中并在清除后释放快照。
- (void)testBulletAndCyclicNetworkHitTesting {
    JHBulletChart *bullet = [[JHBulletChart alloc] initWithFrame:CGRectMake(0, 0, 280, 180)];
    bullet.items = @[[[JHBulletItem alloc] initWithTitle:@"A" value:-5 target:2 rangeLimits:@[@-10, @0, @5]],
                     [[JHBulletItem alloc] initWithTitle:@"B" value:8 target:5 rangeLimits:@[@0, @5, @10]]];
    [bullet showAnimation];
    XCTAssertEqual([bullet itemIndexAtPoint:CGPointMake(90, 140)], 1u);
    DrawChart(bullet);
    [bullet clear];
    XCTAssertEqual([bullet itemIndexAtPoint:CGPointMake(90, 140)], NSNotFound);

    JHNetworkChart *network = [[JHNetworkChart alloc] initWithFrame:CGRectMake(0, 0, 300, 200)];
    network.contentInsets = UIEdgeInsetsZero;
    network.nodeTitles = @[@"A", @"B", @"C", @"D"];
    network.nodePositions = @[[NSValue valueWithCGPoint:CGPointMake(0.2, 0.2)],
        [NSValue valueWithCGPoint:CGPointMake(0.8, 0.2)], [NSValue valueWithCGPoint:CGPointMake(0.5, 0.8)],
        [NSValue valueWithCGPoint:CGPointMake(0.2, 0.8)]];
    network.links = @[[[JHNetworkLink alloc] initWithSourceIndex:0 targetIndex:1],
        [[JHNetworkLink alloc] initWithSourceIndex:1 targetIndex:0],
        [[JHNetworkLink alloc] initWithSourceIndex:2 targetIndex:2],
        [[JHNetworkLink alloc] initWithSourceIndex:3 targetIndex:99]];
    network.directed = YES;
    [network showAnimation];
    XCTAssertEqual([network nodeIndexAtPoint:CGPointMake(150, 160)], 2u);
    DrawChart(network);
    network.nodePositions = nil;
    [network showAnimation];
    XCTAssertEqual([[network valueForKey:@"displayLinks"] count], 3u);
    DrawChart(network);
}

/// 密集窗口缩减路径点，命中极值时仍返回完整数据集中的索引。
- (void)testDenseLineSamplingRetainsOriginalPeak {
    NSUInteger count = 18000, peak = 8193;
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:count];
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) {
        [labels addObject:@(i)];
        [values addObject:i == peak ? @50 : @12];
    }
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:CGRectMake(0, 0, 310, 200)];
    chart.animationDuration = 0;
    chart.enablesViewportInteraction = YES;
    chart.hasPoint = NO;
    chart.showPointDescription = NO;
    chart.showValueLeadingLine = NO;
    chart.xValues = labels;
    chart.valueArr = @[values];
    chart.contentScaleFactor = 1;
    [chart showAnimation];
    NSData *data = [[chart valueForKey:@"pointSeries"] firstObject];
    NSUInteger projected = data.length / sizeof(CGPoint);
    XCTAssertLessThan(projected, count / 2);
    const CGPoint *points = data.bytes;
    CGPoint top = CGPointMake(0, CGFLOAT_MAX);
    for (NSUInteger i = 0; i < projected; i++) {
        if (points[i].y < top.y) top = points[i];
    }
    __block NSUInteger picked = NSNotFound;
    chart.selectionHandler = ^(JHLineChart *sender, NSUInteger series, NSUInteger index, double value) {
        picked = index;
        XCTAssertEqualWithAccuracy(value, 50, 0.001);
    };
    XCTAssertTrue([chart selectSampleNearPoint:top]);
    XCTAssertEqual(picked, peak);
}

/// 缩放改变可见分块的坐标，同时复用预先生成的分块计划。
- (void)testDenseColumnZoomReusesTileLayout {
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:600];
    for (NSUInteger i = 0; i < 600; i++) [values addObject:@[@(i % 20 + 1)]];
    for (NSUInteger direction = 0; direction < 2; direction++) {
        JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 320, 200)];
        chart.orientation = (JHColumnChartOrientation)direction;
        chart.animationDuration = 0;
        chart.valueArr = values;
        [chart showAnimation];
        NSArray *tiles = [chart valueForKey:@"tiles"];
        XCTAssertEqual(tiles.count, 600u);
        UIScrollView *scroll = [chart valueForKey:@"BGScrollView"];
        CGSize before = scroll.contentSize;
        [chart setCategoryScale:1.5 anchoredAtPoint:CGPointMake(150, 80)];
        [chart layoutIfNeeded];
        XCTAssertTrue(tiles == [chart valueForKey:@"tiles"]);
        XCTAssertGreaterThan(direction ? scroll.contentSize.height : scroll.contentSize.width,
                             direction ? before.height : before.width);
    }
}

/// 在下一批数据提交前，缩放和点击仍返回已显示的原始折线读数。
- (void)testColumnOverlaySelectionUsesSubmittedValues {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 0, 320, 180)];
    chart.animationDuration = 0;
    chart.isShowLineChart = YES;
    chart.valueArr = @[@[@1], @[@5], @[@4]];
    NSMutableArray *values = [@[@1, @3, @4] mutableCopy];
    chart.lineValueArray = values;
    JHOverlayRecorder *recorder = [JHOverlayRecorder new];
    chart.delegate = recorder;
    [chart showAnimation];
    [values removeAllObjects];
    chart.lineValueArray = @[@7];
    [chart setCategoryScale:1.5 anchoredAtPoint:CGPointMake(80, 80)];
    [chart layoutIfNeeded];
    UIScrollView *scroll = [chart valueForKey:@"BGScrollView"];
    NSArray<NSValue *> *points = [chart valueForKey:@"drawLineValue"];
    JHChartTestTap *tap = [JHChartTestTap new];
    tap.point = [chart convertPoint:points[1].CGPointValue fromView:scroll];
    [chart selectOverlayPoint:tap];
    XCTAssertEqual(recorder.group, 1u);
    XCTAssertEqual(recorder.value, 3);
    [chart showAnimation];
    points = [chart valueForKey:@"drawLineValue"];
    XCTAssertEqual(points.count, 1u);
    tap.point = [chart convertPoint:points[0].CGPointValue fromView:scroll];
    [chart selectOverlayPoint:tap];
    XCTAssertEqual(recorder.group, 0u);
    XCTAssertEqual(recorder.value, 7);

    chart.valueArr = nil;
    [chart showAnimation];
    chart.valueArr = @[@[@9]];
    chart.frame = CGRectMake(0, 0, 360, 200);
    [chart layoutIfNeeded];
    XCTAssertEqual([[chart valueForKey:@"drawLineValue"] count], 0u);
    [chart showAnimation];
    XCTAssertEqual([[chart valueForKey:@"drawLineValue"] count], 1u);
}

/// 已提交的标签、曲线和堆叠量在缩放和尺寸变化后仍属于同一批数据。
- (void)testLineLayoutKeepsSubmittedAxisAndSeriesTogether {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:CGRectMake(0, 0, 320, 180)];
    chart.animationDuration = 0;
    chart.enablesViewportInteraction = YES;
    chart.contentFill = YES;
    chart.areaStacking = JHLineChartAreaStackingAbsolute;
    chart.xValues = @[@0, @10, @20];
    NSMutableString *oldValue = [@"5" mutableCopy];
    chart.valueArr = @[@[@2, oldValue, @8]];
    [chart showAnimation];
    [oldValue setString:@"999"];
    chart.xValues = @[@0, @1, @2, @3, @20];
    chart.valueArr = @[@[@1, @11, @21, @31, @41], @[@3, @3, @3, @3, @3]];
    chart.frame = CGRectMake(0, 0, 360, 180);
    [chart layoutIfNeeded];
    NSArray<NSData *> *geometry = [chart valueForKey:@"pointSeries"];
    XCTAssertEqual(geometry.count, 1u);
    XCTAssertEqual(geometry[0].length, 3 * sizeof(CGPoint));
    const CGPoint *points = geometry[0].bytes;
    XCTAssertEqualWithAccuracy((points[1].x - points[0].x) / (points[2].x - points[0].x), 0.5, 1e-8);
    [chart accessibilityIncrement];
    [chart accessibilityIncrement];
    XCTAssertTrue([chart.accessibilityValue hasPrefix:@"10,"]);
    XCTAssertTrue([chart.accessibilityValue hasSuffix:@" 5"]);
    [chart showAnimation];
    geometry = [chart valueForKey:@"pointSeries"];
    XCTAssertEqual(geometry.count, 2u);
    XCTAssertEqual(geometry[0].length, 5 * sizeof(CGPoint));
    points = geometry[0].bytes;
    XCTAssertEqualWithAccuracy((points[1].x - points[0].x) / (points[4].x - points[0].x), 0.05, 1e-8);
}

/// 分箱下端点属于本档，相邻浮点数分别位于边界两侧，最高价属于末档。
- (void)testVolumeProfileUsesPublishedBinEdges {
    JHVolumeProfileChart *chart = [[JHVolumeProfileChart alloc] initWithFrame:CGRectMake(0, 0, 320, 180)];
    chart.minimumPrice = @100;
    chart.maximumPrice = @200;
    chart.binCount = 10;
    chart.samples = @[[[JHPriceVolumeSample alloc] initWithPrice:100 volume:1]];
    [chart showAnimation];
    NSArray<NSNumber *> *edges = chart.binEdges;
    for (NSUInteger i = 1; i < chart.binCount; i++) {
        double price = edges[i].doubleValue;
        XCTAssertEqual(price, 100.0 + i * 10.0);
        chart.samples = @[[[JHPriceVolumeSample alloc] initWithPrice:nextafter(price, -INFINITY) volume:1],
                          [[JHPriceVolumeSample alloc] initWithPrice:price volume:2],
                          [[JHPriceVolumeSample alloc] initWithPrice:nextafter(price, INFINITY) volume:4]];
        [chart showAnimation];
        XCTAssertEqual(chart.pointOfControlIndex, i);
        XCTAssertEqualObjects(chart.binVolumes[i - 1], @1);
        XCTAssertEqualObjects(chart.binVolumes[i], @6);
    }
}

/// 跨数量级的数据保留每档的原始成交量，百分之百价值区覆盖两端的成交。
- (void)testVolumeProfilePreservesSmallVolumesAndFullValueArea {
    JHVolumeProfileChart *chart = [[JHVolumeProfileChart alloc] initWithFrame:CGRectZero];
    chart.minimumPrice = @(-DBL_MAX);
    chart.maximumPrice = @(DBL_MAX);
    chart.binCount = 4;
    chart.valueAreaFraction = 1;
    chart.samples = @[[[JHPriceVolumeSample alloc] initWithPrice:-DBL_MAX volume:DBL_MIN],
                      [[JHPriceVolumeSample alloc] initWithPrice:DBL_MAX volume:DBL_MAX]];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.binEdges[2], @0);
    XCTAssertEqualObjects(chart.binVolumes.firstObject, @(DBL_MIN));
    XCTAssertEqualObjects(chart.binVolumes.lastObject, @(DBL_MAX));
    XCTAssertTrue(NSEqualRanges(chart.valueArea, NSMakeRange(0, 4)));
}

/// 整表高度在合并和拆分后均按即时列宽重新测量。
- (void)testTableHeightFollowsMergingAndUnmerging {
    JHTableChart *chart = [[JHTableChart alloc] initWithFrame:CGRectMake(0, 0, 240, 200)];
    chart.automaticallySizesRows = YES;
    chart.minHeightItems = 10;
    chart.dataArr = @[@[@"Some long table text that wraps onto several lines in a narrow column and needs less height when two columns are merged.", @"B"]];
    CGFloat original = [chart heightFromThisDataSource];
    JHTableCellSpan *span = [[JHTableCellSpan alloc] initWithRows:NSMakeRange(0, 1) columns:NSMakeRange(0, 2)];
    chart.cellSpans = @[span];
    CGFloat merged = [chart heightFromThisDataSource];
    XCTAssertLessThan(merged, original);
    chart.cellSpans = @[];
    XCTAssertEqual([chart heightFromThisDataSource], original);
}

/// 八个日期使用日期格式，只有调用方提供的非空标签才覆盖日期。
- (void)testEightDatesUseFormattedLabelsUnlessOverridden {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:CGRectMake(0, 0, 320, 180)];
    chart.animationDuration = 0;
    NSMutableArray *dates = [NSMutableArray array];
    for (NSUInteger i = 0; i < 8; i++) [dates addObject:[NSDate dateWithTimeIntervalSince1970:86400 * i]];
    NSDateFormatter *format = [NSDateFormatter new];
    format.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    format.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    format.dateFormat = @"yyyy-MM-dd";
    chart.xDateFormatter = format;
    chart.xValues = dates;
    chart.valueArr = @[@[@1, @2, @3, @4, @5, @6, @7, @8]];
    [chart showAnimation];
    [chart accessibilityIncrement];
    XCTAssertTrue([chart.accessibilityValue hasPrefix:@"1970-01-01,"]);
    if (@available(iOS 15.0, *)) XCTAssertEqualObjects(chart.accessibilityChartDescriptor.series[0].dataPoints[0].label, @"1970-01-01");
    chart.xLineDataArr = @[@"Opening", NSNull.null, @"C", @"D", @"E", @"F", @"G", @"H"];
    [chart showAnimation];
    [chart accessibilityIncrement];
    XCTAssertTrue([chart.accessibilityValue hasPrefix:@"Opening,"]);
    [chart accessibilityIncrement];
    XCTAssertTrue([chart.accessibilityValue hasPrefix:@"1970-01-02,"]);
}

/// 两侧的邻点只参与描边，在窗口内没有样本时不能产生选择事件。
- (void)testViewportSelectionExcludesBothDrawingNeighbors {
    JHLineChart *chart = [self lineChart];
    chart.xValues = @[@0, @49, @50, @51, @100];
    chart.valueArr = @[@[@5, @5, @5, @5, @5]];
    chart.enablesViewportInteraction = YES;
    __block NSUInteger picked = NSNotFound;
    chart.selectionHandler = ^(JHLineChart *sender, NSUInteger series, NSUInteger index, double value) { picked = index; };
    [chart showAnimation];
    [chart setViewportFromFraction:0 toFraction:0.5];
    [chart layoutIfNeeded];
    NSArray<NSData *> *geometry = [chart valueForKey:@"pointSeries"];
    const CGPoint *points = geometry[0].bytes;
    XCTAssertTrue([chart selectSampleNearPoint:points[3]]);
    XCTAssertEqual(picked, 2u);
    [chart setViewportFromFraction:0.491 toFraction:0.499];
    [chart layoutIfNeeded];
    XCTAssertFalse([chart selectSampleNearPoint:CGPointMake(160, 100)]);
}

/// 正负跨越时分别验证前跳、后跳和居中阶梯的正负填充边界。
- (void)testStackedStepSignChangesAtConfiguredX {
    JHLineChart *chart = [self lineChart];
    chart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndFouthQuardrant;
    chart.contentFill = YES;
    chart.areaStacking = JHLineChartAreaStackingAbsolute;
    chart.xLineDataArr = @[@"A", @"B"];
    for (NSNumber *direction in @[@1, @(-1)]) {
        double sign = direction.doubleValue;
        chart.valueArr = @[@[@(10 * sign), @(-10 * sign)]];
        for (NSNumber *mode in @[@(JHLineChartStepModeBefore), @(JHLineChartStepModeCenter), @(JHLineChartStepModeAfter)]) {
            chart.stepMode = mode.integerValue;
            [chart showAnimation];
            NSArray<NSData *> *geometry = [chart valueForKey:@"pointSeries"];
            const CGPoint *points = geometry[0].bytes;
            CAShapeLayer *fill = (CAShapeLayer *)chart.layer.sublayers[0];
            CGFloat jump = chart.stepMode == JHLineChartStepModeBefore ? 0 : chart.stepMode == JHLineChartStepModeCenter ? 0.5 : 1;
            for (NSNumber *position in @[@0.1, @0.45, @0.55, @0.9]) {
                CGFloat t = position.doubleValue, x = points[0].x + t * (points[1].x - points[0].x);
                CGPoint firstSide = CGPointMake(x, (points[0].y + chart.chartOrigin.y) / 2);
                CGPoint lastSide = CGPointMake(x, (points[1].y + chart.chartOrigin.y) / 2);
                XCTAssertEqual(CGPathContainsPoint(fill.path, NULL, firstSide, NO), t < jump);
                XCTAssertEqual(CGPathContainsPoint(fill.path, NULL, lastSide, NO), t > jump);
            }
        }
    }
}

/// 音频下采样在桶内和跨桶缺测时都保留断点，且断点两侧存在有限值。
- (void)testAudioGraphKeepsGapsAcrossSamplingThreshold {
    if (@available(iOS 15.0, *)) {
        for (NSNumber *size in @[@256, @257, @1024]) {
            JHLineChart *chart = [self lineChart];
            NSMutableArray *xs = [NSMutableArray array], *ys = [NSMutableArray array];
            for (NSUInteger i = 0; i < size.unsignedIntegerValue; i++) {
                [xs addObject:@(i)];
                [ys addObject:(i == 1 || (i >= 61 && i < 161)) ? NSNull.null : @(i)];
            }
            chart.xValues = xs;
            chart.valueArr = @[ys];
            [chart showAnimation];
            NSArray<AXDataPoint *> *points = chart.accessibilityChartDescriptor.series[0].dataPoints;
            NSMutableArray *gaps = [NSMutableArray array];
            for (NSUInteger i = 0; i < points.count; i++) {
                if (points[i].yValue) continue;
                [gaps addObject:@(points[i].xValue.number)];
                XCTAssertGreaterThan(i, 0u);
                XCTAssertLessThan(i + 1, points.count);
                XCTAssertNotNil(points[i - 1].yValue);
                XCTAssertNotNil(points[i + 1].yValue);
            }
            XCTAssertEqualObjects(gaps, (@[@1, @61]));
        }
    }
}

/// 内容未重载时，标题和视图几何的变化仍反映在无障碍描述上。
- (void)testAudioGraphMetadataAndFrameRefreshIndependently {
    if (@available(iOS 15.0, *)) {
        UIView *parent = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 500, 500)];
        JHLineChart *chart = [self lineChart];
        [parent addSubview:chart];
        chart.valueArr = @[@[@1, @2, @3]];
        [chart showAnimation];
        (void)chart.accessibilityChartDescriptor;
        chart.chartTitle = @"Latency";
        chart.chartAccessibilityXTitle = @"Time";
        chart.chartAccessibilityYTitle = @"Milliseconds";
        chart.chartAccessibilitySeriesNames = @[@"Server"];
        chart.chartAccessibilitySummary = @"Three requests";
        AXChartDescriptor *descriptor = chart.accessibilityChartDescriptor;
        XCTAssertEqualObjects(descriptor.title, @"Latency");
        XCTAssertEqualObjects(descriptor.xAxis.title, @"Time");
        XCTAssertEqualObjects(descriptor.yAxis.title, @"Milliseconds");
        XCTAssertEqualObjects(descriptor.series[0].name, @"Server");
        XCTAssertEqualObjects(descriptor.summary, @"Three requests");
        chart.frame = CGRectMake(30, 40, 360, 260);
        [chart layoutIfNeeded];
        CGRect expected = [chart convertRect:UIEdgeInsetsInsetRect(chart.bounds, chart.contentInsets) toView:parent];
        XCTAssertTrue(CGRectEqualToRect(chart.accessibilityChartDescriptor.contentFrame, expected));
    }
}

/// 稠密有向图的概览在节点选中时显示关联箭头，取消选择后恢复原图。
- (void)testDenseNetworkOverviewReflectsNodeSelection {
    JHNetworkChart *chart = [[JHNetworkChart alloc] initWithFrame:CGRectMake(0, 0, 300, 200)];
    chart.directed = YES;
    chart.nodeTitles = @[@"A", @"B"];
    chart.nodePositions = @[[NSValue valueWithCGPoint:CGPointMake(0.2, 0.5)], [NSValue valueWithCGPoint:CGPointMake(0.8, 0.5)]];
    JHNetworkLink *edge = [[JHNetworkLink alloc] initWithSourceIndex:0 targetIndex:1];
    NSMutableArray *links = [NSMutableArray arrayWithCapacity:2001];
    for (NSUInteger i = 0; i < 2001; i++) [links addObject:edge];
    chart.links = links;
    [chart showAnimation];
    DrawChart(chart);
    UIImage *initial = [chart valueForKey:@"overviewImage"];
    NSData *plain = UIImagePNGRepresentation(initial);
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertEqual(initial, [chart valueForKey:@"overviewImage"]);
    CGRect plot = UIEdgeInsetsInsetRect(chart.bounds, chart.contentInsets);
    JHChartTestTap *tap = [JHChartTestTap new];
    tap.point = CGPointMake(CGRectGetMinX(plot) + plot.size.width * 0.2, CGRectGetMidY(plot));
    [chart tapNetwork:tap];
    DrawChart(chart);
    XCTAssertNotEqualObjects(UIImagePNGRepresentation([chart valueForKey:@"overviewImage"]), plain);
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertEqualObjects(UIImagePNGRepresentation([chart valueForKey:@"overviewImage"]), plain);
    tap.point = CGPointMake(CGRectGetMidX(plot), CGRectGetMidY(plot));
    [chart tapNetwork:tap];
    DrawChart(chart);
    XCTAssertEqualObjects(UIImagePNGRepresentation([chart valueForKey:@"overviewImage"]), plain);
}

/// 等价边可复用概览，连接、位置、面积和颜色变化必须刷新相应像素。
- (void)testDenseNetworkOverviewTracksItsDrawingInputs {
    JHNetworkChart *chart = [[JHNetworkChart alloc] initWithFrame:CGRectMake(0, 0, 300, 200)];
    chart.nodeTitles = @[@"A", @"B"];
    chart.nodePositions = @[[NSValue valueWithCGPoint:CGPointMake(0.2, 0.5)],
                            [NSValue valueWithCGPoint:CGPointMake(0.8, 0.5)]];
    NSMutableArray *links = [NSMutableArray array];
    for (NSUInteger i = 0; i < 2001; i++) {
        [links addObject:[[JHNetworkLink alloc] initWithSourceIndex:0 targetIndex:1]];
    }
    chart.links = links;
    [chart showAnimation];
    DrawChart(chart);
    UIImage *original = [chart valueForKey:@"overviewImage"];
    NSData *positions = [chart valueForKey:@"positions"];
    XCTAssertNotNil(original);
    links[0] = [[JHNetworkLink alloc] initWithSourceIndex:0 targetIndex:1];
    chart.links = links;
    [chart showAnimation];
    DrawChart(chart);
    XCTAssertEqual(original, [chart valueForKey:@"overviewImage"]);
    XCTAssertEqual(positions, [chart valueForKey:@"positions"]);
    links[0] = [[JHNetworkLink alloc] initWithSourceIndex:0 targetIndex:0];
    chart.links = links;
    [chart showAnimation];
    DrawChart(chart);
    NSData *withLoop = UIImagePNGRepresentation([chart valueForKey:@"overviewImage"]);
    XCTAssertNotEqualObjects(withLoop, UIImagePNGRepresentation(original));
    chart.nodePositions = @[[NSValue valueWithCGPoint:CGPointMake(0.2, 0.1)], chart.nodePositions[1]];
    [chart showAnimation];
    DrawChart(chart);
    NSData *moved = UIImagePNGRepresentation([chart valueForKey:@"overviewImage"]);
    XCTAssertNotEqualObjects(moved, withLoop);
    chart.nodeColor = UIColor.redColor;
    DrawChart(chart);
    UIImage *recolored = [chart valueForKey:@"overviewImage"];
    XCTAssertNotEqualObjects(UIImagePNGRepresentation(recolored), moved);
    chart.bounds = CGRectMake(0, 0, 400, 240);
    DrawChart(chart);
    UIImage *resized = [chart valueForKey:@"overviewImage"];
    XCTAssertFalse(CGSizeEqualToSize(resized.size, recolored.size));
    chart.nodePositions = nil;
    chart.networkLayout = JHNetworkLayoutCircular;
    [chart showAnimation];
    NSData *circular = [chart valueForKey:@"positions"];
    XCTAssertNotEqualObjects(circular, positions);
    chart.networkLayout = JHNetworkLayoutLayered;
    [chart showAnimation];
    XCTAssertNotEqualObjects([chart valueForKey:@"positions"], circular);
}

/// 同一批重叠半透明节点只混合一次；不透明节点完全覆盖底图。
- (void)testDenseNetworkPreservesOverlappingNodeOpacity {
    JHNetworkChart *chart = [[JHNetworkChart alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
    chart.contentInsets = UIEdgeInsetsZero;
    chart.nodeTitles = @[@"A", @"B"];
    NSValue *center = [NSValue valueWithCGPoint:CGPointMake(0.5, 0.5)];
    chart.nodePositions = @[center, center];
    JHNetworkLink *edge = [[JHNetworkLink alloc] initWithSourceIndex:0 targetIndex:1];
    NSMutableArray *links = [NSMutableArray array];
    for (NSUInteger i = 0; i < 2001; i++) [links addObject:edge];
    chart.links = links;
    chart.linkColor = UIColor.clearColor;
    [chart showAnimation];
    for (NSNumber *alpha in @[@0.5, @1]) {
        chart.nodeColor = [UIColor.blueColor colorWithAlphaComponent:alpha.doubleValue];
        DrawChart(chart);
        UIImageView *view = [[UIImageView alloc] initWithImage:[chart valueForKey:@"overviewImage"]];
        ChartPixel pixel = PixelInChartLayer(view.layer, CGPointMake(50, 50));
        XCTAssertEqualWithAccuracy(pixel.alpha, 255 * alpha.doubleValue, 2);
        XCTAssertEqual(pixel.blue, pixel.alpha);
    }
}

/// 交叉盘口在每个价格分别统计价格不低于它的买单和不高于它的卖单。
- (void)testCrossedDepthBookUsesExecutableQuantitiesBetweenPrices {
    JHOrderBookDepthChart *chart = [[JHOrderBookDepthChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    chart.bids = @[[[JHOrderBookLevel alloc] initWithPrice:98 quantity:2],
                   [[JHOrderBookLevel alloc] initWithPrice:100 quantity:7]];
    chart.asks = @[[[JHOrderBookLevel alloc] initWithPrice:99 quantity:5],
                   [[JHOrderBookLevel alloc] initWithPrice:101 quantity:8]];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.valueArr[0], (@[@9, @7, @7, NSNull.null]));
    XCTAssertEqualObjects(chart.valueArr[1], (@[NSNull.null, @5, @5, @13]));
    NSArray<NSData *> *series = [chart valueForKey:@"pointSeries"];
    const CGPoint *bid = series[0].bytes;
    CAShapeLayer *fill = (id)chart.layer.sublayers.firstObject;
    CGFloat x = (bid[0].x + bid[1].x) / 2;
    XCTAssertFalse(CGPathContainsPoint(fill.path, NULL, CGPointMake(x, (bid[0].y + bid[2].y) / 2), NO));
    XCTAssertTrue(CGPathContainsPoint(fill.path, NULL, CGPointMake(x, (bid[2].y + chart.chartOrigin.y) / 2), NO));
}

/// 同长度的刻度也可能换成另一组日期；再次点选应返回当前名称。
- (void)testWaveSelectionFollowsReplacementLabels {
    JHWaveChart *chart = [[JHWaveChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    chart.contentInsets = UIEdgeInsetsZero;
    chart.xLineDataArr = @[@"Mon", @"Tue"];
    chart.valueDataArr = @[@1, @2];
    CGPoint point = CGPointMake(3, 20);
    XCTAssertTrue([chart selectDataAtPoint:point]);
    XCTAssertEqualObjects(chart.selectedData.title, @"Mon");
    chart.xLineDataArr = @[@"Wed", @"Thu"];
    XCTAssertNil(chart.selectedData);
    XCTAssertTrue([chart selectDataAtPoint:point]);
    XCTAssertEqualObjects(chart.selectedData.title, @"Wed");
}

/// 分别覆盖独立图层与密集画布，已提交点的命中位置和原始索引必须一致。
- (void)testScatterHitUsesSubmittedVisibleGlyphs {
    for (NSNumber *count in @[@4, @130]) {
        JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
        chart.contentInsets = UIEdgeInsetsZero;
        chart.xLineDataArray = @[@0, @10];
        NSMutableArray *points = [NSMutableArray array];
        for (NSUInteger i = 0; i < count.unsignedIntegerValue; i++) {
            CGPoint p = i % 2 ? CGPointMake(5, 5) : CGPointZero;
            [points addObject:[NSValue valueWithCGPoint:p]];
        }
        chart.valueDataArray = points;
        [chart showAnimation];
        chart.chartOrigin = CGPointMake(60, 60);
        CGPoint center = CGPointMake(155, 10);
        JHChartDataSelection *hit = [chart dataSelectionAtPoint:center];
        XCTAssertNotNil(hit);
        XCTAssertEqual(hit.index, points.count - 1);
        chart.maxRadius = 0;
        [chart showAnimation];
        XCTAssertNil([chart dataSelectionAtPoint:center]);
    }
}

/// 跨象限折线允许读数手势，只有自身的视口缩放和平移受限。
- (void)testNegativeXAxisAllowsInspectionGestures {
    JHLineChart *chart = [self lineChart];
    chart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndSecondQuardrant;
    chart.enablesViewportInteraction = YES;
    for (UIGestureRecognizer *gesture in chart.gestureRecognizers) {
        BOOL viewport = [gesture isKindOfClass:UIPanGestureRecognizer.class] ||
                        [gesture isKindOfClass:UIPinchGestureRecognizer.class];
        XCTAssertEqual([chart gestureRecognizerShouldBegin:gesture], !viewport);
    }
    UIScrollView *scroll = [UIScrollView new];
    [scroll addSubview:chart];
    XCTAssertTrue([chart gestureRecognizerShouldBegin:scroll.panGestureRecognizer]);
}

/// 缩放或平移后允许命中部分可见的圆点，完全裁掉的邻近点不能被选中。
- (void)testNetworkHitRespectsVisibleNodeDisc {
    JHNetworkChart *chart = [[JHNetworkChart alloc] initWithFrame:CGRectMake(0, 0, 300, 200)];
    chart.nodeTitles = @[@"A"];
    chart.nodePositions = @[[NSValue valueWithCGPoint:CGPointMake(0, 0.5)]];
    [chart showAnimation];
    CGRect plot = UIEdgeInsetsInsetRect(chart.bounds, chart.contentInsets);
    CGPoint tap = CGPointMake(CGRectGetMinX(plot) + 1, CGRectGetMidY(plot));
    [chart setViewportScale:1 translation:CGPointMake(-8, 0)];
    XCTAssertEqual([chart nodeIndexAtPoint:tap], NSNotFound);
    [chart setViewportScale:1 translation:CGPointMake(-3, 0)];
    XCTAssertEqual([chart nodeIndexAtPoint:tap], 0u);
}

/// 日历热力图的读数使用与网格相同的历法、语言和时区。
- (void)testCalendarHeatmapReadoutUsesSubmittedCalendar {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 140, 140)];
    chart.contentInsets = UIEdgeInsetsZero;
    chart.showsColorScale = NO;
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:1720000000];
    for (NSCalendarIdentifier identifier in @[NSCalendarIdentifierBuddhist, NSCalendarIdentifierGregorian]) {
        NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:identifier];
        calendar.locale = [NSLocale localeWithLocaleIdentifier:@"th_TH"];
        calendar.timeZone = [NSTimeZone timeZoneWithName:@"Asia/Bangkok"];
        calendar.firstWeekday = [calendar component:NSCalendarUnitWeekday fromDate:date];
        [chart setCalendarValues:@{date:@4} fromDate:date throughDate:date calendar:calendar];
        [chart showAnimation];
        NSDateFormatter *formatter = [NSDateFormatter new];
        formatter.locale = calendar.locale;
        formatter.calendar = calendar;
        formatter.timeZone = calendar.timeZone;
        formatter.dateStyle = NSDateFormatterMediumStyle;
        XCTAssertEqualObjects([chart dataSelectionAtPoint:CGPointMake(10, 10)].title, [formatter stringFromDate:date]);
    }
}

/// 一档的十笔成交与另一档的一笔等量成交平局时，应选较低的价位。
- (void)testEqualVolumeTotalsPreferTheLowerBin {
    JHVolumeProfileChart *chart = [[JHVolumeProfileChart alloc] initWithFrame:CGRectZero];
    chart.minimumPrice = @0;
    chart.maximumPrice = @2;
    chart.binCount = 2;
    NSMutableArray *samples = [NSMutableArray array];
    for (NSUInteger i = 0; i < 10; i++) [samples addObject:[[JHPriceVolumeSample alloc] initWithPrice:0 volume:1]];
    [samples addObject:[[JHPriceVolumeSample alloc] initWithPrice:1 volume:10]];
    chart.samples = samples;
    [chart showAnimation];
    XCTAssertEqualObjects(chart.binVolumes, (@[@10, @10]));
    XCTAssertEqual(chart.pointOfControlIndex, 0u);
}

/// 两端异号且跨度超过 double 上限时，有限横坐标仍保留真实比例。
- (void)testContinuousAxisWithExtremeFiniteEndpoints {
    JHLineChart *chart = [self lineChart];
    chart.xValues = @[@(-DBL_MAX), @(DBL_MAX * 0.5), @(DBL_MAX)];
    chart.valueArr = @[@[@2, @4, @8]];
    [chart showAnimation];
    NSArray<NSData *> *geometry = [chart valueForKey:@"pointSeries"];
    const CGPoint *points = geometry[0].bytes;
    XCTAssertEqualWithAccuracy((points[1].x - points[0].x) / (points[2].x - points[0].x), 0.75, 1e-8);
}

/// 密集折线选点同时经过抽样和普通绘制，切换视口不会混入待提交的新系列。
- (void)testDenseViewportKeepsSubmittedValuesWhenSwitchingSamplingModes {
    JHLineChart *chart = [self lineChart];
    chart.hasPoint = NO;
    chart.showPointDescription = NO;
    chart.showValueLeadingLine = NO;
    chart.enablesViewportInteraction = YES;
    NSMutableArray *xs = [NSMutableArray array], *values = [NSMutableArray array];
    for (NSUInteger i = 0; i <= 12000; i++) {
        [xs addObject:@(i)];
        [values addObject:@5];
    }
    chart.xValues = xs;
    chart.valueArr = @[values];
    [chart showAnimation];
    XCTAssertTrue([[chart valueForKey:@"sampledViewport"] boolValue]);
    [values removeAllObjects];
    chart.valueArr = @[];
    chart.xValues = @[@0, @1];
    __block double selected = NAN;
    chart.selectionHandler = ^(JHLineChart *sender, NSUInteger series, NSUInteger index, double value) { selected = value; };
    for (NSNumber *end in @[@0.501, @1]) {
        [chart setViewportFromFraction:end.doubleValue == 1 ? 0 : 0.5 toFraction:end.doubleValue];
        [chart layoutIfNeeded];
        XCTAssertEqual([[chart valueForKey:@"sampledViewport"] boolValue], end.doubleValue == 1);
        selected = NAN;
        XCTAssertTrue([chart selectSampleNearPoint:CGPointMake(145, 90)]);
        XCTAssertEqual(selected, 5);
    }
    [chart showAnimation];
    XCTAssertFalse([chart selectSampleNearPoint:CGPointMake(145, 90)]);
}

/// 修改手动纵轴刻度后，已提交的点随新刻度投影，恢复自动刻度亦如此。
- (void)testRenderedLineRespondsToExplicitYTicks {
    JHLineChart *chart = [self lineChart];
    chart.valueArr = @[@[@5, @5, @5]];
    chart.yLineDataArr = @[@0, @10];
    [chart showAnimation];
    NSArray<NSData *> *geometry = [chart valueForKey:@"pointSeries"];
    CGFloat originalHeight = chart.chartOrigin.y - ((const CGPoint *)geometry[0].bytes)[0].y;
    chart.yLineDataArr = @[@0, @20];
    [chart layoutIfNeeded];
    geometry = [chart valueForKey:@"pointSeries"];
    CGFloat height = chart.chartOrigin.y - ((const CGPoint *)geometry[0].bytes)[0].y;
    XCTAssertEqualWithAccuracy(height, originalHeight / 2, 0.001);
    chart.yLineDataArr = nil;
    [chart layoutIfNeeded];
    geometry = [chart valueForKey:@"pointSeries"];
    XCTAssertGreaterThan(chart.chartOrigin.y - ((const CGPoint *)geometry[0].bytes)[0].y, height);
}

/// 点击图例保留原索引，读取同一个 X 上所有可见系列，联动调用不回传。
- (void)testTrendLegendAndDomainSelection {
    JHLineChart *chart = [self lineChart];
    chart.xValues = @[@0, @10, @20];
    chart.seriesNames = @[@"API", @"Worker"];
    chart.showsAllSeriesInSelection = YES;
    chart.valueArr = @[@[@1, @2, @3], @[@4, @5, @6]];
    [chart showAnimation];
    UIButton *first = (UIButton *)chart.seriesLegendView.subviews.firstObject;
    chart.xValues = @[@100, @200, @300];
    chart.valueArr = @[@[@7, @8, @9]];
    [first sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertTrue([chart.hiddenSeriesIndexes containsIndex:0]);
    __block NSDictionary *readings;
    __block NSUInteger notifications = 0;
    chart.domainSelectionHandler = ^(JHLineChart *sender, id x, NSDictionary *values) {
        XCTAssertEqualObjects(x, @10);
        readings = values;
        notifications++;
    };
    NSArray<NSData *> *points = [chart valueForKey:@"pointSeries"];
    XCTAssertEqual(points.firstObject.length, 0u);
    const CGPoint *visible = points[1].bytes;
    XCTAssertTrue([chart selectSampleNearPoint:visible[1]]);
    XCTAssertEqualObjects(readings, (@{@1:@5}));
    XCTAssertTrue([chart selectXValue:@10.1]);
    XCTAssertEqual(notifications, 1u);
    if (@available(iOS 15.0, *)) {
        XCTAssertEqual(chart.accessibilityChartDescriptor.series.count, 1u);
        XCTAssertEqualObjects(chart.accessibilityChartDescriptor.series[0].name, @"Worker");
    }
}

/// 不同采样频率的配对图按原始日期高亮，并正确拒绝无交集的范围。
- (void)testTrendRangeUsesOriginalDates {
    JHLineChart *chart = [self lineChart];
    NSDate *base = [NSDate dateWithTimeIntervalSince1970:1700000000];
    chart.xValues = @[base, [base dateByAddingTimeInterval:10], [base dateByAddingTimeInterval:35]];
    chart.valueArr = @[@[@2, @3, @4]];
    [chart showAnimation];
    XCTAssertTrue([chart selectXRangeFrom:[base dateByAddingTimeInterval:2] to:[base dateByAddingTimeInterval:25]]);
    XCTAssertTrue(NSEqualRanges([[chart valueForKey:@"highlightedRange"] rangeValue], NSMakeRange(1, 1)));
    XCTAssertFalse([chart selectXRangeFrom:@0 to:@10]);
    [chart clearXRangeSelection];
    XCTAssertNil([chart valueForKey:@"rangeLayer"]);
}

/// 追加和修订保持系列对齐。坏批次、日期混用以及过期数据均按约定处理。
- (void)testStreamingKeepsAlignedSamplesAndHistoricalWindow {
    JHLineChart *chart = [self lineChart];
    chart.enablesViewportInteraction = YES;
    chart.xValues = @[@0, @1, @2, @3, @4];
    chart.valueArr = @[@[@1, @2, @3, @4, @5]];
    [chart showAnimation];
    [chart setViewportFromFraction:0.25 toFraction:0.75];
    XCTAssertTrue(([chart appendXValues:@[@5, @6] seriesValues:@[@[@6, NSNull.null]]]));
    XCTAssertEqualWithAccuracy(chart.viewportStart, 1.0 / 6, 0.00001);
    XCTAssertEqualWithAccuracy(chart.viewportEnd, 0.5, 0.00001);
    XCTAssertFalse(([chart appendXValues:@[@7, @7] seriesValues:@[@[@7, @8]]]));
    XCTAssertFalse(([chart appendXValues:@[NSDate.date] seriesValues:@[@[@7]]]));
    XCTAssertTrue([chart replaceLatestSampleValues:@[@9]]);
    XCTAssertEqualObjects([chart.valueArr[0] lastObject], @9);
    chart.streamCapacity = 4;
    [chart setViewportFromFraction:0.5 toFraction:1];
    XCTAssertTrue(([chart appendXValues:@[@7, @8] seriesValues:@[@[@10, @11]]]));
    XCTAssertEqualObjects(chart.xValues, (@[@5, @6, @7, @8]));
    XCTAssertEqualObjects(chart.valueArr[0], (@[@6, @9, @10, @11]));
    XCTAssertEqualWithAccuracy(chart.viewportEnd, 1, 0.00001);
}

/// Pareto 按频次稳定排序，0 值保留且累计比例有独立定义。
- (void)testParetoUsesStableOriginalIndexesAndCumulativePercent {
    JHParetoChart *chart = [[JHParetoChart alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    chart.categoryTitles = @[@"A", @"B", @"C", @"D"];
    chart.categoryValues = @[@2, @8, @2, @0];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.sortedCategoryIndexes, (@[@1, @0, @2, @3]));
    XCTAssertEqualWithAccuracy(chart.cumulativePercentages[0].doubleValue, 100.0 * 8 / 12, 1e-8);
    XCTAssertEqual(chart.cumulativePercentages.lastObject.doubleValue, 100);
    XCTAssertEqual([chart categoryIndexAtPoint:CGPointMake(58, 80)], 1u);
    DrawChart(chart);
}

/// 两侧按最优价向外累计，同价合并且忽略无效挂单。
- (void)testDepthBookAggregatesAndKeepsTheSpread {
    JHOrderBookDepthChart *chart = [[JHOrderBookDepthChart alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    chart.animationDuration = 0;
    chart.bids = @[[[JHOrderBookLevel alloc] initWithPrice:98 quantity:2],
                   [[JHOrderBookLevel alloc] initWithPrice:99 quantity:3],
                   [[JHOrderBookLevel alloc] initWithPrice:99 quantity:4]];
    chart.asks = @[[[JHOrderBookLevel alloc] initWithPrice:102 quantity:8],
                   [[JHOrderBookLevel alloc] initWithPrice:101 quantity:5],
                   [[JHOrderBookLevel alloc] initWithPrice:103 quantity:-1]];
    [chart showAnimation];
    XCTAssertEqualObjects(chart.bestBid, @99);
    XCTAssertEqualObjects(chart.bestAsk, @101);
    XCTAssertEqual(chart.cumulativeBids.lastObject.quantity, 9);
    XCTAssertEqual(chart.cumulativeAsks.lastObject.quantity, 13);
    XCTAssertEqualObjects(chart.xValues, (@[@98, @99, @101, @102]));
    XCTAssertEqualObjects(chart.valueArr[0], (@[@9, @7, NSNull.null, NSNull.null]));
    XCTAssertEqualObjects(chart.valueArr[1], (@[NSNull.null, NSNull.null, @5, @13]));
    XCTAssertTrue([chart selectXValue:@102]);
    CATextLayer *tooltip = [chart valueForKey:@"selectionText"];
    XCTAssertEqualObjects(tooltip.string, @"102  13");

    NSArray<NSData *> *geometry = [chart valueForKey:@"pointSeries"];
    const CGPoint *asks = geometry[1].bytes;
    __block double selected = NAN;
    chart.selectionHandler = ^(JHLineChart *sender, NSUInteger series, NSUInteger index, double amount) {
        XCTAssertEqual(series, 1u);
        XCTAssertEqualObjects(sender.xValues[index], @102);
        selected = amount;
    };
    XCTAssertTrue([chart selectSampleNearPoint:asks[3]]);
    XCTAssertEqual(selected, 13);
    if (@available(iOS 15.0, *)) {
        AXDataPoint *lastAsk = chart.accessibilityChartDescriptor.series.lastObject.dataPoints.lastObject;
        XCTAssertEqual(lastAsk.xValue.number, 102);
        XCTAssertEqual(lastAsk.yValue.number, 13);
    }
    [chart clear];
    XCTAssertNil(chart.bestBid);
    DrawChart(chart);
}

/// 过滤无效端点后，仍可命中原始索引以及端点交叉或重合的行。
- (void)testDumbbellKeepsOriginalRows {
    JHDumbbellChart *chart = [[JHDumbbellChart alloc] initWithFrame:CGRectMake(0, 0, 300, 240)];
    chart.items = @[[[JHDumbbellItem alloc] initWithTitle:@"Invalid" firstValue:NAN secondValue:3],
                    [[JHDumbbellItem alloc] initWithTitle:@"Lower" firstValue:3 secondValue:-2],
                    [[JHDumbbellItem alloc] initWithTitle:@"Equal" firstValue:1 secondValue:1]];
    [chart showAnimation];
    XCTAssertEqual([chart itemIndexAtPoint:CGPointMake(100, 85)], 1u);
    XCTAssertEqual([chart itemIndexAtPoint:CGPointMake(100, 175)], 2u);
    DrawChart(chart);
}

/// 折叠父节点隐藏后代，再展开时恢复原有子分支。
- (void)testCollapsibleTreePreservesDescendantExpansion {
    JHTreeChart *chart = [[JHTreeChart alloc] initWithFrame:CGRectMake(0, 0, 300, 240)];
    JHHierarchyNode *leaf = [[JHHierarchyNode alloc] initWithTitle:@"Leaf" weight:1];
    JHHierarchyNode *branch = [[JHHierarchyNode alloc] initWithTitle:@"Branch" children:@[leaf]];
    JHHierarchyNode *rootNode = [[JHHierarchyNode alloc] initWithTitle:@"Root" children:@[branch]];
    chart.root = rootNode;
    [chart showAnimation];
    XCTAssertEqualObjects(chart.visibleNodes, (@[rootNode, branch]));
    XCTAssertTrue([chart setNode:branch expanded:YES]);
    XCTAssertEqualObjects(chart.visibleNodes, (@[rootNode, branch, leaf]));
    XCTAssertTrue([chart setNode:rootNode expanded:NO]);
    XCTAssertEqualObjects(chart.visibleNodes, (@[rootNode]));
    XCTAssertTrue([chart setNode:rootNode expanded:YES]);
    XCTAssertEqualObjects(chart.visibleNodes, (@[rootNode, branch, leaf]));
    XCTAssertFalse([chart setNode:leaf expanded:YES]);
    [chart clear];
    XCTAssertEqual(chart.visibleNodes.count, 0u);
}

/// 在 VoiceOver 逐项浏览饼图和蜡烛，数据刷新后音频图表读到新快照。
- (void)testPieAndFinancialAccessibleReadings {
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    pie.animationDuration = 0;
    pie.descArr = @[@"Desktop", @"Mobile"];
    pie.valueArr = @[@2, @6];
    [pie showAnimation];
    [pie accessibilityIncrement];
    XCTAssertTrue([pie.accessibilityValue containsString:@"Desktop"]);
    XCTAssertTrue([pie.accessibilityValue containsString:@"25"]);
    JHFinancialChart *financial = [[JHFinancialChart alloc] initWithFrame:CGRectMake(0, 0, 300, 220)];
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:1700000000];
    JHFinancialSample *first = [[JHFinancialSample alloc] initWithDate:date open:10 high:16 low:8 close:14 volume:20];
    [financial resetWithSamples:@[first]];
    [financial accessibilityIncrement];
    XCTAssertEqual(financial.selectedSampleIndex, 0u);
    XCTAssertTrue([financial.accessibilityValue containsString:@"14"]);
    if (@available(iOS 15.0, *)) {
        XCTAssertEqual(pie.accessibilityChartDescriptor.series.firstObject.dataPoints.count, 2u);
        XCTAssertEqual(financial.accessibilityChartDescriptor.series.firstObject.dataPoints.firstObject.yValue.number, 14);
        JHFinancialSample *latest = [[JHFinancialSample alloc] initWithDate:date open:10 high:16 low:8 close:15 volume:21];
        XCTAssertTrue([financial upsertSample:latest]);
        XCTAssertEqual(financial.accessibilityChartDescriptor.series.firstObject.dataPoints.firstObject.yValue.number, 15);
    }
}

/// 图表公开返回的数据可以继续作为批次输入，且被拒绝的新增不改变 X 或 Y。
- (void)testStreamingBatchCanReusePreviouslySubmittedSeries {
    JHLineChart *chart = [self lineChart];
    chart.xValues = @[@0, @1];
    chart.valueArr = @[@[@10, @20], @[@4, @5]];
    [chart showAnimation];
    XCTAssertTrue(([chart appendXValues:@[@2] seriesValues:@[@[@30], @[@6]]]));
    NSArray *snapshot = chart.valueArr;
    XCTAssertTrue(([chart appendXValues:@[@3, @4, @5] seriesValues:snapshot]));
    XCTAssertEqualObjects(snapshot, (@[@[@10, @20, @30], @[@4, @5, @6]]));
    XCTAssertEqualObjects(chart.xValues, (@[@0, @1, @2, @3, @4, @5]));
    XCTAssertEqualObjects(chart.valueArr, (@[@[@10, @20, @30, @10, @20, @30], @[@4, @5, @6, @4, @5, @6]]));
    NSArray *before = chart.valueArr;
    XCTAssertFalse(([chart appendXValues:@[@6] seriesValues:@[@[@7], @[@(INFINITY)]]]));
    XCTAssertEqual(chart.xValues.count, 6u);
    XCTAssertEqualObjects(chart.valueArr, before);
}

/// 从缩放视口裁到一条样本后，唯一可见样本仍可选中。
- (void)testStreamingSingleRetainedPointStaysVisibleAfterZoom {
    JHLineChart *chart = [self lineChart];
    chart.enablesViewportInteraction = YES;
    chart.xValues = @[@0, @1, @2];
    chart.valueArr = @[@[@1, @2, @3]];
    [chart showAnimation];
    XCTAssertTrue([chart setViewportFromFraction:0.75 toFraction:1]);
    chart.streamCapacity = 1;
    XCTAssertTrue(([chart appendXValues:@[@3] seriesValues:@[@[@4]]]));
    XCTAssertEqualObjects(chart.xValues, (@[@3]));
    XCTAssertEqual(chart.viewportStart, 0);
    XCTAssertEqual(chart.viewportEnd, 1);
    XCTAssertTrue([chart selectXValue:@3]);
    CATextLayer *tooltip = [chart valueForKey:@"selectionText"];
    XCTAssertEqualObjects(tooltip.string, @"3  4");
}

/// 修订不改变日期坐标或自定义标签，滚动淘汰时标签和原始点一起移动。
- (void)testStreamingPreservesExplicitLabelsForRetainedSamples {
    JHLineChart *chart = [self lineChart];
    chart.xValues = @[@0, @1, @2];
    chart.xLineDataArr = @[@"Start", @"Middle", @"End"];
    chart.valueArr = @[@[@1, @2, @3]];
    [chart showAnimation];
    XCTAssertTrue([chart replaceLatestSampleValues:@[@8]]);
    XCTAssertTrue([chart selectXValue:@2]);
    CATextLayer *tooltip = [chart valueForKey:@"selectionText"];
    XCTAssertEqualObjects(tooltip.string, @"End  8");
    chart.streamCapacity = 3;
    XCTAssertTrue(([chart appendXValues:@[@3] seriesValues:@[@[@10]]]));
    XCTAssertEqualObjects(chart.xLineDataArr, (@[@"Middle", @"End", NSNull.null]));
    XCTAssertTrue([chart selectXValue:@1]);
    XCTAssertEqualObjects(tooltip.string, @"Middle  2");
    XCTAssertTrue([chart selectXValue:@3]);
    XCTAssertEqualObjects(tooltip.string, @"3  10");
}

/// 跨图联动接收不到对应点或区间时，旧提示和色带不应留在画面上。
- (void)testLinkedSelectionsClearOnMissingMatch {
    JHLineChart *chart = [self lineChart];
    chart.xValues = @[@0, @10, @20];
    chart.valueArr = @[@[@1, NSNull.null, @3]];
    [chart showAnimation];
    XCTAssertTrue([chart selectXValue:@20]);
    CATextLayer *tooltip = [chart valueForKey:@"selectionText"];
    XCTAssertNotNil(tooltip);
    XCTAssertFalse(tooltip.hidden);
    XCTAssertFalse([chart selectXValue:@25]);
    XCTAssertTrue(tooltip.hidden);
    XCTAssertTrue([chart selectXValue:@0]);
    XCTAssertFalse([chart selectXValue:@10]);
    XCTAssertTrue(tooltip.hidden);
    XCTAssertTrue([chart selectXRangeFrom:@5 to:@15]);
    CALayer *highlight = [chart valueForKey:@"rangeLayer"];
    XCTAssertNotNil(highlight.superlayer);
    XCTAssertFalse([chart selectXRangeFrom:@22 to:@25]);
    XCTAssertNil([chart valueForKey:@"rangeLayer"]);
    XCTAssertNil(highlight.superlayer);
}

/// 共享读数接口支持点击和长按两种识别器，回调只报告新的已提交元素。
- (void)testSharedInspectionRespectsSnapshotsAndLifecycle {
    JHBulletChart *chart = [[JHBulletChart alloc] initWithFrame:CGRectMake(0, 0, 280, 180)];
    chart.animationDuration = 0;
    JHBulletItem *first = [[JHBulletItem alloc] initWithTitle:@"A" value:7 target:10 rangeLimits:@[@5, @10]];
    chart.items = @[first];
    chart.dataInspectionEnabled = YES;
    XCTAssertEqual(chart.gestureRecognizers.count, 2u);
    XCTAssertTrue([chart.gestureRecognizers.firstObject isKindOfClass:UITapGestureRecognizer.class]);
    XCTAssertTrue([chart.gestureRecognizers.lastObject isKindOfClass:UILongPressGestureRecognizer.class]);
    [chart showAnimation];
    chart.items = @[];
    __block NSUInteger callbacks = 0;
    chart.dataSelectionHandler = ^(JHChart *sender, JHChartDataSelection *selection) {
        XCTAssertEqualObjects(selection.readings[@"Target"], @10);
        XCTAssertEqualObjects(selection.readings[@"Value"], @7);
        callbacks++;
    };
    XCTAssertTrue([chart selectDataAtPoint:CGPointMake(90, 80)]);
    XCTAssertTrue([chart selectDataAtPoint:CGPointMake(100, 90)]);
    XCTAssertEqual(callbacks, 1u);
    XCTAssertFalse([chart selectDataAtPoint:CGPointMake(-1, -1)]);
    XCTAssertNil(chart.selectedData);
    XCTAssertTrue([chart selectDataAtPoint:CGPointMake(90, 80)]);
    [chart clear];
    XCTAssertNil(chart.selectedData);
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(90, 80)]);
    chart.dataInspectionEnabled = NO;
    XCTAssertEqual(chart.gestureRecognizers.count, 0u);
}

/// 不规则分箱、区间缺测与按行列读数复用各自的几何。
- (void)testStatisticalChartsInspectSubmittedBinsAndCells {
    CGRect frame = CGRectMake(0, 0, 320, 240);
    JHHistogramChart *histogram = [[JHHistogramChart alloc] initWithFrame:frame];
    histogram.contentInsets = UIEdgeInsetsZero;
    histogram.binEdges = @[@0, @1, @4];
    histogram.samples = @[@0, @0.5, @1, @4];
    [histogram showAnimation];
    XCTAssertEqual([histogram dataSelectionAtPoint:CGPointMake(79, 80)].index, 0u);
    JHChartDataSelection *selection = [histogram dataSelectionAtPoint:CGPointMake(80, 80)];
    XCTAssertEqual(selection.index, 1u);
    XCTAssertEqualObjects(selection.readings[@"Count"], @2);

    JHHeatmapChart *heatmap = [[JHHeatmapChart alloc] initWithFrame:frame];
    heatmap.contentInsets = UIEdgeInsetsZero;
    heatmap.showsColorScale = NO;
    heatmap.values = @[@[@2, NSNull.null], @[@9, @3]];
    [heatmap showAnimation];
    selection = [heatmap dataSelectionAtPoint:CGPointMake(240, 40)];
    XCTAssertEqual(selection.index, 0u);
    XCTAssertEqual(selection.secondaryIndex, 1u);
    XCTAssertEqual(selection.readings.count, 0u);
    XCTAssertNil([heatmap dataSelectionAtPoint:CGPointMake(159.5, 40)]);
    XCTAssertEqualObjects([heatmap dataSelectionAtPoint:CGPointMake(80, 160)].readings[@"Value"], @9);

    JHIntervalChart *interval = [[JHIntervalChart alloc] initWithFrame:frame];
    interval.contentInsets = UIEdgeInsetsZero;
    interval.style = JHIntervalChartStyleBoxPlot;
    interval.samples = @[[JHIntervalSample boxWithValues:@[@1, @2, @3]], NSNull.null];
    [interval showAnimation];
    XCTAssertEqualObjects([interval dataSelectionAtPoint:CGPointMake(50, 80)].readings[@"Median"], @2);
    XCTAssertNil([interval dataSelectionAtPoint:CGPointMake(280, 80)]);
}

/// 波形与散点读回真实点位，密集或缺测数据不会改变原始索引。
- (void)testPointReadoutsUseActualWaveAndScatterGeometry {
    CGRect frame = CGRectMake(0, 0, 320, 240);
    JHWaveChart *wave = [[JHWaveChart alloc] initWithFrame:frame];
    wave.contentInsets = UIEdgeInsetsZero;
    wave.xLineDataArr = @[];
    wave.valueDataArr = @[@1, NSNull.null, @8];
    [wave showAnimation];
    XCTAssertNil([wave dataSelectionAtPoint:CGPointMake(160, 30)]);
    XCTAssertEqualObjects([wave dataSelectionAtPoint:CGPointMake(315, 30)].readings[@"Value"], @8);

    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:frame];
    scatter.contentInsets = UIEdgeInsetsZero;
    scatter.xLineDataArray = @[@0, @10];
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(5, 5)]];
    [scatter showAnimation];
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(8, 1)]];
    JHChartDataSelection *point = [scatter dataSelectionAtPoint:CGPointMake(155, 10)];
    XCTAssertNotNil(point);
    XCTAssertEqualObjects(point.readings[@"X"], @5);
    XCTAssertEqualObjects(point.readings[@"Y"], @5);
}

/// 漏斗、瀑布、分布和仪表读数来自与当前图形一致的模型。
- (void)testSpecializedChartsExposeCurrentReadings {
    CGRect frame = CGRectMake(0, 0, 320, 240);
    JHFunnelChart *funnel = [[JHFunnelChart alloc] initWithFrame:frame];
    funnel.values = @[@100, @25];
    [funnel showAnimation];
    XCTAssertEqualObjects([funnel dataSelectionAtPoint:CGPointMake(80, 175)].readings[@"Conversion %"], @25);

    JHWaterfallChart *waterfall = [[JHWaterfallChart alloc] initWithFrame:frame];
    waterfall.values = @[@10, @(-3)];
    [waterfall showAnimation];
    JHChartDataSelection *step = [waterfall dataSelectionAtPoint:CGPointMake(240, 110)];
    XCTAssertEqualObjects(step.readings[@"Change"], @(-3));
    XCTAssertEqualObjects(step.readings[@"Total"], @7);

    JHViolinChart *violin = [[JHViolinChart alloc] initWithFrame:frame];
    violin.sampleGroups = @[@[@1, @3, @5]];
    violin.groupTitles = @[@"A"];
    [violin showAnimation];
    XCTAssertEqualObjects([violin dataSelectionAtPoint:CGPointMake(170, 100)].readings[@"Median"], @3);

    JHVolumeProfileChart *profile = [[JHVolumeProfileChart alloc] initWithFrame:frame];
    profile.minimumPrice = @0;
    profile.maximumPrice = @4;
    profile.binCount = 2;
    profile.samples = @[[[JHPriceVolumeSample alloc] initWithPrice:3 volume:7]];
    [profile showAnimation];
    XCTAssertEqualObjects([profile dataSelectionAtPoint:CGPointMake(120, 50)].readings[@"Volume"], @7);

    JHGaugeChart *gauge = [[JHGaugeChart alloc] initWithFrame:frame];
    gauge.value = 125;
    gauge.maximumValue = 100;
    [gauge showAnimation];
    XCTAssertEqualObjects([gauge dataSelectionAtPoint:CGPointMake(164, 83)].readings[@"Value"], @100);
    XCTAssertTrue([gauge selectDataAtPoint:CGPointMake(164, 83)]);
    gauge.value = NAN;
    [gauge showAnimation];
    XCTAssertNil(gauge.selectedData);
    XCTAssertNil([gauge dataSelectionAtPoint:CGPointMake(164, 83)]);
}

/// 环形读数排除圆心与角度间隙，并返回未经比例换算的原始值。
- (void)testRingInspectionSkipsHoleAndSegmentSpacing {
    JHRingChart *chart = [[JHRingChart alloc] initWithFrame:CGRectMake(0, 0, 320, 280)];
    chart.animationDuration = 0;
    chart.valueDataArr = @[@2, @2];
    chart.segmentSpacingDegrees = 20;
    [chart showAnimation];
    CGPoint center = chart.chartOrigin;
    CGFloat radius = [[chart valueForKey:@"radius"] doubleValue];
    XCTAssertNil([chart dataSelectionAtPoint:center]);
    JHChartDataSelection *slice = [chart dataSelectionAtPoint:CGPointMake(center.x + radius, center.y)];
    XCTAssertEqualObjects(slice.readings[@"Share %"], @50);
    XCTAssertEqualObjects(slice.readings[@"Value"], @2);
    XCTAssertNil([chart dataSelectionAtPoint:CGPointMake(center.x + sin(175 * M_PI / 180) * radius,
                                                        center.y - cos(175 * M_PI / 180) * radius)]);
}

/// 以前静态显示的图表共用相同入场生命周期。只移除框架自己的动画。
- (void)testChartPresentationHonorsDurationClearAndDeferredLayout {
    JHBulletChart *chart = [[JHBulletChart alloc] initWithFrame:CGRectZero];
    chart.items = @[[[JHBulletItem alloc] initWithTitle:@"A" value:7 target:10 rangeLimits:@[]]];
    chart.animationDuration = 0.7;
    [chart showAnimation];
    XCTAssertNil([chart.layer animationForKey:@"JHChart.appearance"]);
    chart.frame = CGRectMake(0, 0, 280, 180);
    [chart setNeedsLayout];
    [chart layoutIfNeeded];
    if (!UIAccessibilityIsReduceMotionEnabled() && UIView.areAnimationsEnabled) {
        CAAnimation *appearance = [chart.layer animationForKey:@"JHChart.appearance"];
        XCTAssertNotNil(appearance);
        XCTAssertEqualWithAccuracy(appearance.duration, 0.7, 0.001);
    }
    CABasicAnimation *caller = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
    caller.duration = 10;
    [chart.layer addAnimation:caller forKey:@"Caller"];
    chart.animationDuration = 0;
    [chart showAnimation];
    XCTAssertNil([chart.layer animationForKey:@"JHChart.appearance"]);
    [chart clear];
    XCTAssertNotNil([chart.layer animationForKey:@"Caller"]);
}

/// 滚动和缩放后，可用 UIKit 坐标转换读取同一个原始单元格。
- (void)testZoomableViewportKeepsChartHitCoordinates {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 240, 160)];
    chart.animationDuration = 0;
    chart.contentInsets = UIEdgeInsetsZero;
    chart.showsColorScale = NO;
    chart.values = @[@[@1, @2], @[@3, @4]];
    JHChartViewportView *viewport = [[JHChartViewportView alloc] initWithChart:chart];
    [viewport setNeedsLayout];
    [viewport layoutIfNeeded];
    [chart showAnimation];
    CGPoint anchor = CGPointMake(90, 65);
    CGPoint coordinate = [viewport convertPoint:anchor toView:chart];
    XCTAssertTrue([viewport setZoomScale:2 anchoredAtPoint:anchor animated:NO]);
    XCTAssertEqualWithAccuracy(viewport.zoomScale, 2, 0.001);
    CGPoint afterZoom = [viewport convertPoint:anchor toView:chart];
    XCTAssertEqualWithAccuracy(afterZoom.x, coordinate.x, 1);
    XCTAssertEqualWithAccuracy(afterZoom.y, coordinate.y, 1);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:afterZoom].readings[@"Value"], @1);
    viewport.contentOffset = CGPointMake(10000, 10000);
    XCTAssertEqualWithAccuracy(viewport.contentOffset.x, 240, 1);
    XCTAssertEqualWithAccuracy(viewport.contentOffset.y, 160, 1);
    XCTAssertFalse([viewport setZoomScale:INFINITY anchoredAtPoint:anchor animated:NO]);
    [viewport resetViewportAnimated:NO];
    XCTAssertEqualWithAccuracy(viewport.zoomScale, 1, 0.001);
    XCTAssertTrue(CGPointEqualToPoint(viewport.contentOffset, CGPointZero));
}

/// 首次布局和调整画布尺寸前定位时，滚动范围应使用新的画布。
- (void)testViewportAppliesOffsetBeforePendingLayout {
    JHChart *chart = [[JHChart alloc] initWithFrame:CGRectMake(0, 0, 240, 160)];
    JHChartViewportView *viewport = [[JHChartViewportView alloc] initWithChart:chart];
    viewport.chartSize = CGSizeMake(500, 320);
    viewport.contentOffset = CGPointMake(180, 130);
    [viewport layoutIfNeeded];
    XCTAssertEqualWithAccuracy(viewport.contentOffset.x, 180, 0.001);
    XCTAssertEqualWithAccuracy(viewport.contentOffset.y, 130, 0.001);

    viewport.chartSize = CGSizeMake(800, 580);
    viewport.contentOffset = CGPointMake(470, 390);
    [viewport layoutIfNeeded];
    XCTAssertEqualWithAccuracy(viewport.contentOffset.x, 470, 0.001);
    XCTAssertEqualWithAccuracy(viewport.contentOffset.y, 390, 0.001);

    viewport.chartSize = CGSizeMake(1000, 800);
    [viewport resetViewportAnimated:NO];
    [viewport layoutIfNeeded];
    XCTAssertTrue(CGPointEqualToPoint(viewport.contentOffset, CGPointZero));
}

/// 在已缩放和平移的画布上点击视口边缘，读数仍应完整可见。
- (void)testInspectionReadoutStaysInsideZoomedViewport {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(0, 0, 240, 160)];
    chart.animationDuration = 0;
    chart.contentInsets = UIEdgeInsetsZero;
    chart.showsColorScale = NO;
    chart.values = @[@[@1, @2], @[@3, @4]];
    JHChartViewportView *viewport = [[JHChartViewportView alloc] initWithChart:chart];
    XCTAssertTrue([viewport setZoomScale:2 anchoredAtPoint:CGPointMake(120, 80) animated:NO]);
    [chart showAnimation];
    CGPoint touch = [viewport convertPoint:CGPointMake(5, 10) toView:chart];
    XCTAssertTrue([chart selectDataAtPoint:touch]);

    UILabel *readout = [chart valueForKey:@"inspectionLabel"];
    XCTAssertNotNil(readout);
    XCTAssertFalse(readout.hidden);
    CGRect frame = [readout convertRect:readout.bounds toView:viewport];
    XCTAssertFalse(CGRectIsEmpty(frame));
    XCTAssertTrue(CGRectContainsRect(viewport.bounds, frame), @"%@", NSStringFromCGRect(frame));
}

/// 圆环命中在提交和重新布局时更新，其余时间沿用屏幕上的几何。
- (void)testRingInspectionUsesLastRenderedGeometry {
    JHRingChart *chart = [[JHRingChart alloc] initWithFrame:CGRectMake(0, 0, 320, 280)];
    chart.animationDuration = 0;
    chart.ringWidth = 20;
    chart.valueDataArr = @[@2, @2];
    [chart showAnimation];
    CGFloat radius = [[chart valueForKey:@"radius"] doubleValue];
    CGPoint original = CGPointMake(chart.chartOrigin.x + radius + 8, chart.chartOrigin.y);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:original].readings[@"Value"], @2);

    chart.ringWidth = 2;
    XCTAssertEqualObjects([chart dataSelectionAtPoint:original].readings[@"Value"], @2);
    chart.chartOrigin = CGPointMake(110, 100);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:original].readings[@"Value"], @2);

    [chart showAnimation];
    XCTAssertNil([chart dataSelectionAtPoint:original]);
    CGPoint updated = CGPointMake(chart.chartOrigin.x + radius, chart.chartOrigin.y);
    XCTAssertEqualObjects([chart dataSelectionAtPoint:updated].readings[@"Value"], @2);
    updated.x += 8;
    XCTAssertNil([chart dataSelectionAtPoint:updated]);

    chart.ringWidth = 20;
    chart.frame = CGRectMake(0, 0, 340, 280);
    [chart layoutIfNeeded];
    XCTAssertEqualObjects([chart dataSelectionAtPoint:updated].readings[@"Value"], @2);
}

/// 正值模式把负数画在零线上，但读数仍应返回原始的负数。
- (void)testPositiveWaveInspectionReturnsUnclampedSample {
    JHWaveChart *chart = [[JHWaveChart alloc] initWithFrame:CGRectMake(0, 0, 240, 160)];
    chart.animationDuration = 0;
    chart.xLineDataArr = @[@"A", @"B", @"C"];
    chart.valueDataArr = @[@4, @(-5), @2];
    [chart showAnimation];
    JHChartDataSelection *selection = [chart dataSelectionAtPoint:CGPointMake(120, 139)];
    XCTAssertEqualObjects(selection.title, @"B");
    XCTAssertEqualObjects(selection.readings[@"Value"], @(-5));
}

/// 关闭动画并提交新表盘时，旧指针的淡入动画应立即结束。
- (void)testGaugeImmediateSubmissionCancelsPreviousReadoutAnimation {
    XCTSkipIf(UIAccessibilityIsReduceMotionEnabled() || !UIView.areAnimationsEnabled, @"Animations are disabled");
    JHGaugeChart *chart = [[JHGaugeChart alloc] initWithFrame:CGRectMake(0, 0, 340, 260)];
    chart.animationDuration = 10;
    chart.value = 20;
    [chart showAnimation];
    DisplayGauge(chart);
    chart.value = 30;
    [chart showAnimation];
    UIView *readout = [chart valueForKey:@"readoutView"];
    XCTAssertNotNil([readout.layer animationForKey:@"JHChart.appearance"]);

    chart.animationDuration = 0;
    chart.maximumValue = 120;
    [chart showAnimation];
    XCTAssertNil([readout.layer animationForKey:@"JHChart.appearance"]);
}

/// 每个原来静态呈现的图表都能安装、取消自己的入场动画。
- (void)testFormerlyStaticChartTypesShareEntranceAnimation {
    CGRect frame = CGRectMake(0, 0, 320, 220);
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:1700000000];
    JHHierarchyNode *leaf = [[JHHierarchyNode alloc] initWithTitle:@"Leaf" weight:1];
    JHHierarchyNode *node = [[JHHierarchyNode alloc] initWithTitle:@"Root" children:@[leaf]];
    JHBulletChart *bullet = [[JHBulletChart alloc] initWithFrame:frame];
    bullet.items = @[[[JHBulletItem alloc] initWithTitle:@"A" value:1 target:2 rangeLimits:@[@2]]];
    JHDumbbellChart *dumbbell = [[JHDumbbellChart alloc] initWithFrame:frame];
    dumbbell.items = @[[[JHDumbbellItem alloc] initWithTitle:@"A" firstValue:1 secondValue:3]];
    JHFinancialChart *financial = [[JHFinancialChart alloc] initWithFrame:frame];
    financial.samples = @[[[JHFinancialSample alloc] initWithDate:date open:2 high:4 low:1 close:3 volume:4]];
    JHFunnelChart *funnel = [[JHFunnelChart alloc] initWithFrame:frame];
    funnel.values = @[@3, @1];
    JHGanttChart *gantt = [[JHGanttChart alloc] initWithFrame:frame];
    gantt.tasks = @[[[JHGanttTask alloc] initWithTitle:@"A" startDate:date endDate:[date dateByAddingTimeInterval:60] progress:0.5]];
    JHGaugeChart *gauge = [[JHGaugeChart alloc] initWithFrame:frame];
    gauge.value = 25;
    JHHeatmapChart *heatmap = [[JHHeatmapChart alloc] initWithFrame:frame];
    heatmap.values = @[@[@2, @1]];
    JHHierarchyChart *hierarchy = [[JHHierarchyChart alloc] initWithFrame:frame];
    hierarchy.root = node;
    JHMapChart *map = [[JHMapChart alloc] initWithFrame:frame];
    NSDictionary *region = MapTestFeature(@"A", @"Polygon", @[MapTestRing(0, 0, 10, 10)]);
    map.regions = [JHMapRegion regionsFromGeoJSONData:MapTestData(@[region]) identifierProperty:nil error:NULL];
    JHNetworkChart *network = [[JHNetworkChart alloc] initWithFrame:frame];
    network.nodeTitles = @[@"A", @"B"];
    network.links = @[[[JHNetworkLink alloc] initWithSourceIndex:0 targetIndex:1]];
    JHParetoChart *pareto = [[JHParetoChart alloc] initWithFrame:frame];
    pareto.categoryTitles = @[@"A"];
    pareto.categoryValues = @[@2];
    JHRadarChart *radar = [[JHRadarChart alloc] initWithFrame:frame];
    radar.valueDescArray = @[@"A", @"B", @"C"];
    radar.valueDataArray = @[@[@2, @3, @4]];
    radar.perfectNumber = 5;
    JHSankeyChart *sankey = [[JHSankeyChart alloc] initWithFrame:frame];
    sankey.nodeTitles = @[@"A", @"B"];
    sankey.links = @[[[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:1 value:2]];
    JHScatterChart *scatter = [[JHScatterChart alloc] initWithFrame:frame];
    scatter.xLineDataArray = @[@0, @10];
    scatter.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(4, 2)]];
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:frame];
    table.dataArr = @[@[@"A"]];
    JHTreeChart *tree = [[JHTreeChart alloc] initWithFrame:frame];
    tree.root = node;
    JHViolinChart *violin = [[JHViolinChart alloc] initWithFrame:frame];
    violin.sampleGroups = @[@[@1, @2, @3]];
    JHVolumeProfileChart *profile = [[JHVolumeProfileChart alloc] initWithFrame:frame];
    profile.samples = @[[[JHPriceVolumeSample alloc] initWithPrice:1 volume:2]];
    JHWaterfallChart *waterfall = [[JHWaterfallChart alloc] initWithFrame:frame];
    waterfall.values = @[@3, @(-1)];

    NSArray<JHChart *> *charts = @[bullet, dumbbell, financial, funnel, gantt, gauge, heatmap, hierarchy,
                                    map, network, pareto, radar, sankey, scatter, table, tree, violin, profile, waterfall];
    BOOL expectsAnimation = !UIAccessibilityIsReduceMotionEnabled() && UIView.areAnimationsEnabled;
    for (JHChart *chart in charts) {
        chart.animationDuration = 0.35;
        [chart showAnimation];
        CAAnimation *animation = [chart.layer animationForKey:@"JHChart.appearance"];
        if (expectsAnimation) {
            XCTAssertNotNil(animation, @"%@", NSStringFromClass(chart.class));
            XCTAssertEqualWithAccuracy(animation.duration, 0.35, 0.001);
        }
        chart.animationDuration = 0;
        [chart showAnimation];
        XCTAssertNil([chart.layer animationForKey:@"JHChart.appearance"], @"%@", NSStringFromClass(chart.class));
        [chart clear];
        XCTAssertNil([chart.layer animationForKey:@"JHChart.appearance"], @"%@", NSStringFromClass(chart.class));
    }
}

@end
