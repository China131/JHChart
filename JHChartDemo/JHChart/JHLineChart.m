//
//  JHLineChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/4/10.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHLineChart.h"
#import "JHChartAccessibilityInternal.h"
#import "JHMarkerPixels.h"
#import "JHPathSampling.h"
#define kXandYSpaceForSuperView 20.0
static const NSUInteger JHDenseLineMarkerCount = 64;
static const NSUInteger JHLineMarkerCanvasThreshold = 512;
static const NSUInteger JHLineMarkerRasterThreshold = 2048;
static const CGFloat JHLineMarkerMaxTilePixels = 2000000;
static const CGFloat JHLineMarkerMaxTotalPixels = 6000000;
static const CGFloat JHLineMarkerRadius = 2.5;
static const NSUInteger JHLineMarkerPhases = 64;
static const CGFloat JHMinimumAnnotationSpacing = 6;
static const CGFloat JHMinimumTickSpacing = 2;

/// 陡而窄的曲线段用折线近似，横向误差小于半个物理像素，保留原始端点。
static void JHLineAppendSegment(UIBezierPath *path, CGPoint start, CGPoint end, BOOL curved, CGFloat scale) {
    CGFloat dx = end.x - start.x;
    CGFloat width = fabs(dx) * scale;
    if (!curved || !(width >= 2)) {
        [path addLineToPoint:end];
        return;
    }
    CGFloat dy = end.y - start.y;
    if (width <= 5.8 && fabs(dy) > 4 * fabs(dx)) {
        if (width >= 3.4) {
            // 三次曲线在 t = 1/4、1/2、3/4 时的归一化坐标。
            [path addLineToPoint:CGPointMake(start.x + dx * 0.296875, start.y + dy * 0.15625)];
            [path addLineToPoint:CGPointMake(start.x + dx * 0.5, start.y + dy * 0.5)];
            [path addLineToPoint:CGPointMake(start.x + dx * 0.703125, start.y + dy * 0.84375)];
        }
        [path addLineToPoint:end];
        return;
    }
    CGFloat midpoint = (start.x + end.x) / 2;
    [path addCurveToPoint:end controlPoint1:CGPointMake(midpoint, start.y) controlPoint2:CGPointMake(midpoint, end.y)];
}

/// 允许数据源用 NSNull 表示缺测，沿用数字和数字字符串的转换。
static double JHLineSampleValue(id sample) {
    return sample == NSNull.null ? NAN : [sample doubleValue];
}

typedef struct {
    double positiveBase, negativeBase, top, amount;
} JHLineStackedValue;

typedef struct {
    CGFloat positiveY, negativeY;
    double amount;
} JHLineStackedBase;

/// 在符号变化的区间内按数值比例定位过零点，并用本侧基底收拢面积。
static CGPoint JHLineStackedCrossing(const CGPoint *points, const JHLineStackedBase *bases,
                                    NSUInteger left, BOOL negative) {
    NSUInteger right = left + 1;
    double first = fabs(bases[left].amount), second = fabs(bases[right].amount);
    double scale = MAX(first, second);
    double t = (first / scale) / (first / scale + second / scale);
    CGFloat firstY = negative ? bases[left].negativeY : bases[left].positiveY;
    CGFloat secondY = negative ? bases[right].negativeY : bases[right].positiveY;
    return CGPointMake(points[left].x + (points[right].x - points[left].x) * t, firstY + (secondY - firstY) * t);
}

/// 阶梯的跳变位置与路径遍历方向无关，反向闭合填充时也经过相同的 X。
static CGFloat JHLineStepX(CGFloat start, CGFloat end, JHLineChartStepMode mode) {
    if (mode == JHLineChartStepModeCenter) return start + (end - start) / 2;
    return mode == JHLineChartStepModeAfter ? MAX(start, end) : MIN(start, end);
}

/// 根据原始点坐标计算标记圆的外接矩形。
static CGRect JHLineMarkerRect(CGPoint center) {
    return CGRectMake(center.x - JHLineMarkerRadius, center.y - JHLineMarkerRadius,
                      JHLineMarkerRadius * 2, JHLineMarkerRadius * 2);
}

/// 点列以连续的 CGPoint 存储，描边、标记和说明读取同一份坐标。
static NSUInteger JHLinePointCount(NSData *points) {
    return points.length / sizeof(CGPoint);
}

/// 先按缺测和堆叠正负分段，再选取实际参与绘制的点。
static void JHLineKeepPathPoints(NSData *points, NSData *bases, CGFloat scale, NSMutableData *selection) {
    const CGPoint *coordinates = points.bytes;
    const JHLineStackedBase *baseline = bases.bytes;
    NSUInteger count = JHLinePointCount(points);
    uint8_t *keep = selection.mutableBytes;
    for (NSUInteger i = 0; i < count;) {
        if (!isfinite(coordinates[i].y)) {
            i++;
            continue;
        }
        NSUInteger first = i++;
        BOOL negative = baseline && baseline[first].amount < 0;
        while (i < count && isfinite(coordinates[i].y) && (!baseline || (baseline[i].amount < 0) == negative)) i++;
        JHPathKeepColumnExtrema(coordinates, first, i, scale, keep);
    }
}

/// 缓存严格递增的刻度前缀，跳过代表基线的首刻度。
static NSData *JHLineTickMagnitudes(NSArray *ticks, double minimum) {
    NSUInteger start = ticks.count && [ticks.firstObject doubleValue] == minimum ? 1 : 0;
    NSMutableData *data = [NSMutableData dataWithLength:(ticks.count - start) * sizeof(double)];
    double *magnitudes = data.mutableBytes;
    double previous = minimum;
    for (NSUInteger i = start; i < ticks.count; i++) {
        double next = fabs([ticks[i] doubleValue]);
        if (!isfinite(next) || next <= previous) {
            // 合法前缀仍然可以插值，结束标记禁止在错误的刻度上外推。
            magnitudes[i - start] = NAN;
            data.length = (i - start + 1) * sizeof(double);
            break;
        }
        magnitudes[i - start] = previous = next;
    }
    return data;
}

/// 二分定位刻度区间后插值，超出有效刻度表时沿末段外推。
static CGFloat JHLineHeightForValue(double value, double minimum, CGFloat spacing, NSData *ticks) {
    double magnitude = minimum > 0 ? MAX(minimum, value) : fabs(value);
    const double *magnitudes = ticks.bytes;
    NSUInteger count = ticks.length / sizeof(double);
    if (!count) return 0;
    BOOL truncated = isnan(magnitudes[count - 1]);
    if (truncated) count--;
    if (!count || (truncated && magnitude > magnitudes[count - 1])) return 0;
    NSUInteger first = 0, last = count - 1;
    while (first < last) {
        NSUInteger middle = first + (last - first) / 2;
        if (magnitude > magnitudes[middle]) first = middle + 1;
        else last = middle;
    }
    double previous = first ? magnitudes[first - 1] : minimum;
    CGFloat height = (first + (magnitude - previous) / (magnitudes[first] - previous)) * spacing;
    return value < 0 ? -height : height;
}

@interface JHLineMarkerCache : NSObject
@property (nonatomic, copy, readonly) NSArray *colors;
@property (nonatomic, readonly) CGFloat scale;
@property (nonatomic, readonly) NSUInteger stampSize;
@property (nonatomic, strong, readonly) NSMutableData *stamps;
@property (nonatomic, strong, readonly) NSMutableData *ready;
@property (nonatomic, strong, readonly) NSData *palette;
@property (nonatomic, strong, readonly) id scratch;
@property (nonatomic, strong, readonly) id colorSpace;
- (instancetype)initWithColors:(NSArray *)colors scale:(CGFloat)scale;
@end

@implementation JHLineMarkerCache
/// 折线顶点半径固定，按物理像素中的位置复用遮罩，各系列共用同一份几何。
- (instancetype)initWithColors:(NSArray *)colors scale:(CGFloat)scale {
    if (!(self = [super init])) return nil;
    _colors = [colors copy];
    _scale = scale;
    _stampSize = ceil(JHLineMarkerRadius * 2 * scale) + 3;
    NSUInteger phases = JHLineMarkerPhases * JHLineMarkerPhases;
    _stamps = [NSMutableData dataWithLength:phases * _stampSize * _stampSize];
    _ready = [NSMutableData dataWithLength:phases];
    CGContextRef scratch = CGBitmapContextCreate(NULL, _stampSize, _stampSize, 8, 0, NULL, kCGImageAlphaOnly);
    if (!scratch) return nil;
    CGContextTranslateCTM(scratch, 0, _stampSize);
    CGContextScaleCTM(scratch, 1, -1);
    CGContextSetGrayFillColor(scratch, 0, 1);
    _scratch = CFBridgingRelease(scratch);
    _colorSpace = CFBridgingRelease(CGColorSpaceCreateDeviceRGB());
    _palette = JHMarkerPalette(colors, (__bridge CGColorSpaceRef)_colorSpace, YES);
    return _palette ? self : nil;
}
@end

/// 空像素无需写入，完全不透明的像素直接覆盖，其余像素按原顺序混合。
static void JHLineBlendMarkerRow(uint32_t *restrict target, const uint8_t *restrict mask,
                                 const uint32_t *palette, NSUInteger count) {
    for (NSUInteger i = 0; i < count; i++) {
        uint8_t coverage = mask[i];
        if (!coverage) continue;
        uint32_t front = palette[coverage];
        uint8_t alpha = ((const uint8_t *)&front)[3];
        target[i] = alpha == 255 ? front : JHMarkerBlendPixel(front, target[i], alpha);
    }
}

/// 将顶点逐个合成到画布，按 1/64 个物理像素复用 Quartz 生成的圆形遮罩。
static CF_RETURNS_RETAINED CGImageRef JHLineRenderMarkers(JHLineMarkerCache *cache, NSArray<NSData *> *series, CGRect area) {
    CGFloat scale = cache.scale;
    NSUInteger width = (NSUInteger)(area.size.width * scale), height = (NSUInteger)(area.size.height * scale);
    CGContextRef bitmap = CGBitmapContextCreate(NULL, width, height, 8, width * 4,
                                                 (__bridge CGColorSpaceRef)cache.colorSpace,
                                                 kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
    if (!bitmap) return NULL;
    uint32_t *pixels = CGBitmapContextGetData(bitmap);
    uint8_t *stamps = cache.stamps.mutableBytes, *ready = cache.ready.mutableBytes;
    const uint32_t *palette = cache.palette.bytes;
    NSUInteger size = cache.stampSize, stampLength = size * size;
    NSUInteger phases = JHLineMarkerPhases;
    CGContextRef scratch = (__bridge CGContextRef)cache.scratch;
    const uint8_t *scratchPixels = CGBitmapContextGetData(scratch);
    NSUInteger scratchStride = CGBitmapContextGetBytesPerRow(scratch);
    CGFloat diameter = JHLineMarkerRadius * scale * 2;
    for (NSUInteger m = 0; m < series.count; m++) {
        NSData *data = series[m];
        NSUInteger count = JHLinePointCount(data);
        const CGPoint *points = data.bytes;
        const uint32_t *color = palette + m * 256;
        for (NSUInteger i = 0; i < count; i++) {
            CGPoint point = points[i];
            CGFloat x = (point.x - area.origin.x - JHLineMarkerRadius) * scale;
            CGFloat y = (point.y - area.origin.y - JHLineMarkerRadius) * scale;
            if (!(x > -diameter && x < width && y > -diameter && y < height)) continue;
            NSInteger ix = llround(x * phases), iy = llround(y * phases);
            NSUInteger subX = (NSUInteger)ix & (phases - 1), subY = (NSUInteger)iy & (phases - 1);
            NSInteger left = (ix - (NSInteger)subX) / (NSInteger)phases - 1;
            NSInteger top = (iy - (NSInteger)subY) / (NSInteger)phases - 1;
            NSUInteger index = subY * phases + subX;
            uint8_t *stamp = stamps + index * stampLength;
            if (!ready[index]) {
                CGContextClearRect(scratch, CGRectMake(0, 0, size, size));
                CGContextFillEllipseInRect(scratch, CGRectMake(1 + subX / (CGFloat)phases,
                                                              1 + subY / (CGFloat)phases, diameter, diameter));
                for (NSUInteger row = 0; row < size; row++) {
                    memcpy(stamp + row * size, scratchPixels + row * scratchStride, size);
                }
                ready[index] = 1;
            }
            NSInteger firstX = MAX(left, 0), lastX = MIN(left + (NSInteger)size, (NSInteger)width);
            NSInteger firstY = MAX(top, 0), lastY = MIN(top + (NSInteger)size, (NSInteger)height);
            for (NSInteger row = firstY; row < lastY; row++) {
                const uint8_t *mask = stamp + (row - top) * size + firstX - left;
                uint32_t *target = pixels + row * width + firstX;
                JHLineBlendMarkerRow(target, mask, color, (NSUInteger)(lastX - firstX));
            }
        }
    }
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    return image;
}

@interface JHLineMarkerLayer : CALayer
@property (nonatomic, copy) NSArray<NSData *> *series;
@property (nonatomic, copy) NSArray *colors;
@property (nonatomic, strong) JHLineMarkerCache *markerCache;
@end

@implementation JHLineMarkerLayer
/// 提交合成后的位图，复用与矢量绘制相同的点顺序和图层范围。
- (void)display {
    if (_markerCache) {
        CGImageRef image = JHLineRenderMarkers(_markerCache, _series, self.bounds);
        if (image) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            self.contents = (__bridge id)image;
            [CATransaction commit];
            CGImageRelease(image);
            return;
        }
    }
    [super display];
}

/// 按系列和点的原有顺序绘制，半透明标记继续逐点叠加。
- (void)drawInContext:(CGContextRef)context {
    CGRect clip = CGContextGetClipBoundingBox(context);
    for (NSUInteger i = 0; i < _series.count; i++) {
        CGContextSetFillColorWithColor(context, (__bridge CGColorRef)_colors[i]);
        NSData *series = _series[i];
        const CGPoint *coordinates = series.bytes;
        NSUInteger count = JHLinePointCount(series);
        for (NSUInteger j = 0; j < count; j++) {
            CGPoint point = coordinates[j];
            if (!isfinite(point.y)) continue;
            CGRect marker = JHLineMarkerRect(point);
            if (CGRectIntersectsRect(clip, marker)) CGContextFillEllipseInRect(context, marker);
        }
    }
}
@end

enum { JHLineViewportBlockSize = 16 };
typedef struct {
    NSUInteger lowest, highest;
    BOOL hasGap;
} JHLineViewportBlock;

@interface JHLineChart ()

@property (assign, nonatomic)   CGFloat  xLength;
@property (assign , nonatomic)  CGFloat  yLength;
@property (assign , nonatomic)  CGFloat  perXLen ;
@property (nonatomic, strong) NSArray<NSData *> *pointSeries;
@property (nonatomic, strong) NSArray<NSData *> *stackedBases;
@property (nonatomic, strong) JHLineMarkerCache *markerCache;
@property (nonatomic, copy) NSArray *xLabels;
@property (nonatomic) BOOL hasExplicitXLabels;
@property (nonatomic, copy) NSArray *displayXOverrides;
@property (nonatomic, copy) NSArray *displayYTicks;
@property (nonatomic) NSUInteger leftSeriesCount;
@property (nonatomic, copy) NSArray *displaySeries;
@property (nonatomic) NSUInteger firstDataIndex;
@property (nonatomic) NSUInteger leftXCount;
@property (nonatomic) NSUInteger renderGeneration;
@property (nonatomic) CGRect renderedBounds;
@property (nonatomic) CGFloat renderedScale;
@property (nonatomic) BOOL customYScale;
@property (nonatomic) BOOL drawingAxes;
@property (nonatomic) double viewportStart;
@property (nonatomic) double viewportEnd;
@property (nonatomic) BOOL viewportDirty;
@property (nonatomic) double gestureStart;
@property (nonatomic) double gestureEnd;
@property (nonatomic) double pinchAnchor;
@property (nonatomic, strong) NSData *continuousCoordinates;
@property (nonatomic, strong) NSArray<NSData *> *cachedViewportStacks;
@property (nonatomic, strong) CALayer *plotLayer;
@property (nonatomic, strong) NSArray<NSData *> *viewportRawValues;
@property (nonatomic, strong) NSArray<NSData *> *viewportBlocks;
@property (nonatomic, strong) NSData *viewportUpperTicks;
@property (nonatomic, strong) NSData *viewportOtherTicks;
@property (nonatomic) double viewportScaleMinimum;
@property (nonatomic) CGFloat viewportUpperSpacing;
@property (nonatomic) CGFloat viewportOtherSpacing;
@property (nonatomic) BOOL sampledViewport;
@property (nonatomic) NSInteger accessibilitySampleIndex;

@property (nonatomic, strong) CAShapeLayer *selectionGuide;
@property (nonatomic, strong) CATextLayer *selectionText;
@property (nonatomic, strong) NSArray<UIGestureRecognizer *> *lineGestures;
@property (assign , nonatomic) BOOL  isEndAnimation ;
@property (nonatomic,strong) NSMutableArray * layerArr;
@end

@implementation JHLineChart



/// 默认构造入口与 Demo 的构造方法使用相同的绘制设置。
- (instancetype)initWithFrame:(CGRect)frame {
    return [self initWithFrame:frame andLineChartType:JHChartLineEveryValueForEveryX];
}

/// 设置指定折线类型和初始绘图状态。
- (instancetype)initWithFrame:(CGRect)frame andLineChartType:(JHLineChartType)lineChartType {
    if ((self = [super initWithFrame:frame])) {
        [self configureLineDefaults];
        _lineType = lineChartType;
    }
    return self;
}

/// 从 Storyboard 或归档加载时也初始化颜色、刻度和图层缓存。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureLineDefaults];
    return self;
}

/// 为折线图设置默认刻度、颜色和绘制选项。
- (void)configureLineDefaults {
    self.backgroundColor = UIColor.whiteColor;
    _lineWidth = 0.5;
    _yLineDataArr = @[@"1",@"2",@"3",@"4",@"5",@"6",@"7"];
    _xLineDataArr = @[@"0",@"1",@"2",@"3",@"4",@"5",@"6",@"7"];
    _xDescriptionAngle = M_PI_2 / 15;
    _xDescMaxWidth = 20;
    _pointNumberColorArr = @[UIColor.redColor];
    _positionLineColorArr = @[UIColor.darkGrayColor];
    _pointColorArr = @[UIColor.orangeColor];
    _xAndYNumberColor = UIColor.darkGrayColor;
    _valueLineColorArr = @[UIColor.redColor];
    _layerArr = [NSMutableArray array];
    _hasPoint = YES;
    _showYLine = YES;
    _yGridLinesDashed = YES;
    _referenceLineColor = UIColor.redColor;
    _showValueLeadingLine = YES;
    _valueFontSize = 8;
    _viewportEnd = 1;
    _accessibilitySampleIndex = -1;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits |= UIAccessibilityTraitAdjustable;
    self.accessibilityLabel = NSLocalizedString(@"Line chart", nil);
    _showPointDescription = YES;
    [self configChartXAndYLength];
    [self configChartOrigin];
}

/// 改变线宽后重绘坐标轴。非正数或非有限值恢复默认宽度。
- (void)setLineWidth:(CGFloat)lineWidth {
    _lineWidth = isfinite(lineWidth) && lineWidth > 0 ? lineWidth : 0.5;
    [self setNeedsDisplay];
}

/// 轴线、刻度和网格使用配置值，参考线与选中引导线保留通用线宽。
- (CGFloat)chartStrokeWidth {
    return _drawingAxes ? _lineWidth : 0.3;
}

/**
 *  清除图标内容
 */
- (void)clear {
    _displaySeries = nil;
    _xLabels = nil;
    _displayXOverrides = nil;
    _displayYTicks = nil;
    _valueArr = nil;
    _valueBaseRightYLineArray = nil;
    _markerCache = nil;
    _cachedViewportStacks = nil;
    _continuousCoordinates = nil;
    _viewportRawValues = nil;
    _viewportBlocks = nil;
    _viewportDirty = NO;
    _accessibilitySampleIndex = -1;
    [self invalidateChartAccessibility];
    [self removePlottedSeries];
}

/// 保留显式指定分类标签的意图，连续轴默认从日期或数值生成标签。
- (void)setXLineDataArr:(NSArray *)labels {
    _xLineDataArr = labels;
    _hasExplicitXLabels = YES;
}

/// 使旧动画完成回调失效，仅移除本组件创建的图层。
- (void)removePlottedSeries {
    _renderGeneration++;
    [_plotLayer removeFromSuperlayer];
    _plotLayer = nil;
    _selectionGuide.hidden = YES;
    _selectionText.hidden = YES;
    _isEndAnimation = NO;
    for (CALayer *layer in _layerArr) {
        [layer removeAllAnimations];
        [layer removeFromSuperlayer];
    }
    [_layerArr removeAllObjects];
    _pointSeries = nil;
    _stackedBases = nil;
    [self setNeedsDisplay];
}

/// 判断 X 轴是否横跨原点。
- (BOOL)hasNegativeX {
    return _lineChartQuadrantType == JHLineChartQuadrantTypeFirstAndSecondQuardrant ||
           _lineChartQuadrantType == JHLineChartQuadrantTypeAllQuardrant;
}

/// 判断 Y 轴是否包含负刻度。
- (BOOL)hasNegativeY {
    return _lineChartQuadrantType == JHLineChartQuadrantTypeFirstAndFouthQuardrant ||
           _lineChartQuadrantType == JHLineChartQuadrantTypeAllQuardrant;
}

/// 双 Y 轴目前仅用于第一象限。
- (BOOL)hasRightAxis {
    return _showDoubleYLevelLine && _lineChartQuadrantType == JHLineChartQuadrantTypeFirstQuardrant &&
           ![self usesStackedAreas];
}

/// 堆叠选项仅作用于开启填充的折线。
- (BOOL)usesStackedAreas {
    return _contentFill && _areaStacking != JHLineChartAreaStackingNone;
}

/// 单点落在原点，跨原点时左右分别按对应刻度数均分。
- (CGFloat)xForIndex:(NSUInteger)index {
    if (![self hasNegativeX]) {
        if (_continuousCoordinates || _enablesViewportInteraction) {
            double start = _enablesViewportInteraction ? _viewportStart : 0;
            double span = _enablesViewportInteraction ? _viewportEnd - start : 1;
            return self.chartOrigin.x + MAX(0, _xLength - kXandYSpaceForSuperView) *
                ([self axisFractionAtIndex:index] - start) / span;
        }
        return self.chartOrigin.x + index * _perXLen;
    }
    CGFloat span = MAX(0, _xLength / 2 - kXandYSpaceForSuperView);
    if (index < _leftXCount) {
        return self.chartOrigin.x - span * (_leftXCount - index) / _leftXCount;
    }
    NSUInteger rightCount = _xLabels.count - _leftXCount;
    return self.chartOrigin.x + (rightCount > 1 ? span * (index - _leftXCount) / (rightCount - 1) : 0);
}

/// 切换象限后重算原点和自动刻度。
-(void)setLineChartQuadrantType:(JHLineChartQuadrantType)lineChartQuadrantType{
    
    _lineChartQuadrantType = lineChartQuadrantType;
    [self updateYScale];
    [self configChartOrigin];
    
}



/**
 *  获取X与Y轴的长度
 */
- (void)configChartXAndYLength{
    _xLength = MAX(0, CGRectGetWidth(self.bounds) - self.contentInsets.left - self.contentInsets.right);
    _yLength = MAX(0, CGRectGetHeight(self.bounds) - self.contentInsets.top - self.contentInsets.bottom);
}


/**
 *  重写ValueArr的setter方法 赋值时改变Y轴刻度大小
 *
 */
-(void)setValueArr:(NSArray *)valueArr{
    
    _valueArr = valueArr;
    
    [self updateYScale];
    
    
}


/// 自动刻度单正向轴可以使用非零起点，手动刻度与双轴沿用既有规则。
- (double)scaleMinimum {
    return !_customYScale && ![self usesStackedAreas] && ![self hasNegativeY] &&
        ![self hasRightAxis] && isfinite(_minimumYValue)
        ? MAX(0, _minimumYValue) : 0;
}

/// 更新自动刻度，沿用显式刻度优先的规则。
- (void)updateYScale {
    if (_customYScale) return;
    NSArray<NSData *> *stack = [self usesStackedAreas] ? [self stackedAreaValuesForLabelCount:[self currentXLabels].count] : nil;
    [self updateYScaleWithStack:stack];
}

/// 堆叠使用累计值的范围，百分比轴使用等距的百分比刻度。
- (void)updateYScaleWithStack:(NSArray<NSData *> *)stackedValues {
    BOOL signedAxis = [self hasNegativeY];
    double minimum = [self scaleMinimum];
    double maximum = minimum;
    double reference = _referenceLineValue.doubleValue;
    if (_referenceLineValue && isfinite(reference)) maximum = MAX(maximum, signedAxis ? fabs(reference) : reference);
    BOOL percent = stackedValues && _areaStacking == JHLineChartAreaStackingPercent;
    if (stackedValues) {
        for (NSData *data in stackedValues) {
            const JHLineStackedValue *values = data.bytes;
            for (NSUInteger i = 0; i < data.length / sizeof(JHLineStackedValue); i++) {
                if (isfinite(values[i].top)) maximum = MAX(maximum, signedAxis ? fabs(values[i].top) : values[i].top);
            }
        }
    } else {
        for (NSArray *series in _valueArr) {
            for (id value in series) {
                double number = JHLineSampleValue(value);
                if (isfinite(number)) maximum = MAX(maximum, signedAxis ? fabs(number) : number);
            }
        }
    }
    double rounded = ceil(maximum / 5) * 5;
    double step = 1;
    NSUInteger count = 5;
    if (rounded > 100) {
        step = floor(rounded / 10);
        count = 11;
    } else if (rounded > 10) {
        step = (signedAxis || rounded <= 50) ? 5 : 10;
        count = (NSUInteger)ceil(rounded / step);
        if (!signedAxis && rounded <= 50) count++;
    } else if (rounded > 5) {
        step = 2;
    }
    if (percent) {
        count = _yGridLineCount > 0 ? MIN(100, _yGridLineCount) : 5;
        step = 100.0 / count;
    } else if (_yGridLineCount > 0 || minimum > 0) {
        count = _yGridLineCount > 0 ? MIN(100, _yGridLineCount) : 5;
        double required = (maximum - minimum) / count;
        step = required > 0 && required < 1 ? required : MAX(1, ceil(required));
    }
    NSMutableArray *upper = [NSMutableArray array];
    if (minimum > 0) [upper addObject:[@(minimum) stringValue]];
    NSMutableArray *lower = [NSMutableArray array];
    // 舍入后的步长可能把末刻度推到浮点上限之外，此时改按实际最大值等分。
    BOOL useDataLimit = !percent && !isfinite(minimum + step * count);
    for (NSUInteger i = 1; i <= count; i++) {
        double tick = minimum + step * i;
        if (percent && i == count) tick = 100;
        if (useDataLimit) tick = i == count ? maximum : minimum + (maximum - minimum) * (i / (double)count);
        [upper addObject:useDataLimit ? @(tick) : [@(tick) stringValue]];
        if (signedAxis) [lower addObject:useDataLimit ? @(-tick) : [@(-tick) stringValue]];
    }
    if (signedAxis) {
        _yLineDataArr = @[upper, lower];
    } else if ([self hasRightAxis]) {
        double rightMaximum = 0;
        for (NSArray *series in _valueBaseRightYLineArray) {
            for (id value in series) {
                double number = JHLineSampleValue(value);
                if (isfinite(number)) rightMaximum = MAX(rightMaximum, number);
            }
        }
        double rightStep = MAX(1, ceil(rightMaximum / count));
        BOOL useRightLimit = !isfinite(rightStep * count);
        for (NSUInteger i = 1; i <= count; i++) {
            double tick = useRightLimit ? rightMaximum * (i / (double)count) : rightStep * i;
            [lower addObject:useRightLimit ? @(tick) : [@(tick) stringValue]];
        }
        _yLineDataArr = @[upper, lower];
    } else {
        _yLineDataArr = upper;
    }
    [self setNeedsDisplay];
}

/// 显式刻度在数据刷新后仍然有效；传空恢复自动计算。
- (void)setYLineDataArr:(NSArray *)ticks {
    _yLineDataArr = [ticks copy];
    _customYScale = ticks.count > 0;
    if (!_customYScale) [self updateYScale];
    if (_displaySeries) {
        _displayYTicks = [[NSArray alloc] initWithArray:_yLineDataArr ?: @[] copyItems:YES];
        _viewportDirty = YES;
        [self setNeedsLayout];
    }
    [self setNeedsDisplay];
}

-(void)setContentInsets:(UIEdgeInsets)contentInsets{
    [super setContentInsets:contentInsets];
    [self configChartOrigin];
}

/**
 *  构建折线图原点
 */
- (void)configChartOrigin{
    
    CGFloat x = CGRectGetMinX(self.bounds) + self.contentInsets.left;
    CGFloat y = CGRectGetMaxY(self.bounds) - self.contentInsets.bottom;
    if ([self hasNegativeX]) x += _xLength / 2;
    if ([self hasNegativeY]) y = CGRectGetMinY(self.bounds) + self.contentInsets.top + _yLength / 2;
    self.chartOrigin = CGPointMake(x, y);
}




/// 显式零刻度放在原点，正负侧和右轴各自均分可用空间。
- (CGFloat)spacingForTicks:(NSArray *)ticks {
    if (!ticks.count) return 0;
    NSUInteger intervals = ticks.count - ([ticks.firstObject doubleValue] == [self scaleMinimum] ? 1 : 0);
    CGFloat length = [self hasNegativeY] ? _yLength / 2 : _yLength;
    return intervals ? MAX(0, length - kXandYSpaceForSuperView) / intervals : 0;
}

/// 绘制一侧的纵轴刻度。双轴即使没有网格也保留右侧短刻线。
- (void)drawYTicks:(NSArray *)ticks right:(BOOL)right descending:(BOOL)descending context:(CGContextRef)context {
    if (!ticks.count) return;
    CGFloat left = CGRectGetMinX(self.bounds) + self.contentInsets.left;
    CGFloat x = right ? left + _xLength : self.chartOrigin.x;
    CGFloat spacing = [self spacingForTicks:ticks];
    NSUInteger offset = [ticks.firstObject doubleValue] == [self scaleMinimum] ? 0 : 1;
    CGFloat labelSpacing = ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight) + 2;
    CGFloat minimumLabelDistance = 0;
    BOOL sharedOriginLabel = NO;
    if ([self hasNegativeY]) {
        NSArray *positive = [self ticksForSide:0], *negative = [self ticksForSide:1];
        BOOL positiveShowsZero = positive.count && [positive.firstObject doubleValue] == 0;
        BOOL negativeShowsZero = negative.count && [negative.firstObject doubleValue] == 0;
        sharedOriginLabel = descending && positiveShowsZero;
        minimumLabelDistance = positiveShowsZero || negativeShowsZero ? labelSpacing : labelSpacing / 2;
    }
    CGFloat lastDistance = (ticks.count - 1 + offset) * spacing;
    for (NSUInteger i = 0; i < ticks.count; i++) {
        BOOL originTick = i + offset == 0;
        CGFloat distance = (i + offset) * spacing;
        CGFloat y = self.chartOrigin.y + (descending ? distance : -distance);
        CGPoint point = CGPointMake(x, y);
        if (_showYLevelLine && !right) {
            if (!originTick) {
                [self drawLineWithContext:context andStarPoint:CGPointMake(left, y)
                     andEndPoint:CGPointMake(left + _xLength, y) andIsDottedLine:_yGridLinesDashed andColor:self.xAndYLineColor];
            }
        } else {
            [self drawLineWithContext:context andStarPoint:point andEndPoint:CGPointMake(x + (right ? -3 : 3), y)
                     andIsDottedLine:NO andColor:self.xAndYLineColor];
        }
        // 密集刻度保留网格位置，稀疏显示数字并给末端读数留出空间。
        if (originTick ? sharedOriginLabel : (distance < minimumLabelDistance ||
            (i + 1 < ticks.count && lastDistance - distance < labelSpacing))) continue;
        NSString *text = [self usesStackedAreas] && _areaStacking == JHLineChartAreaStackingPercent
            ? [NSString stringWithFormat:@"%.4g%%", [ticks[i] doubleValue]] : [ticks[i] description];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
        [self drawText:text andContext:context atPoint:CGPointMake(right ? x + 3 : x - size.width - 3, y - size.height / 2)
             WithColor:_xAndYNumberColor andFontSize:self.yDescTextFontSize];
        minimumLabelDistance = distance + labelSpacing;
    }
}

/// 获取一侧的刻度；不完整的双轴配置留空，等待调用方补齐。
- (NSArray *)ticksForSide:(NSUInteger)side {
    NSArray *ticks = _displayYTicks ?: _yLineDataArr;
    if (![self hasRightAxis] && ![self hasNegativeY]) {
        return [ticks.firstObject isKindOfClass:NSArray.class] ? ticks.firstObject : ticks;
    }
    if (ticks.count != 2 || ![ticks[side] isKindOfClass:NSArray.class]) return @[];
    return ticks[side];
}

/// 只有可用宽度时才格式化和测量文字，旋转标签直接写入绘图上下文。
- (CGFloat)drawXLabel:(id)label atPoint:(CGPoint)point afterX:(CGFloat)previousEnd context:(CGContextRef)context {
    if (point.x <= previousEnd) return previousEnd;
    NSString *text = [label description];
    if (_showXDescVertical) {
        CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(_xDescMaxWidth, CGFLOAT_MAX)
                                           textFont:self.xDescTextFontSize aimString:text];
        CGFloat halfWidth = (fabs(cos(_xDescriptionAngle)) * size.width + fabs(sin(_xDescriptionAngle)) * size.height) / 2;
        if (point.x - halfWidth < previousEnd) return previousEnd;
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, point.x, point.y + 2 + size.height / 2);
        CGContextRotateCTM(context, _xDescriptionAngle);
        [self drawText:text context:context atPoint:CGRectMake(-size.width / 2, -size.height / 2, ceil(size.width), ceil(size.height))
             WithColor:_xAndYNumberColor font:[UIFont systemFontOfSize:self.xDescTextFontSize]];
        CGContextRestoreGState(context);
        return point.x + halfWidth + 2;
    } else {
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.xDescTextFontSize aimString:text];
        if (point.x - size.width / 2 < previousEnd) return previousEnd;
        [self drawText:text andContext:context atPoint:CGPointMake(point.x - size.width / 2, point.y + 2)
             WithColor:_xAndYNumberColor andFontSize:self.xDescTextFontSize];
        return point.x + size.width / 2 + 2;
    }
}

/// 稀疏绘制密集的水平刻线，始终保留标签对应的刻线及原始数据坐标。
- (void)drawXTicksInContext:(CGContextRef)context {
    CGFloat labelEnd = -CGFLOAT_MAX, lastTickX = -CGFLOAT_MAX;
    NSRange range = [self viewportIndexesIncludingNeighbors:NO];
    NSUInteger stride = (_enablesViewportInteraction || _continuousCoordinates)
        ? MAX((NSUInteger)1, range.length / (NSUInteger)MAX(1, _xLength / 12)) : 1;
    for (NSUInteger i = range.location; i < NSMaxRange(range); i += stride) {
        CGPoint point = CGPointMake([self xForIndex:i], self.chartOrigin.y);
        CGFloat nextLabelEnd = [self drawXLabel:[self displayLabelAtIndex:i] atPoint:point afterX:labelEnd context:context];
        if (!_showXDescVertical && (nextLabelEnd > labelEnd || point.x - lastTickX >= JHMinimumTickSpacing)) {
            [self drawLineWithContext:context andStarPoint:point andEndPoint:CGPointMake(point.x, point.y - 3)
                     andIsDottedLine:NO andColor:self.xAndYLineColor];
            lastTickX = point.x;
        }
        labelEnd = nextLabelEnd;
    }
}

/// 绘制坐标轴、刻度及当前绘制轮次的点说明。
- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat left = CGRectGetMinX(self.bounds) + self.contentInsets.left, right = left + _xLength;
    CGFloat top = CGRectGetMinY(self.bounds) + self.contentInsets.top;
    _drawingAxes = YES;
    [self drawLineWithContext:context andStarPoint:CGPointMake(left, self.chartOrigin.y) andEndPoint:CGPointMake(right, self.chartOrigin.y)
             andIsDottedLine:NO andColor:self.xAndYLineColor];
    if (_showYLine) {
        [self drawLineWithContext:context andStarPoint:CGPointMake(self.chartOrigin.x, top + _yLength)
             andEndPoint:CGPointMake(self.chartOrigin.x, top) andIsDottedLine:NO andColor:self.xAndYLineColor];
    }
    if ([self hasRightAxis]) {
        [self drawLineWithContext:context andStarPoint:CGPointMake(right, self.chartOrigin.y)
             andEndPoint:CGPointMake(right, top) andIsDottedLine:NO andColor:self.xAndYLineColor];
    }
    [self drawXTicksInContext:context];
    [self drawYTicks:[self ticksForSide:0] right:NO descending:NO context:context];
    if ([self hasRightAxis] || [self hasNegativeY]) {
        [self drawYTicks:[self ticksForSide:1] right:[self hasRightAxis] descending:[self hasNegativeY] context:context];
    }
    _drawingAxes = NO;
    [self drawReferenceLineInContext:context];
    if (_topDescription.length && self.contentInsets.top > 0) {
        [self drawText:_topDescription context:context atPoint:CGRectMake(left, CGRectGetMinY(self.bounds), MAX(0, _xLength), self.contentInsets.top)
             WithColor:_xAndYNumberColor font:[UIFont systemFontOfSize:self.xDescTextFontSize]];
    }
    if (_isEndAnimation) {
        CGContextSaveGState(context);
        if (_plotLayer) CGContextClipToRect(context, _plotLayer.frame);
        [self drawPositionLineWithContext:context];
        CGContextRestoreGState(context);
    }
}

/// 参考线与数据点使用同一个坐标变换，超出显式刻度范围时不绘制。
- (void)drawReferenceLineInContext:(CGContextRef)context {
    double value = _referenceLineValue.doubleValue;
    double minimum = [self scaleMinimum];
    if (!_referenceLineValue || !isfinite(value) || (value < minimum && ![self hasNegativeY])) return;
    BOOL negative = [self hasNegativeY] && value < 0;
    if (value < 0 && !negative) return;
    NSArray *ticks = [self ticksForSide:negative ? 1 : 0];
    if (!ticks.count || fabs(value) > fabs([ticks.lastObject doubleValue])) return;
    CGFloat height = JHLineHeightForValue(value, minimum, [self spacingForTicks:ticks], JHLineTickMagnitudes(ticks, minimum));
    CGFloat y = self.chartOrigin.y - height;
    CGFloat left = CGRectGetMinX(self.bounds) + self.contentInsets.left, right = left + _xLength;
    UIColor *color = _referenceLineColor ?: UIColor.redColor;
    [self drawLineWithContext:context andStarPoint:CGPointMake(left, y)
                  andEndPoint:CGPointMake(right, y) andIsDottedLine:YES andColor:color];
    if (_referenceLineTitle.length) {
        CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(MAX(0, _xLength), 30)
                                       textFont:_valueFontSize aimString:_referenceLineTitle];
        [self drawText:_referenceLineTitle andContext:context atPoint:CGPointMake(right - ceil(size.width), MAX(0, y - size.height - 2))
             WithColor:color andFontSize:_valueFontSize];
    }
}

/// 数据索引按水平刻度排列，跨轴时将左右刻度拼到同一序列。
- (NSArray *)currentXLabels {
    if (![self hasNegativeX]) return [(_continuousCoordinates ? _xValues : _xLineDataArr) copy];
    if (_xLineDataArr.count != 2 || ![_xLineDataArr[0] isKindOfClass:NSArray.class] ||
        ![_xLineDataArr[1] isKindOfClass:NSArray.class]) return @[];
    return [_xLineDataArr[0] arrayByAddingObjectsFromArray:_xLineDataArr[1]];
}

/// 逐列累计正负数值。未填报的单元格保留断点，其余系列继续累计。
- (NSArray<NSData *> *)stackedAreaValuesForLabelCount:(NSUInteger)count {
    if (![self usesStackedAreas]) return nil;
    NSMutableArray<NSMutableData *> *series = [NSMutableArray arrayWithCapacity:_valueArr.count];
    NSUInteger columns = 0;
    for (NSArray *values in _valueArr) {
        NSUInteger length = MIN(count, values.count);
        columns = MAX(columns, length);
        [series addObject:[NSMutableData dataWithLength:length * sizeof(JHLineStackedValue)]];
    }
    BOOL percent = _areaStacking == JHLineChartAreaStackingPercent;
    for (NSUInteger column = 0; column < columns; column++) {
        double totals[2] = {0, 0}, maxima[2] = {0, 0};
        for (NSUInteger i = 0; i < series.count; i++) {
            if (column >= series[i].length / sizeof(JHLineStackedValue)) continue;
            JHLineStackedValue *values = series[i].mutableBytes;
            double amount = JHLineSampleValue(_valueArr[i][column]);
            values[column].amount = isfinite(amount) ? amount : NAN;
            if (percent && isfinite(amount)) {
                NSUInteger side = amount < 0;
                double magnitude = fabs(amount);
                if (magnitude > maxima[side]) {
                    totals[side] = 1 + totals[side] * (maxima[side] / magnitude);
                    maxima[side] = magnitude;
                } else if (maxima[side] > 0) {
                    totals[side] += magnitude / maxima[side];
                }
            }
        }
        double base[2] = {0, 0};
        for (NSMutableData *data in series) {
            if (column >= data.length / sizeof(JHLineStackedValue)) continue;
            JHLineStackedValue *values = data.mutableBytes;
            double amount = values[column].amount;
            NSUInteger side = amount < 0;
            double contribution = percent && maxima[side] > 0 ? (amount / maxima[side]) / totals[side] * 100 : amount;
            double top = base[side] + contribution;
            values[column] = (JHLineStackedValue){base[0], base[1], top, contribution};
            if (isfinite(top)) base[side] = top;
        }
    }
    return series;
}

/// 用本次数据生成与标签一一对应的点，堆叠时同时保存带状填充的两侧基底。
- (void)configValueDataArrayWithStack:(NSArray<NSData *> *)stackedValues {
    _perXLen = _xLabels.count > 1 ? MAX(0, _xLength - kXandYSpaceForSuperView) / (_xLabels.count - 1) : 0;
    BOOL hasNegativeY = [self hasNegativeY];
    BOOL hasRightAxis = [self hasRightAxis];
    NSArray *upper = [self ticksForSide:0];
    NSArray *other = (hasRightAxis || hasNegativeY) ? [self ticksForSide:1] : upper;
    double minimum = [self scaleMinimum];
    CGFloat upperSpacing = [self spacingForTicks:upper];
    CGFloat otherSpacing = (other == upper) ? upperSpacing : [self spacingForTicks:other];
    NSData *upperTicks = JHLineTickMagnitudes(upper, minimum);
    NSData *otherTicks = (other == upper) ? upperTicks : JHLineTickMagnitudes(other, minimum);
    NSRange viewport = [self viewportIndexesIncludingNeighbors:YES];
    _firstDataIndex = MAX(viewport.location, [self hasNegativeX] ? 0 : MAX(0, _drawPathFromXIndex));
    _viewportUpperTicks = upperTicks;
    _viewportOtherTicks = otherTicks;
    _viewportScaleMinimum = minimum;
    _viewportUpperSpacing = upperSpacing;
    _viewportOtherSpacing = otherSpacing;
    _sampledViewport = _enablesViewportInteraction && ![self hasNegativeX] && !stackedValues &&
        !_hasPoint && !_showPointDescription && !_showValueLeadingLine &&
        JHPathShouldSample(viewport.length, _xLength * 8, MAX(1, _renderedScale));
    if (_sampledViewport && !_viewportRawValues) [self prepareViewportExtrema];
    NSMutableArray<NSData *> *pointSeries = [NSMutableArray arrayWithCapacity:_displaySeries.count];
    NSMutableArray<NSData *> *stackedBases = stackedValues ? [NSMutableArray arrayWithCapacity:_displaySeries.count] : nil;
    CGFloat originY = self.chartOrigin.y;
    for (NSUInteger m = 0; m < _displaySeries.count; m++) {
        NSArray *series = _displaySeries[m];
        NSUInteger limit = MIN(series.count, NSMaxRange(viewport));
        NSUInteger start = MIN(_firstDataIndex, limit);
        if (_sampledViewport) {
            [pointSeries addObject:[self sampledViewportPointsForSeries:m start:start end:limit]];
            continue;
        }
        NSMutableData *points = [NSMutableData dataWithLength:(limit - start) * sizeof(CGPoint)];
        CGPoint *coordinates = points.mutableBytes;
        const JHLineStackedValue *values = stackedValues[m].bytes;
        NSMutableData *bases = stackedValues ? [NSMutableData dataWithLength:(limit - start) * sizeof(JHLineStackedBase)] : nil;
        JHLineStackedBase *base = bases.mutableBytes;
        BOOL rightSeries = m >= _leftSeriesCount;
        for (NSUInteger i = start; i < limit; i++) {
            double value = values ? values[i].top : JHLineSampleValue(series[i]);
            BOOL secondAxis = rightSeries || (hasNegativeY && value < 0);
            CGFloat y = isfinite(value) ? originY - JHLineHeightForValue(value, minimum,
                secondAxis ? otherSpacing : upperSpacing, secondAxis ? otherTicks : upperTicks) : NAN;
            coordinates[i - start] = CGPointMake([self xForIndex:i], y);
            if (base) {
                CGFloat above = originY - JHLineHeightForValue(values[i].positiveBase, minimum, upperSpacing, upperTicks);
                CGFloat below = originY - JHLineHeightForValue(values[i].negativeBase, minimum, otherSpacing, otherTicks);
                base[i - start] = (JHLineStackedBase){above, below, values[i].amount};
            }
        }
        [pointSeries addObject:points];
        if (bases) [stackedBases addObject:bases];
    }
    _pointSeries = pointSeries;
    _stackedBases = stackedBases;
}

/// 启动本轮绘制，静态模式立即展示最终结果。
- (void)showAnimation {
    [self prepareContinuousAxis];
    _xLabels = [[NSArray alloc] initWithArray:[self currentXLabels] ?: @[] copyItems:YES];
    _displayXOverrides = _continuousCoordinates && _hasExplicitXLabels && _xLineDataArr.count == _xLabels.count
        ? [[NSArray alloc] initWithArray:_xLineDataArr copyItems:YES] : nil;
    _leftXCount = [self hasNegativeX] && _xLabels.count ? [_xLineDataArr[0] count] : 0;
    _leftSeriesCount = _valueArr.count;
    NSMutableArray *seriesSnapshot = [NSMutableArray arrayWithCapacity:_leftSeriesCount];
    for (NSArray *series in _valueArr) {
        [seriesSnapshot addObject:[[NSArray alloc] initWithArray:series copyItems:YES]];
    }
    if ([self hasRightAxis]) {
        for (NSArray *series in _valueBaseRightYLineArray) {
            [seriesSnapshot addObject:[[NSArray alloc] initWithArray:series copyItems:YES]];
        }
    }
    _displaySeries = seriesSnapshot;
    _cachedViewportStacks = [self stackedAreaValuesForLabelCount:_xLabels.count];
    if (!_customYScale) [self updateYScaleWithStack:_cachedViewportStacks];
    _displayYTicks = [[NSArray alloc] initWithArray:_yLineDataArr ?: @[] copyItems:YES];
    _accessibilitySampleIndex = -1;
    _viewportRawValues = nil;
    _viewportBlocks = nil;
    [self invalidateChartAccessibility];
    [self renderLineWithDuration:self.animationDuration];
}

/// 首次布局和尺寸变化时重新投影已有数据，避免重复启动动画。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_pointSeries && (_viewportDirty || !CGRectEqualToRect(_renderedBounds, self.bounds) ||
                         _renderedScale != self.contentScaleFactor)) {
        [self renderLineWithDuration:0];
    }
}

/// 让坐标轴、数据路径和说明使用同一轮布局。
- (void)renderLineWithDuration:(NSTimeInterval)duration {
    _viewportDirty = NO;
    [self removePlottedSeries];
    _renderedBounds = self.bounds;
    _renderedScale = self.contentScaleFactor;
    [self configChartXAndYLength];
    [self configChartOrigin];
    NSArray<NSData *> *stackedValues = _cachedViewportStacks;
    if (_enablesViewportInteraction && ![self hasNegativeX]) {
        CGRect plot = CGRectMake(self.chartOrigin.x, CGRectGetMinY(self.bounds) + self.contentInsets.top, _xLength, _yLength);
        _plotLayer = [CALayer layer];
        _plotLayer.frame = plot;
        _plotLayer.bounds = plot;
        _plotLayer.masksToBounds = YES;
        [self.layer insertSublayer:_plotLayer atIndex:0];
    }
    [self configValueDataArrayWithStack:stackedValues];
    NSData *stackSelection = [self sharedStackedPathSelection];
    NSUInteger generation = _renderGeneration;
    [CATransaction begin];
    if (duration > 0) {
        __weak typeof(self) weakSelf = self;
        [CATransaction setCompletionBlock:^{
            if (weakSelf.renderGeneration == generation) [weakSelf drawPoint];
        }];
    }
    for (NSUInteger i = 0; i < _pointSeries.count; i++) {
        [self drawPathWithPoints:_pointSeries[i] index:i duration:duration stackSelection:stackSelection];
    }
    [CATransaction commit];
    if (duration <= 0) [self drawPoint];
    [self setNeedsDisplay];
}

/// 相邻堆叠色带使用同一组 X 坐标，避免独立简化后出现缝隙。
- (NSData *)sharedStackedPathSelection {
    CGFloat scale = MAX(1, _renderedScale);
    NSUInteger count = 0;
    for (NSData *points in _pointSeries) count = MAX(count, JHLinePointCount(points));
    if (!_stackedBases || !JHPathShouldSample(count, _xLength, scale)) return nil;
    NSMutableData *selection = [NSMutableData dataWithLength:count];
    for (NSUInteger i = 0; i < _pointSeries.count; i++) {
        JHLineKeepPathPoints(_pointSeries[i], _stackedBases[i], scale, selection);
    }
    return selection;
}

/// 连续有效值形成一段描边和填充，缺测处不会连线或补零。
- (void)drawPathWithPoints:(NSData *)points index:(NSUInteger)index duration:(NSTimeInterval)duration
           stackSelection:(NSData *)stackSelection {
    UIBezierPath *path = [UIBezierPath bezierPath];
    UIBezierPath *area = _contentFill ? [UIBezierPath bezierPath] : nil;
    NSData *bases = _stackedBases[index];
    if (bases) {
        [self buildStackedPath:path area:area points:points bases:bases selection:stackSelection.bytes];
    } else {
        NSUInteger count = JHLinePointCount(points);
        const CGPoint *coordinates = points.bytes;
        CGFloat scale = MAX(1, _renderedScale);
        NSMutableData *selection = nil;
        if (count && JHPathShouldSample(count, coordinates[count - 1].x - coordinates[0].x, scale)) {
            selection = [NSMutableData dataWithLength:count];
            JHLineKeepPathPoints(points, nil, scale, selection);
        }
        [self buildLinePath:path area:area points:points selection:selection.bytes];
    }
    [self addStroke:path area:area series:index duration:duration];
}

/// 普通折线与面积从原有基线绘制，缺测值分隔各段。
- (void)buildLinePath:(UIBezierPath *)path area:(UIBezierPath *)area points:(NSData *)points selection:(const uint8_t *)keep {
    CGFloat baseline = self.chartOrigin.y;
    CGFloat scale = MAX(1, self.contentScaleFactor);
    const CGPoint *coordinates = points.bytes;
    NSUInteger count = JHLinePointCount(points);
    NSUInteger i = 0;
    while (i < count) {
        CGPoint start = coordinates[i++];
        if (!isfinite(start.y)) continue;
        UIBezierPath *run = area ? [UIBezierPath bezierPath] : path;
        [run moveToPoint:start];
        CGPoint previous = start;
        for (; i < count; i++) {
            CGPoint point = coordinates[i];
            if (!isfinite(point.y)) break;
            if (keep && !keep[i]) continue;
            [self appendSegment:run from:previous to:point scale:scale];
            previous = point;
        }
        if (area) {
            [path appendPath:run];
            [run addLineToPoint:CGPointMake(previous.x, baseline)];
            [run addLineToPoint:CGPointMake(start.x, baseline)];
            [run closePath];
            [area appendPath:run];
        }
    }
}

/// 将同侧连续点闭合到各自的累计基底，避免正负色带跨过别的系列。
- (void)buildStackedPath:(UIBezierPath *)path area:(UIBezierPath *)area points:(NSData *)points
                   bases:(NSData *)bases selection:(const uint8_t *)keep {
    const CGPoint *coordinates = points.bytes;
    const JHLineStackedBase *baseline = bases.bytes;
    NSUInteger count = JHLinePointCount(points);
    CGFloat scale = MAX(1, self.contentScaleFactor);
    for (NSUInteger i = 0; i < count;) {
        if (!isfinite(coordinates[i].y)) {
            i++;
            continue;
        }
        NSUInteger start = i;
        BOOL negative = baseline[start].amount < 0;
        while (++i < count && isfinite(coordinates[i].y) && (baseline[i].amount < 0) == negative) {}
        NSUInteger end = i - 1;
        BOOL hasLeftCrossing = start > 0 && isfinite(coordinates[start - 1].y);
        BOOL hasRightCrossing = i < count && isfinite(coordinates[i].y);
        UIBezierPath *run = [UIBezierPath bezierPath];
        CGPoint previous = coordinates[start];
        if (hasLeftCrossing && _stepMode != JHLineChartStepModeNone) {
            CGFloat x = JHLineStepX(coordinates[start - 1].x, previous.x, _stepMode);
            CGFloat baseY = negative ? baseline[start].negativeY : baseline[start].positiveY;
            [run moveToPoint:CGPointMake(x, baseY)];
            [run addLineToPoint:CGPointMake(x, previous.y)];
            [run addLineToPoint:previous];
        } else if (hasLeftCrossing) {
            CGPoint crossing = JHLineStackedCrossing(coordinates, baseline, start - 1, negative);
            [run moveToPoint:crossing];
            [self appendSegment:run from:crossing to:previous scale:scale];
        } else {
            [run moveToPoint:previous];
        }
        for (NSUInteger j = start + 1; j <= end; j++) {
            if (keep && !keep[j]) continue;
            [self appendSegment:run from:previous to:coordinates[j] scale:scale];
            previous = coordinates[j];
        }
        if (hasRightCrossing && _stepMode != JHLineChartStepModeNone) {
            CGFloat x = JHLineStepX(previous.x, coordinates[i].x, _stepMode);
            CGFloat baseY = negative ? baseline[end].negativeY : baseline[end].positiveY;
            [run addLineToPoint:CGPointMake(x, previous.y)];
            [run addLineToPoint:CGPointMake(x, baseY)];
        } else if (hasRightCrossing) {
            [run addLineToPoint:JHLineStackedCrossing(coordinates, baseline, end, negative)];
        }
        [path appendPath:run];
        previous = CGPointMake(coordinates[end].x, negative ? baseline[end].negativeY : baseline[end].positiveY);
        [run addLineToPoint:previous];
        for (NSUInteger j = end; j > start; j--) {
            if (keep && !keep[j - 1]) continue;
            CGPoint point = CGPointMake(coordinates[j - 1].x, negative ? baseline[j - 1].negativeY : baseline[j - 1].positiveY);
            [self appendSegment:run from:previous to:point scale:scale];
            previous = point;
        }
        [run closePath];
        [area appendPath:run];
    }
}

/// 给生成的轮廓配置颜色和既有动画，切换绘制模式时仍沿用同一图层生命周期。
- (void)addStroke:(UIBezierPath *)path area:(UIBezierPath *)area series:(NSUInteger)index duration:(NSTimeInterval)duration {
    if (path.empty) return;
    if (area) {
        CAShapeLayer *fill = [CAShapeLayer layer];
        fill.path = area.CGPath;
        UIColor *color = index < _contentFillColorArr.count ? _contentFillColorArr[index] : UIColor.lightGrayColor;
        fill.fillColor = color.CGColor;
        if (duration > 0) {
            CABasicAnimation *delay = [CABasicAnimation animationWithKeyPath:@"opacity"];
            delay.fromValue = @0;
            delay.toValue = @0;
            delay.duration = duration;
            [fill addAnimation:delay forKey:@"waitForStroke"];
        }
        [(_plotLayer ?: self.layer) addSublayer:fill];
        [_layerArr addObject:fill];
    }
    CAShapeLayer *stroke = [CAShapeLayer layer];
    stroke.path = path.CGPath;
    stroke.fillColor = UIColor.clearColor.CGColor;
    UIColor *color = index < _valueLineColorArr.count ? _valueLineColorArr[index] : UIColor.orangeColor;
    stroke.strokeColor = color.CGColor;
    stroke.lineWidth = _animationPathWidth > 0 ? _animationPathWidth : 2;
    if (duration > 0) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = duration;
        [stroke addAnimation:animation forKey:@"strokeEnd"];
    }
    [(_plotLayer ?: self.layer) addSublayer:stroke];
    [_layerArr addObject:stroke];
}

/// 本轮动画完成时一次性放置全部顶点。
- (void)drawPoint {
    _isEndAnimation = YES;
    if (!_hasPoint || ![self drawDenseMarkerLayer]) {
        _markerCache = nil;
        if (_hasPoint) [self drawVectorMarkers];
    }
    [self setNeedsDisplay];
}

/// 创建独立画布，图层坐标和点数据共用图表的坐标系。
- (void)addMarkerLayerInArea:(CGRect)area colors:(NSArray *)colors scale:(CGFloat)scale {
    JHLineMarkerLayer *layer = [JHLineMarkerLayer layer];
    layer.series = _pointSeries;
    layer.colors = colors;
    layer.markerCache = _markerCache;
    layer.frame = area;
    layer.bounds = area;
    layer.contentsScale = scale;
    [(_plotLayer ?: self.layer) addSublayer:layer];
    [_layerArr addObject:layer];
    [layer setNeedsDisplay];
}

/// 沿长边切分大画布。每块绘制与其相交的圆点，跨边界的圆点保持完整。
- (BOOL)addMarkerLayersInArea:(CGRect)area colors:(NSArray *)colors scale:(CGFloat)scale {
    if (area.size.width * area.size.height * scale * scale <= JHLineMarkerMaxTilePixels) {
        [self addMarkerLayerInArea:area colors:colors scale:scale];
        return YES;
    }
    BOOL horizontal = area.size.width >= area.size.height;
    CGFloat shortSide = horizontal ? area.size.height : area.size.width;
    CGFloat length = horizontal ? area.size.width : area.size.height;
    CGFloat tileLength = floor(JHLineMarkerMaxTilePixels / (shortSide * scale * scale));
    if (tileLength < 1) return NO;
    for (CGFloat offset = 0; offset < length; offset += tileLength) {
        CGFloat span = MIN(tileLength, length - offset);
        CGRect tile = horizontal ? CGRectMake(area.origin.x + offset, area.origin.y, span, area.size.height)
                                 : CGRectMake(area.origin.x, area.origin.y + offset, area.size.width, span);
        [self addMarkerLayerInArea:tile colors:colors scale:scale];
    }
    return YES;
}

/// 按标记实际范围选择画布，限制单块和整张图表的像素数。
- (BOOL)drawDenseMarkerLayer {
    NSUInteger count = 0;
    for (NSData *points in _pointSeries) count += JHLinePointCount(points);
    CGRect bounds = self.bounds;
    if (count < JHLineMarkerCanvasThreshold || CGRectIsEmpty(bounds)) return NO;

    CGRect area = CGRectNull;
    NSUInteger visibleCount = 0;
    BOOL clips = self.clipsToBounds;
    for (NSData *points in _pointSeries) {
        const CGPoint *coordinates = points.bytes;
        NSUInteger count = JHLinePointCount(points);
        for (NSUInteger i = 0; i < count; i++) {
            CGPoint point = coordinates[i];
            if (!isfinite(point.y)) continue;
            CGRect marker = JHLineMarkerRect(point);
            if (clips && !CGRectIntersectsRect(bounds, marker)) continue;
            visibleCount++;
            area = CGRectUnion(area, marker);
        }
    }
    if (visibleCount < JHLineMarkerCanvasThreshold) return NO;
    if (clips) area = CGRectIntersection(bounds, area);
    area = CGRectIntegral(area);
    CGFloat scale = MAX(1, self.contentScaleFactor);
    if (area.size.width * area.size.height * scale * scale > JHLineMarkerMaxTotalPixels) return NO;

    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:_pointSeries.count];
    for (NSUInteger i = 0; i < _pointSeries.count; i++) {
        UIColor *color = i < _pointColorArr.count ? _pointColorArr[i] : UIColor.orangeColor;
        [colors addObject:(__bridge id)color.CGColor];
    }
    if (visibleCount >= JHLineMarkerRasterThreshold && scale <= 3 && floor(scale) == scale) {
        if (_markerCache.scale != scale || ![_markerCache.colors isEqualToArray:colors]) {
            _markerCache = JHMarkerColorsSupportRaster(colors) ?
                [[JHLineMarkerCache alloc] initWithColors:colors scale:scale] : nil;
        }
    } else {
        _markerCache = nil;
    }
    return [self addMarkerLayersInArea:area colors:colors scale:scale];
}

/// 少量标记或超大绘制范围保留矢量图层。
- (void)drawVectorMarkers {
    for (NSUInteger i = 0; i < _pointSeries.count; i++) {
        UIColor *color = i < _pointColorArr.count ? _pointColorArr[i] : UIColor.orangeColor;
        NSData *points = _pointSeries[i];
        const CGPoint *coordinates = points.bytes;
        NSUInteger count = JHLinePointCount(points);
        if (count >= JHDenseLineMarkerCount && CGColorGetAlpha(color.CGColor) == 1) {
            [self drawCombinedMarkers:points color:color];
            continue;
        }
        for (NSUInteger j = 0; j < count; j++) {
            CGPoint center = coordinates[j];
            if (!isfinite(center.y)) continue;
            CAShapeLayer *marker = [CAShapeLayer layer];
            marker.bounds = CGRectMake(0, 0, JHLineMarkerRadius * 2, JHLineMarkerRadius * 2);
            marker.position = center;
            marker.path = [UIBezierPath bezierPathWithOvalInRect:marker.bounds].CGPath;
            marker.fillColor = color.CGColor;
            [(_plotLayer ?: self.layer) addSublayer:marker];
            [_layerArr addObject:marker];
        }
    }
}

/// 同一组不透明标记共用一条路径，保留每个采样点及其原始坐标。
- (void)drawCombinedMarkers:(NSData *)points color:(UIColor *)color {
    CGMutablePathRef path = CGPathCreateMutable();
    const CGPoint *coordinates = points.bytes;
    NSUInteger count = JHLinePointCount(points);
    for (NSUInteger i = 0; i < count; i++) {
        CGPoint point = coordinates[i];
        if (!isfinite(point.y)) continue;
        CGPathAddEllipseInRect(path, NULL, JHLineMarkerRect(point));
    }
    if (CGPathIsEmpty(path)) {
        CGPathRelease(path);
        return;
    }
    CAShapeLayer *markers = [CAShapeLayer layer];
    markers.path = path;
    markers.fillColor = color.CGColor;
    CGPathRelease(path);
    [(_plotLayer ?: self.layer) addSublayer:markers];
    [_layerArr addObject:markers];
}

/// 尝试在点的上下两侧放置说明。已经占用的位置留给先绘制的数据系列。
- (CGRect)labelRectForPoint:(CGPoint)point size:(CGSize)size occupied:(NSArray<NSValue *> *)occupied {
    CGRect rect = CGRectMake(point.x - size.width / 2, point.y - size.height - 3, size.width, size.height);
    for (NSUInteger attempt = 0; attempt < 2; attempt++) {
        BOOL intersects = NO;
        for (NSValue *value in occupied) {
            if (CGRectIntersectsRect(rect, value.CGRectValue)) {
                intersects = YES;
                break;
            }
        }
        if (!intersects) return rect;
        rect.origin.y = point.y + 3;
    }
    return CGRectNull;
}

/// 按原始下标绘制引导线及数据说明；后续重绘沿用同一轮数据。
- (void)drawPositionLineWithContext:(CGContextRef)context {
    if (!_showValueLeadingLine && !_showPointDescription) return;
    NSMutableArray *occupied = [NSMutableArray array];
    for (NSUInteger m = 0; m < _pointSeries.count; m++) {
        NSData *points = _pointSeries[m];
        const CGPoint *coordinates = points.bytes;
        NSUInteger count = JHLinePointCount(points);
        BOOL dense = count > 1 &&
            (coordinates[count - 1].x - coordinates[0].x) / (count - 1) < JHMinimumAnnotationSpacing;
        CGFloat nextAnnotationX = -CGFLOAT_MAX;
        for (NSUInteger i = 0; i < count; i++) {
            CGPoint p = coordinates[i];
            if (!isfinite(p.y)) continue;
            // 点的间距小于文字和虚线需要的空间时，保留点和曲线，稀疏绘制说明。
            if (dense && p.x < nextAnnotationX) continue;
            nextAnnotationX = p.x + JHMinimumAnnotationSpacing;
            if (_showValueLeadingLine) {
                UIColor *color = m < _positionLineColorArr.count ? _positionLineColorArr[m] : UIColor.orangeColor;
                [self drawLineWithContext:context andStarPoint:CGPointMake(self.chartOrigin.x, p.y) andEndPoint:p andIsDottedLine:YES andColor:color];
                [self drawLineWithContext:context andStarPoint:CGPointMake(p.x, self.chartOrigin.y) andEndPoint:p andIsDottedLine:YES andColor:color];
            }
            if (_showPointDescription) {
                NSUInteger index = _firstDataIndex + i;
                NSString *label = [NSString stringWithFormat:@"(%@,%@)", [self displayLabelAtIndex:index], _displaySeries[m][index]];
                CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(100, 25) textFont:_valueFontSize aimString:label];
                UIColor *color = m < _pointNumberColorArr.count ? _pointNumberColorArr[m] : UIColor.orangeColor;
                CGRect rect = [self labelRectForPoint:p size:size occupied:occupied];
                if (CGRectIsNull(rect)) continue;
                [occupied addObject:[NSValue valueWithCGRect:rect]];
                [self drawText:label andContext:context atPoint:rect.origin
                     WithColor:color andFontSize:_valueFontSize];
            }
        }
    }
}

/// 将业务坐标归一化一次，平移缩放不再逐点转换 NSDate。
- (void)prepareContinuousAxis {
    _continuousCoordinates = nil;
    if ([self hasNegativeX] || !_xValues.count) return;
    NSMutableData *data = [NSMutableData dataWithLength:_xValues.count * sizeof(double)];
    double *values = data.mutableBytes;
    BOOL dates = [_xValues.firstObject isKindOfClass:NSDate.class];
    for (NSUInteger i = 0; i < _xValues.count; i++) {
        id input = _xValues[i];
        if (![input isKindOfClass:dates ? NSDate.class : NSNumber.class]) return;
        double value = dates ? [input timeIntervalSinceReferenceDate] : [input doubleValue];
        if (!isfinite(value) || (i && value < values[i - 1])) return;
        values[i] = value;
    }
    double first = values[0], span = values[_xValues.count - 1] - first;
    if (!isfinite(span)) {
        for (NSUInteger i = 0; i < _xValues.count; i++) values[i] *= 0.5;
        first = values[0];
        span = values[_xValues.count - 1] - first;
    }
    for (NSUInteger i = 0; i < _xValues.count; i++) values[i] = span > 0 ? (values[i] - first) / span : 0;
    _continuousCoordinates = data;
}

/// 保留分类轴文字，日期只在生成可见刻度或选择提示时格式化。
- (id)displayLabelAtIndex:(NSUInteger)index {
    id label = _xLabels[index];
    if (!_continuousCoordinates) return label;
    if (_displayXOverrides && _displayXOverrides[index] != NSNull.null) return _displayXOverrides[index];
    if (![label isKindOfClass:NSDate.class]) return label;
    return _xDateFormatter ? [_xDateFormatter stringFromDate:label] :
        [NSDateFormatter localizedStringFromDate:label dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
}

/// 读取连续坐标或兼容分类下标。
- (double)axisFractionAtIndex:(NSUInteger)index {
    if (_continuousCoordinates) return ((const double *)_continuousCoordinates.bytes)[index];
    return _xLabels.count > 1 ? index / (double)(_xLabels.count - 1) : 0;
}

/// 搜索范围端点，重复 X 值保留明确的左右边界。
- (NSUInteger)axisIndexForFraction:(double)value upper:(BOOL)upper {
    NSUInteger first = 0, last = _xLabels.count;
    while (first < last) {
        NSUInteger middle = first + (last - first) / 2;
        double candidate = [self axisFractionAtIndex:middle];
        if (candidate < value || (upper && candidate == value)) first = middle + 1;
        else last = middle;
    }
    return first;
}

/// 绘制多保留两端相邻样本，让跨视口边缘的线段连续。
- (NSRange)viewportIndexesIncludingNeighbors:(BOOL)neighbors {
    if (!_enablesViewportInteraction || [self hasNegativeX]) return NSMakeRange(0, _xLabels.count);
    NSUInteger first = [self axisIndexForFraction:_viewportStart upper:NO];
    NSUInteger last = [self axisIndexForFraction:_viewportEnd upper:YES];
    if (neighbors && first) first--;
    if (neighbors && last < _xLabels.count) last++;
    return NSMakeRange(first, last - first);
}

/// 合并同一帧到达的手势事件，保留全局 Y 轴刻度。
- (BOOL)setViewportFromFraction:(double)start toFraction:(double)end {
    if (!isfinite(start) || !isfinite(end) || start < 0 || end > 1 || end - start < 0.000001) return NO;
    if (_viewportStart != start || _viewportEnd != end) {
        _viewportStart = start;
        _viewportEnd = end;
        _viewportDirty = YES;
        [self setNeedsLayout];
    }
    return YES;
}

/// 只为选择了交互的调用方安装识别器。
- (void)setEnablesViewportInteraction:(BOOL)enabled {
    if (_enablesViewportInteraction == enabled) return;
    _enablesViewportInteraction = enabled;
    if (enabled) {
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleLinePan:)];
        pan.maximumNumberOfTouches = 1;
        UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handleLinePinch:)];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(inspectLine:)];
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(inspectLine:)];
        [tap requireGestureRecognizerToFail:press];
        _lineGestures = @[pan, pinch, tap, press];
        for (UIGestureRecognizer *recognizer in _lineGestures) [self addGestureRecognizer:recognizer];
    } else {
        for (UIGestureRecognizer *recognizer in _lineGestures) [self removeGestureRecognizer:recognizer];
        _lineGestures = nil;
    }
    _viewportDirty = YES;
    [self setNeedsLayout];
}

/// 手势位移映射到当前窗口覆盖的业务范围。
- (void)handleLinePan:(UIPanGestureRecognizer *)gesture {
    if ([self hasNegativeX]) return;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _gestureStart = _viewportStart;
        _gestureEnd = _viewportEnd;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        double span = _gestureEnd - _gestureStart;
        double start = _gestureStart - [gesture translationInView:self].x * span / MAX(1, _xLength - kXandYSpaceForSuperView);
        [self shiftViewportTo:start span:span];
    }
}

/// 双指缩放保持手指中心处的数据值稳定。
- (void)handleLinePinch:(UIPinchGestureRecognizer *)gesture {
    if ([self hasNegativeX]) return;
    double anchor = ([gesture locationInView:self].x - self.chartOrigin.x) / MAX(1, _xLength - kXandYSpaceForSuperView);
    anchor = MAX(0, MIN(1, anchor));
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _gestureStart = _viewportStart;
        _gestureEnd = _viewportEnd;
        _pinchAnchor = _gestureStart + (_gestureEnd - _gestureStart) * anchor;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        double span = MAX(0.00001, MIN(1, (_gestureEnd - _gestureStart) / MAX(0.001, gesture.scale)));
        [self shiftViewportTo:_pinchAnchor - span * anchor span:span];
    }
}

/// 保持窗口宽度并在两端停止。
- (void)shiftViewportTo:(double)start span:(double)span {
    start = MAX(0, MIN(1 - span, start));
    [self setViewportFromFraction:start toFraction:MIN(1, start + span)];
}

/// 单击或长按拖动时检查原始数据。
- (void)inspectLine:(UIGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged ||
        ([gesture isKindOfClass:UITapGestureRecognizer.class] && gesture.state == UIGestureRecognizerStateEnded)) {
        [self selectSampleNearPoint:[gesture locationInView:self]];
    }
}

/// 在每个已投影系列里二分定位附近的样本，按屏幕距离选择系列。
- (BOOL)selectSampleNearPoint:(CGPoint)point {
    CGRect plot = CGRectMake(CGRectGetMinX(self.bounds) + self.contentInsets.left,
                             CGRectGetMinY(self.bounds) + self.contentInsets.top, _xLength, _yLength);
    if (!CGRectContainsPoint(plot, point)) return NO;
    if (_sampledViewport) return [self selectOriginalViewportPoint:point plot:plot];
    NSUInteger series = NSNotFound, index = NSNotFound;
    CGPoint selected = CGPointZero;
    NSRange visible = [self viewportIndexesIncludingNeighbors:NO];
    double best = INFINITY;
    for (NSUInteger m = 0; m < _pointSeries.count; m++) {
        NSData *data = _pointSeries[m];
        const CGPoint *points = data.bytes;
        NSUInteger count = JHLinePointCount(data), low = 0, high = count;
        while (low < high) {
            NSUInteger middle = low + (high - low) / 2;
            if (points[middle].x < point.x) low = middle + 1;
            else high = middle;
        }
        for (NSUInteger side = 0; side < 2; side++) {
            NSUInteger cursor = low;
            while (side ? cursor < count : cursor > 0) {
                NSUInteger i = side ? cursor++ : --cursor;
                CGPoint sample = points[i];
                if (fabs(sample.x - point.x) >= best) break;
                if (!NSLocationInRange(_firstDataIndex + i, visible)) continue;
                if (!isfinite(sample.y) || !CGRectContainsPoint(CGRectInset(plot, -0.5, -0.5), sample)) continue;
                double distance = hypot(sample.x - point.x, sample.y - point.y);
                if (distance >= best) continue;
                best = distance;
                selected = sample;
                series = m;
                index = _firstDataIndex + i;
            }
        }
    }
    if (index == NSNotFound) {
        _selectionGuide.hidden = YES;
        _selectionText.hidden = YES;
        return NO;
    }
    double value = JHLineSampleValue(_displaySeries[series][index]);
    [self showSelectionAtPoint:selected plot:plot
                          text:[NSString stringWithFormat:@"%@  %.8g", [self displayLabelAtIndex:index], value]];
    if (_selectionHandler) _selectionHandler(self, series, index, value);
    return YES;
}

/// 选择提示复用两个图层，避免拖动时重新绘制数据系列。
- (void)showSelectionAtPoint:(CGPoint)point plot:(CGRect)plot text:(NSString *)text {
    if (!_selectionGuide) {
        _selectionGuide = [CAShapeLayer layer];
        _selectionGuide.strokeColor = UIColor.grayColor.CGColor;
        _selectionGuide.fillColor = UIColor.clearColor.CGColor;
        _selectionGuide.lineDashPattern = @[@3, @3];
        _selectionText = [CATextLayer layer];
        _selectionText.fontSize = 12;
        _selectionText.alignmentMode = kCAAlignmentCenter;
        _selectionText.backgroundColor = UIColor.darkGrayColor.CGColor;
        _selectionText.foregroundColor = UIColor.whiteColor.CGColor;
        _selectionText.cornerRadius = 4;
        _selectionText.truncationMode = kCATruncationEnd;
        [self.layer addSublayer:_selectionGuide];
        [self.layer addSublayer:_selectionText];
    }
    UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(point.x - 4, point.y - 4, 8, 8)];
    [path moveToPoint:CGPointMake(point.x, CGRectGetMinY(plot))];
    [path addLineToPoint:CGPointMake(point.x, CGRectGetMaxY(plot))];
    CGFloat width = MIN(plot.size.width, ceil([text sizeWithAttributes:@{NSFontAttributeName:[UIFont systemFontOfSize:12]}].width) + 12);
    CGFloat x = MAX(CGRectGetMinX(plot), MIN(CGRectGetMaxX(plot) - width, point.x - width / 2));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _selectionGuide.hidden = NO;
    _selectionText.hidden = NO;
    _selectionGuide.path = path.CGPath;
    _selectionText.contentsScale = self.contentScaleFactor;
    _selectionText.string = text;
    _selectionText.frame = CGRectMake(x, CGRectGetMinY(plot), width, 18);
    [CATransaction commit];
}

/// 阶梯折线在左端、中点或右端发生变化。
- (void)appendSegment:(UIBezierPath *)path from:(CGPoint)start to:(CGPoint)end scale:(CGFloat)scale {
    if (_stepMode == JHLineChartStepModeNone) {
        JHLineAppendSegment(path, start, end, _pathCurve, scale);
        return;
    }
    CGFloat x = JHLineStepX(start.x, end.x, _stepMode);
    [path addLineToPoint:CGPointMake(x, start.y)];
    [path addLineToPoint:CGPointMake(x, end.y)];
    [path addLineToPoint:end];
}

/// 为 VoiceOver 提供原始值和真实时间或数值坐标。
- (AXChartDescriptor *)makeChartAccessibilityDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0)) {
    NSArray *axis = _xLabels;
    if (!_continuousCoordinates && [axis.firstObject isKindOfClass:NSNumber.class]) {
        NSMutableArray *labels = [NSMutableArray arrayWithCapacity:axis.count];
        for (id value in axis) [labels addObject:[value description]];
        axis = labels;
    }
    return [self descriptorWithXValues:axis direction:AXChartContentDirectionLeftToRight
                           seriesCount:_displaySeries.count continuous:YES xLabels:^NSString *(NSUInteger index) {
        return [[self displayLabelAtIndex:index] description];
    } values:^double(NSUInteger series, NSUInteger index) {
        NSArray *values = self.displaySeries[series];
        return index < values.count ? JHLineSampleValue(values[index]) : NAN;
    }];
}

/// 缓存每块的极值和断点。连续缩放过程中只重新投影可见块。
- (void)prepareViewportExtrema {
    NSMutableArray *allValues = [NSMutableArray arrayWithCapacity:_displaySeries.count];
    NSMutableArray *allBlocks = [NSMutableArray arrayWithCapacity:_displaySeries.count];
    for (NSArray *series in _displaySeries) {
        NSUInteger count = MIN(series.count, _xLabels.count);
        NSMutableData *values = [NSMutableData dataWithLength:count * sizeof(double)];
        NSMutableData *blocks = [NSMutableData dataWithLength:((count + JHLineViewportBlockSize - 1) /
            JHLineViewportBlockSize) * sizeof(JHLineViewportBlock)];
        double *raw = values.mutableBytes;
        JHLineViewportBlock *extrema = blocks.mutableBytes;
        for (NSUInteger start = 0; start < count; start += JHLineViewportBlockSize) {
            JHLineViewportBlock *block = extrema + start / JHLineViewportBlockSize;
            double minimum = INFINITY, maximum = -INFINITY;
            for (NSUInteger i = start; i < MIN(count, start + JHLineViewportBlockSize); i++) {
                double value = raw[i] = JHLineSampleValue(series[i]);
                if (!isfinite(value)) {
                    block->hasGap = YES;
                    continue;
                }
                if (value < minimum) { minimum = value; block->lowest = i; }
                if (value > maximum) { maximum = value; block->highest = i; }
            }
        }
        [allValues addObject:values];
        [allBlocks addObject:blocks];
    }
    _viewportRawValues = allValues;
    _viewportBlocks = allBlocks;
}

/// 使用正常折线的轴刻度投影原始样本。
- (CGPoint)viewportPointForSeries:(NSUInteger)series index:(NSUInteger)index {
    const double *values = _viewportRawValues[series].bytes;
    double value = values[index];
    BOOL second = series >= _leftSeriesCount || ([self hasNegativeY] && value < 0);
    CGFloat y = isfinite(value) ? self.chartOrigin.y - JHLineHeightForValue(value, _viewportScaleMinimum,
        second ? _viewportOtherSpacing : _viewportUpperSpacing, second ? _viewportOtherTicks : _viewportUpperTicks) : NAN;
    return CGPointMake([self xForIndex:index], y);
}

/// 完全落在一个物理像素列内的块只保留首尾与极值。有断点或跨列的块逐点处理。
- (NSData *)sampledViewportPointsForSeries:(NSUInteger)series start:(NSUInteger)start end:(NSUInteger)end {
    const JHLineViewportBlock *blocks = _viewportBlocks[series].bytes;
    CGFloat scale = MAX(1, _renderedScale);
    NSMutableData *data = [NSMutableData dataWithCapacity:MIN(end - start, (NSUInteger)MAX(1, _xLength * scale * 6)) * sizeof(CGPoint)];
    for (NSUInteger i = start; i < end;) {
        NSUInteger blockEnd = i + JHLineViewportBlockSize;
        if (i % JHLineViewportBlockSize == 0 && blockEnd <= end && !blocks[i / JHLineViewportBlockSize].hasGap &&
            floor([self xForIndex:i] * scale / 2) == floor([self xForIndex:blockEnd - 1] * scale / 2)) {
            JHLineViewportBlock block = blocks[i / JHLineViewportBlockSize];
            NSUInteger indexes[] = {i, MIN(block.lowest, block.highest), MAX(block.lowest, block.highest), blockEnd - 1};
            for (NSUInteger j = 0; j < 4; j++) {
                if (j && indexes[j] == indexes[j - 1]) continue;
                CGPoint point = [self viewportPointForSeries:series index:indexes[j]];
                [data appendBytes:&point length:sizeof(point)];
            }
            i = blockEnd;
        } else {
            CGPoint point = [self viewportPointForSeries:series index:i++];
            [data appendBytes:&point length:sizeof(point)];
        }
    }
    return data;
}

/// 路径抽样时以源数据二分命中，各个系列仍可选到真实点。
- (BOOL)selectOriginalViewportPoint:(CGPoint)point plot:(CGRect)plot {
    double fraction = _viewportStart + (point.x - self.chartOrigin.x) /
        MAX(1, _xLength - kXandYSpaceForSuperView) * (_viewportEnd - _viewportStart);
    NSUInteger middle = [self axisIndexForFraction:fraction upper:NO];
    NSRange range = [self viewportIndexesIncludingNeighbors:NO];
    NSUInteger series = NSNotFound, index = NSNotFound;
    CGPoint selected = CGPointZero;
    double best = INFINITY;
    for (NSUInteger m = 0; m < _viewportRawValues.count; m++) {
        NSUInteger end = MIN(NSMaxRange(range), _viewportRawValues[m].length / sizeof(double));
        if (end <= range.location) continue;
        NSUInteger start = MAX(_firstDataIndex, range.location);
        if (end <= start) continue;
        NSUInteger split = MAX(start, MIN(middle, end));
        for (NSUInteger side = 0; side < 2; side++) {
            NSUInteger cursor = split;
            while (side ? cursor < end : cursor > start) {
                NSUInteger i = side ? cursor++ : --cursor;
                CGPoint sample = [self viewportPointForSeries:m index:i];
                if (fabs(sample.x - point.x) >= best) break;
                if (!isfinite(sample.y) || !CGRectContainsPoint(CGRectInset(plot, -0.5, -0.5), sample)) continue;
                double distance = hypot(sample.x - point.x, sample.y - point.y);
                if (distance < best) {
                    best = distance;
                    selected = sample;
                    series = m;
                    index = i;
                }
            }
        }
    }
    if (index == NSNotFound) {
        _selectionGuide.hidden = YES;
        _selectionText.hidden = YES;
        return NO;
    }
    double value = ((const double *)_viewportRawValues[series].bytes)[index];
    [self showSelectionAtPoint:selected plot:plot
                          text:[NSString stringWithFormat:@"%@  %.8g", [self displayLabelAtIndex:index], value]];
    if (_selectionHandler) _selectionHandler(self, series, index, value);
    return YES;
}

/// VoiceOver 可逐个读取原始样本，即使音频图表使用抽样。
- (void)accessibilityIncrement {
    [self moveAccessibilitySampleBy:1];
}

/// 反向浏览同一个原始序列。
- (void)accessibilityDecrement {
    [self moveAccessibilitySampleBy:-1];
}

/// 按原始索引报告每个有效系列的数值。
- (void)moveAccessibilitySampleBy:(NSInteger)delta {
    if (!_displaySeries.count || !_xLabels.count) return;
    NSInteger position = MAX(0, MIN((NSInteger)_xLabels.count - 1, _accessibilitySampleIndex + delta));
    _accessibilitySampleIndex = position;
    NSMutableArray *parts = [NSMutableArray arrayWithObject:[[self displayLabelAtIndex:position] description]];
    for (NSUInteger i = 0; i < _displaySeries.count; i++) {
        NSArray *values = _displaySeries[i];
        double value = (NSUInteger)position < values.count ? JHLineSampleValue(values[position]) : NAN;
        if (!isfinite(value)) continue;
        NSString *name = i < self.chartAccessibilitySeriesNames.count ? self.chartAccessibilitySeriesNames[i] :
            [NSString stringWithFormat:NSLocalizedString(@"Series %lu", nil), (unsigned long)i + 1];
        NSString *number = [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
        [parts addObject:[NSString stringWithFormat:@"%@ %@", name, number]];
    }
    self.accessibilityValue = [parts componentsJoinedByString:@", "];
}
@end
