//
//  JHPieChart.m
//  JHCALayer
//
//  Created by Jian Hao on 16/5/3.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHPieChart.h"
#import "JHChartRenderingInternal.h"
#import "JHChartAccessibilityInternal.h"
#import "JHPieForeBGView.h"
#import "JHShowInfoView.h"

/// Cache the fixed palette to avoid recreating colors for each slice.
static NSArray<UIColor *> *JHPiePalette(void) {
    static NSArray<UIColor *> *colors;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        colors = @[
            [UIColor colorWithRed:244/255.0 green:161/255.0 blue:100/255.0 alpha:1],
            [UIColor colorWithRed:87/255.0 green:255/255.0 blue:191/255.0 alpha:1],
            [UIColor colorWithRed:254/255.0 green:224/255.0 blue:90/255.0 alpha:1],
            [UIColor colorWithRed:240/255.0 green:58/255.0 blue:63/255.0 alpha:1],
            [UIColor colorWithRed:147/255.0 green:111/255.0 blue:255/255.0 alpha:1],
            [UIColor colorWithRed:255/255.0 green:255/255.0 blue:199/255.0 alpha:1],
            [UIColor colorWithRed:90/255.0 green:159/255.0 blue:229/255.0 alpha:1],
            [UIColor colorWithRed:100/255.0 green:230/255.0 blue:95/255.0 alpha:1],
            [UIColor colorWithRed:33/255.0 green:255/255.0 blue:255/255.0 alpha:1],
            [UIColor colorWithRed:249/255.0 green:110/255.0 blue:176/255.0 alpha:1],
            [UIColor colorWithRed:192/255.0 green:168/255.0 blue:250/255.0 alpha:1],
            [UIColor colorWithRed:166/255.0 green:134/255.0 blue:54/255.0 alpha:1],
            [UIColor colorWithRed:217/255.0 green:221/255.0 blue:228/255.0 alpha:1],
            [UIColor colorWithRed:99/255.0 green:106/255.0 blue:192/255.0 alpha:1]
        ];
    });
    return colors;
}

/// Combine radial edge coverage on a shared transparent canvas before compositing the slices with the background.
@interface JHPieSectorsLayer : CALayer
@property (nonatomic, weak) JHPieChart *chart;
@property (nonatomic, copy) NSArray<NSNumber *> *ends;
@property (nonatomic, copy) NSArray *colors;
@property (nonatomic) CGPoint origin;
@property (nonatomic) CGFloat radius;
@property (nonatomic) NSUInteger selectedIndex;
@property (nonatomic) CGPoint selectedOffset;
@property (nonatomic) CGFloat selectedExpansion;
@property (nonatomic) BOOL selectionOverlaps;
@property (nonatomic) BOOL ordered;
@property (nonatomic) CGFloat rotationAngle;
@property (nonatomic) CGFloat spacing;
@property (nonatomic, copy) NSArray<NSAttributedString *> *labels;
- (void)animateRevealWithDuration:(CFTimeInterval)duration;
- (void)layoutRevealMask;
- (BOOL)canSelectSector:(NSUInteger)index;
@end

@implementation JHPieSectorsLayer
/// Use the same center and radius for artwork and the animation mask.
- (void)getCenter:(CGPoint *)center radius:(CGFloat *)radius forSector:(NSUInteger)index {
    *center = _origin;
    *radius = _radius;
    if (index == _selectedIndex && index != NSNotFound) {
        center->x += _selectedOffset.x;
        center->y += _selectedOffset.y;
        *radius = MAX(0, _radius + _selectedExpansion);
    }
}

/// Cap the gap at half of a narrow slice. A single full circle has no shared boundary.
- (CGFloat)insetForSweep:(CGFloat)sweep {
    return sweep >= 2 * M_PI ? 0 : MIN(_spacing / 2, sweep / 4);
}

/// A one-pass overlap is safe only for opaque, contiguous slices with enough room at the perimeter.
- (BOOL)canOverlapEdges {
    if (_spacing || _selectedIndex != NSNotFound || _ends.count < 2) return NO;
    if (_radius * self.contentsScale < 4) return NO;
    CGFloat start = 0;
    for (NSUInteger i = 0; i < _ends.count; i++) {
        CGFloat end = _ends[i].doubleValue;
        if ((end - start) * _radius * self.contentsScale < 4 ||
            CGColorGetAlpha((__bridge CGColorRef)_colors[i]) < 1) return NO;
        start = end;
    }
    return YES;
}

/// Extend the lower slice just past the next antialiased edge. The last slice closes against the first.
/// Keep the extension parallel to each radius so the overlap is also present near the center.
- (UIBezierPath *)opaqueSectorFrom:(CGFloat)start to:(CGFloat)end {
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat width = 1.5 / self.contentsScale;
    CGFloat turn = asin(width / _radius);
    CGFloat a = start + _rotationAngle, b = end + _rotationAngle;
    [path moveToPoint:_origin];
    if (start == 0) {
        [path addLineToPoint:CGPointMake(_origin.x + width * sin(a), _origin.y - width * cos(a))];
        a -= turn;
    }
    BOOL last = end >= 2 * M_PI;
    [path addArcWithCenter:_origin radius:_radius startAngle:a endAngle:last ? b : b + turn clockwise:YES];
    if (!last) [path addLineToPoint:CGPointMake(_origin.x - width * sin(b), _origin.y + width * cos(b))];
    [path closePath];
    return path;
}

/// Keep a small, unselected pie in the compositor. Use the original canvas for labels, custom alpha and selection.
- (void)display {
    self.sublayers = nil;
    if (_ends.count > JHChartVectorSectorLimit || _labels.count || _chart.observesChartEvents || ![self canOverlapEdges]) {
        [super display];
        return;
    }
    self.contents = nil;
    CGFloat start = 0;
    for (NSUInteger i = 0; i < _ends.count; i++) {
        CGFloat end = _ends[i].doubleValue;
        JHChartAddSector(self, [self opaqueSectorFrom:start to:end], (__bridge CGColorRef)_colors[i]);
        start = end;
    }
}

/// Add the coverage of nonoverlapping slices to preserve translucency and antialiasing around the circle.
- (void)drawSectorsFrom:(NSUInteger)first to:(NSUInteger)limit inContext:(CGContextRef)context {
    if (first == limit) return;
    CGContextSaveGState(context);
    // The backing store is already transparent. Only overlapping sectors need isolated groups.
    if (_selectionOverlaps) CGContextBeginTransparencyLayer(context, NULL);
    BOOL overlap = [self canOverlapEdges];
    if (!overlap) CGContextSetBlendMode(context, kCGBlendModePlusLighter);
    CGFloat start = first ? _ends[first - 1].doubleValue : 0;
    BOOL changedGeometry = _selectedExpansion != 0 || !CGPointEqualToPoint(_selectedOffset, CGPointZero);
    NSUInteger separate = changedGeometry ? _selectedIndex : NSNotFound;
    for (NSUInteger i = first; i < limit; i++) {
        CGFloat end = _ends[i].doubleValue;
        if (end <= start) continue;
        CGPoint center;
        CGFloat radius;
        [self getCenter:&center radius:&radius forSector:i];
        CGColorRef color = (__bridge CGColorRef)_colors[i];
        // Merge adjacent concentric slices of the same color to reduce coverage rounding at the center of very narrow slices.
        while (!_spacing && i != separate && i + 1 < limit && i + 1 != separate &&
               CGColorEqualToColor(color, (__bridge CGColorRef)_colors[i + 1])) {
            end = _ends[++i].doubleValue;
        }
        if (radius > 0) {
            CGContextSetFillColorWithColor(context, color);
            if (start == 0 && end >= 2 * M_PI) {
                CGContextFillEllipseInRect(context, CGRectMake(center.x - radius, center.y - radius, 2 * radius, 2 * radius));
            } else {
                if (overlap) {
                    CGContextAddPath(context, [self opaqueSectorFrom:start to:end].CGPath);
                } else {
                    CGContextMoveToPoint(context, center.x, center.y);
                    CGFloat inset = [self insetForSweep:end - start];
                    CGContextAddArc(context, center.x, center.y, radius, _rotationAngle + start + inset,
                                    _rotationAngle + end - inset, 0);
                }
                CGContextClosePath(context);
                CGContextFillPath(context);
            }
        }
        start = end;
    }
    if (_selectionOverlaps) CGContextEndTransparencyLayer(context);
    CGContextRestoreGState(context);
}

/// Keep the label's bounding circle inside its wedge, leaving the center and the perimeter free.
- (void)drawSliceLabelsInContext:(CGContextRef)context {
    UIGraphicsPushContext(context);
    CGFloat start = 0;
    for (NSUInteger i = 0; i < _labels.count; i++) {
        CGFloat end = _ends[i].doubleValue, sweep = end - start;
        CGFloat angle = _rotationAngle + (start + end) / 2;
        start = end;
        if (!_labels[i].length || sweep <= 0) continue;
        CGPoint center;
        CGFloat radius;
        [self getCenter:&center radius:&radius forSector:i];
        CGFloat offset = radius * 0.64;
        CGFloat halfAngle = sweep / 2 - [self insetForSweep:sweep];
        CGFloat room = MIN(radius - offset, offset * sin(MIN(M_PI_2, halfAngle)));
        CGSize size = _labels[i].size;
        if (hypot(size.width, size.height) / 2 + 1 > room) continue;
        CGPoint point = CGPointMake(center.x + offset * cos(angle) - size.width / 2,
                                    center.y + offset * sin(angle) - size.height / 2);
        [_labels[i] drawAtPoint:point];
    }
    UIGraphicsPopContext();
}

/// An inward offset can overlap other slices, so composite the selected slice and the groups on either side in data order.
- (void)paintSectorsInContext:(CGContextRef)context {
    if (_selectionOverlaps) {
        [self drawSectorsFrom:0 to:_selectedIndex inContext:context];
        [self drawSectorsFrom:_selectedIndex to:_selectedIndex + 1 inContext:context];
        [self drawSectorsFrom:_selectedIndex + 1 to:_ends.count inContext:context];
    } else {
        [self drawSectorsFrom:0 to:_ends.count inContext:context];
    }
    if (_labels.count) [self drawSliceLabelsInContext:context];
}

/// Sector selection repaints this layer without invalidating the chart's legend.
- (void)drawInContext:(CGContextRef)context {
    JHPieChart *chart = _chart;
    if (chart.observesChartEvents && NSThread.isMainThread) {
        [chart performChartRender:@"sectors" drawing:^{ [self paintSectorsInContext:context]; }];
    } else [self paintSectorsInContext:context];
}

/// Reveal only the current angles with a mask slightly beyond the disk so its outer edge is antialiased once.
- (void)layoutRevealMask {
    CALayer *mask = self.mask;
    if (!mask) return;
    mask.bounds = self.bounds;
    mask.position = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    CGFloat start = 0;
    NSUInteger index = 0;
    for (CAShapeLayer *arc in mask.sublayers) {
        CGPoint center;
        CGFloat radius;
        [self getCenter:&center radius:&radius forSector:_ordered ? NSNotFound : index];
        if (_ordered) radius += MAX(0, _selectedExpansion) + hypot(_selectedOffset.x, _selectedOffset.y);
        radius += 1 / self.contentsScale;
        CGFloat end = _ordered ? 2 * M_PI : _ends[index].doubleValue;
        arc.path = end > start ? [UIBezierPath bezierPathWithArcCenter:center radius:radius / 2
                                                            startAngle:_rotationAngle + start
                                                              endAngle:_rotationAngle + end clockwise:YES].CGPath : nil;
        arc.lineWidth = radius;
        start = end;
        index++;
    }
}

/// Let Core Animation sweep one mask for sequential reveal or each slice's angle for simultaneous reveal.
- (void)animateRevealWithDuration:(CFTimeInterval)duration {
    CALayer *mask = [CALayer layer];
    self.mask = mask;
    NSUInteger count = _ordered ? 1 : _ends.count;
    CABasicAnimation *reveal = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    reveal.duration = duration;
    reveal.fromValue = @0;
    reveal.toValue = @1;
    reveal.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    __weak JHPieSectorsLayer *weakSelf = self;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [CATransaction setCompletionBlock:^{
        if (weakSelf.mask == mask) weakSelf.mask = nil;
    }];
    for (NSUInteger i = 0; i < count; i++) {
        CAShapeLayer *arc = [CAShapeLayer layer];
        arc.strokeColor = UIColor.blackColor.CGColor;
        arc.fillColor = nil;
        [mask addSublayer:arc];
        [arc addAnimation:reveal forKey:@"strokeEnd"];
    }
    [self layoutRevealMask];
    [CATransaction commit];
}

/// Allow selection only for fully revealed slices during sequential animation.
- (BOOL)canSelectSector:(NSUInteger)index {
    if (!_ordered || !self.mask) return YES;
    CAShapeLayer *arc = (CAShapeLayer *)self.mask.sublayers.firstObject;
    CAShapeLayer *presentation = arc.presentationLayer;
    CGFloat progress = presentation ? presentation.strokeEnd : ([arc animationForKey:@"strokeEnd"] ? 0 : 1);
    return _ends[index].doubleValue <= progress * (2 * M_PI);
}

@end

@interface JHPieChart ()
@property (nonatomic, strong) JHPieForeBGView *pieForeView;
@property (nonatomic, strong) JHShowInfoView *showInfoView;
@property (nonatomic, strong) JHPieSectorsLayer *sectorsLayer;
@property (nonatomic, strong) NSArray<NSNumber *> *endAngles;
@property (nonatomic, copy) NSArray *displayValues;
@property (nonatomic, copy) NSArray *displayTitles;
@property (nonatomic, copy) NSArray *displayColors;
@property (nonatomic) BOOL displaysLegend;
@property (nonatomic) double allValueCount;
@property (nonatomic) double valueUnit;
@property (nonatomic) NSInteger saveIndex;
@property (nonatomic) NSInteger spokenIndex;
@property (nonatomic) CGFloat chartArcLength;
@property (nonatomic) NSUInteger legendRowCount;
@property (nonatomic) CGRect renderedBounds;
@property (nonatomic, copy) NSArray *staticRenderingInputs;
@property (nonatomic) CGFloat displayedRotation;
@property (nonatomic) CGFloat displayedSpacing;
@property (nonatomic, copy) NSArray<NSAttributedString *> *displayedLabels;
@end

@implementation JHPieChart

/// Keep decorated charts on UIKit's normal drawing path.
+ (Class)layerClass {
    return JHCanvasLayerClass(self, JHPieChart.class);
}

/// Do not allocate an empty bitmap behind the layer-rendered marks.
- (BOOL)needsChartCanvas { return _legendRowCount > 0; }

/// Share initial state between programmatic and decoded pie charts.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configurePieDefaults];
    return self;
}

/// Restore the default legend and slice cache.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configurePieDefaults];
    return self;
}

/// Initialize legend and tap state.
- (void)configurePieDefaults {
    _showDescripotion = YES;
    _spokenIndex = -1;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = NSLocalizedString(@"Pie chart", nil);
    self.accessibilityTraits |= UIAccessibilityTraitAdjustable;
    _saveIndex = NSNotFound;
}

/// Return the shared color for a slice and its legend entry.
- (UIColor *)colorAtIndex:(NSUInteger)index {
    NSArray *colors = _displayColors.count == _displayValues.count ? _displayColors : JHPiePalette();
    return colors[index % colors.count];
}

/// Preserve source precision and use the rendered total to build the readout.
- (NSString *)descriptionAtIndex:(NSUInteger)index {
    id value = _displayValues[index];
    NSString *name = index < _displayTitles.count ? _displayTitles[index] : @"";
    if (!name.length) name = [NSString localizedStringWithFormat:NSLocalizedString(@"Category %lu", nil), (unsigned long)index + 1];
    return [NSString localizedStringWithFormat:NSLocalizedString(@"%@, value %@, share %.1f%%", nil), name, value,
            _allValueCount ? ([value doubleValue] / _valueUnit) / _allValueCount * 100 : 0];
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw the legend for the current slices.
- (void)drawChartContentInRect:(CGRect)rect {
    if (!_legendRowCount) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIFont *font = [UIFont fontWithName:@"CourierNewPSMT" size:8] ?: [UIFont systemFontOfSize:8];
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary *attributes = @{NSFontAttributeName:font, NSForegroundColorAttributeName:UIColor.blackColor,
                                 NSParagraphStyleAttributeName:paragraph};
    NSUInteger slots = _legendRowCount * 2;
    NSUInteger count = _displayValues.count > slots ? slots - 1 : _displayValues.count;
    CGFloat columnWidth = CGRectGetWidth(self.bounds) / 2;
    for (NSUInteger i = 0; i <= count && i < _displayValues.count; i++) {
        CGFloat x = CGRectGetMinX(self.bounds) + 10 + columnWidth * (i % 2);
        CGFloat y = CGRectGetMinY(self.bounds) + 16 + _chartArcLength * 2 + 20 * (i / 2);
        CGRect textRect = CGRectMake(x, y, MAX(0, columnWidth - 14), ceil(font.lineHeight));
        NSString *text;
        if (i == count) {
            text = [NSString localizedStringWithFormat:NSLocalizedString(@"+%lu more", nil), (unsigned long)(_displayValues.count - count)];
        } else {
            [self drawQuartWithColor:[self colorAtIndex:i] andBeginPoint:CGPointMake(x, y) andContext:context];
            textRect.origin.x += 14;
            textRect.size.width = MAX(0, textRect.size.width - 14);
            text = [self descriptionAtIndex:i];
        }
        [text drawInRect:textRect withAttributes:attributes];
    }
}

/// Clear the previous selection and animation while retaining submitted data for layout changes.
- (void)removePieViews {
    _staticRenderingInputs = nil;
    [_sectorsLayer removeAllAnimations];
    [_sectorsLayer removeFromSuperlayer];
    _sectorsLayer = nil;
    [_pieForeView removeFromSuperview];
    _pieForeView = nil;
    _showInfoView = nil;
    _saveIndex = NSNotFound;
    _legendRowCount = 0;
    _endAngles = nil;
    [self setNeedsDisplay];
}

/// Clear the displayed snapshot so later layout cannot restore old slices.
- (void)clearChartContent {
    [super clearChartContent];
    [self removePieViews];
    _displayValues = nil;
    _displayTitles = nil;
    _displayedLabels = nil;
    _displayColors = nil;
    _allValueCount = 0;
    _spokenIndex = -1;
    [self invalidateChartAccessibility];
}

/// Build slices from cumulative proportions and limit the diameter by both available dimensions.
- (void)submitChartContent {
    NSTimeInterval duration = [self effectiveAnimationDuration];
    NSArray *values = _valueArr ? [[NSArray alloc] initWithArray:_valueArr copyItems:YES] : @[];
    NSArray *titles = _descArr ? [[NSArray alloc] initWithArray:_descArr copyItems:YES] : @[];
    NSArray *colors = [_colorArr copy] ?: @[];
    CGFloat rotation = isfinite(_startAngleDegrees) ? fmod(_startAngleDegrees, 360) * M_PI / 180 : 0;
    CGFloat spacing = isfinite(_sliceSpacingDegrees) ? MIN(360, MAX(0, _sliceSpacingDegrees)) * M_PI / 180 : 0;
    NSArray *inputs = duration <= 0 && !_showsSliceValues ?
        @[[NSValue valueWithCGRect:self.bounds], @(_showDescripotion), @(rotation), @(spacing),
                                        self.traitCollection, values, titles, colors] : nil;
    if (inputs && _saveIndex == NSNotFound && [_staticRenderingInputs isEqualToArray:inputs] &&
        CGPointEqualToPoint(self.chartOrigin, _pieForeView.center)) return;

    _displayValues = values;
    _displayTitles = titles;
    _displayColors = colors;
    _displaysLegend = _showDescripotion;
    _allValueCount = 0;
    _valueUnit = 1;
    double maximum = 0;
    for (id value in values) {
        double amount = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : NAN;
        if (!isfinite(amount) || amount < 0) {
            NSLog(@"JHPieChart: invalid slice value %@", value);
            [self clearChartContent];
            return;
        }
        maximum = MAX(maximum, amount);
        _allValueCount += amount;
    }
    if (!isfinite(_allValueCount)) {
        _valueUnit = maximum;
        _allValueCount = 0;
        for (id value in values) _allValueCount += [value doubleValue] / _valueUnit;
    }
    _displayedRotation = rotation;
    _displayedSpacing = spacing;
    _displayedLabels = _showsSliceValues && _allValueCount > 0 ? [self makeSliceLabels] : nil;
    _spokenIndex = -1;
    [self invalidateChartAccessibility];
    [self renderPieWithDuration:duration];
    if (_pieForeView) _staticRenderingInputs = inputs;
}

/// Format once on submission so a layout change or a selection never calls user code during painting.
- (NSArray<NSAttributedString *> *)makeSliceLabels {
    NSDictionary *attributes = @{NSFontAttributeName:_sliceValueFont ?: [UIFont boldSystemFontOfSize:11],
                                 NSForegroundColorAttributeName:_sliceValueColor ?: UIColor.whiteColor};
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:_displayValues.count];
    for (NSUInteger i = 0; i < _displayValues.count; i++) {
        double value = [_displayValues[i] doubleValue];
        double share = (value / _valueUnit) / _allValueCount;
        NSString *text = _sliceValueFormatter ? _sliceValueFormatter(i, value, share) :
            [NSString localizedStringWithFormat:@"%.0f%%", 100 * share];
        [labels addObject:[[NSAttributedString alloc] initWithString:text ?: @"" attributes:attributes]];
    }
    return labels;
}

/// Rebuild slices and hit regions on resize using the submitted snapshot.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_allValueCount > 0 && !CGRectEqualToRect(_renderedBounds, self.bounds)) [self renderPieWithDuration:0];
    if (_sectorsLayer && _sectorsLayer.contentsScale != self.contentScaleFactor) {
        _sectorsLayer.contentsScale = self.contentScaleFactor;
        [_sectorsLayer layoutRevealMask];
        [_sectorsLayer setNeedsDisplay];
    }
}

/// Draw slices and legends from the same submitted values, names, and colors.
- (void)renderPieWithDuration:(NSTimeInterval)duration {
    [self removePieViews];
    _renderedBounds = self.bounds;
    if (_allValueCount <= 0 || !isfinite(_allValueCount)) return;

    NSUInteger rows = _displaysLegend && _displayTitles.count == _displayValues.count ? (_displayTitles.count + 1) / 2 : 0;
    CGFloat maxDiameter = MIN(CGRectGetWidth(self.bounds) - 20, CGRectGetHeight(self.bounds) - 20);
    if (maxDiameter <= 0) return;
    CGFloat minimumDiameter = MIN(maxDiameter, 64);
    CGFloat legendRoom = CGRectGetHeight(self.bounds) - 20 - minimumDiameter;
    _legendRowCount = MIN(rows, (NSUInteger)floor(MAX(0, legendRoom) / 20));
    CGFloat diameter = MIN(maxDiameter, CGRectGetHeight(self.bounds) - 20 - _legendRowCount * 20);
    _chartArcLength = diameter / 2;
    self.chartOrigin = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMinY(self.bounds) + 10 + _chartArcLength);
    NSMutableArray *angles = [NSMutableArray arrayWithCapacity:_displayValues.count];
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:_displayValues.count];
    double sum = 0;
    for (NSUInteger i = 0; i < _displayValues.count; i++) {
        sum += [_displayValues[i] doubleValue] / _valueUnit;
        [angles addObject:@(sum / _allValueCount * (2 * M_PI))];
        [colors addObject:(__bridge id)[self colorAtIndex:i].CGColor];
    }
    _endAngles = [angles copy];
    _sectorsLayer = [JHPieSectorsLayer layer];
    _sectorsLayer.chart = self;
    _sectorsLayer.contentsScale = self.contentScaleFactor;
    _sectorsLayer.ends = _endAngles;
    _sectorsLayer.rotationAngle = _displayedRotation;
    _sectorsLayer.spacing = _displayedSpacing;
    _sectorsLayer.labels = _displayedLabels;
    _sectorsLayer.colors = colors;
    _sectorsLayer.radius = _chartArcLength;
    _sectorsLayer.origin = self.chartOrigin;
    _sectorsLayer.ordered = _animationType == JHPieChartAnimationByOrder;
    [self updateSectorsForSelection:NSNotFound];
    [self.layer addSublayer:_sectorsLayer];
    if (duration > 0) [_sectorsLayer animateRevealWithDuration:duration];
    _pieForeView = [[JHPieForeBGView alloc] initWithFrame:CGRectMake(0, 0, diameter, diameter)];
    _pieForeView.center = self.chartOrigin;
    _pieForeView.backgroundColor = UIColor.clearColor;
    _showInfoView = [[JHShowInfoView alloc] init];
    _showInfoView.hidden = YES;
    _showInfoView.userInteractionEnabled = NO;
    [_pieForeView addSubview:_showInfoView];
    __weak typeof(self) weakSelf = self;
    _pieForeView.select = ^(CGFloat angle, CGPoint point) {
        [weakSelf judgeWhitchOneIsNowAngle:angle andShowPoint:point];
    };
    [self addSubview:_pieForeView];
}

/// Update the selected slice and allow an outward offset or expansion beyond the original circle.
- (void)updateSectorsForSelection:(NSUInteger)index {
    CGPoint offset = CGPointZero;
    CGFloat expansion = 0;
    CGRect circle = CGRectMake(_sectorsLayer.origin.x - _chartArcLength, _sectorsLayer.origin.y - _chartArcLength,
                               2 * _chartArcLength, 2 * _chartArcLength);
    CGRect area = circle;
    if (index != NSNotFound) {
        CGFloat requested = self.positionChangeLengthWhenClick;
        CGFloat limit = MAX(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
        CGFloat length = isfinite(requested) ? MAX(-limit, MIN(limit, requested)) : 0;
        if (_didClickType == JHPieChartDidClickTranslateToBig) {
            expansion = 2 * length;
            if (expansion > 0) area = CGRectInset(circle, -expansion, -expansion);
        } else {
            CGFloat start = index ? _endAngles[index - 1].doubleValue : 0;
            CGFloat middle = _displayedRotation + (start + _endAngles[index].doubleValue) / 2;
            offset = CGPointMake(cos(middle) * length, sin(middle) * length);
            area = CGRectUnion(area, CGRectOffset(circle, offset.x, offset.y));
        }
    }
    area = CGRectIntersection(CGRectIntegral(area), self.bounds);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _sectorsLayer.bounds = area;
    _sectorsLayer.position = CGPointMake(CGRectGetMidX(area), CGRectGetMidY(area));
    _sectorsLayer.selectedIndex = index;
    _sectorsLayer.selectedExpansion = expansion;
    _sectorsLayer.selectedOffset = offset;
    _sectorsLayer.selectionOverlaps = index != NSNotFound && _didClickType != JHPieChartDidClickTranslateToBig &&
                                     self.positionChangeLengthWhenClick < 0;
    [_sectorsLayer layoutRevealMask];
    [_sectorsLayer setNeedsDisplay];
    [CATransaction commit];
}

/// Binary-search cumulative angles, skipping zero-value slices with duplicate boundaries.
- (NSUInteger)sliceIndexAtAngle:(CGFloat)angle {
    angle = fmod(angle - _displayedRotation, 2 * M_PI);
    if (angle < 0) angle += 2 * M_PI;
    NSUInteger start = 0, end = _endAngles.count;
    while (start < end) {
        NSUInteger middle = start + (end - start) / 2;
        if (angle < _endAngles[middle].doubleValue) end = middle;
        else start = middle + 1;
    }
    if (start >= _endAngles.count) return NSNotFound;
    CGFloat lower = start ? _endAngles[start - 1].doubleValue : 0;
    CGFloat upper = _endAngles[start].doubleValue;
    CGFloat inset = [_sectorsLayer insetForSweep:upper - lower];
    return angle < lower + inset || angle >= upper - inset ? NSNotFound : start;
}

/// Toggle the tooltip by angle. Tapping the same slice again dismisses it.
- (void)judgeWhitchOneIsNowAngle:(CGFloat)angle andShowPoint:(CGPoint)point {
    NSUInteger i = [self sliceIndexAtAngle:angle];
    if (i == NSNotFound) return;
    if (![_sectorsLayer canSelectSector:i]) return;
    BOOL deselect = _saveIndex == i;
    [self updateSectorsForSelection:deselect ? NSNotFound : i];
    _saveIndex = deselect ? NSNotFound : (NSInteger)i;
    _spokenIndex = deselect ? -1 : (NSInteger)i;
    self.accessibilityValue = deselect ? self.chartAccessibilitySummary : [self descriptionAtIndex:i];
    [self invalidateOverlayPositions];
    _showInfoView.hidden = deselect || self.tooltipViewProvider != nil;
    if (!_showInfoView.hidden) [self showTooltipForSector:i atPoint:point];
    if (self.observesChartEvents) [self emitChartEvent:deselect ? JHChartEventDeselection : JHChartEventSelection
        details:@{@"source":@"slice", @"index":@(i), @"value":_displayValues[i]}];
}

/// Center the tooltip on the touch and move it inside the chart near the perimeter so all text fits.
- (void)showTooltipForSector:(NSUInteger)index atPoint:(CGPoint)point {
    _showInfoView.showContentString = [self descriptionAtIndex:index];
    CGRect bounds = [_pieForeView convertRect:self.bounds fromView:self];
    if (_showInfoView.bounds.size.width > bounds.size.width || _showInfoView.bounds.size.height > bounds.size.height) {
        _showInfoView.hidden = YES;
        return;
    }
    CGRect desired = CGRectMake(point.x - _showInfoView.bounds.size.width / 2,
                                point.y - _showInfoView.bounds.size.height / 2,
                                _showInfoView.bounds.size.width, _showInfoView.bounds.size.height);
    CGRect frame = JHChartFrameInsideBounds(desired, bounds);
    _showInfoView.layer.borderColor = [self colorAtIndex:index].CGColor;
    [UIView animateWithDuration:0.5 animations:^{ self.showInfoView.frame = frame; }];
}

/// Read pie categories and their shares one at a time.
- (void)accessibilityIncrement { [self moveSpokenSlice:1]; }

/// Browse the slices in reverse order.
- (void)accessibilityDecrement { [self moveSpokenSlice:-1]; }

/// Read from the current snapshot using the same indexes as the visible legend.
- (void)moveSpokenSlice:(NSInteger)delta {
    if (!_displayValues.count) return;
    _spokenIndex = MAX(0, MIN((NSInteger)_displayValues.count - 1, _spokenIndex + delta));
    self.accessibilityValue = [self descriptionAtIndex:(NSUInteger)_spokenIndex];
}

/// Expose raw values by category and announce their shares during navigation.
- (AXChartDescriptor *)makeChartAccessibilityDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0)) {
    if (_allValueCount <= 0) return nil;
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:_displayValues.count];
    for (NSUInteger i = 0; i < _displayValues.count; i++) {
        NSString *title = i < _displayTitles.count ? [_displayTitles[i] description] : nil;
        [labels addObject:title.length ? title : [NSString localizedStringWithFormat:NSLocalizedString(@"Category %lu", nil), (unsigned long)i + 1]];
    }
    return [self descriptorWithXValues:labels direction:AXChartContentDirectionRadialClockwise
                           seriesCount:1 continuous:NO xLabels:^NSString *(NSUInteger index) {
        return [self descriptionAtIndex:index];
    } values:^double(NSUInteger series, NSUInteger index) {
        return [self.displayValues[index] doubleValue];
    }];
}

/// Follow the slice's submitted input index.
- (JHChartOverlay *)addOverlayView:(UIView *)view slice:(NSUInteger)index {
    return [self addOverlayView:view atIndex:index];
}

/// Follow the selected slice's translation or expansion along its bisector.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    if (!_sectorsLayer) return;
    [layout enumerateRange:NSMakeRange(0,_endAngles.count) usingBlock:^(NSUInteger i) {
        CGFloat start = i ? self->_endAngles[i-1].doubleValue : 0;
        CGFloat end = self->_endAngles[i].doubleValue;
        if (end <= start) return;
        CGFloat angle = self->_displayedRotation + (start + end) / 2;
        BOOL selected = self->_sectorsLayer.selectedIndex == i;
        CGFloat radius = (self->_chartArcLength + (selected ? self->_sectorsLayer.selectedExpansion : 0)) * 0.6;
        CGPoint offset = selected ? self->_sectorsLayer.selectedOffset : CGPointZero;
        CGPoint p = CGPointMake(self.chartOrigin.x + radius*cos(angle) + offset.x,
                                self.chartOrigin.y + radius*sin(angle) + offset.y);
        [layout addIndex:i point:p value:[self->_displayValues[i] doubleValue]];
    }];
}
@end
