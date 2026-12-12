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

/// Initialize a programmatically created waterfall chart.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureWaterfallChart];
    return self;
}

/// Apply the same defaults when loading from an interface file.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureWaterfallChart];
    return self;
}

/// Distinguish increase, decrease, and total bars.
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

/// Compute each step's start and end before deriving the scale from the full cumulative range.
- (void)submitChartContent {
    if (!_values.count) {
        [self clearChartContent];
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

/// Clear submitted steps and totals while retaining input settings.
- (void)clearChartContent {
    [super clearChartContent];
    _renderedSteps = nil;
    _renderedLabels = nil;
    _runningTotals = @[];
    [self setNeedsDisplay];
}

/// Project signed totals onto a shared axis without overflowing the span between extreme values.
- (CGFloat)yForValue:(double)value plot:(CGRect)plot {
    double span = _axisMaximum - _axisMinimum;
    double fraction = isfinite(span) ? (value - _axisMinimum) / span :
        (value / 2 - _axisMinimum / 2) / (_axisMaximum / 2 - _axisMinimum / 2);
    return CGRectGetMaxY(plot) - fraction * plot.size.height;
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw bars, connectors, and ticks together, reusing totals when the size changes.
- (void)drawChartContentInRect:(CGRect)rect {
    const JHWaterfallStep *steps = _renderedSteps.bytes;
    NSUInteger count = _renderedSteps.length / sizeof(JHWaterfallStep);
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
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
    // Batch short connectors as solid strokes when each gap fits within the first dash.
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

/// Report the signed change and running total by category, skipping invalid categories.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    const JHWaterfallStep *steps = _renderedSteps.bytes;
    NSUInteger index = JHChartSlotAtPoint(point, JHChartInsetPlot(self.bounds, self.contentInsets),
                                          _renderedSteps.length / sizeof(JHWaterfallStep), NO);
    if (index == NSNotFound || !steps[index].visible) return nil;
    NSMutableDictionary *readings = [@{@"Total":@(steps[index].end)} mutableCopy];
    if (!steps[index].total && isfinite(steps[index].change)) readings[@"Change"] = @(steps[index].change);
    return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound
        title:_renderedLabels[index] readings:readings];
}

/// Place the attachment on the running total after each visible step.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = JHChartInsetPlot(self.bounds,self.contentInsets);
    if (CGRectIsEmpty(plot)) return;
    const JHWaterfallStep *steps = _renderedSteps.bytes;
    NSUInteger count = _renderedSteps.length/sizeof(JHWaterfallStep);
    [layout enumerateRange:NSMakeRange(0,count) usingBlock:^(NSUInteger i) {
        if (!steps[i].visible) return;
        CGFloat x = plot.origin.x+(i+0.5)*plot.size.width/count;
        [layout addIndex:i point:CGPointMake(x,[self yForValue:steps[i].end plot:plot]) value:steps[i].end];
    }];
}
@end
