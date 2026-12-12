#import "JHFunnelChart.h"
#import "JHChartRenderingInternal.h"

/// Use the default distinct stage colors when none are specified.
static NSArray<UIColor *> *JHFunnelPalette(void) {
    static NSArray<UIColor *> *colors;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        colors = @[[UIColor colorWithRed:0.14 green:0.43 blue:0.69 alpha:1],
                   [UIColor colorWithRed:0.07 green:0.52 blue:0.53 alpha:1],
                   [UIColor colorWithRed:0.34 green:0.57 blue:0.28 alpha:1],
                   [UIColor colorWithRed:0.72 green:0.43 blue:0.17 alpha:1],
                   [UIColor colorWithRed:0.50 green:0.35 blue:0.65 alpha:1]];
    });
    return colors;
}

@interface JHFunnelChart ()
@property (nonatomic, copy) NSData *renderedValues;
@property (nonatomic, copy) NSArray<NSString *> *renderedLabels;
@property (nonatomic, copy) NSArray *renderedAppearance;
@property (nonatomic) double maximum;
@end

@implementation JHFunnelChart

/// Initialize a programmatically created funnel chart.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureFunnel];
    return self;
}

/// Restore the same defaults when decoding a funnel chart.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureFunnel];
    return self;
}

/// Show stage names and conversion rates from the first stage by default.
- (void)configureFunnel {
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    self.contentInsets = UIEdgeInsetsMake(10, 10, 10, 10);
    self.xDescTextFontSize = 11;
    _showsLabels = YES;
    _showsConversion = YES;
}

/// Replace only the rendered snapshot. Missing and negative values do not affect other stage widths.
- (void)submitChartContent {
    NSMutableData *prepared = [NSMutableData dataWithLength:_values.count * sizeof(double)];
    double *values = prepared.mutableBytes;
    double maximum = 0;
    for (NSUInteger i = 0; i < _values.count; i++) {
        id item = _values[i];
        double value = [item isKindOfClass:NSNumber.class] ? [item doubleValue] : NAN;
        values[i] = isfinite(value) && value >= 0 ? value : NAN;
        if (isfinite(values[i])) maximum = fmax(maximum, values[i]);
    }
    NSArray *labels = _stageLabels ? [[NSArray alloc] initWithArray:_stageLabels copyItems:YES] : @[];
    NSArray *appearance = [self currentFunnelAppearance];
    if (self.class == JHFunnelChart.class && [_renderedValues isEqualToData:prepared] &&
        [_renderedLabels isEqualToArray:labels] && [_renderedAppearance isEqualToArray:appearance]) {
        [self presentChartContent:_maximum > 0];
        return;
    }
    _renderedValues = prepared;
    _renderedLabels = labels;
    _maximum = maximum;
    [self setNeedsDisplay];
    [self presentChartContent:_maximum > 0];
}

/// Reuse the rendered chart only when the stages and appearance inputs match.
- (NSArray *)currentFunnelAppearance {
    return @[[NSValue valueWithCGRect:self.bounds], [NSValue valueWithUIEdgeInsets:self.contentInsets],
             @(self.contentScaleFactor), self.traitCollection, @(_showsLabels), @(_showsConversion),
             @(self.xDescTextFontSize), self.xAndYLineColor ?: NSNull.null, _stageColors ?: @[]];
}

/// Clear the rendered shapes and stage labels.
- (void)clearChartContent {
    [super clearChartContent];
    _renderedValues = nil;
    _renderedLabels = nil;
    _renderedAppearance = nil;
    _maximum = 0;
    [self setNeedsDisplay];
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw adjacent trapezoids in one plot. Wider later stages preserve growth in the original process order.
- (void)drawChartContentInRect:(CGRect)rect {
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    NSUInteger count = _renderedValues.length / sizeof(double);
    if (!count || plot.size.width <= 0 || plot.size.height <= 0) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat stageHeight = plot.size.height / count;
    CGFloat funnelWidth = _showsLabels ? plot.size.width * 0.63 : plot.size.width;
    CGFloat labelWidth = MAX(0, plot.size.width - funnelWidth - 7);
    UIFont *font = _showsLabels && labelWidth > 0 ? [UIFont systemFontOfSize:self.xDescTextFontSize] : nil;
    BOOL drawLabels = font && stageHeight >= font.lineHeight;
    CGFloat center = plot.origin.x + funnelWidth / 2;
    self.chartOrigin = CGPointMake(center, plot.origin.y);
    const double *values = _renderedValues.bytes;
    NSArray<UIColor *> *palette = JHFunnelPalette();
    // Add pixel coverage along adjacent trapezoid edges before compositing the group onto the background.
    CGContextSaveGState(context);
    CGContextBeginTransparencyLayer(context, NULL);
    CGContextSetBlendMode(context, kCGBlendModePlusLighter);
    for (NSUInteger i = 0; i < count; i++) {
        double value = values[i];
        if (!(value > 0)) continue;
        CGFloat top = plot.origin.y + i * stageHeight;
        CGFloat bottom = plot.origin.y + (i + 1) * stageHeight;
        double next = i + 1 < count ? values[i + 1] : value;
        CGFloat topWidth = value / _maximum * funnelWidth;
        CGFloat bottomWidth = fmax(0, next) / _maximum * funnelWidth;
        UIColor *color = i < _stageColors.count ? _stageColors[i] : palette[i % palette.count];
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextMoveToPoint(context, center - topWidth / 2, top);
        CGContextAddLineToPoint(context, center + topWidth / 2, top);
        CGContextAddLineToPoint(context, center + bottomWidth / 2, bottom);
        CGContextAddLineToPoint(context, center - bottomWidth / 2, bottom);
        CGContextClosePath(context);
        CGContextFillPath(context);
    }
    CGContextEndTransparencyLayer(context);
    CGContextRestoreGState(context);
    if (drawLabels) {
        for (NSUInteger i = 0; i < count; i++) {
            CGFloat top = plot.origin.y + i * stageHeight;
            CGRect label = CGRectMake(plot.origin.x + funnelWidth + 7, top, labelWidth, stageHeight);
            [self drawStage:i value:values[i] firstValue:values[0] inRect:label font:font context:context];
        }
    }
    _renderedAppearance = [self currentFunnelAppearance];
}

/// Show original values by stage and omit percentages when the first stage is not a valid denominator.
- (void)drawStage:(NSUInteger)index value:(double)value firstValue:(double)first inRect:(CGRect)rect
             font:(UIFont *)font context:(CGContextRef)context {
    NSString *label = index < _renderedLabels.count ? _renderedLabels[index] : [@(index + 1) stringValue];
    NSString *number = isfinite(value) ? [NSString stringWithFormat:@"%.5g", value] : @"—";
    double percent = first > 0 ? value / first * 100 : NAN;
    if (_showsConversion && isfinite(percent)) number = [number stringByAppendingFormat:@" · %.3g%%", percent];
    CGFloat height = ceil(font.lineHeight);
    if (rect.size.height >= 2 * height) {
        CGFloat y = CGRectGetMidY(rect) - height;
        [self drawText:label context:context atPoint:CGRectMake(rect.origin.x, y, rect.size.width, height)
             WithColor:self.xAndYLineColor font:font];
        [self drawText:number context:context atPoint:CGRectMake(rect.origin.x, y + height, rect.size.width, height)
             WithColor:self.xAndYLineColor font:font];
    } else {
        NSString *text = [NSString stringWithFormat:@"%@ %@", label, number];
        [self drawText:text context:context atPoint:CGRectMake(rect.origin.x, CGRectGetMidY(rect) - height / 2, rect.size.width, height)
             WithColor:self.xAndYLineColor font:font];
    }
}

/// Use the same row boundaries for drawing and hit testing, and report submitted values and names.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    NSUInteger index = JHChartSlotAtPoint(point, JHChartInsetPlot(self.bounds, self.contentInsets),
                                          _renderedValues.length / sizeof(double), YES);
    const double *values = _renderedValues.bytes;
    if (index == NSNotFound || !isfinite(values[index])) return nil;
    NSMutableDictionary *readings = [@{@"Value":@(values[index])} mutableCopy];
    double conversion = values[0] > 0 ? (values[index] / values[0]) * 100 : NAN;
    if (isfinite(conversion)) readings[@"Conversion %"] = @(conversion);
    NSString *title = index < _renderedLabels.count ? _renderedLabels[index] : [@(index + 1) stringValue];
    return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound title:title readings:readings];
}

/// Anchor to the center of each stage, outside its optional label column.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = JHChartInsetPlot(self.bounds,self.contentInsets);
    NSUInteger count = _renderedValues.length/sizeof(double);
    if (!count || CGRectIsEmpty(plot)) return;
    const double *values = _renderedValues.bytes;
    CGFloat x = plot.origin.x + plot.size.width*(_showsLabels ? 0.315 : 0.5);
    [layout enumerateRange:NSMakeRange(0,count) usingBlock:^(NSUInteger i) {
        if (!isfinite(values[i])) return;
        [layout addIndex:i point:CGPointMake(x,plot.origin.y+(i+0.5)*plot.size.height/count) value:values[i]];
    }];
}
@end
