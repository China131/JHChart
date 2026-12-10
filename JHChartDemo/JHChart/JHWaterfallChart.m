#import "JHWaterfallChart.h"
#import "JHChartRenderingInternal.h"

typedef struct {
    double end;
    double change;
    BOOL visible;
    BOOL total;
    BOOL decreasing;
} JHWaterfallStep;

@interface JHChart (WaterfallStroke)
- (CGFloat)chartStrokeWidth;
@end

@interface JHWaterfallChart ()
@property (nonatomic, copy, readwrite) NSArray<NSNumber *> *runningTotals;
@property (nonatomic, copy) NSArray<NSString *> *renderedLabels;
@property (nonatomic, copy) NSData *renderedSteps;
@property (nonatomic) double axisMinimum;
@property (nonatomic) double axisMaximum;
@end

@implementation JHWaterfallChart

/// 初始化程序创建的瀑布图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureWaterfallChart];
    return self;
}

/// 从界面文件加载时应用同样的默认样式。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureWaterfallChart];
    return self;
}

/// 区分增加、减少和合计三种柱体。
- (void)configureWaterfallChart {
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    self.contentInsets = UIEdgeInsetsMake(14, 44, 24, 14);
    _increaseColor = [UIColor colorWithRed:0.14 green:0.55 blue:0.42 alpha:1];
    _decreaseColor = [UIColor colorWithRed:0.78 green:0.29 blue:0.24 alpha:1];
    _totalColor = [UIColor colorWithRed:0.16 green:0.39 blue:0.68 alpha:1];
    _showsConnectors = YES;
    _runningTotals = @[];
}

/// 先计算所有步骤的起止值，再用完整的累计范围定标。
- (void)showAnimation {
    if (!_values.count) {
        [self clear];
        return;
    }
    NSMutableData *data = [NSMutableData dataWithLength:_values.count * sizeof(JHWaterfallStep)];
    JHWaterfallStep *steps = data.mutableBytes;
    NSMutableArray<NSNumber *> *totals = [NSMutableArray arrayWithCapacity:_values.count];
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:_values.count];
    double balance = 0, minimum = 0, maximum = 0;
    for (NSUInteger i = 0; i < _values.count; i++) {
        BOOL total = [_totalIndexes containsIndex:i];
        id value = _values[i];
        double delta = [value isKindOfClass:NSNumber.class] ? [value doubleValue] : NAN;
        double next = total ? balance : balance + delta;
        BOOL visible = isfinite(next);
        steps[i] = (JHWaterfallStep){visible ? next : balance, delta, visible, total, visible && next < balance};
        if (visible) {
            balance = next;
            minimum = fmin(minimum, balance);
            maximum = fmax(maximum, balance);
        }
        [totals addObject:@(balance)];
        [labels addObject:i < _xLabels.count ? _xLabels[i] : [@(i + 1) stringValue]];
    }
    _runningTotals = totals;
    _renderedLabels = labels;
    _renderedSteps = data;
    _axisMinimum = minimum;
    _axisMaximum = maximum == minimum ? 1 : maximum;
    [self setNeedsDisplay];
    [self presentChartContent:_renderedSteps.length > 0];
}

/// 清空已提交的步骤和累计值，保留输入配置。
- (void)clear {
    [super clear];
    _renderedSteps = nil;
    _renderedLabels = nil;
    _runningTotals = @[];
    [self setNeedsDisplay];
}

/// 将正负累计值投影到同一轴，避免在跨越极端值时计算出无穷跨度。
- (CGFloat)yForValue:(double)value plot:(CGRect)plot {
    double span = _axisMaximum - _axisMinimum;
    double fraction = isfinite(span) ? (value - _axisMinimum) / span :
        (value / 2 - _axisMinimum / 2) / (_axisMaximum / 2 - _axisMinimum / 2);
    return CGRectGetMaxY(plot) - fraction * plot.size.height;
}

/// 统一绘制柱体、累计连线和坐标刻度，尺寸变化无需重新累计。
- (void)drawRect:(CGRect)rect {
    const JHWaterfallStep *steps = _renderedSteps.bytes;
    NSUInteger count = _renderedSteps.length / sizeof(JHWaterfallStep);
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    if (!count || plot.size.width <= 0 || plot.size.height <= 0) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat slotWidth = plot.size.width / count;
    CGFloat barWidth = MIN(52, slotWidth * 0.65);
    CGFloat zero = [self yForValue:0 plot:plot];
    self.chartOrigin = CGPointMake(plot.origin.x, zero);
    UIColor *axisColor = self.xAndYLineColor;
    [self drawLineWithContext:context andStarPoint:plot.origin
                  andEndPoint:CGPointMake(plot.origin.x, CGRectGetMaxY(plot)) andIsDottedLine:NO andColor:axisColor];
    [self drawLineWithContext:context andStarPoint:self.chartOrigin
                  andEndPoint:CGPointMake(CGRectGetMaxX(plot), zero) andIsDottedLine:NO andColor:axisColor];
    // 间隔落在虚线的第一段内时，沿用整段可见的形状，避免为每条线重新设定虚线状态。
    BOOL shortConnectors = _showsConnectors && count >= 128 && slotWidth - barWidth <= 1.5 &&
                           self.class == JHWaterfallChart.class;
    if (shortConnectors) {
        CGContextSaveGState(context);
        CGContextSetLineDash(context, 0, NULL, 0);
        CGContextSetLineWidth(context, [self chartStrokeWidth]);
        [axisColor setStroke];
    }
    CGFloat previousEnd = zero;
    for (NSUInteger i = 0; i < count; i++) {
        JHWaterfallStep step = steps[i];
        if (!step.visible) continue;
        CGFloat x = plot.origin.x + (i + 0.5) * slotWidth;
        CGFloat start = step.total ? zero : previousEnd;
        CGFloat end = [self yForValue:step.end plot:plot];
        if (_showsConnectors && i > 0 && steps[i - 1].visible) {
            CGPoint a = CGPointMake(x - slotWidth + barWidth / 2, previousEnd);
            CGPoint b = CGPointMake(x - barWidth / 2, previousEnd);
            if (shortConnectors) {
                CGPoint line[] = {a, b};
                CGContextStrokeLineSegments(context, line, 2);
            } else {
                [self drawLineWithContext:context andStarPoint:a andEndPoint:b andIsDottedLine:YES andColor:axisColor];
            }
        }
        UIColor *color = step.total ? _totalColor : (step.decreasing ? _decreaseColor : _increaseColor);
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGFloat height = MAX(1, fabs(end - start));
        CGContextFillRect(context, CGRectMake(x - barWidth / 2, (start + end - height) / 2, barWidth, height));
        previousEnd = end;
    }
    if (shortConnectors) CGContextRestoreGState(context);
    NSUInteger ticks = (NSUInteger)MAX(1, MIN(5, floor(plot.size.height / 15)));
    for (NSUInteger i = 0; i <= ticks; i++) {
        double t = i / (double)ticks;
        NSString *label = [NSString stringWithFormat:@"%.5g", _axisMinimum * (1 - t) + _axisMaximum * t];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:label];
        CGPoint point = CGPointMake(plot.origin.x - size.width - 4, CGRectGetMaxY(plot) - t * plot.size.height - size.height / 2);
        [self drawText:label andContext:context atPoint:point WithColor:axisColor andFontSize:self.yDescTextFontSize];
    }
    [self drawHorizontalTicks:_renderedLabels origin:CGPointMake(plot.origin.x, CGRectGetMaxY(plot))
                        width:plot.size.width labelOffset:5 position:^CGFloat(NSUInteger i) {
        return plot.origin.x + (i + 0.5) * slotWidth;
    } context:context];
}

/// 按类别返回原始方向的增减值与累计值，跳过无效类别。
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    const JHWaterfallStep *steps = _renderedSteps.bytes;
    NSUInteger index = JHChartSlotAtPoint(point, UIEdgeInsetsInsetRect(self.bounds, self.contentInsets),
                                          _renderedSteps.length / sizeof(JHWaterfallStep), NO);
    if (index == NSNotFound || !steps[index].visible) return nil;
    NSMutableDictionary *readings = [@{@"Total":@(steps[index].end)} mutableCopy];
    if (!steps[index].total && isfinite(steps[index].change)) readings[@"Change"] = @(steps[index].change);
    return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound
        title:_renderedLabels[index] readings:readings];
}

@end
