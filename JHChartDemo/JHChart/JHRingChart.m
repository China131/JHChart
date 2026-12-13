//
//  JHRingChart.m
//  JHChartDemo
//
//  Created by Jian Hao on 16/7/5.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHRingChart.h"
#import "JHChartRenderingInternal.h"

/// Cache the fixed palette to avoid recreating colors for each slice.
static NSArray<UIColor *> *JHRingPalette(void) {
    static NSArray<UIColor *> *colors;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        colors = @[
            [UIColor colorWithRed:1.000 green:0.783 blue:0.371 alpha:1.000],
            [UIColor colorWithRed:1.000 green:0.562 blue:0.968 alpha:1.000],
            [UIColor colorWithRed:0.313 green:1.000 blue:0.983 alpha:1.000],
            [UIColor colorWithRed:0.560 green:1.000 blue:0.276 alpha:1.000],
            [UIColor colorWithRed:0.239 green:0.651 blue:0.170 alpha:1.000]
        ];
    });
    return colors;
}

typedef struct {
    CGFloat start;
    CGFloat end;
} JHRingArc;

@interface JHRingSegmentLayer : CALayer
@property (nonatomic, copy) NSData *arcs;
@property (nonatomic, copy) NSArray<UIColor *> *colors;
@property (nonatomic) CGPoint center;
@property (nonatomic) CGFloat radius;
@property (nonatomic) CGFloat ringWidth;
@property (nonatomic) BOOL joinsSegments;
@end

@implementation JHRingSegmentLayer

/// For wide opaque arcs, a small overlap hides antialiasing gaps without a second full bitmap.
- (CGFloat)overlapForArcs:(const JHRingArc *)arcs {
    if (!_joinsSegments || _colors.count < 2) return 0;
    CGFloat innerPixels = (_radius - _ringWidth / 2) * self.contentsScale;
    CGFloat bleed = 1.5;
    if (innerPixels < 2 * bleed) return 0;
    for (NSUInteger i = 0; i < _colors.count; i++) {
        if (CGColorGetAlpha(_colors[i].CGColor) < 1 ||
            (arcs[i].end - arcs[i].start) * innerPixels < 2 * bleed) return 0;
    }
    return bleed / innerPixels;
}

/// Return a closed annular sector for either native vector layers or a shared drawing context.
- (UIBezierPath *)sectorFrom:(CGFloat)start to:(CGFloat)end {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path addArcWithCenter:_center radius:_radius + _ringWidth / 2 startAngle:start endAngle:end clockwise:YES];
    [path addArcWithCenter:_center radius:_radius - _ringWidth / 2 startAngle:end endAngle:start clockwise:NO];
    [path closePath];
    return path;
}

/// Submit a bounded number of vector paths for small opaque rings.
- (void)display {
    const JHRingArc *arcs = _arcs.bytes;
    CGFloat overlap = _colors.count <= JHChartVectorSectorLimit ? [self overlapForArcs:arcs] : 0;
    self.sublayers = nil;
    if (!overlap) {
        [super display];
        return;
    }
    self.contents = nil;
    for (NSUInteger i = 0; i < _colors.count; i++) {
        CGFloat start = arcs[i].start - (i == 0 ? overlap : 0);
        CGFloat end = arcs[i].end + (i + 1 < _colors.count ? overlap : 0);
        JHChartAddSector(self, [self sectorFrom:start to:end], _colors[i].CGColor);
    }
}

/// Draw dense static rings on a shared canvas in source order, keeping each segment's color and spacing.
- (void)drawInContext:(CGContextRef)context {
    const JHRingArc *arcs = _arcs.bytes;
    CGFloat overlap = [self overlapForArcs:arcs];
    CGContextSaveGState(context);
    // This layer has its own transparent backing. Add edge coverage only for translucent or narrow slices.
    if (_joinsSegments && !overlap) CGContextSetBlendMode(context, kCGBlendModePlusLighter);
    CGContextSetLineWidth(context, _ringWidth);
    for (NSUInteger i = 0; i < _colors.count; i++) {
        UIColor *color = _colors[i];
        CGFloat start = arcs[i].start, end = arcs[i].end;
        // Stroke adjacent same-color arcs once, preserving their opacity when they form a closed ring.
        while (_joinsSegments && i + 1 < _colors.count && CGColorEqualToColor(color.CGColor, _colors[i + 1].CGColor))
            end = arcs[++i].end;
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        if (end - start >= 2 * M_PI - 1e-12) {
            CGContextStrokeEllipseInRect(context, CGRectMake(_center.x - _radius, _center.y - _radius,
                                                            _radius * 2, _radius * 2));
            continue;
        }
        if (overlap > 0) {
            if (start == arcs[0].start) start -= overlap;
            if (i + 1 < _colors.count) end += overlap;
            CGContextSetFillColorWithColor(context, color.CGColor);
            CGContextAddPath(context, [self sectorFrom:start to:end].CGPath);
            CGContextFillPath(context);
        } else {
            CGContextAddArc(context, _center.x, _center.y, _radius, start, end, NO);
            CGContextStrokePath(context);
        }
    }
    CGContextRestoreGState(context);
}

@end

@interface JHRingChart ()
@property (nonatomic) CGFloat itemsSpace;
@property (nonatomic) double total;
@property (nonatomic) CGFloat radius;
@property (nonatomic) CGRect renderedBounds;
@property (nonatomic) BOOL customOrigin;
@property (nonatomic) CGPoint renderedOrigin;
@property (nonatomic) CGFloat renderedRingWidth;
@property (nonatomic) CGFloat renderedHoleRatio;
@property (nonatomic, copy) NSArray<NSNumber *> *renderedValues;
@property (nonatomic, copy) NSArray<NSNumber *> *rawSegmentValues;
@property (nonatomic, copy) NSArray<UIColor *> *renderedColors;
@property (nonatomic, copy) NSArray<NSString *> *renderedTitles;
@property (nonatomic) JHRingChartLabelPosition renderedLabelPosition;
@property (nonatomic) NSUInteger visibleSegmentCount;
@property (nonatomic, strong) CALayer *segmentsLayer;
@property (nonatomic, copy) NSArray<NSNumber *> *outsideAngles;
@property (nonatomic, copy) NSArray<NSNumber *> *leftLabels;
@property (nonatomic, copy) NSArray<NSNumber *> *rightLabels;
@property (nonatomic, copy) NSArray *staticRenderingInputs;
@end

@implementation JHRingChart

/// Keep decorated charts on UIKit's normal drawing path.
+ (Class)layerClass {
    return JHCanvasLayerClass(self, JHRingChart.class);
}

/// Do not allocate an empty bitmap behind the layer-rendered marks.
- (BOOL)needsChartCanvas { return _renderedLabelPosition != JHRingChartLabelPositionHidden || _centerText.length; }

/// Set ring width and initial center for programmatically created charts.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureRingDefaults];
    return self;
}

/// Restore the same ring width and center when decoding.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureRingDefaults];
    return self;
}

/// Position the ring in bounds coordinates.
- (void)configureRingDefaults {
    _ringWidth = 40;
    _segmentSpacingDegrees = 10;
    [super setChartOrigin:CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds))];
}

/// Keep a caller-specified center. The default center follows the container size.
- (void)setChartOrigin:(CGPoint)chartOrigin {
    [super setChartOrigin:chartOrigin];
    _customOrigin = YES;
}

/// Reuse current arcs and redraw the shared bitmap at the new display scale.
- (void)setContentScaleFactor:(CGFloat)contentScaleFactor {
    [super setContentScaleFactor:contentScaleFactor];
    CALayer *canvas = _segmentsLayer.sublayers.firstObject;
    if ([canvas isKindOfClass:JHRingSegmentLayer.class] && canvas.contentsScale != self.contentScaleFactor) {
        canvas.contentsScale = self.contentScaleFactor;
        [canvas setNeedsDisplay];
    }
}

/// Remove the previous ring and labels.
- (void)clearChartContent {
    [super clearChartContent];
    _staticRenderingInputs = nil;
    [_segmentsLayer removeFromSuperlayer];
    _segmentsLayer = nil;
    _renderedValues = nil;
    _rawSegmentValues = nil;
    _renderedColors = nil;
    _renderedTitles = nil;
    _outsideAngles = nil;
    _leftLabels = nil;
    _rightLabels = nil;
    _total = 0;
    [self setNeedsDisplay];
}

/// Use the same submitted colors for rendering and annotations.
- (UIColor *)colorForSegment:(NSUInteger)index {
    if (index < _renderedColors.count) return _renderedColors[index];
    NSArray<UIColor *> *colors = JHRingPalette();
    return colors[index % colors.count];
}

/// Convert a segment value to an angle using the submitted total.
- (CGFloat)angleForValue:(double)value {
    return value / _total * (2 * M_PI - _itemsSpace * _visibleSegmentCount);
}

/// Update the shared snapshot for segments and labels.
- (void)submitChartContent {
    BOOL animated = [self effectiveAnimationDuration] > 0;
    NSArray *inputs = animated ? nil : [self staticRingInputs];
    if (inputs && [_staticRenderingInputs isEqualToArray:inputs]) return;

    NSMutableArray<NSNumber *> *values = [NSMutableArray array];
    double total = 0, maximum = 0;
    NSUInteger visibleCount = 0;
    for (id value in _valueDataArr) {
        double number = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0;
        number = isfinite(number) ? MAX(number, 0) : 0;
        if (number > 0) visibleCount++;
        maximum = MAX(maximum, number);
        total += number;
        [values addObject:@(number)];
    }
    NSArray<NSNumber *> *raw = [values copy];
    if (!isfinite(total)) {
        total = 0;
        for (NSUInteger i = 0; i < values.count; i++) {
            double weight = values[i].doubleValue / maximum;
            values[i] = @(weight);
            total += weight;
        }
    }
    if (total <= 0) {
        [self clearChartContent];
        return;
    }
    [self clearDataSelection];
    _renderedValues = [values copy];
    _rawSegmentValues = raw;
    _renderedColors = [_fillColorArray copy];
    _total = total;
    _renderedTitles = _segmentTitles ? [[NSArray alloc] initWithArray:_segmentTitles copyItems:YES] : nil;
    _renderedLabelPosition = _labelPosition;
    _renderedHoleRatio = _holeRadiusRatio > 0 && _holeRadiusRatio < 1 ? _holeRadiusRatio : 0;
    _visibleSegmentCount = visibleCount;
    CGFloat degrees = isfinite(_segmentSpacingDegrees) ? MIN(359, MAX(0, _segmentSpacingDegrees)) : 10;
    _itemsSpace = degrees * M_PI / 180 / visibleCount;
    [self rebuildSegmentsWithAnimation:animated];
    _staticRenderingInputs = _segmentsLayer ? inputs : nil;
}

/// Reuse unchanged static rings and make a new snapshot when arcs, titles, or styling change.
- (NSArray *)staticRingInputs {
    return @[[NSValue valueWithCGRect:self.bounds], @(_ringWidth), @(_holeRadiusRatio), @(_segmentSpacingDegrees), @(_labelPosition),
             [NSValue valueWithCGPoint:_customOrigin ? self.chartOrigin : CGPointZero], @(_customOrigin),
             _centerText ?: @"", self.xAndYLineColor ?: NSNull.null, self.traitCollection,
             _valueDataArr ? [[NSArray alloc] initWithArray:_valueDataArr copyItems:YES] : @[],
             _segmentTitles ? [[NSArray alloc] initWithArray:_segmentTitles copyItems:YES] : @[],
             [_fillColorArray copy] ?: @[]];
}

/// Relayout the rendered data when Auto Layout establishes or changes the size.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_renderedValues.count && !CGRectEqualToRect(self.bounds, _renderedBounds)) {
        [self rebuildSegmentsWithAnimation:NO];
    }
}

/// Generate arcs from the displayed data and share the resulting geometry with labels.
- (void)rebuildSegmentsWithAnimation:(BOOL)animated {
    _staticRenderingInputs = nil;
    [_segmentsLayer removeFromSuperlayer];
    _segmentsLayer = nil;
    _renderedBounds = self.bounds;
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    CGFloat plotHeight = height;
    if (_renderedLabelPosition == JHRingChartLabelPositionBelow) {
        CGFloat needed = ceil(_visibleSegmentCount / 2.0) * [self legendRowHeight] + 4;
        plotHeight -= MIN(needed, height * 0.35);
    }
    if (!_customOrigin) {
        [super setChartOrigin:CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMinY(self.bounds) + plotHeight / 2)];
    }
    _renderedOrigin = self.chartOrigin;
    CGRect plot = (CGRect){self.bounds.origin, {width, plotHeight}};
    CGFloat available = MIN(MIN(_renderedOrigin.x - CGRectGetMinX(plot), CGRectGetMaxX(plot) - _renderedOrigin.x),
                            MIN(_renderedOrigin.y - CGRectGetMinY(plot), CGRectGetMaxY(plot) - _renderedOrigin.y));
    _radius = MAX(0, MIN(MIN(width, plotHeight - 60 * k_Width_Scale) / 4, available * 0.75));
    // Account for stroke expansion on both sides of the arc to fit inner and outer edges on a compact canvas.
    CGFloat maximumWidth = 2 * MIN(_radius, available - _radius);
    _renderedRingWidth = isfinite(_ringWidth) ? MAX(0, MIN(_ringWidth, maximumWidth)) : 0;
    if (_renderedHoleRatio > 0) {
        CGFloat outer = MAX(0, available);
        if (_renderedLabelPosition == JHRingChartLabelPositionOutside) outer = MIN(outer, _radius * 1.5);
        _renderedRingWidth = outer * (1 - _renderedHoleRatio);
        _radius = outer - _renderedRingWidth / 2;
    }
    [self setNeedsDisplay];
    if (_radius <= 0 || _renderedRingWidth <= 0) return;

    _segmentsLayer = [CALayer layer];
    [self.layer addSublayer:_segmentsLayer];
    CGFloat outerRadius = _radius + _renderedRingWidth / 2;
    BOOL joinsSegments = _itemsSpace == 0;
    BOOL collectsArcs = joinsSegments || (!animated && _visibleSegmentCount >= 64);
    NSMutableData *arcs = collectsArcs ? [NSMutableData dataWithCapacity:_visibleSegmentCount * sizeof(JHRingArc)] : nil;
    NSMutableArray<UIColor *> *colors = collectsArcs ? [NSMutableArray arrayWithCapacity:_visibleSegmentCount] : nil;
    BOOL replacesAnimation = animated && joinsSegments;
    if (replacesAnimation) {
        [CATransaction begin];
        __weak JHRingChart *weakSelf = self;
        CALayer *currentSegments = _segmentsLayer;
        [CATransaction setCompletionBlock:^{
            JHRingChart *chart = weakSelf;
            if (!chart || chart.segmentsLayer != currentSegments) return;
            currentSegments.sublayers = nil;
            [chart addSegmentCanvas:arcs colors:colors outerRadius:outerRadius joinsSegments:YES];
        }];
    }
    BOOL outside = _renderedLabelPosition == JHRingChartLabelPositionOutside;
    NSMutableArray<NSNumber *> *angles = outside ? [NSMutableArray arrayWithCapacity:_renderedValues.count] : nil;
    NSMutableArray<NSNumber *> *left = outside ? [NSMutableArray array] : nil;
    NSMutableArray<NSNumber *> *right = outside ? [NSMutableArray array] : nil;
    CGFloat start = -M_PI_2;
    for (NSUInteger i = 0; i < _renderedValues.count; i++) {
        CGFloat angle = [self angleForValue:_renderedValues[i].doubleValue];
        if (outside) {
            CGFloat middle = start + M_PI_2 + angle / 2;
            [angles addObject:@(middle)];
            if (angle > 0) [(middle < M_PI ? right : left) addObject:@(i)];
        }
        if (angle > 0) {
            UIColor *color = [self colorForSegment:i];
            if (collectsArcs) {
                JHRingArc arc = {start, start + angle};
                [arcs appendBytes:&arc length:sizeof(arc)];
                [colors addObject:color];
            }
            if (animated || !collectsArcs) [self addSegmentFrom:start to:start + angle color:color animated:animated];
            start += angle + _itemsSpace;
        }
    }
    _outsideAngles = angles;
    _leftLabels = left;
    _rightLabels = right;
    if (replacesAnimation) {
        [CATransaction commit];
    } else if (arcs.length) {
        [self addSegmentCanvas:arcs colors:colors outerRadius:outerRadius joinsSegments:joinsSegments];
    }
}

/// Use individual stroke layers for animation or a small number of separated segments.
- (void)addSegmentFrom:(CGFloat)start to:(CGFloat)end color:(UIColor *)color animated:(BOOL)animated {
    CAShapeLayer *segment = [CAShapeLayer layer];
    segment.path = [UIBezierPath bezierPathWithArcCenter:_renderedOrigin radius:_radius
                            startAngle:start endAngle:end clockwise:YES].CGPath;
    segment.fillColor = UIColor.clearColor.CGColor;
    segment.strokeColor = color.CGColor;
    segment.lineWidth = _renderedRingWidth;
    [_segmentsLayer addSublayer:segment];
    if (animated) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = [self effectiveAnimationDuration];
        [segment addAnimation:animation forKey:@"strokeEnd"];
    }
}

/// Size the bitmap around the ring's outer edge while allowing a caller-specified center.
- (void)addSegmentCanvas:(NSData *)arcs colors:(NSArray<UIColor *> *)colors outerRadius:(CGFloat)outerRadius
            joinsSegments:(BOOL)joinsSegments {
    CGRect frame = CGRectIntegral(CGRectInset((CGRect){_renderedOrigin, CGSizeZero}, -outerRadius - 1, -outerRadius - 1));
    JHRingSegmentLayer *canvas = [JHRingSegmentLayer layer];
    canvas.frame = frame;
    canvas.contentsScale = self.contentScaleFactor;
    canvas.center = CGPointMake(_renderedOrigin.x - CGRectGetMinX(frame), _renderedOrigin.y - CGRectGetMinY(frame));
    canvas.radius = _radius;
    canvas.ringWidth = _renderedRingWidth;
    canvas.arcs = arcs;
    canvas.colors = colors;
    canvas.joinsSegments = joinsSegments;
    [_segmentsLayer addSublayer:canvas];
    [canvas setNeedsDisplay];
}

/// Place labels in two columns. When space is limited, choose evenly spaced labels and keep all segments.
- (void)drawLabelsForIndices:(NSArray<NSNumber *> *)indices angles:(NSArray<NSNumber *> *)angles
                       right:(BOOL)right context:(CGContextRef)context {
    CGFloat fontSize = MAX(1, 10 * k_Width_Scale);
    UIFont *font = [UIFont systemFontOfSize:fontSize];
    NSDictionary *attributes = @{NSFontAttributeName:font};
    CGFloat spacing = ceil(font.lineHeight) + 2;
    CGFloat height = CGRectGetHeight(self.bounds);
    NSUInteger count = MIN(indices.count, (NSUInteger)floor(height / spacing));
    CGFloat lastY = CGRectGetMinY(self.bounds) - spacing / 2;
    CGFloat length = _radius + 30 * k_Width_Scale;
    CGFloat maxWidth = MAX(0, CGRectGetWidth(self.bounds) / 2 - 8);
    for (NSUInteger n = 0; n < count; n++) {
        NSUInteger rank = count > 1 ? n * (indices.count - 1) / (count - 1) : 0;
        NSUInteger i = indices[right ? rank : indices.count - 1 - rank].unsignedIntegerValue;
        CGFloat angle = angles[i].doubleValue;
        CGFloat xFactor = sin(angle), yFactor = -cos(angle);
        CGPoint begin = CGPointMake(_renderedOrigin.x + xFactor * _radius, _renderedOrigin.y + yFactor * _radius);
        CGFloat y = _renderedOrigin.y + yFactor * length;
        y = MAX(lastY + spacing, MIN(y, CGRectGetMaxY(self.bounds) - spacing / 2 - (count - 1 - n) * spacing));
        lastY = y;
        NSString *text = [self textForSegment:i];
        CGSize size = [text sizeWithAttributes:attributes];
        if (size.width > maxWidth) {
            text = [NSString stringWithFormat:@"%.02f%%", _renderedValues[i].doubleValue / _total * 100];
            size = [text sizeWithAttributes:attributes];
        }
        CGFloat x = _renderedOrigin.x + xFactor * length;
        CGFloat tipX = right ? MIN(x + 20 * k_Width_Scale, CGRectGetMaxX(self.bounds) - size.width - 3)
                             : MAX(x - 20 * k_Width_Scale, CGRectGetMinX(self.bounds) + size.width + 3);
        CGPoint bend = CGPointMake(x, y), tip = CGPointMake(tipX, y);
        UIColor *color = [self colorForSegment:i];
        [self drawLineWithContext:context andStarPoint:begin andEndPoint:bend andIsDottedLine:NO andColor:color];
        [self drawLineWithContext:context andStarPoint:bend andEndPoint:tip andIsDottedLine:NO andColor:color];
        [self drawPointWithRedius:3 * k_Width_Scale andColor:color andPoint:tip andContext:context];
        [self drawText:text andContext:context atPoint:CGPointMake(right ? tipX + 3 : tipX - size.width - 3, y - size.height / 2)
             WithColor:color andFontSize:fontSize];
    }
}

/// Generate the same names and shares for the legend and leader labels.
- (NSString *)textForSegment:(NSUInteger)index {
    NSString *percent = [NSString stringWithFormat:@"%.02f%%", _renderedValues[index].doubleValue / _total * 100];
    NSString *title = index < _renderedTitles.count ? _renderedTitles[index] : nil;
    return title.length ? [NSString stringWithFormat:@"%@ %@", title, percent] : percent;
}

/// Use a legible legend font size.
- (UIFont *)legendFont {
    return [UIFont systemFontOfSize:MAX(10, 10 * k_Width_Scale)];
}

/// Space legend rows so labels do not cover each other.
- (CGFloat)legendRowHeight {
    return ceil([self legendFont].lineHeight) + 6;
}

/// Truncate the two-column legend where needed and preserve the full ring.
- (void)drawBottomLegendWithContext:(CGContextRef)context {
    CGFloat rowHeight = [self legendRowHeight];
    CGFloat plotBottom = _renderedOrigin.y + _radius + _renderedRingWidth / 2 + 4;
    CGFloat width = CGRectGetWidth(self.bounds) / 2;
    UIFont *font = [self legendFont];
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
    NSUInteger slot = 0;
    for (NSUInteger i = 0; i < _renderedValues.count; i++) {
        if (_renderedValues[i].doubleValue <= 0) continue;
        CGFloat y = plotBottom + (slot / 2) * rowHeight;
        if (y + rowHeight > CGRectGetMaxY(self.bounds)) break;
        CGFloat x = CGRectGetMinX(self.bounds) + (slot % 2) * width + 4;
        UIColor *color = [self colorForSegment:i];
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextFillRect(context, CGRectMake(x, y + 2, 6, 6));
        [[self textForSegment:i] drawWithRect:CGRectMake(x + 9, y, MAX(0, width - 17), font.lineHeight)
                                    options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine
                                 attributes:@{NSFontAttributeName:font, NSForegroundColorAttributeName:self.xAndYLineColor,
                                              NSParagraphStyleAttributeName:paragraph} context:nil];
        slot++;
    }
}

/// Center optional text within the ring's opening.
- (void)drawCenterTextWithContext:(CGContextRef)context {
    CGFloat width = _radius * 2 - _renderedRingWidth - 4;
    if (!_centerText.length || width <= 0) return;
    CGFloat fontSize = MIN(20, width / 4);
    CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(width, width) textFont:fontSize aimString:_centerText];
    size = CGSizeMake(ceil(size.width), ceil(size.height));
    CGRect frame = CGRectMake(_renderedOrigin.x - size.width / 2, _renderedOrigin.y - size.height / 2,
                              size.width, size.height);
    [self drawText:_centerText context:context atPoint:frame WithColor:self.xAndYLineColor
             font:[UIFont systemFontOfSize:fontSize]];
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Sort each side's leaders by angle before laying out their labels.
- (void)drawChartContentInRect:(CGRect)rect {
    if (!_segmentsLayer) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    [self drawCenterTextWithContext:context];
    if (_renderedLabelPosition == JHRingChartLabelPositionHidden) return;
    if (_renderedLabelPosition == JHRingChartLabelPositionBelow) {
        [self drawBottomLegendWithContext:context];
        return;
    }
    [self drawLabelsForIndices:_leftLabels angles:_outsideAngles right:NO context:context];
    [self drawLabelsForIndices:_rightLabels angles:_outsideAngles right:YES context:context];
}
/// Hit-test by centerline radius and angle, excluding the center and gaps.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    if (_radius <= 0 || !_segmentsLayer || _renderedRingWidth <= 0) return nil;
    double dx = point.x - _renderedOrigin.x, dy = point.y - _renderedOrigin.y;
    double radius = hypot(dx, dy);
    if (radius <= 0 || fabs(radius - _radius) > _renderedRingWidth / 2) return nil;
    double angle = atan2(dy, dx), start = -M_PI_2;
    if (angle < start) angle += 2 * M_PI;
    for (NSUInteger index = 0; index < _renderedValues.count; index++) {
        double value = _renderedValues[index].doubleValue;
        if (value <= 0) continue;
        double span = [self angleForValue:value];
        if (angle >= start && angle < start + span) {
            NSString *title = index < _renderedTitles.count ? _renderedTitles[index] : [@(index + 1) stringValue];
            NSMutableDictionary *readings = [@{@"Share %":@(100 * (value / _total))} mutableCopy];
            if (index < _rawSegmentValues.count) readings[@"Value"] = _rawSegmentValues[index];
            return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound title:title readings:readings];
        }
        start += span + _itemsSpace;
    }
    return nil;
}

/// Follow each arc's centerline, excluding the gap between adjacent segments.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    if (!_segmentsLayer || _radius <= 0 || _renderedRingWidth <= 0) return;
    double start = -M_PI_2;
    for (NSUInteger i = 0; i < _renderedValues.count; i++) {
        double value = _renderedValues[i].doubleValue;
        if (value <= 0) continue;
        double span = [self angleForValue:value];
        CGFloat mid = start + span/2;
        CGPoint p = CGPointMake(_renderedOrigin.x + _radius*cos(mid),_renderedOrigin.y + _radius*sin(mid));
        [layout addIndex:i point:p value:i < _rawSegmentValues.count ? [_rawSegmentValues[i] doubleValue] : value];
        start += span + _itemsSpace;
    }
}
@end
