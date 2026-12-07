#import "JHFinancialChart.h"

@implementation JHFinancialSample

/// 保存不可变的行情采样，非法价格区间不进入图表。
- (instancetype)initWithDate:(NSDate *)date open:(double)open high:(double)high low:(double)low
                        close:(double)close volume:(double)volume {
    if (!date || !isfinite(open) || !isfinite(high) || !isfinite(low) || !isfinite(close) || !isfinite(volume) ||
        low > fmin(open, close) || high < fmax(open, close) || volume < 0) return nil;
    if ((self = [super init])) {
        _date = [date copy];
        _open = open;
        _high = high;
        _low = low;
        _close = close;
        _volume = volume;
    }
    return self;
}

@end

/// 将需要显示的窗口约束在有效采样范围内。
static NSRange JHFinancialWindow(NSRange requested, NSUInteger count) {
    NSUInteger length = requested.length ? MIN(count, requested.length) : count;
    NSUInteger limit = count - length;
    NSUInteger start = requested.location == NSNotFound ? limit : MIN(limit, requested.location);
    return NSMakeRange(start, length);
}

/// 把数值按完整的价格域映射，跨度超出 double 范围时先缩放。
static double JHFinancialFraction(double value, double lower, double upper) {
    double span = upper - lower;
    return isfinite(span) ? (value - lower) / span : (value / 2 - lower / 2) / (upper / 2 - lower / 2);
}

/// 为同一颜色的一根价格标记绘制互相独立的线段。
static void JHFinancialStroke(CGContextRef context, CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2) {
    CGContextMoveToPoint(context, x1, y1);
    CGContextAddLineToPoint(context, x2, y2);
}

@interface JHFinancialChart () <UIGestureRecognizerDelegate>
@property (nonatomic, copy) NSArray<JHFinancialSample *> *renderedSamples;
@property (nonatomic) NSRange requestedRange;
@property (nonatomic) NSRange gestureStartRange;
@property (nonatomic) double pinchAnchor;
@property (nonatomic) double priceMinimum;
@property (nonatomic) double priceMaximum;
@property (nonatomic) double volumeMaximum;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@property (nonatomic, strong) UIPinchGestureRecognizer *pinch;
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@end

@implementation JHFinancialChart

@synthesize visibleRange = _visibleRange;

/// 初始化程序创建的行情图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureFinancialChart];
    return self;
}

/// 归档后的行情图具有相同的窗口、配色和手势。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureFinancialChart];
    return self;
}

/// 用固定的默认可见数量控制绘图负担，支持水平拖动、双指缩放与单击查值。
- (void)configureFinancialChart {
    self.contentInsets = UIEdgeInsetsMake(24, 46, 22, 12);
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    _requestedRange = NSMakeRange(NSNotFound, 60);
    _selectedSampleIndex = NSNotFound;
    _showsVolume = YES;
    _gesturesEnabled = YES;
    _risingColor = [UIColor colorWithRed:0.12 green:0.58 blue:0.40 alpha:1];
    _fallingColor = [UIColor colorWithRed:0.79 green:0.26 blue:0.24 alpha:1];
    _flatColor = UIColor.darkGrayColor;
    _dateFormatter = [NSDateFormatter new];
    _dateFormatter.dateStyle = NSDateFormatterShortStyle;
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    _pan.maximumNumberOfTouches = 1;
    _pan.delegate = self;
    [self addGestureRecognizer:_pan];
    _pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handlePinch:)];
    [self addGestureRecognizer:_pinch];
    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    [_tap requireGestureRecognizerToFail:_pan];
    [self addGestureRecognizer:_tap];
}

/// 关闭内置手势时仍可通过 visibleRange 和 selectSampleAtIndex: 控制图表。
- (void)setGesturesEnabled:(BOOL)gesturesEnabled {
    _gesturesEnabled = gesturesEnabled;
    _pan.enabled = gesturesEnabled;
    _pinch.enabled = gesturesEnabled;
    _tap.enabled = gesturesEnabled;
}

/// 读取有效的快照成员，索引在刷新与点击之间保持不变。
- (JHFinancialSample *)sampleAtIndex:(NSUInteger)index {
    if (index >= _renderedSamples.count) return nil;
    id sample = _renderedSamples[index];
    return [sample isKindOfClass:JHFinancialSample.class] ? sample : nil;
}

/// 最新窗口会跟随新增数据，历史窗口保持位置。
- (void)showAnimation {
    NSDate *selectionDate = [self sampleAtIndex:_selectedSampleIndex].date;
    _renderedSamples = [_samples copy];
    NSDate *currentDate = [self sampleAtIndex:_selectedSampleIndex].date;
    if (!currentDate || ![currentDate isEqualToDate:selectionDate]) _selectedSampleIndex = NSNotFound;
    [self setVisibleRange:_requestedRange];
}

/// 更新价格和成交量所共享的窗口及各自使用的轴域。
- (void)setVisibleRange:(NSRange)visibleRange {
    _requestedRange = visibleRange;
    _visibleRange = JHFinancialWindow(visibleRange, _renderedSamples.count);
    if (!NSLocationInRange(_selectedSampleIndex, _visibleRange)) _selectedSampleIndex = NSNotFound;
    double minimum = INFINITY, maximum = -INFINITY;
    _volumeMaximum = 0;
    for (NSUInteger i = _visibleRange.location; i < NSMaxRange(_visibleRange); i++) {
        JHFinancialSample *sample = [self sampleAtIndex:i];
        if (!sample) continue;
        minimum = fmin(minimum, sample.low);
        maximum = fmax(maximum, sample.high);
        _volumeMaximum = fmax(_volumeMaximum, sample.volume);
    }
    if (minimum == maximum) {
        double pad = fmax(0.01, fabs(minimum) * 0.025);
        maximum = fmin(DBL_MAX, maximum + pad);
        minimum = fmax(-DBL_MAX, minimum - pad);
    }
    _priceMinimum = minimum;
    _priceMaximum = maximum;
    [self setNeedsDisplay];
}

/// 清空画面与选中，保留输入和请求的窗口。
- (void)clear {
    _renderedSamples = nil;
    _visibleRange = NSMakeRange(0, 0);
    _selectedSampleIndex = NSNotFound;
    [self setNeedsDisplay];
}

/// 可见范围内的原始索引是十字光标唯一的数据来源。
- (void)selectSampleAtIndex:(NSUInteger)index {
    JHFinancialSample *sample = NSLocationInRange(index, _visibleRange) ? [self sampleAtIndex:index] : nil;
    NSUInteger selection = sample ? index : NSNotFound;
    if (selection == _selectedSampleIndex) return;
    _selectedSampleIndex = selection;
    [self setNeedsDisplay];
    if (sample && [_delegate respondsToSelector:@selector(financialChart:didSelectSample:index:)]) {
        [_delegate financialChart:self didSelectSample:sample index:selection];
    }
}

/// 价格和成交量共用同一个横轴矩形。
- (CGRect)plotRect {
    CGRect bounds = self.bounds;
    UIEdgeInsets insets = self.contentInsets;
    return CGRectMake(bounds.origin.x + insets.left, bounds.origin.y + insets.top,
                      MAX(0, bounds.size.width - insets.left - insets.right),
                      MAX(0, bounds.size.height - insets.top - insets.bottom));
}

/// 通过横向位置定位实际采样，下方成交量也能选中同一根行情。
- (void)selectSampleAtPoint:(CGPoint)point {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || !CGRectContainsPoint(plot, point) || point.x >= CGRectGetMaxX(plot)) {
        [self selectSampleAtIndex:NSNotFound];
        return;
    }
    double relative = (point.x - plot.origin.x) / plot.size.width;
    NSUInteger offset = MIN(_visibleRange.length - 1, (NSUInteger)(relative * _visibleRange.length));
    [self selectSampleAtIndex:_visibleRange.location + offset];
}

/// 单击图面查询价格和成交量。
- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    [self selectSampleAtPoint:[recognizer locationInView:self]];
}

/// 垂直滑动保留给外层滚动容器。
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    CGPoint velocity = [_pan velocityInView:self];
    return _visibleRange.length > 0 && fabs(velocity.x) > fabs(velocity.y);
}

/// 从拖动开始时的窗口计算位移，每跨过一根即可回看相邻周期。
- (void)handlePan:(UIPanGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateBegan) _gestureStartRange = _visibleRange;
    if (recognizer.state != UIGestureRecognizerStateChanged) return;
    CGFloat width = [self plotRect].size.width;
    if (width <= 0 || !_gestureStartRange.length) return;
    double shift = [recognizer translationInView:self].x * _gestureStartRange.length / width;
    [self moveViewportTo:_gestureStartRange.location - shift length:_gestureStartRange.length];
}

/// 捏合前后的指间位置使用同一索引，缩放保持当前焦点。
- (void)handlePinch:(UIPinchGestureRecognizer *)recognizer {
    CGRect plot = [self plotRect];
    if (plot.size.width <= 0 || !_visibleRange.length) return;
    double fraction = MIN(1, MAX(0, ([recognizer locationInView:self].x - plot.origin.x) / plot.size.width));
    if (recognizer.state == UIGestureRecognizerStateBegan) {
        _gestureStartRange = _visibleRange;
        _pinchAnchor = _visibleRange.location + fraction * _visibleRange.length;
    } else if (recognizer.state == UIGestureRecognizerStateChanged && recognizer.scale > 0) {
        double length = round(_gestureStartRange.length / recognizer.scale);
        NSUInteger count = (NSUInteger)MIN(_renderedSamples.count, MAX(1, length));
        [self moveViewportTo:_pinchAnchor - fraction * count length:count];
    }
}

/// 手势滑到最新端时自动切回跟随状态，未移动到另一根时跳过重复定标。
- (void)moveViewportTo:(double)proposed length:(NSUInteger)length {
    if (!_renderedSamples.count) return;
    length = MIN(_renderedSamples.count, MAX(1, length));
    NSUInteger limit = _renderedSamples.count - length;
    NSUInteger start = (NSUInteger)MIN(limit, MAX(0, round(proposed)));
    if (_visibleRange.location == start && _visibleRange.length == length) return;
    self.visibleRange = NSMakeRange(start == limit ? NSNotFound : start, length);
}

/// 无论是蜡烛还是 OHLC 标记，价格均以同一函数投影。
- (CGFloat)priceY:(double)price plot:(CGRect)plot {
    return CGRectGetMaxY(plot) - JHFinancialFraction(price, _priceMinimum, _priceMaximum) * plot.size.height;
}

/// 绘制一根蜡烛或 OHLC，成交量中心沿用该根价格的 X。
- (void)drawSample:(JHFinancialSample *)sample atX:(CGFloat)x halfWidth:(CGFloat)halfWidth
             price:(CGRect)price volume:(CGRect)volume context:(CGContextRef)context {
    UIColor *color = sample.close > sample.open ? _risingColor : (sample.close < sample.open ? _fallingColor : _flatColor);
    CGFloat open = [self priceY:sample.open plot:price], close = [self priceY:sample.close plot:price];
    CGFloat high = [self priceY:sample.high plot:price], low = [self priceY:sample.low plot:price];
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.1);
    JHFinancialStroke(context, x, low, x, high);
    if (_style == JHFinancialChartStyleOHLC) {
        JHFinancialStroke(context, x - halfWidth, open, x, open);
        JHFinancialStroke(context, x, close, x + halfWidth, close);
    }
    CGContextStrokePath(context);
    if (_style == JHFinancialChartStyleCandlestick) {
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGFloat height = MAX(1.2, fabs(close - open));
        CGContextFillRect(context, CGRectMake(x - halfWidth, (open + close - height) / 2, 2 * halfWidth, height));
    }
    if (!CGRectIsEmpty(volume) && _volumeMaximum > 0 && sample.volume > 0) {
        CGFloat height = sample.volume / _volumeMaximum * volume.size.height;
        CGContextSaveGState(context);
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextSetAlpha(context, 0.65);
        CGContextFillRect(context, CGRectMake(x - halfWidth, CGRectGetMaxY(volume) - height, 2 * halfWidth, height));
        CGContextRestoreGState(context);
    }
}

/// 只绘制当前窗口。两个面板保持相同的交易周期位置和缩放比例。
- (void)drawRect:(CGRect)rect {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || CGRectIsEmpty(plot) || !isfinite(_priceMinimum)) return;
    CGFloat volumeHeight = _showsVolume ? plot.size.height * 0.24 : 0;
    CGRect volume = CGRectMake(plot.origin.x, CGRectGetMaxY(plot) - volumeHeight, plot.size.width, volumeHeight);
    CGRect price = plot;
    if (_showsVolume) price.size.height = MAX(0, price.size.height - volumeHeight - 10);
    self.chartOrigin = CGPointMake(plot.origin.x, CGRectGetMaxY(plot));
    if (CGRectIsEmpty(price)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat slotWidth = plot.size.width / _visibleRange.length;
    for (NSUInteger i = 0; i < _visibleRange.length; i++) {
        JHFinancialSample *sample = [self sampleAtIndex:_visibleRange.location + i];
        if (!sample) continue;
        CGFloat x = plot.origin.x + (i + 0.5) * slotWidth;
        [self drawSample:sample atX:x halfWidth:MIN(10, slotWidth * 0.33) price:price volume:volume context:context];
    }
    [self drawAxesInPlot:plot price:price volume:volume slotWidth:slotWidth context:context];
    if (_selectedSampleIndex != NSNotFound) [self drawCrosshairInPlot:plot price:price slotWidth:slotWidth context:context];
}

/// 从可见日期中取少量均匀标签，并显示两个面板各自的数值轴。
- (void)drawAxesInPlot:(CGRect)plot price:(CGRect)price volume:(CGRect)volume slotWidth:(CGFloat)slotWidth
               context:(CGContextRef)context {
    UIColor *color = self.xAndYLineColor;
    [self drawLineWithContext:context andStarPoint:price.origin andEndPoint:self.chartOrigin andIsDottedLine:NO andColor:color];
    [self drawLineWithContext:context andStarPoint:self.chartOrigin andEndPoint:CGPointMake(CGRectGetMaxX(plot), self.chartOrigin.y)
             andIsDottedLine:NO andColor:color];
    NSUInteger steps = MAX(1, MIN(4, (NSUInteger)(price.size.height / ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight))));
    for (NSUInteger i = 0; i <= steps; i++) {
        double fraction = i / (double)steps;
        double priceValue = _priceMinimum * (1 - fraction) + _priceMaximum * fraction;
        [self drawYLabel:priceValue x:plot.origin.x y:CGRectGetMaxY(price) - price.size.height * fraction context:context];
    }
    if (!CGRectIsEmpty(volume) && _volumeMaximum > 0) {
        [self drawYLabel:_volumeMaximum x:volume.origin.x y:volume.origin.y context:context];
    }
    NSUInteger tickCount = MIN(_visibleRange.length, 10);
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:tickCount];
    NSMutableArray<NSNumber *> *offsets = [NSMutableArray arrayWithCapacity:tickCount];
    for (NSUInteger i = 0; i < tickCount; i++) {
        NSUInteger offset = tickCount > 1 ? (NSUInteger)round(i / (double)(tickCount - 1) * (_visibleRange.length - 1)) : 0;
        NSDate *date = [self sampleAtIndex:_visibleRange.location + offset].date;
        if (!date) continue;
        [labels addObject:[_dateFormatter stringFromDate:date]];
        [offsets addObject:@(offset)];
    }
    [self drawHorizontalTicks:labels origin:self.chartOrigin width:plot.size.width labelOffset:5
                     position:^CGFloat(NSUInteger index) { return plot.origin.x + (offsets[index].doubleValue + 0.5) * slotWidth; }
                      context:context];
}

/// 数值标签与对应的轴坐标保持一致。
- (void)drawYLabel:(double)value x:(CGFloat)x y:(CGFloat)y context:(CGContextRef)context {
    NSString *text = [NSString stringWithFormat:@"%.5g", value];
    CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
    [self drawText:text andContext:context atPoint:CGPointMake(x - size.width - 4, y - size.height / 2)
         WithColor:self.xAndYLineColor andFontSize:self.yDescTextFontSize];
}

/// 十字线贯穿两个面板，横线标明选中周期的收盘价。
- (void)drawCrosshairInPlot:(CGRect)plot price:(CGRect)price slotWidth:(CGFloat)slotWidth context:(CGContextRef)context {
    JHFinancialSample *sample = [self sampleAtIndex:_selectedSampleIndex];
    if (!sample) return;
    CGFloat x = plot.origin.x + (_selectedSampleIndex - _visibleRange.location + 0.5) * slotWidth;
    CGFloat y = [self priceY:sample.close plot:price];
    UIColor *color = self.xAndYLineColor;
    [self drawLineWithContext:context andStarPoint:CGPointMake(x, plot.origin.y) andEndPoint:CGPointMake(x, CGRectGetMaxY(plot))
             andIsDottedLine:YES andColor:color];
    [self drawLineWithContext:context andStarPoint:CGPointMake(plot.origin.x, y) andEndPoint:CGPointMake(CGRectGetMaxX(plot), y)
             andIsDottedLine:YES andColor:color];
    NSString *detail = [NSString stringWithFormat:@"%@  O %.5g  H %.5g  L %.5g  C %.5g  V %.5g",
                        [_dateFormatter stringFromDate:sample.date], sample.open, sample.high, sample.low, sample.close, sample.volume];
    CGRect label = CGRectMake(CGRectGetMinX(self.bounds) + 4, CGRectGetMinY(self.bounds) + 2,
                              MAX(0, CGRectGetWidth(self.bounds) - 8), MAX(0, self.contentInsets.top - 2));
    [self drawText:detail context:context atPoint:label WithColor:color font:[UIFont systemFontOfSize:self.xDescTextFontSize]];
}

@end
