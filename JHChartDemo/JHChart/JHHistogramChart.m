#import "JHHistogramChart.h"
#import "JHChartRenderingInternal.h"

/// Map a value to the unit interval, scaling first when the endpoint difference would overflow.
static CGFloat JHHistogramFraction(double value, double lower, double upper) {
    double width = upper - lower;
    if (isfinite(width)) return (value - lower) / width;
    return (value / 2 - lower / 2) / (upper / 2 - lower / 2);
}

/// Assign samples on internal edges to the right bin and include the far right edge in the last bin.
static NSUInteger JHHistogramBinIndex(const double *edges, NSUInteger bins, double value) {
    NSUInteger left = 0, right = bins;
    while (left + 1 < right) {
        NSUInteger middle = left + (right - left) / 2;
        if (value < edges[middle]) right = middle;
        else left = middle;
    }
    return left;
}

@interface JHHistogramChart ()
@property (nonatomic, copy, readwrite) NSArray<NSNumber *> *resolvedBinEdges;
@property (nonatomic, copy, readwrite) NSArray<NSNumber *> *binCounts;
@property (nonatomic, copy) NSArray<NSNumber *> *binHeights;
@property (nonatomic) double yMaximum;
@property (nonatomic) BOOL renderedDensity;
@property (nonatomic) NSUInteger yTickCount;
@property (nonatomic) CGRect renderedPlot;
@property (nonatomic, strong) CAShapeLayer *bars;
@end

@implementation JHHistogramChart

/// Initialize a programmatically created histogram.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureHistogram];
    return self;
}

/// Configure the same rendering defaults when decoding.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureHistogram];
    return self;
}

/// Use the same axis insets, colors, and empty state in both initializers.
- (void)configureHistogram {
    self.contentInsets = UIEdgeInsetsMake(16, 42, 28, 14);
    self.backgroundColor = UIColor.whiteColor;
    _barColor = [UIColor colorWithRed:0.12 green:0.44 blue:0.73 alpha:1];
    _resolvedBinEdges = @[];
    _binCounts = @[];
}

/// Discard the rendered snapshot without changing source samples, which may be edited or resubmitted.
- (void)clearChartContent {
    [super clearChartContent];
    [_bars removeFromSuperlayer];
    _bars = nil;
    _resolvedBinEdges = @[];
    _binCounts = @[];
    _binHeights = nil;
    [self setNeedsDisplay];
}

/// Derive bins from sample extrema when edges are omitted. Constant data gets a nonzero interval containing the value.
- (NSArray<NSNumber *> *)automaticEdgesForSampleCount:(NSUInteger)count minimum:(double)lower maximum:(double)upper {
    if (!count) return @[];
    if (lower == upper) {
        double pad = fmax(0.5, fabs(lower) * 0.05);
        return @[@(fmax(-DBL_MAX, lower - pad)), @(fmin(DBL_MAX, upper + pad))];
    }

    NSUInteger bins = MIN(4096, _binCount ?: (NSUInteger)ceil(log2(count)) + 1);
    NSMutableArray<NSNumber *> *edges = [NSMutableArray arrayWithObject:@(lower)];
    for (NSUInteger i = 1; i < bins; i++) {
        double fraction = i / (double)bins;
        double edge = lower * (1 - fraction) + upper * fraction;
        if (edge > edges.lastObject.doubleValue && edge < upper) [edges addObject:@(edge)];
    }
    [edges addObject:@(upper)];
    return edges;
}

/// Bin once and retain the edges, counts, and display heights.
- (void)submitChartContent {
    [self clearChartContent];
    __attribute__((objc_precise_lifetime)) NSMutableData *samples = [NSMutableData dataWithLength:_samples.count * sizeof(double)];
    double *values = samples.mutableBytes;
    NSUInteger sampleCount = 0;
    double minimum = INFINITY, maximumSample = -INFINITY;
    BOOL automatic = _binEdges == nil;
    for (NSNumber *sample in _samples) {
        if (![sample isKindOfClass:NSNumber.class]) continue;
        double value = sample.doubleValue;
        if (!isfinite(value)) continue;
        values[sampleCount++] = value;
        if (automatic) {
            minimum = fmin(minimum, value);
            maximumSample = fmax(maximumSample, value);
        }
    }
    NSArray<NSNumber *> *edges = _binEdges ?: [self automaticEdgesForSampleCount:sampleCount minimum:minimum maximum:maximumSample];
    if (edges.count < 2) return;

    NSMutableData *edgeData = [NSMutableData dataWithLength:edges.count * sizeof(double)];
    double *edgeValues = edgeData.mutableBytes;
    for (NSUInteger i = 0; i < edges.count; i++) {
        NSNumber *edge = edges[i];
        double value = [edge isKindOfClass:NSNumber.class] ? edge.doubleValue : NAN;
        if (!isfinite(value) || (i && value <= edgeValues[i - 1])) {
#if DEBUG
            NSLog(@"JHHistogramChart: binEdges must be finite and strictly increasing");
#endif
            return;
        }
        edgeValues[i] = value;
    }
    NSUInteger bins = edges.count - 1, included = 0;
    NSMutableData *countData = [NSMutableData dataWithLength:bins * sizeof(NSUInteger)];
    NSUInteger *counts = countData.mutableBytes;
    double span = edgeValues[bins] - edgeValues[0];
    double binsPerUnit = bins / span;
    BOOL estimateBin = automatic && bins >= 8 && isfinite(binsPerUnit) && binsPerUnit > 0;
    for (NSUInteger i = 0; i < sampleCount; i++) {
        double value = values[i];
        if (value < edgeValues[0] || value > edgeValues[bins]) continue;
        NSUInteger bin = estimateBin ? MIN(bins - 1, (NSUInteger)((value - edgeValues[0]) * binsPerUnit)) : 0;
        // Correct an estimated bin using actual edges after rounding or merging neighboring edges.
        if (!estimateBin || value < edgeValues[bin] || (bin + 1 < bins && value >= edgeValues[bin + 1])) {
            bin = JHHistogramBinIndex(edgeValues, bins, value);
        }
        counts[bin]++;
        included++;
    }

    NSMutableArray *binCounts = [NSMutableArray arrayWithCapacity:bins];
    NSMutableArray *binHeights = [NSMutableArray arrayWithCapacity:bins];
    double maximum = 0;
    for (NSUInteger i = 0; i < bins; i++) {
        [binCounts addObject:@(counts[i])];
        double height = counts[i];
        if (_showsProbabilityDensity && counts[i]) {
            double probability = height / included, width = edgeValues[i + 1] - edgeValues[i];
            double density = isfinite(width) ? probability / width :
                (probability / 2) / (edgeValues[i + 1] / 2 - edgeValues[i] / 2);
            height = fmin(DBL_MAX, density);
        }
        maximum = fmax(maximum, height);
        [binHeights addObject:@(height)];
    }
    _resolvedBinEdges = [edges copy];
    _binCounts = binCounts;
    _binHeights = binHeights;
    _renderedDensity = _showsProbabilityDensity;
    _yTickCount = _showsProbabilityDensity ? 4 : (NSUInteger)MIN(5, MAX(1, maximum));
    _yMaximum = maximum > 0 ? (_showsProbabilityDensity ? maximum : ceil(maximum / _yTickCount) * _yTickCount) : 1;
    [self renderBarsWithDuration:[self effectiveAnimationDuration]];
}

/// Compute the plot rectangle after Auto Layout supplies a size, even if data was submitted first.
- (CGRect)plotRect {
    UIEdgeInsets insets = self.contentInsets;
    CGRect bounds = self.bounds;
    return CGRectMake(CGRectGetMinX(bounds) + insets.left, CGRectGetMinY(bounds) + insets.top,
                      MAX(0, CGRectGetWidth(bounds) - insets.left - insets.right),
                      MAX(0, CGRectGetHeight(bounds) - insets.top - insets.bottom));
}

/// Size each bin by its original numeric span and render the bars in one shape layer.
- (void)renderBarsWithDuration:(NSTimeInterval)duration {
    CGRect plot = [self plotRect];
    _renderedPlot = plot;
    self.chartOrigin = CGPointMake(CGRectGetMinX(plot), CGRectGetMaxY(plot));
    [self setNeedsDisplay];
    if (!_binHeights.count || CGRectIsEmpty(plot)) {
        [_bars removeFromSuperlayer];
        _bars = nil;
        return;
    }
    double lower = _resolvedBinEdges.firstObject.doubleValue, upper = _resolvedBinEdges.lastObject.doubleValue;
    CGFloat x = CGRectGetMinX(plot), baseline = CGRectGetMaxY(plot);
    UIBezierPath *rectangles = [UIBezierPath bezierPath];
    for (NSUInteger i = 0; i < _binHeights.count; i++) {
        CGFloat nextX = CGRectGetMinX(plot) + JHHistogramFraction(_resolvedBinEdges[i + 1].doubleValue, lower, upper) * plot.size.width;
        CGFloat height = (_binHeights[i].doubleValue / _yMaximum) * plot.size.height;
        if (height > 0 && nextX > x) [rectangles appendPath:[UIBezierPath bezierPathWithRect:CGRectMake(x, baseline - height, nextX - x, height)]];
        x = nextX;
    }
    if (!_bars) {
        _bars = [CAShapeLayer layer];
        [self.layer addSublayer:_bars];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _bars.frame = self.bounds;
    _bars.bounds = self.bounds;
    _bars.fillColor = _barColor.CGColor;
    _bars.path = rectangles.CGPath;
    [_bars removeAllAnimations];
    [CATransaction commit];
    if (duration > 0 && !rectangles.empty) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = duration;
        [_bars addAnimation:animation forKey:@"fade"];
    }
}

/// Reuse binning results across rotation and resize, updating only screen geometry.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_binHeights && !CGRectEqualToRect(_renderedPlot, [self plotRect])) [self renderBarsWithDuration:0];
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw frequency or density on the same scale as the bars, with true bin edges.
- (void)drawChartContentInRect:(CGRect)rect {
    CGRect plot = _renderedPlot;
    if (!_binHeights.count || CGRectIsEmpty(plot)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIColor *color = self.xAndYLineColor;
    CGPoint origin = self.chartOrigin;
    [self drawLineWithContext:context andStarPoint:origin andEndPoint:CGPointMake(CGRectGetMaxX(plot), origin.y)
             andIsDottedLine:NO andColor:color];
    [self drawLineWithContext:context andStarPoint:origin andEndPoint:plot.origin andIsDottedLine:NO andColor:color];
    for (NSUInteger i = 0; i <= _yTickCount; i++) {
        CGFloat fraction = i / (CGFloat)_yTickCount;
        CGFloat y = origin.y - plot.size.height * fraction;
        NSString *label = [NSString stringWithFormat:@"%.4g", _yMaximum * fraction];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:label];
        [self drawText:label andContext:context atPoint:CGPointMake(origin.x - size.width - 4, y - size.height / 2)
             WithColor:color andFontSize:self.yDescTextFontSize];
    }
    NSArray *edges = _resolvedBinEdges;
    double lower = _resolvedBinEdges.firstObject.doubleValue, upper = _resolvedBinEdges.lastObject.doubleValue;
    [self drawHorizontalTicks:edges origin:origin width:plot.size.width labelOffset:5 position:^CGFloat(NSUInteger index) {
        return origin.x + JHHistogramFraction([edges[index] doubleValue], lower, upper) * plot.size.width;
    } context:context];
}

/// Binary-search rendered bin edges to find the actual interval, including unequal bin widths.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    CGRect plot = [self plotRect];
    if (!_binCounts.count || CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return nil;
    double fraction = (point.x - plot.origin.x) / plot.size.width;
    double lower = _resolvedBinEdges.firstObject.doubleValue, upper = _resolvedBinEdges.lastObject.doubleValue;
    NSUInteger left = 0, right = _binCounts.count;
    while (right - left > 1) {
        NSUInteger middle = left + (right - left) / 2;
        if (fraction < JHHistogramFraction(_resolvedBinEdges[middle].doubleValue, lower, upper)) right = middle;
        else left = middle;
    }
    NSMutableDictionary *readings = [@{@"Lower":_resolvedBinEdges[left], @"Upper":_resolvedBinEdges[left + 1],
                                       @"Count":_binCounts[left]} mutableCopy];
    if (_renderedDensity) readings[@"Density"] = _binHeights[left];
    return [[JHChartDataSelection alloc] initWithIndex:left secondaryIndex:NSNotFound
        title:NSLocalizedString(@"Histogram bin", nil) readings:readings];
}

/// Use each bin's actual edges and height, including unequal widths and probability density.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = [self plotRect];
    if (!_binHeights.count || CGRectIsEmpty(plot)) return;
    double lower = _resolvedBinEdges.firstObject.doubleValue, upper = _resolvedBinEdges.lastObject.doubleValue;
    [layout enumerateRange:NSMakeRange(0,_binHeights.count) usingBlock:^(NSUInteger i) {
        CGFloat a = JHHistogramFraction(self->_resolvedBinEdges[i].doubleValue,lower,upper);
        CGFloat b = JHHistogramFraction(self->_resolvedBinEdges[i+1].doubleValue,lower,upper);
        double value = self->_binHeights[i].doubleValue;
        CGFloat y = CGRectGetMaxY(plot) - value/self->_yMaximum*plot.size.height;
        [layout addIndex:i point:CGPointMake(plot.origin.x+(a+b)*plot.size.width/2,y) value:value];
    }];
}
@end
