#import "JHGaugeChart.h"
#import "JHChartRenderingInternal.h"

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

@interface JHGaugeChart (Readout)
- (void)drawGaugeReadout;
@end

@interface JHGaugeReadout : UIView
@property (nonatomic, weak) JHGaugeChart *gauge;
@end

@implementation JHGaugeReadout

/// 指针和读数独立绘制，频繁改变数值时不重画表盘。
- (void)drawRect:(CGRect)rect {
    [_gauge drawGaugeReadout];
}

@end

@interface JHGaugeChart ()
@property (nonatomic, readwrite) double displayedValue;
@property (nonatomic) double renderedMinimum;
@property (nonatomic) double renderedMaximum;
@property (nonatomic) BOOL hasScale;
@property (nonatomic, copy) NSArray<JHGaugeBand *> *renderedBands;
@property (nonatomic, copy) NSArray *dialAppearance;
@property (nonatomic, strong) JHGaugeReadout *readoutView;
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
    [self clearDataSelection];
    double previousValue = _displayedValue;
    _displayedValue = isfinite(_value) ? fmin(_maximumValue, fmax(_minimumValue, _value)) : NAN;
    _renderedBands = [_bands copy];
    _hasScale = YES;
    BOOL sameDial = [_dialAppearance isEqualToArray:[self currentDialAppearance]];
    // 首绘把指针画进表盘；读数开始变化时再拆成两层并清掉原来的指针。
    BOOL separateReadout = sameDial && isfinite(_displayedValue) && previousValue != _displayedValue;
    if (!sameDial || !_readoutView) [super setNeedsDisplay];
    if (_readoutView || separateReadout) [self updateReadoutView];
    if (separateReadout) [self animateChartLayer:_readoutView.layer];
    else if (!sameDial || !isfinite(_displayedValue) || [self effectiveAnimationDuration] <= 0) {
        [self cancelChartAppearanceOnLayer:_readoutView.layer];
    }
    if (!sameDial) [self presentChartContent:YES];
}

/// 只有轴域、色段、刻度或窗口在变化时，原有表盘才需要重绘。
- (NSArray *)currentDialAppearance {
    return @[@(_renderedMinimum), @(_renderedMaximum), _renderedBands ?: @[],
             [NSValue valueWithCGRect:self.bounds], [NSValue valueWithUIEdgeInsets:self.contentInsets],
             @(self.contentScaleFactor), self.traitCollection, @(_tickCount), @(self.yDescTextFontSize),
             _trackColor ?: NSNull.null, self.xAndYLineColor ?: NSNull.null];
}

/// 更新透明读数视图的位置和倍率，读数暂时无效时保留图层以供恢复。
- (void)updateReadoutView {
    if (!_hasScale) {
        [_readoutView removeFromSuperview];
        _readoutView = nil;
        return;
    }
    if (!_readoutView) {
        if (!isfinite(_displayedValue)) return;
        JHGaugeReadout *view = [[JHGaugeReadout alloc] initWithFrame:self.bounds];
        view.gauge = self;
        view.backgroundColor = UIColor.clearColor;
        view.opaque = NO;
        view.userInteractionEnabled = NO;
        _readoutView = view;
        [self insertSubview:view atIndex:0];
    }
    _readoutView.hidden = !isfinite(_displayedValue);
    if (!CGRectEqualToRect(_readoutView.frame, self.bounds)) _readoutView.frame = self.bounds;
    if (!CGRectEqualToRect(_readoutView.bounds, self.bounds)) _readoutView.bounds = self.bounds;
    _readoutView.contentScaleFactor = self.contentScaleFactor;
    [_readoutView setNeedsDisplay];
}

/// Auto Layout 调整尺寸时，表盘与指针使用同一个新坐标系。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_readoutView && !CGRectEqualToRect(_readoutView.frame, self.bounds)) [self updateReadoutView];
}

/// 调用方主动要求重绘时，读数也用最新样式更新。
- (void)setNeedsDisplay {
    [super setNeedsDisplay];
    [_readoutView setNeedsDisplay];
}

/// 读数视图与表盘共用 bounds，局部失效区域同步传递给两层。
- (void)setNeedsDisplayInRect:(CGRect)rect {
    [super setNeedsDisplayInRect:rect];
    [_readoutView setNeedsDisplayInRect:rect];
}

/// 清除表盘与读数。
- (void)clear {
    [super clear];
    [self cancelChartAppearanceOnLayer:_readoutView.layer];
    _hasScale = NO;
    _renderedBands = nil;
    _dialAppearance = nil;
    _displayedValue = NAN;
    [self updateReadoutView];
    [self setNeedsDisplay];
}

/// 为表盘和读数使用相同的圆心和半径，保证缩放后一致对齐。
- (CGFloat)gaugeRadiusInPlot:(CGRect)plot center:(CGPoint *)center {
    CGFloat labelMargin = MAX(11, self.yDescTextFontSize * 1.6);
    CGFloat radius = MIN(plot.size.width / 2 - labelMargin, (plot.size.height - 2 * labelMargin) / (1 + M_SQRT1_2));
    *center = CGPointMake(CGRectGetMidX(plot), plot.origin.y + labelMargin + radius);
    return radius;
}

/// 绘制轨道、色段和刻度，读数仍在表盘层时一并绘制。
- (void)drawRect:(CGRect)rect {
    if (!_hasScale) return;
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    CGPoint center;
    CGFloat radius = [self gaugeRadiusInPlot:plot center:&center];
    if (radius <= 0) return;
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
    if (!_readoutView && isfinite(_displayedValue)) [self drawNeedleAtCenter:center radius:radius context:context];
    _dialAppearance = [self currentDialAppearance];
}

/// 独立更新指针和读数，静态表盘继续使用原有图层内容。
- (void)drawGaugeReadout {
    if (!_hasScale || !isfinite(_displayedValue)) return;
    CGPoint center;
    CGFloat radius = [self gaugeRadiusInPlot:UIEdgeInsetsInsetRect(self.bounds, self.contentInsets) center:&center];
    if (radius > 0) [self drawNeedleAtCenter:center radius:radius context:UIGraphicsGetCurrentContext()];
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

/// 表盘范围内可读取当前指针值，不修改调用方的数据。
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    if (!_hasScale || !isfinite(_displayedValue) || !CGRectContainsPoint(self.bounds, point)) return nil;
    CGPoint center;
    CGFloat radius = [self gaugeRadiusInPlot:UIEdgeInsetsInsetRect(self.bounds, self.contentInsets) center:&center];
    if (radius <= 0 || hypot(point.x - center.x, point.y - center.y) > radius + 6) return nil;
    NSString *title = self.chartTitle ?: NSLocalizedString(@"Gauge", nil);
    if (_unit.length) title = [NSString stringWithFormat:@"%@ (%@)", title, _unit];
    return [[JHChartDataSelection alloc] initWithIndex:0 secondaryIndex:NSNotFound title:title
        readings:@{@"Value":@(_displayedValue), @"Minimum":@(_renderedMinimum), @"Maximum":@(_renderedMaximum)}];
}

@end
