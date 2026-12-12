#import "JHGaugeChart.h"
#import "JHChartRenderingInternal.h"

static const CGFloat JHGaugeStartAngle = M_PI * 0.75;
static const CGFloat JHGaugeSweep = M_PI * 1.5;

@implementation JHGaugeBand

/// Reject bands with invalid upper bounds so their angles can be compared.
- (instancetype)initWithUpperBound:(double)upperBound color:(UIColor *)color {
    if (!isfinite(upperBound) || !color) return nil;
    if ((self = [super init])) {
        _upperBound = upperBound;
        _color = color;
    }
    return self;
}

@end

/// Calculate angular coordinates consistently across the dial.
static CGPoint JHGaugePoint(CGPoint center, CGFloat radius, CGFloat angle) {
    return CGPointMake(center.x + cos(angle) * radius, center.y + sin(angle) * radius);
}

/// Map bands and the needle in one domain, avoiding overflow across large signed bounds.
static CGFloat JHGaugeAngle(double value, double lower, double upper) {
    double span = upper - lower;
    double fraction = isfinite(span) ? (value - lower) / span : (value / 2 - lower / 2) / (upper / 2 - lower / 2);
    return JHGaugeStartAngle + fraction * JHGaugeSweep;
}

/// Draw an arc with opacity supplied by the color.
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

/// Draw the needle and readout separately so frequent updates can reuse the dial.
- (void)drawRect:(CGRect)rect {
    JHGaugeChart *chart = _gauge;
    [chart performChartRender:@"needle" drawing:^{ [chart drawGaugeReadout]; }];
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

/// Initialize a programmatically created gauge.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureGauge];
    return self;
}

/// Restore the same defaults, colors, and insets when decoding.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureGauge];
    return self;
}

/// Define the default 0–100 dial and five tick intervals.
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

/// Snapshot bounds and the reading so rotation or zoom only changes the dial projection.
- (void)submitChartContent {
    if (!isfinite(_minimumValue) || !isfinite(_maximumValue) || _minimumValue >= _maximumValue) {
#if DEBUG
        NSLog(@"JHGaugeChart: minimumValue must be finite and less than maximumValue");
#endif
        [self clearChartContent];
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
    // Draw the needle with the dial initially, then split it into a separate layer and clear the original when values change.
    BOOL separateReadout = sameDial && isfinite(_displayedValue) && previousValue != _displayedValue;
    if (!sameDial || !_readoutView) [super setNeedsDisplay];
    if (_readoutView || separateReadout) [self updateReadoutView];
    if (separateReadout) [self animateChartLayer:_readoutView.layer];
    else if (!sameDial || !isfinite(_displayedValue) || [self effectiveAnimationDuration] <= 0) {
        [self cancelChartAppearanceOnLayer:_readoutView.layer];
    }
    if (!sameDial || [self effectiveAnimationDuration] <= 0) [self presentChartContent:YES];
}

/// Redraw the dial only when the value range, bands, ticks, or viewport changes.
- (NSArray *)currentDialAppearance {
    return @[@(_renderedMinimum), @(_renderedMaximum), _renderedBands ?: @[],
             [NSValue valueWithCGRect:self.bounds], [NSValue valueWithUIEdgeInsets:self.contentInsets],
             @(self.contentScaleFactor), self.traitCollection, @(_tickCount), @(self.yDescTextFontSize),
             _trackColor ?: NSNull.null, self.xAndYLineColor ?: NSNull.null];
}

/// Update the transparent readout view's position and scale and retain its layer while the value is invalid.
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

/// Update the dial and needle in the same coordinate system when Auto Layout resizes the view.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_readoutView && !CGRectEqualToRect(_readoutView.frame, self.bounds)) [self updateReadoutView];
}

/// Refresh readout styling when the caller requests a redraw.
- (void)setNeedsDisplay {
    [super setNeedsDisplay];
    [_readoutView setNeedsDisplay];
}

/// Share bounds between the readout and the dial, forwarding partial invalidations to both layers.
- (void)setNeedsDisplayInRect:(CGRect)rect {
    [super setNeedsDisplayInRect:rect];
    [_readoutView setNeedsDisplayInRect:rect];
}

/// Clear the dial and readout.
- (void)clearChartContent {
    [super clearChartContent];
    [self cancelChartAppearanceOnLayer:_readoutView.layer];
    _hasScale = NO;
    _renderedBands = nil;
    _dialAppearance = nil;
    _displayedValue = NAN;
    [self updateReadoutView];
    [self setNeedsDisplay];
}

/// Use the same center and radius for the dial and readout so they stay aligned after resizing.
- (CGFloat)gaugeRadiusInPlot:(CGRect)plot center:(CGPoint *)center {
    CGFloat labelMargin = MAX(11, self.yDescTextFontSize * 1.6);
    CGFloat radius = MIN(plot.size.width / 2 - labelMargin, (plot.size.height - 2 * labelMargin) / (1 + M_SQRT1_2));
    *center = CGPointMake(CGRectGetMidX(plot), plot.origin.y + labelMargin + radius);
    return radius;
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw the track, bands, and ticks. Include the readout when it still shares the dial layer.
- (void)drawChartContentInRect:(CGRect)rect {
    if (!_hasScale) return;
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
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

/// Update the needle and readout independently while retaining the static dial layer.
- (void)drawGaugeReadout {
    if (!_hasScale || !isfinite(_displayedValue)) return;
    CGPoint center;
    CGFloat radius = [self gaugeRadiusInPlot:JHChartInsetPlot(self.bounds, self.contentInsets) center:&center];
    if (radius > 0) [self drawNeedleAtCenter:center radius:radius context:UIGraphicsGetCurrentContext()];
}

/// Use the same linear scale for ticks and color bands. Reduce tick density to avoid overlapping labels.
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

/// Position the needle using the reading and show the same clamped value below the dial.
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

/// Read the current needle value inside the dial without changing caller data.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    if (!_hasScale || !isfinite(_displayedValue) || !CGRectContainsPoint(self.bounds, point)) return nil;
    CGPoint center;
    CGFloat radius = [self gaugeRadiusInPlot:JHChartInsetPlot(self.bounds, self.contentInsets) center:&center];
    if (radius <= 0 || hypot(point.x - center.x, point.y - center.y) > radius + 6) return nil;
    NSString *title = self.chartTitle ?: NSLocalizedString(@"Gauge", nil);
    if (_unit.length) title = [NSString stringWithFormat:@"%@ (%@)", title, _unit];
    return [[JHChartDataSelection alloc] initWithIndex:0 secondaryIndex:NSNotFound title:title
        readings:@{@"Value":@(_displayedValue), @"Minimum":@(_renderedMinimum), @"Maximum":@(_renderedMaximum)}];
}

/// Follow the needle tip using the dial's clamped value.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    if (!_hasScale || !isfinite(_displayedValue)) return;
    CGPoint center;
    CGFloat radius = [self gaugeRadiusInPlot:JHChartInsetPlot(self.bounds,self.contentInsets) center:&center];
    CGFloat angle = JHGaugeAngle(_displayedValue,_renderedMinimum,_renderedMaximum);
    if (radius > 0) [layout addIndex:0 point:JHGaugePoint(center,radius*0.78,angle) value:_displayedValue];
}
@end
