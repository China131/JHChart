#import "JHViolinChart.h"
#import "JHChartRenderingInternal.h"

enum { JHViolinGrid = 128 };

/// Compare validated finite values in qsort.
static int JHViolinCompare(const void *a, const void *b) {
    double left = *(const double *)a, right = *(const double *)b;
    return (left > right) - (left < right);
}

/// Compute quantiles by linear interpolation.
static double JHViolinQuantile(const double *values, NSUInteger count, double fraction) {
    double index = (count - 1) * fraction;
    NSUInteger lower = (NSUInteger)index;
    double weight = index - lower;
    return values[lower] * (1 - weight) + values[MIN(lower + 1, count - 1)] * weight;
}

@interface JHViolinChart ()
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *quartiles;
@property (nonatomic, copy) NSArray<NSData *> *densities;
@property (nonatomic) double lower;
@property (nonatomic) double upper;
@property (nonatomic) double unit;
@property (nonatomic) double peak;
@property (nonatomic, copy) NSArray<NSString *> *renderedGroupTitles;
@end

@implementation JHViolinChart

/// Project samples onto a fixed grid using linear binning followed by Gaussian convolution.
- (NSData *)densityForValues:(const double *)values count:(NSUInteger)count bandwidth:(double)bandwidth {
    if (!count) return NSData.data;
    double bins[JHViolinGrid] = {0}, weights[JHViolinGrid];
    double cells = JHViolinGrid - 1;
    double span = _upper - _lower;
    for (NSUInteger i = 0; i < count; i++) {
        double projected = MAX(0, MIN(cells, (values[i] / _unit - _lower) / span * cells));
        NSUInteger lower = (NSUInteger)projected;
        double fraction = projected - lower;
        bins[lower] += 1 - fraction;
        if (lower + 1 < JHViolinGrid) bins[lower + 1] += fraction;
    }
    double sigma = MAX(0.75, MIN(cells, bandwidth / span * cells));
    NSUInteger radius = MIN((NSUInteger)ceil(sigma * 4), JHViolinGrid - 1);
    for (NSUInteger i = 0; i <= radius; i++) {
        double u = i / sigma;
        weights[i] = exp(-0.5 * u * u) / (count * sigma);
    }
    NSMutableData *data = [NSMutableData dataWithLength:sizeof(double) * JHViolinGrid];
    double *density = data.mutableBytes;
    for (NSUInteger i = 0; i < JHViolinGrid; i++) {
        NSUInteger start = i > radius ? i - radius : 0;
        NSUInteger end = MIN(i + radius + 1, JHViolinGrid);
        for (NSUInteger j = start; j < end; j++) density[i] += bins[j] * weights[i > j ? i - j : j - i];
        _peak = MAX(_peak, density[i]);
    }
    return data;
}

/// Compute exact quartiles and density on submission and rebuild only pixel paths on resize.
- (void)submitChartContent {
    self.contentMode = UIViewContentModeRedraw;
    double minimum = INFINITY, maximum = -INFINITY;
    NSMutableArray<NSData *> *groups = [NSMutableArray arrayWithCapacity:_sampleGroups.count];
    NSMutableArray *statistics = [NSMutableArray arrayWithCapacity:_sampleGroups.count];
    for (NSArray<NSNumber *> *group in _sampleGroups) {
        NSMutableData *samples = [NSMutableData dataWithLength:group.count * sizeof(double)];
        double *values = samples.mutableBytes;
        NSUInteger count = 0;
        for (NSNumber *sample in group) {
            if (![sample respondsToSelector:@selector(doubleValue)]) continue;
            double value = sample.doubleValue;
            if (isfinite(value)) values[count++] = value;
        }
        if (count) {
            qsort(values, count, sizeof(double), JHViolinCompare);
            minimum = MIN(minimum, values[0]);
            maximum = MAX(maximum, values[count - 1]);
            [statistics addObject:@[@(JHViolinQuantile(values,count,0.25)), @(JHViolinQuantile(values,count,0.5)),
                                    @(JHViolinQuantile(values,count,0.75))]];
        } else {
            [statistics addObject:@[]];
        }
        samples.length = count * sizeof(double);
        [groups addObject:samples];
    }
    _quartiles = statistics;
    _renderedGroupTitles = _groupTitles ? [[NSArray alloc] initWithArray:_groupTitles copyItems:YES] : @[];
    _peak = 0;
    if (!isfinite(minimum)) {
        _densities = nil;
        [self presentChartContent:NO];
        [self setNeedsDisplay];
        return;
    }
    _unit = MAX(fabs(minimum), fabs(maximum));
    if (!_unit) _unit = 1;
    double low = minimum / _unit, high = maximum / _unit;
    double padding = high > low ? (high - low) * 0.10 : 0.1;
    _lower = low - padding;
    _upper = high + padding;
    NSMutableArray *densities = [NSMutableArray arrayWithCapacity:groups.count];
    for (NSUInteger i = 0; i < groups.count; i++) {
        NSData *data = groups[i];
        NSUInteger count = data.length / sizeof(double);
        NSArray<NSNumber *> *quartiles = _quartiles[i];
        double iqr = count ? quartiles[2].doubleValue / _unit - quartiles[0].doubleValue / _unit : 0;
        double bandwidth = isfinite(_bandwidth) && _bandwidth > 0 ? _bandwidth / _unit :
            MAX((_upper - _lower) / 64, count ? 0.9 * (iqr / 1.34) * pow(count, -0.2) : 0);
        [densities addObject:[self densityForValues:data.bytes count:count bandwidth:bandwidth]];
    }
    _densities = densities;
    [self setNeedsDisplay];
    [self presentChartContent:_densities.count > 0];
}

/// Release cached density and statistics.
- (void)clearChartContent {
    [super clearChartContent];
    _densities = nil;
    _quartiles = nil;
    [self setNeedsDisplay];
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Mirror the density and mark the quartile interval and median.
- (void)drawChartContentInRect:(CGRect)rect {
    CGRect plot = [self violinPlot];
    if (!_densities.count || !(_peak > 0) || CGRectIsEmpty(plot)) return;
    UIFont *font = [UIFont systemFontOfSize:10];
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect axis = [self plotBeforeValueAxis];
    CGFloat axisWidth = plot.origin.x - axis.origin.x;
    if (axisWidth > 0) [self drawValueAxisInPlot:axis labelWidth:axisWidth font:font context:context];
    CGFloat width = plot.size.width / _densities.count;
    for (NSUInteger i = 0; i < _densities.count; i++) {
        NSData *data = _densities[i];
        if (!data.length) continue;
        CGFloat x = CGRectGetMinX(plot) + (i + 0.5) * width;
        const double *density = data.bytes;
        CGContextBeginPath(context);
        for (NSUInteger j = 0; j < JHViolinGrid * 2; j++) {
            BOOL right = j < JHViolinGrid;
            NSUInteger row = right ? j : JHViolinGrid * 2 - j - 1;
            CGFloat y = CGRectGetMaxY(plot) - plot.size.height * row / (JHViolinGrid - 1);
            CGFloat next = x + (right ? 1 : -1) * width * 0.44 * density[row] / _peak;
            if (j == 0) CGContextMoveToPoint(context, next, y);
            else CGContextAddLineToPoint(context, next, y);
        }
        CGContextClosePath(context);
        UIColor *color = i < _groupColors.count ? _groupColors[i] : UIColor.blueColor;
        CGContextSetFillColorWithColor(context, [color colorWithAlphaComponent:0.65].CGColor);
        CGContextFillPath(context);
        NSArray<NSNumber *> *q = _quartiles[i];
        CGFloat bottom = CGRectGetMaxY(plot);
        CGFloat low = bottom - (q[0].doubleValue / _unit - _lower) / (_upper - _lower) * plot.size.height;
        CGFloat middle = bottom - (q[1].doubleValue / _unit - _lower) / (_upper - _lower) * plot.size.height;
        CGFloat high = bottom - (q[2].doubleValue / _unit - _lower) / (_upper - _lower) * plot.size.height;
        CGContextSetFillColorWithColor(context, UIColor.darkGrayColor.CGColor);
        CGContextFillRect(context, CGRectMake(x - 1, high, 2, low - high));
        CGContextFillRect(context, CGRectMake(x - 5, middle - 1, 10, 2));
        if (i < _renderedGroupTitles.count) {
            [self drawText:_renderedGroupTitles[i] context:context atPoint:CGRectMake(x - width / 2, bottom + 3, width, 15)
                 WithColor:UIColor.darkGrayColor font:font];
        }
    }
}

/// Draw shared value ticks and guides with the same domain projection.
- (void)drawValueAxisInPlot:(CGRect)plot labelWidth:(CGFloat)labelWidth font:(UIFont *)font context:(CGContextRef)context {
    CGFloat left = CGRectGetMinX(plot);
    CGFloat right = CGRectGetMaxX(plot);
    for (NSUInteger i = 0; i <= 4; i++) {
        CGFloat ratio = i / 4.0;
        CGFloat y = CGRectGetMaxY(plot) - ratio * plot.size.height;
        double value = (_lower + (_upper - _lower) * ratio) * _unit;
        if (!isfinite(value)) continue;
        [self drawLineWithContext:context andStarPoint:CGPointMake(left + labelWidth - 3, y)
            andEndPoint:CGPointMake(right, y) andIsDottedLine:NO andColor:[UIColor colorWithWhite:0.9 alpha:1]];
        [self drawText:[NSString stringWithFormat:@"%.4g", value] context:context
            atPoint:CGRectMake(left, y - font.lineHeight / 2, labelWidth - 4, font.lineHeight)
            WithColor:UIColor.darkGrayColor font:font];
    }
}
/// Reserve space below the plot for category names.
- (CGRect)plotBeforeValueAxis {
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    plot.size.height = MAX(0, plot.size.height - 18);
    return plot;
}

/// Share plot width and axis label space between drawing and hit testing.
- (CGRect)violinPlot {
    CGRect plot = [self plotBeforeValueAxis];
    if (plot.size.width > 70 && plot.size.height >= 48) {
        CGFloat offset = MIN(52, plot.size.width * 0.20);
        plot.origin.x += offset;
        plot.size.width -= offset;
    }
    return plot;
}

/// Report quartiles from original samples when a group is tapped.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    NSUInteger index = JHChartSlotAtPoint(point, [self violinPlot], _quartiles.count, NO);
    if (index == NSNotFound || !_quartiles[index].count) return nil;
    NSArray<NSNumber *> *q = _quartiles[index];
    NSString *title = index < _renderedGroupTitles.count ? _renderedGroupTitles[index] : [@(index + 1) stringValue];
    return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound title:title
        readings:@{@"Q1":q[0], @"Median":q[1], @"Q3":q[2]}];
}

/// Use the group's median and the same domain as the quartile indicator.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = [self violinPlot];
    if (CGRectIsEmpty(plot) || _upper <= _lower) return;
    [layout enumerateRange:NSMakeRange(0,_quartiles.count) usingBlock:^(NSUInteger i) {
        if (self->_quartiles[i].count < 3) return;
        double median = [self->_quartiles[i][1] doubleValue];
        CGFloat x = plot.origin.x+(i+0.5)*plot.size.width/self->_quartiles.count;
        CGFloat y = CGRectGetMaxY(plot)-(median/self->_unit-self->_lower)/(self->_upper-self->_lower)*plot.size.height;
        [layout addIndex:i point:CGPointMake(x,y) value:median];
    }];
}
@end
