#import "JHGaugeChart.h"

static const CGFloat JHGaugeStartAngle = M_PI * 0.75;
static const CGFloat JHGaugeSweep = M_PI * 1.5;

@implementation JHGaugeBand

/// 色段上界无效时拒绝创建，避免产生无法比较的角度。
- (instancetype)initWithUpperBound:(double)upperBound color:(UIColor *)color {
    if (!isfinite(upperBound) || !color) return nil;
    if ((self = [super init])) {
        _upperBound = upperBound;
        _color = color;
    }
    return self;
}

@end

/// 统一计算表盘上各元素的角度坐标。
static CGPoint JHGaugePoint(CGPoint center, CGFloat radius, CGFloat angle) {
    return CGPointMake(center.x + cos(angle) * radius, center.y + sin(angle) * radius);
}

/// 在同一个坐标域计算色段与指针角度，跨越极大正负值时避免溢出。
static CGFloat JHGaugeAngle(double value, double lower, double upper) {
    double span = upper - lower;
    double fraction = isfinite(span) ? (value - lower) / span : (value / 2 - lower / 2) / (upper / 2 - lower / 2);
    return JHGaugeStartAngle + fraction * JHGaugeSweep;
}

/// 在表盘上绘制一段不透明度由颜色决定的圆弧。
static void JHGaugeStrokeArc(CGContextRef context, CGPoint center, CGFloat radius, CGFloat from, CGFloat to, UIColor *color) {
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextAddArc(context, center.x, center.y, radius, from, to, NO);
    CGContextStrokePath(context);
}

@interface JHGaugeChart ()
@property (nonatomic, readwrite) double displayedValue;
@property (nonatomic) double renderedMinimum;
@property (nonatomic) double renderedMaximum;
@property (nonatomic) BOOL hasScale;
@property (nonatomic, copy) NSArray<JHGaugeBand *> *renderedBands;
@end

@implementation JHGaugeChart

/// 初始化程序创建的仪表盘。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureGauge];
    return self;
}

/// 归档入口使用同样的默认值、配色和边距。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureGauge];
    return self;
}

/// 定义默认的 0–100 表盘与五个刻度间隔。
- (void)configureGauge {
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    self.contentInsets = UIEdgeInsetsMake(10, 10, 10, 10);
    _maximumValue = 100;
    _displayedValue = NAN;
    _tickCount = 5;
    _needleColor = UIColor.darkGrayColor;
    _trackColor = [UIColor colorWithWhite:0.87 alpha:1];
}

/// 快照化范围和读数，让缩放或旋转只修改表盘投影。
- (void)showAnimation {
    if (!isfinite(_minimumValue) || !isfinite(_maximumValue) || _minimumValue >= _maximumValue) {
#if DEBUG
        NSLog(@"JHGaugeChart: minimumValue must be finite and less than maximumValue");
#endif
        [self clear];
        return;
    }
    _renderedMinimum = _minimumValue;
    _renderedMaximum = _maximumValue;
    _displayedValue = isfinite(_value) ? fmin(_maximumValue, fmax(_minimumValue, _value)) : NAN;
    _renderedBands = [_bands copy];
    _hasScale = YES;
    [self setNeedsDisplay];
}

/// 清除表盘与读数。
- (void)clear {
    _hasScale = NO;
    _renderedBands = nil;
    _displayedValue = NAN;
    [self setNeedsDisplay];
}

/// 绘制轨道、色段、刻度和指针，确保狭小容器也不会生成无效路径。
- (void)drawRect:(CGRect)rect {
    if (!_hasScale) return;
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    CGFloat labelMargin = MAX(11, self.yDescTextFontSize * 1.6);
    CGFloat radius = MIN(plot.size.width / 2 - labelMargin, (plot.size.height - 2 * labelMargin) / (1 + M_SQRT1_2));
    if (radius <= 0) return;
    CGPoint center = CGPointMake(CGRectGetMidX(plot), plot.origin.y + labelMargin + radius);
    self.chartOrigin = center;
    CGFloat bandWidth = MIN(14, radius * 0.13);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetLineWidth(context, bandWidth);
    JHGaugeStrokeArc(context, center, radius, JHGaugeStartAngle, JHGaugeStartAngle + JHGaugeSweep, _trackColor);
    double previous = _renderedMinimum;
    for (JHGaugeBand *band in _renderedBands) {
        if (![band isKindOfClass:JHGaugeBand.class]) continue;
        double end = fmin(_renderedMaximum, band.upperBound);
        if (end <= previous) continue;
        JHGaugeStrokeArc(context, center, radius, JHGaugeAngle(previous, _renderedMinimum, _renderedMaximum),
                         JHGaugeAngle(end, _renderedMinimum, _renderedMaximum), band.color);
        previous = end;
    }
    [self drawTicksAtCenter:center radius:radius bandWidth:bandWidth plot:plot context:context];
    if (isfinite(_displayedValue)) [self drawNeedleAtCenter:center radius:radius context:context];
}

/// 刻度与颜色区间共用线性数值轴。过密时减少刻线，并避免相邻文字叠加。
- (void)drawTicksAtCenter:(CGPoint)center radius:(CGFloat)radius bandWidth:(CGFloat)width
                     plot:(CGRect)plot context:(CGContextRef)context {
    if (!_tickCount) return;
    NSUInteger steps = MIN(_tickCount, (NSUInteger)MAX(1, floor(radius * JHGaugeSweep / 24)));
    CGRect previousLabel = CGRectNull;
    UIColor *color = self.xAndYLineColor;
    for (NSUInteger i = 0; i <= steps; i++) {
        double fraction = i / (double)steps;
        CGFloat angle = JHGaugeStartAngle + fraction * JHGaugeSweep;
        CGFloat trackOutside = radius + width / 2;
        CGPoint start = JHGaugePoint(center, trackOutside + 2, angle);
        CGPoint end = JHGaugePoint(center, trackOutside + 5, angle);
        [self drawLineWithContext:context andStarPoint:start andEndPoint:end andIsDottedLine:NO andColor:color];
        double value = _renderedMinimum * (1 - fraction) + _renderedMaximum * fraction;
        NSString *text = [NSString stringWithFormat:@"%.4g", value];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
        CGPoint position = JHGaugePoint(center, trackOutside + 6 + size.height / 2, angle);
        CGRect label = CGRectMake(MAX(plot.origin.x, MIN(position.x - size.width / 2, CGRectGetMaxX(plot) - size.width)),
                                  MAX(plot.origin.y, MIN(position.y - size.height / 2, CGRectGetMaxY(plot) - size.height)),
                                  size.width, size.height);
        if (CGRectIntersectsRect(previousLabel, label)) continue;
        [self drawText:text andContext:context atPoint:label.origin WithColor:color andFontSize:self.yDescTextFontSize];
        previousLabel = label;
    }
}

/// 以真实读数定位指针角度，表盘下方显示同一个已裁剪的数值。
- (void)drawNeedleAtCenter:(CGPoint)center radius:(CGFloat)radius context:(CGContextRef)context {
    CGFloat angle = JHGaugeAngle(_displayedValue, _renderedMinimum, _renderedMaximum);
    CGPoint tip = JHGaugePoint(center, radius * 0.78, angle);
    CGContextSetStrokeColorWithColor(context, _needleColor.CGColor);
    CGContextSetLineWidth(context, MIN(2.4, radius * 0.08));
    CGContextMoveToPoint(context, center.x, center.y);
    CGContextAddLineToPoint(context, tip.x, tip.y);
    CGContextStrokePath(context);
    [self drawPointWithRedius:MIN(4, radius * 0.12) andColor:_needleColor andPoint:center andContext:context];
    if (radius < 15) return;
    CGFloat fontSize = MIN(22, radius * 0.20);
    NSString *text = [NSString stringWithFormat:@"%.5g%@", _displayedValue, _unit ?: @""];
    CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:fontSize aimString:text];
    [self drawText:text andContext:context atPoint:CGPointMake(center.x - size.width / 2, center.y + radius * 0.30)
         WithColor:_needleColor andFontSize:fontSize];
}

@end
