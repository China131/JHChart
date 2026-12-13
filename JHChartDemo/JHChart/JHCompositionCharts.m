#import "JHCompositionCharts.h"
#import "JHPlotInternal.h"

/// Normalize before accumulation to keep the proportions finite for large counts.
static double JHPositiveMaximum(JHValuePlot *plot) {
    double maximum = 0;
    for (NSUInteger i = 0; i < plot.valueCount; i++) maximum = fmax(maximum, [plot valueAt:i]);
    return maximum;
}

/// Sum only observations that can contribute area.
static double JHPositiveTotal(JHValuePlot *plot, double maximum) {
    double total = 0;
    for (NSUInteger i = 0; i < plot.valueCount; i++) total += fmax(0, [plot valueAt:i]) / maximum;
    return total;
}

/// Use original indexes as a deterministic tie breaker when placing large marks first.
static NSArray<NSNumber *> *JHWeightOrder(JHValuePlot *plot) {
    NSMutableArray *order = [NSMutableArray array];
    for (NSUInteger i = 0; i < plot.valueCount; i++) if ([plot valueAt:i] > 0) [order addObject:@(i)];
    [order sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        double x = [plot valueAt:a.unsignedIntegerValue], y = [plot valueAt:b.unsignedIntegerValue];
        return x == y ? [a compare:b] : (x > y ? NSOrderedAscending : NSOrderedDescending);
    }];
    return order;
}

/// Trace a sector or an annular arc using a common angular convention.
static UIBezierPath *JHSector(CGPoint center, CGFloat inner, CGFloat outer, CGFloat start, CGFloat end) {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path addArcWithCenter:center radius:outer startAngle:start endAngle:end clockwise:YES];
    if (inner > 0) [path addArcWithCenter:center radius:inner startAngle:end endAngle:start clockwise:NO];
    else [path addLineToPoint:center];
    [path closePath];
    return path;
}

@implementation JHRoseChart

/// A square-root radius makes equal angular widths proportional to area.
- (void)buildPlot:(CGRect)area {
    double maximum = JHPositiveMaximum(self);
    CGFloat radius = MIN(area.size.width - 52, area.size.height - 34) / 2;
    if (maximum <= 0 || radius < 1) return;
    CGPoint center = JHPlotPoint(area, 0.5, 0.5);
    CGFloat step = M_PI * 2 / self.valueCount;
    for (NSUInteger i = 1; i <= 3; i++) {
        [self stroke:JHPlotCircle(center, radius * i / 3) color:[UIColor colorWithWhite:0.88 alpha:1] width:0.8 selection:nil];
    }
    for (NSUInteger i = 0; i < self.valueCount; i++) {
        double value = [self valueAt:i];
        CGFloat mid = step * i - M_PI_2;
        if (value > 0) {
            CGFloat length = radius * sqrt(value / maximum);
            [self fill:JHSector(center, 0, length, mid - step * 0.48, mid + step * 0.48)
                 color:[self colorAt:i] selection:[self selectionAt:i]];
        }
        if (step * radius >= 22) {
            [self caption:[self labelAt:i] center:JHPolarPoint(center, radius + 13, mid) width:46 size:10 color:nil];
        }
    }
}
@end

@interface JHRadialBarChart ()
@property (nonatomic) double displayedTarget;
@property (nonatomic) CGFloat displayedWidth;
@property (nonatomic) CGFloat displayedSpacing;
@property (nonatomic) BOOL displaysFullCircle;
@property (nonatomic) BOOL displaysRoundedEnds;
@property (nonatomic, strong) UIColor *displayedTrackColor;
@property (nonatomic, strong) UIColor *displayedGradientStartColor;
@property (nonatomic, strong) CALayer *progressLayer;
@end

@implementation JHRadialBarChart

/// Allow the backing layer to draw only the submitted plot.
+ (Class)layerClass { return JHCanvasLayerClass(self, JHRadialBarChart.class); }

/// In full circle mode the tracks and progress are retained paths, and all hit targets stay in the plot.
- (BOOL)needsChartCanvas { return !_progressLayer; }

/// Release vector tracks with their associated readouts.
- (void)clearChartContent {
    [self resetProgressLayer];
    _displayedTrackColor = nil;
    _displayedGradientStartColor = nil;
    [super clearChartContent];
}

/// Reuse a filled outline on redraw, including the round caps on partial progress arcs.
static UIBezierPath *JHProgressOutline(CGPoint center, CGFloat radius, CGFloat width, CGFloat fraction, BOOL rounded) {
    CGFloat half = width / 2;
    if (fraction == 1) {
        UIBezierPath *ring = JHPlotCircle(center, radius + half);
        [ring appendPath:JHPlotCircle(center, radius - half)];
        ring.usesEvenOddFillRule = YES;
        return ring;
    }
    CGFloat end = 2 * M_PI * fraction - M_PI_2;
    if (!rounded) return JHSector(center, radius - half, radius + half, -M_PI_2, end);

    UIBezierPath *path = [UIBezierPath bezierPath];
    [path addArcWithCenter:center radius:radius + half startAngle:-M_PI_2 endAngle:end clockwise:YES];
    [path addArcWithCenter:JHPolarPoint(center, radius, end) radius:half
                startAngle:end endAngle:end + M_PI clockwise:YES];
    [path addArcWithCenter:center radius:radius - half startAngle:end endAngle:-M_PI_2 clockwise:NO];
    [path addArcWithCenter:JHPolarPoint(center, radius, -M_PI_2) radius:half
                startAngle:M_PI_2 endAngle:3 * M_PI_2 clockwise:YES];
    [path closePath];
    return path;
}

/// Share the same progress geometry for solid color and gradient tracks.
- (void)addArcAt:(CGPoint)center radius:(CGFloat)radius width:(CGFloat)width
        fraction:(CGFloat)fraction color:(UIColor *)color gradientStart:(UIColor *)start rounded:(BOOL)rounded {
    UIBezierPath *path = JHProgressOutline(center, radius, width, fraction, rounded);
    CAShapeLayer *arc = [CAShapeLayer layer];
    arc.path = path.CGPath;
    if (path.usesEvenOddFillRule) arc.fillRule = kCAFillRuleEvenOdd;
    if (!start) {
        arc.fillColor = color.CGColor;
        [_progressLayer addSublayer:arc];
        return;
    }
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.frame = self.bounds;
    gradient.startPoint = CGPointMake(0,0.5);
    gradient.endPoint = CGPointMake(1,0.5);
    gradient.colors = @[(__bridge id)start.CGColor, (__bridge id)color.CGColor];
    arc.bounds = self.bounds;
    arc.frame = gradient.bounds;
    gradient.mask = arc;
    [_progressLayer addSublayer:gradient];
}

/// Resolve dynamic palette and track colors again for the current appearance.
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (@available(iOS 13.0, *)) {
        if (_progressLayer && [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous])
            [self invalidatePlot];
    }
}

/// Discard obsolete vectors when Auto Layout shrinks the plot to an empty rectangle.
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect area = JHChartInsetPlot(self.bounds, self.contentInsets);
    if (area.size.width < 2 || area.size.height < 2) [self resetProgressLayer];
}

/// Remove geometry even when a new submission is empty, or before projecting a zero-size view.
- (void)resetProgressLayer {
    [_progressLayer removeFromSuperlayer];
    _progressLayer = nil;
}

/// Keep a pending target change from affecting a previously submitted set of rings.
- (NSArray *)snapshotRows {
    [self resetProgressLayer];
    _displayedTarget = isfinite(_target) && _target > 0 ? _target : 100;
    _displayedWidth = isfinite(_ringWidth) ? MAX(0, _ringWidth) : 0;
    _displayedSpacing = isfinite(_ringSpacing) ? MAX(0, _ringSpacing) : 0;
    _displaysFullCircle = _fullCircle;
    _displaysRoundedEnds = _roundedEnds;
    _displayedTrackColor = _trackColor;
    _displayedGradientStartColor = _progressGradientStartColor;
    NSArray *rows = [super snapshotRows];
    if (!_targetValues.count) return rows;

    NSMutableArray *table = [NSMutableArray arrayWithObject:[rows.firstObject arrayByAddingObject:@"Target"]];
    for (NSUInteger i = 0; i + 1 < rows.count; i++) {
        id entry = i < _targetValues.count ? _targetValues[i] : nil;
        double target = [entry isKindOfClass:NSNumber.class] ? [entry doubleValue] : 0;
        if (!(target > 0) || !isfinite(target)) target = _displayedTarget;
        [table addObject:[rows[i + 1] arrayByAddingObject:@(target)]];
    }
    return table;
}

/// Scale all rings uniformly to keep the center hole and preserve original data indexes.
- (void)buildPlot:(CGRect)area {
    CGFloat radius = MIN(area.size.width, area.size.height) * (_displaysFullCircle ? 0.5 : 0.48);
    CGFloat slot = radius * 0.86 / self.valueCount;
    CGFloat width = slot * 0.72;
    if (_displayedWidth > 0) {
        CGFloat requested = _displayedWidth + _displayedSpacing;
        width = _displayedWidth * MIN(1, slot / requested);
        slot = MIN(slot, requested);
    }
    [self resetProgressLayer];
    if (_displaysFullCircle && (self.valueCount <= 32 || _displayedGradientStartColor)) {
        _progressLayer = [CALayer layer];
        [self.layer insertSublayer:_progressLayer atIndex:0];
    }
    CGFloat sweep = _displaysFullCircle ? 2 * M_PI : 1.5 * M_PI;
    CGPoint center = JHPlotPoint(area, 0.5, 0.5);
    for (NSUInteger i = 0; i < self.valueCount; i++) {
        double value = [self valueAt:i];
        if (!(value >= 0)) continue;
        CGFloat outer = radius - i * slot, inner = outer - width;
        CGFloat mid = (outer + inner) / 2;
        NSArray *row = self.submittedRows[i + 1];
        double target = row.count > 2 ? [row[2] doubleValue] : _displayedTarget;
        UIColor *ink = [self colorAt:i];
        JHChartDataSelection *hit = JHPlotSelection(i, NSNotFound, [self labelAt:i],
                                                   @{@"Value":@(value), @"Target":@(target)});
        UIBezierPath *track = JHSector(center, inner, outer, -M_PI_2, sweep - M_PI_2);
        CGFloat fraction = MIN(1, value / target);
        CGFloat end = sweep * fraction - M_PI_2;
        UIColor *background = _displayedTrackColor ?: [ink colorWithAlphaComponent:0.12];
        if (_progressLayer) {
            [self hitPath:track selection:hit];
            [self anchorLastMarkAt:JHPolarPoint(center, mid, (end - M_PI_2) / 2)];
            [self addArcAt:center radius:mid width:width fraction:1 color:background gradientStart:nil rounded:NO];
            if (value > 0) [self addArcAt:center radius:mid width:width fraction:fraction color:ink
                         gradientStart:_displayedGradientStartColor rounded:_displaysRoundedEnds && value < target];
            continue;
        }
        [self fill:track color:background selection:hit];
        [self anchorLastMarkAt:JHPolarPoint(center, mid, (end - M_PI_2) / 2)];
        if (_displaysRoundedEnds && value > 0 && (!_displaysFullCircle || value < target)) {
            UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:center radius:mid
                                                            startAngle:-M_PI_2 endAngle:end clockwise:YES];
            [self stroke:arc color:ink width:width selection:nil];
        } else if (value > 0) {
            [self fill:JHSector(center, inner, outer, -M_PI_2, end) color:ink selection:nil];
        }
        if (!_displaysFullCircle && slot >= 13) {
            NSString *title = [NSString stringWithFormat:@"%@  %.3g", [self labelAt:i], value];
            [self caption:title center:CGPointMake(center.x-radius/2, center.y-(outer+inner)/2)
                    width:radius-6 size:11 color:ink];
        }
    }
}
@end

@implementation JHPyramidChart

/// Invert the triangle's cumulative area to obtain each horizontal cut.
- (void)buildPlot:(CGRect)area {
    double maximum = JHPositiveMaximum(self);
    if (!maximum) return;
    double total = JHPositiveTotal(self, maximum), used = 0;
    CGFloat width = area.size.width * 0.61;
    CGRect triangle = CGRectMake(area.origin.x, area.origin.y, width, area.size.height);
    for (NSUInteger i = 0; i < self.valueCount; i++) {
        double value = [self valueAt:i];
        if (!(value > 0)) continue;
        double top = sqrt(used / total);
        used += value / maximum;
        double bottom = sqrt(used / total);
        UIBezierPath *slice = JHPlotLine(JHPlotPoint(triangle, (1-top)/2, top), JHPlotPoint(triangle, (1+top)/2, top));
        [slice addLineToPoint:JHPlotPoint(triangle, (1+bottom)/2, bottom)];
        [slice addLineToPoint:JHPlotPoint(triangle, (1-bottom)/2, bottom)];
        [slice closePath];
        UIColor *ink = [self colorAt:i];
        [self fill:slice color:ink selection:[self selectionAt:i]];
        [self stroke:slice color:UIColor.whiteColor width:1.5 selection:nil];
        if ((bottom - top) * area.size.height >= 14) {
            CGPoint anchor = JHPlotPoint(triangle, 0.5 + (top + bottom) / 4, (top + bottom) / 2);
            [self stroke:JHPlotLine(anchor, CGPointMake(CGRectGetMaxX(triangle)+4, anchor.y)) color:ink width:1 selection:nil];
            [self caption:[NSString stringWithFormat:@"%@ · %.3g", [self labelAt:i], value]
                   center:JHPlotPoint(area, 0.815, (top+bottom)/2) width:area.size.width*0.35 size:11 color:nil];
        }
    }
}
@end

@implementation JHWaffleChart

/// Apportion a fixed grid and show exact percentages alongside rounded cell counts.
- (void)buildPlot:(CGRect)area {
    double maximum = JHPositiveMaximum(self);
    if (!maximum) return;
    double total = JHPositiveTotal(self, maximum), used = 0;
    CGFloat side = MIN(area.size.width * 0.57, area.size.height), step = side / 10;
    CGFloat dy = MIN(34, area.size.height / self.valueCount);
    NSUInteger first = 0;
    for (NSUInteger i = 0; i < self.valueCount; i++) {
        double value = [self valueAt:i];
        if (!(value >= 0)) continue;
        double share = value / maximum / total;
        used += value / maximum;
        NSUInteger end = lround(100 * used / total);
        UIColor *ink = [self colorAt:i];
        JHChartDataSelection *hit = JHPlotSelection(i, NSNotFound, [self labelAt:i],
            @{@"Value":@(value), @"Percent":@(100 * share), @"Cells":@(end - first)});
        // Each rounded cell has its own path. Gutters must never become selectable.
        for (NSUInteger cell = first; cell < end; cell++) {
            CGRect box = CGRectMake(area.origin.x + step * (cell % 10), CGRectGetMidY(area)-side/2 + step * (cell / 10), step, step);
            UIBezierPath *tile = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(box,step*0.065,step*0.065) cornerRadius:step*0.16];
            [self fill:tile color:ink selection:hit];
        }
        first = end;
        if (dy < 14) continue;
        CGFloat y = CGRectGetMidY(area) + (i + 0.5 - self.valueCount / 2.0) * dy;
        CGFloat left = area.origin.x + side + 16, width = CGRectGetMaxX(area) - left - 9;
        [self fill:JHPlotCircle(CGPointMake(left, y), 4) color:ink selection:hit];
        [self caption:[NSString stringWithFormat:@"%@  %.3g%%", [self labelAt:i], share*100]
               center:CGPointMake(left+9+width/2, y) width:width size:11 color:nil];
    }
}
@end

typedef struct { CGPoint center; CGFloat radius; } JHPackedDisk;

/// Find the first collision-free center along a ray, starting outside the existing disks.
static CGPoint JHPackAlongRay(const JHPackedDisk *disks, NSUInteger count, CGFloat radius, CGFloat angle) {
    CGFloat x = cos(angle), y = sin(angle), distance = 0;
    for (NSUInteger i = 0; i < count; i++) {
        CGPoint p = disks[i].center;
        CGFloat gap = radius + disks[i].radius + 0.025;
        CGFloat perpendicular = p.x * y - p.y * x;
        if (fabs(perpendicular) >= gap) continue;
        CGFloat far = p.x * x + p.y * y + sqrt(gap * gap - perpendicular * perpendicular);
        distance = MAX(distance, far);
    }
    return CGPointMake(distance * x, distance * y);
}

@implementation JHPackedBubbleChart

/// Place large disks first, minimize the enclosing radius, then fit the result with one uniform scale.
- (void)buildPlot:(CGRect)area {
    NSArray<NSNumber *> *order = JHWeightOrder(self);
    if (!order.count) return;
    double maximum = [self valueAt:order.firstObject.unsignedIntegerValue];
    NSMutableData *storage = [NSMutableData dataWithLength:order.count * sizeof(JHPackedDisk)];
    JHPackedDisk *disks = storage.mutableBytes;
    CGRect extent = CGRectNull;
    for (NSUInteger i = 0; i < order.count; i++) {
        CGFloat r = sqrt([self valueAt:order[i].unsignedIntegerValue] / maximum);
        CGPoint best = CGPointZero;
        CGFloat score = INFINITY;
        for (NSUInteger j = 0; j < 48; j++) {
            CGPoint p = JHPackAlongRay(disks, i, r, j * M_PI / 24);
            CGFloat candidate = hypot(p.x, p.y * area.size.width / area.size.height);
            if (candidate < score) { best = p; score = candidate; }
        }
        disks[i] = (JHPackedDisk){best, r};
        extent = CGRectUnion(extent, CGRectMake(best.x-r, best.y-r, 2*r, 2*r));
    }
    CGFloat scale = MIN(area.size.width / extent.size.width, area.size.height / extent.size.height);
    for (NSUInteger i = 0; i < order.count; i++) {
        NSUInteger index = order[i].unsignedIntegerValue;
        CGPoint p = CGPointMake(CGRectGetMidX(area) + (disks[i].center.x-CGRectGetMidX(extent))*scale,
                                CGRectGetMidY(area) + (disks[i].center.y-CGRectGetMidY(extent))*scale);
        CGFloat r = disks[i].radius * scale;
        [self fill:JHPlotCircle(p, r) color:[self colorAt:index] selection:[self selectionAt:index]];
        if (r < 14) continue;
        [self caption:[self labelAt:index] center:CGPointMake(p.x, p.y - (r >= 23 ? 7 : 0)) width:r*1.8
                 size:MIN(14, r * 0.39) color:UIColor.whiteColor];
        if (r >= 23) [self caption:[NSString stringWithFormat:@"%.4g", [self valueAt:index]]
            center:CGPointMake(p.x, p.y+9) width:r*1.6 size:11 color:UIColor.whiteColor];
    }
}
@end

@implementation JHWordCloudChart

/// Place weighted words on a deterministic elliptic spiral and reserve their measured text rectangles.
- (void)buildPlot:(CGRect)area {
    NSArray<NSNumber *> *order = JHWeightOrder(self);
    if (!order.count) return;
    double maximum = [self valueAt:order.firstObject.unsignedIntegerValue];
    NSMutableArray<NSValue *> *placed = [NSMutableArray array];
    for (NSNumber *entry in order) {
        NSUInteger i = entry.unsignedIntegerValue;
        NSString *text = [self labelAt:i];
        if (!text.length) continue;
        CGFloat size = 9 + MIN(29, area.size.height / 6) * sqrt([self valueAt:i] / maximum);
        UIFont *font = [UIFont systemFontOfSize:size];
        CGFloat width = ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width) + 4;
        if (width > area.size.width || font.lineHeight + 3 > area.size.height) continue;
        for (NSUInteger j = 0; j < 2400; j++) {
            CGFloat angle = sqrt(j) * 1.4;
            CGPoint center = JHPlotPoint(area, 0.5 + angle * cos(angle) / 110, 0.5 + angle * sin(angle) / 110);
            CGRect box = CGRectMake(center.x-width/2, center.y-ceil(font.lineHeight)/2-2, width, ceil(font.lineHeight)+4);
            if (!CGRectContainsRect(area, box)) continue;
            BOOL collision = NO;
            for (NSValue *other in placed) {
                if (CGRectIntersectsRect(other.CGRectValue, box)) { collision = YES; break; }
            }
            if (collision) continue;
            [placed addObject:[NSValue valueWithCGRect:box]];
            [self caption:text center:center width:width size:size color:[self colorAt:i]];
            [self hitPath:[UIBezierPath bezierPathWithRect:box] selection:[self selectionAt:i]];
            break;
        }
    }
}
@end

/// Integrate the two circular segments intersecting along their common chord.
static double JHLensArea(double a, double b, double d) {
    if (d >= a + b) return 0;
    if (d <= fabs(a-b)) return M_PI * MIN(a,b) * MIN(a,b);
    double x = (d*d + a*a - b*b) / (2*d);
    return a*a*acos(MAX(-1, MIN(1, x/a))) + b*b*acos(MAX(-1, MIN(1, (d-x)/b))) - d*sqrt(MAX(0, a*a-x*x));
}

@implementation JHVennChart

/// Solve for the center separation by area, then make the lens a separate selectable region.
- (void)buildPlot:(CGRect)area {
    if (self.valueCount != 3 || area.size.height < 28) return;
    double a = [self valueAt:0], b = [self valueAt:1], shared = [self valueAt:2];
    if (!(a > 0 && b > 0 && shared >= 0 && shared <= MIN(a,b))) return;
    double maximum = MAX(a,b), r = sqrt(a/maximum), s = sqrt(b/maximum);
    if (!(r > 0 && s > 0)) return;
    double low = fabs(r-s), high = r+s, target = M_PI * (shared/maximum);
    for (NSUInteger i = 0; i < 48; i++) {
        double d = (low+high)/2;
        if (JHLensArea(r,s,d) > target) low = d;
        else high = d;
    }
    double d = shared == 0 ? r+s : shared == MIN(a,b) ? fabs(r-s) : (low+high)/2;
    CGFloat scale = MIN(area.size.width/(r+s+d), (area.size.height-24)/2);
    CGPoint p = CGPointMake(CGRectGetMidX(area) + (r-s-d)*scale/2, CGRectGetMidY(area)-12);
    CGPoint q = CGPointMake(p.x+d*scale, p.y);
    for (NSUInteger i = 0; i < 2; i++) {
        CGFloat radius = (i ? s : r) * scale;
        UIBezierPath *circle = JHPlotCircle(i ? q : p, radius);
        UIColor *color = [self colorAt:i];
        [self fill:circle color:[color colorWithAlphaComponent:0.39] selection:[self selectionAt:i]];
        [self stroke:circle color:color width:1.5 selection:nil];
        [self caption:[NSString stringWithFormat:@"%@ · %.4g", [self labelAt:i], i ? b : a]
               center:CGPointMake(area.origin.x + (i+0.5)*area.size.width/2, CGRectGetMaxY(area)-9)
                width:area.size.width*0.49 size:12 color:color];
    }
    if (!shared) return;
    UIBezierPath *lens;
    if (shared == MIN(a,b)) {
        lens = JHPlotCircle(r < s ? p : q, MIN(r,s)*scale);
    } else {
        double x = (d*d+r*r-s*s)/(2*d);
        CGFloat left = acos(MAX(-1, MIN(1, x/r))), right = acos(MAX(-1, MIN(1, (d-x)/s)));
        lens = [UIBezierPath bezierPath];
        [lens addArcWithCenter:p radius:r*scale startAngle:-left endAngle:left clockwise:YES];
        [lens addArcWithCenter:q radius:s*scale startAngle:M_PI-right endAngle:M_PI+right clockwise:YES];
        [lens closePath];
    }
    NSString *title = [NSString stringWithFormat:@"%@ ∩ %@", [self labelAt:0], [self labelAt:1]];
    [self hitPath:lens selection:JHPlotSelection(2, NSNotFound, title, @{@"Intersection":@(shared)})];
    [self caption:[NSString stringWithFormat:@"%.4g", shared] center:JHPlotPoint(lens.bounds, 0.5, 0.5)
            width:lens.bounds.size.width size:13 color:UIColor.blackColor];
}
@end
