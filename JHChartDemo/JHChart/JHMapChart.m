#import "JHMapChart.h"
#import "JHChartRenderingInternal.h"

NSString *const JHMapChartErrorDomain = @"JHMapChart";
static const CGFloat JHMapBorderWidth = 0.8;

/// Reject nonfinite values and GeoJSON booleans.
static double JHMapNumber(id number) {
    if (![number isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)number) == CFBooleanGetTypeID()) return NAN;
    double value = [number doubleValue];
    return isfinite(value) ? value : NAN;
}

/// Parse GeoJSON rings into compact longitude and latitude arrays.
static NSData *JHMapReadRing(id ring) {
    if (![ring isKindOfClass:NSArray.class] || [ring count] < 4) return nil;
    NSMutableData *data = [NSMutableData dataWithCapacity:[ring count] * sizeof(CGPoint)];
    CGPoint previous = CGPointZero, first = CGPointZero;
    double area = 0;
    for (id coordinate in ring) {
        if (![coordinate isKindOfClass:NSArray.class] || [coordinate count] < 2) return nil;
        double longitude = JHMapNumber(coordinate[0]), latitude = JHMapNumber(coordinate[1]);
        if (!isfinite(longitude) || !isfinite(latitude) || fabs(longitude) > 180 || fabs(latitude) > 90) return nil;
        CGPoint point = CGPointMake(longitude, latitude);
        if (!data.length) first = point;
        else area += (previous.x - first.x) * (point.y - first.y) - (point.x - first.x) * (previous.y - first.y);
        [data appendBytes:&point length:sizeof(point)];
        previous = point;
    }
    return CGPointEqualToPoint(first, previous) && area != 0 ? data : nil;
}

@interface JHMapRegion ()
@property (nonatomic, copy) NSArray<NSArray<NSData *> *> *polygons;
@end

@implementation JHMapRegion

/// Cache region identifiers and validated coordinates to avoid repeated GeoJSON parsing.
- (instancetype)initWithIdentifier:(NSString *)identifier title:(NSString *)title polygons:(NSArray<NSArray<NSData *> *> *)polygons {
    if ((self = [super init])) {
        _identifier = [identifier copy];
        _title = [title copy];
        _polygons = [polygons copy];
    }
    return self;
}

/// Distinguish format, identifier, and geometry errors at the input boundary.
+ (NSArray<JHMapRegion *> *)invalidWithCode:(JHMapChartError)code message:(NSString *)message error:(NSError **)error {
    if (error) *error = [NSError errorWithDomain:JHMapChartErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey:message}];
    return nil;
}

/// Keep polygons and holes from one feature together as a single queryable region.
+ (NSArray<JHMapRegion *> *)regionsFromGeoJSONData:(NSData *)data identifierProperty:(NSString *)identifierProperty error:(NSError **)error {
    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![root isKindOfClass:NSDictionary.class] || ![root[@"type"] isEqual:@"FeatureCollection"] ||
        ![root[@"features"] isKindOfClass:NSArray.class]) {
        return [self invalidWithCode:JHMapChartErrorInvalidGeoJSON message:@"Expected a GeoJSON FeatureCollection." error:error];
    }
    NSMutableArray<JHMapRegion *> *regions = [NSMutableArray array];
    NSMutableSet<NSString *> *identifiers = [NSMutableSet set];
    for (id feature in root[@"features"]) {
        if (![feature isKindOfClass:NSDictionary.class] || ![feature[@"type"] isEqual:@"Feature"]) {
            return [self invalidWithCode:JHMapChartErrorInvalidGeoJSON message:@"The collection contains an invalid Feature." error:error];
        }
        id properties = [feature[@"properties"] isKindOfClass:NSDictionary.class] ? feature[@"properties"] : @{};
        id key = identifierProperty.length ? properties[identifierProperty] : feature[@"id"];
        NSString *identifier = [key isKindOfClass:NSString.class] ? key : (isfinite(JHMapNumber(key)) ? [key stringValue] : nil);
        if (!identifier.length || [identifiers containsObject:identifier]) {
            return [self invalidWithCode:JHMapChartErrorInvalidIdentifier
                                 message:@"Region identifiers must be present and unique." error:error];
        }
        id geometry = feature[@"geometry"];
        id coordinates = [geometry isKindOfClass:NSDictionary.class] ? geometry[@"coordinates"] : nil;
        if (![coordinates isKindOfClass:NSArray.class] || ![coordinates count]) {
            return [self invalidWithCode:JHMapChartErrorInvalidGeometry message:@"The region has no polygon coordinates." error:error];
        }
        id type = geometry[@"type"];
        NSArray *parts = [type isEqual:@"Polygon"] ? @[coordinates] : ([type isEqual:@"MultiPolygon"] ? coordinates : nil);
        if (!parts) return [self invalidWithCode:JHMapChartErrorInvalidGeometry message:@"Expected Polygon or MultiPolygon." error:error];
        NSMutableArray<NSArray<NSData *> *> *polygons = [NSMutableArray array];
        for (id part in parts) {
            if (![part isKindOfClass:NSArray.class] || ![part count]) {
                return [self invalidWithCode:JHMapChartErrorInvalidGeometry message:@"A polygon must have an exterior ring." error:error];
            }
            NSMutableArray<NSData *> *rings = [NSMutableArray array];
            for (id ring in part) {
                NSData *points = JHMapReadRing(ring);
                if (!points) return [self invalidWithCode:JHMapChartErrorInvalidGeometry
                                                 message:@"A polygon ring must be closed and contain valid longitude and latitude." error:error];
                [rings addObject:points];
            }
            [polygons addObject:rings];
        }
        NSString *title = [properties[@"name"] isKindOfClass:NSString.class] ? properties[@"name"] : identifier;
        [regions addObject:[[JHMapRegion alloc] initWithIdentifier:identifier title:title polygons:polygons]];
        [identifiers addObject:identifier];
    }
    return regions;
}

@end

@interface JHMapShape : NSObject
@property (nonatomic, strong) JHMapRegion *region;
@property (nonatomic, strong) UIBezierPath *path;
@property (nonatomic) CGRect bounds;
@property (nonatomic) CGRect labelRect;
@property (nonatomic) NSUInteger sourceIndex;
@property (nonatomic) BOOL resolvedAnchor;
@property (nonatomic) CGPoint anchor;
- (CGPoint)overlayAnchor;
@property (nonatomic, strong) UIColor *fillColor;
@property (nonatomic) double value;
@property (nonatomic) CGRect maskRect;
@property (nonatomic, readonly) CGImageRef fillMask;
@property (nonatomic, readonly) CGImageRef borderMask;
- (void)takeFillMask:(CGImageRef)fillMask borderMask:(CGImageRef)borderMask;
@end
@implementation JHMapShape

/// Test holes once in projected coordinates, then reuse the result across scrolling and zoom.
- (CGPoint)overlayAnchor {
    if (_resolvedAnchor) return _anchor;
    _resolvedAnchor = YES;
    _anchor = JHOverlayCenter(_bounds);
    if ([_path containsPoint:_anchor]) return _anchor;
    CGFloat best = CGFLOAT_MAX;
    _anchor = CGPointMake(NAN,NAN);
    for (NSUInteger y = 1; y < 10; y++) for (NSUInteger x = 1; x < 10; x++) {
        CGFloat distance = hypot((CGFloat)x-5,(CGFloat)y-5);
        if (distance >= best) continue;
        CGPoint p = CGPointMake(_bounds.origin.x+_bounds.size.width*x/10,_bounds.origin.y+_bounds.size.height*y/10);
        if ([_path containsPoint:p]) { best = distance; _anchor = p; }
    }
    return _anchor;
}

/// Own both Create-rule masks and release the old pair when the size changes.
- (void)takeFillMask:(CGImageRef)fillMask borderMask:(CGImageRef)borderMask {
    if (_fillMask) CGImageRelease(_fillMask);
    if (_borderMask) CGImageRelease(_borderMask);
    _fillMask = fillMask;
    _borderMask = borderMask;
}

/// Release pixel coverage when removing a region.
- (void)dealloc {
    if (_fillMask) CGImageRelease(_fillMask);
    if (_borderMask) CGImageRelease(_borderMask);
}

@end

typedef struct {
    NSUInteger shapeIndex;
    CGRect frame;
    CGSize pixels;
    CGPathRef path;
    CGImageRef fill;
    CGImageRef border;
} JHMapCoverageJob;

/// Store separate even-odd fill and outline coverage for the same projected path so colors can be updated independently.
static CGImageRef JHMapCreateCoverage(CGPathRef path, CGRect frame, CGSize pixels, CGFloat scale,
                                     CGAffineTransform projection, BOOL border) CF_RETURNS_RETAINED {
    CGContextRef bitmap = CGBitmapContextCreate(NULL, (size_t)pixels.width, (size_t)pixels.height, 8, 0, NULL,
                                                (CGBitmapInfo)kCGImageAlphaOnly);
    if (!bitmap) return NULL;
    CGContextTranslateCTM(bitmap, 0, pixels.height);
    CGContextScaleCTM(bitmap, scale, -scale);
    CGContextTranslateCTM(bitmap, -CGRectGetMinX(frame), -CGRectGetMinY(frame));
    CGContextConcatCTM(bitmap, projection);
    CGContextAddPath(bitmap, path);
    if (border) {
        CGContextSetLineWidth(bitmap, JHMapBorderWidth / projection.a);
        CGContextStrokePath(bitmap);
    } else {
        CGContextEOFillPath(bitmap);
    }
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    return image;
}

/// Align masks to target pixels so regions and outlines preserve their alpha and draw order.
static void JHMapDrawCoverage(CGContextRef context, CGRect frame, CGImageRef mask, UIColor *color) {
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, CGRectGetMinX(frame), CGRectGetMaxY(frame));
    CGContextScaleCTM(context, 1, -1);
    CGRect local = (CGRect){CGPointZero, frame.size};
    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    CGContextClipToMask(context, local, mask);
    [color setFill];
    CGContextFillRect(context, local);
    CGContextRestoreGState(context);
}

/// Map northward latitude upward and clamp Mercator to the finite polar cutoff.
static CGPoint JHMapProject(CGPoint degrees, JHMapChartProjection projection) {
    if (projection == JHMapChartProjectionEquirectangular) return CGPointMake(degrees.x, -degrees.y);
    double latitude = fmin(85.05112878, fmax(-85.05112878, degrees.y));
    return CGPointMake(degrees.x, -log(tan(M_PI / 4 + latitude * M_PI / 360)) * 180 / M_PI);
}

/// Clamp values outside the color domain to the nearest endpoint color.
static double JHMapFraction(double value, double minimum, double maximum) {
    if (value < minimum) return 0;
    if (value > maximum) return 1;
    if (minimum == maximum) return 0.5;
    double span = maximum - minimum;
    return isfinite(span) ? (value - minimum) / span : (value / 2 - minimum / 2) / (maximum / 2 - minimum / 2);
}

/// Use sRGB luminance to choose higher-contrast text on lighter and darker regions.
static double JHMapLinearColorComponent(double component) {
    return component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4);
}

@interface JHMapChart ()
@property (nonatomic, copy) NSArray<JHMapShape *> *shapes;
@property (nonatomic, copy) NSArray<JHMapRegion *> *projectedRegions;
@property (nonatomic) JHMapChartProjection renderedProjection;
@property (nonatomic) CGRect projectedBounds;
@property (nonatomic) double colorMinimum;
@property (nonatomic) double colorMaximum;
@property (nonatomic) BOOL hasValues;
@property (nonatomic) BOOL hasLabelLayout;
@property (nonatomic) CGAffineTransform labelTransform;
@property (nonatomic) CGFloat labelFontSize;
@property (nonatomic) NSUInteger projectedVertexCount;
@property (nonatomic) CGFloat maskScale;
@property (nonatomic) CGAffineTransform maskTransform;
@end

@implementation JHMapChart

/// Initialize a programmatically created map chart.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureMap];
    return self;
}

/// Redraw decoded maps when the view resizes.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureMap];
    return self;
}

/// Default to Mercator projection and a continuous color scale without fetching map tiles.
- (void)configureMap {
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    self.contentInsets = UIEdgeInsetsMake(8, 10, 8, 10);
    _minimumColor = [UIColor colorWithRed:0.82 green:0.92 blue:0.98 alpha:1];
    _maximumColor = [UIColor colorWithRed:0.10 green:0.34 blue:0.64 alpha:1];
    _missingColor = [UIColor colorWithWhite:0.82 alpha:1];
    _borderColor = UIColor.whiteColor;
    _showsLabels = YES;
    _showsLegend = YES;
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)]];
}

/// Keep region data immutable and rebuild paths only when regions or the projection change.
- (void)updateProjectedShapes {
    if (_shapes && _renderedProjection == _projection && _projectedRegions == _regions) return;
    _projectedRegions = _regions;
    _renderedProjection = _projection;
    _hasLabelLayout = NO;
    _projectedVertexCount = 0;
    _maskScale = 0;
    NSMutableArray<JHMapShape *> *shapes = [NSMutableArray arrayWithCapacity:_regions.count];
    CGRect bounds = CGRectNull;
    for (NSUInteger index = 0; index < _regions.count; index++) {
        JHMapRegion *region = _regions[index];
        if (![region isKindOfClass:JHMapRegion.class]) continue;
        UIBezierPath *path = [UIBezierPath bezierPath];
        path.usesEvenOddFillRule = YES;
        for (NSArray<NSData *> *polygon in region.polygons) {
            for (NSData *ring in polygon) {
                const CGPoint *points = ring.bytes;
                NSUInteger count = ring.length / sizeof(CGPoint);
                _projectedVertexCount += count;
                [path moveToPoint:JHMapProject(points[0], _projection)];
                for (NSUInteger i = 1; i < count; i++) [path addLineToPoint:JHMapProject(points[i], _projection)];
                [path closePath];
            }
        }
        CGRect pathBounds = path.bounds;
        if (CGRectIsEmpty(pathBounds)) continue;
        JHMapShape *shape = [JHMapShape new];
        shape.region = region;
        shape.sourceIndex = index;
        shape.path = path;
        shape.bounds = pathBounds;
        bounds = CGRectUnion(bounds, pathBounds);
        [shapes addObject:shape];
    }
    _projectedBounds = bounds;
    _shapes = shapes;
}

/// Refresh region values and the color scale while reusing unchanged map paths.
- (void)submitChartContent {
    [self updateProjectedShapes];
    double minimum = INFINITY, maximum = -INFINITY;
    for (JHMapShape *shape in _shapes) {
        shape.value = JHMapNumber(_valuesByRegion[shape.region.identifier]);
        if (isfinite(shape.value)) {
            minimum = fmin(minimum, shape.value);
            maximum = fmax(maximum, shape.value);
        }
    }
    if (_colorDomain.count == 2) {
        double low = JHMapNumber(_colorDomain[0]), high = JHMapNumber(_colorDomain[1]);
        if (isfinite(low) && isfinite(high) && low <= high) {
            minimum = low;
            maximum = high;
        }
    }
    _hasValues = isfinite(minimum);
    _colorMinimum = minimum;
    _colorMaximum = maximum;
    [self setNeedsDisplay];
    [self presentChartContent:_shapes.count > 0];
}

/// Clear projected regions and the legend, leaving input available for resubmission.
- (void)clearChartContent {
    [super clearChartContent];
    _shapes = nil;
    _projectedRegions = nil;
    _projectedBounds = CGRectNull;
    _hasValues = NO;
    _hasLabelLayout = NO;
    _maskScale = 0;
    [self setNeedsDisplay];
}

/// Scale the map proportionally, center it, and optionally reserve room for the color scale below.
- (CGRect)mapRect {
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    if (_showsLegend && _hasValues) plot.size.height -= 24;
    return plot;
}

/// Use the same projection for drawing and its inverse for hit testing.
- (CGAffineTransform)transformForRect:(CGRect)plot {
    CGFloat scale = MIN(CGRectGetWidth(plot) / CGRectGetWidth(_projectedBounds),
                        CGRectGetHeight(plot) / CGRectGetHeight(_projectedBounds));
    return CGAffineTransformMake(scale, 0, 0, scale, CGRectGetMidX(plot) - CGRectGetMidX(_projectedBounds) * scale,
                                 CGRectGetMidY(plot) - CGRectGetMidY(_projectedBounds) * scale);
}

/// Hit-test multipolygons and holes with a shared even-odd path.
- (JHMapRegion *)regionAtPoint:(CGPoint)point {
    CGRect plot = [self mapRect];
    if (!_shapes.count || plot.size.width <= 0 || plot.size.height <= 0 || !CGRectContainsPoint(plot, point)) return nil;
    CGPoint projected = CGPointApplyAffineTransform(point, CGAffineTransformInvert([self transformForRect:plot]));
    CGRect location = (CGRect){projected, CGSizeZero};
    for (JHMapShape *shape in _shapes.reverseObjectEnumerator) {
        if (CGRectContainsRect(shape.bounds, location) && [shape.path containsPoint:projected]) return shape.region;
    }
    return nil;
}

/// Report the original region and its stable GeoJSON identifier on tap.
- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    JHMapRegion *region = [self regionAtPoint:[recognizer locationInView:self]];
    if (!region) { [self dismissTooltip]; return; }
    id<JHMapChartDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(mapChart:didSelectRegion:)]) [delegate mapChart:self didSelectRegion:region];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection details:@{@"source":@"region", @"region":region, @"index":@([_projectedRegions indexOfObjectIdenticalTo:region])}];
}

/// Interpolate region colors in RGB and use the same mapping for the legend.
- (UIColor *)colorAtFraction:(double)fraction {
    CGFloat low[4], high[4];
    if (![_minimumColor getRed:&low[0] green:&low[1] blue:&low[2] alpha:&low[3]] ||
        ![_maximumColor getRed:&high[0] green:&high[1] blue:&high[2] alpha:&high[3]]) {
        return fraction < 0.5 ? _minimumColor : _maximumColor;
    }
    for (NSUInteger i = 0; i < 4; i++) low[i] += (high[i] - low[i]) * fraction;
    return [UIColor colorWithRed:low[0] green:low[1] blue:low[2] alpha:low[3]];
}

/// Use the same value-to-color mapping for drawing and label contrast.
- (UIColor *)fillColorForShape:(JHMapShape *)shape {
    return isfinite(shape.value) ? [self colorAtFraction:JHMapFraction(shape.value, _colorMinimum, _colorMaximum)] : _missingColor;
}

/// Choose black or white region titles after accounting for translucent fills over the background.
- (UIColor *)labelColorForFill:(UIColor *)fill {
    CGFloat r, g, b, alpha;
    if (![fill getRed:&r green:&g blue:&b alpha:&alpha]) return self.xAndYLineColor;
    CGFloat backR = 1, backG = 1, backB = 1, backAlpha;
    if (![self.backgroundColor getRed:&backR green:&backG blue:&backB alpha:&backAlpha]) backR = backG = backB = 1;
    double luminance = 0.2126 * JHMapLinearColorComponent(r * alpha + backR * (1 - alpha)) +
                       0.7152 * JHMapLinearColorComponent(g * alpha + backG * (1 - alpha)) +
                       0.0722 * JHMapLinearColorComponent(b * alpha + backB * (1 - alpha));
    return luminance < 0.179 ? UIColor.whiteColor : UIColor.blackColor;
}

/// Reuse title positions on color changes because label placement depends only on the projection, viewport, and font size.
- (void)layoutLabelsWithTransform:(CGAffineTransform)transform {
    CGFloat fontSize = self.xDescTextFontSize;
    if (_hasLabelLayout && _labelFontSize == fontSize && CGAffineTransformEqualToTransform(_labelTransform, transform)) return;
    _labelTransform = transform;
    _labelFontSize = fontSize;
    _hasLabelLayout = YES;
    CGAffineTransform inverse = CGAffineTransformInvert(transform);
    for (JHMapShape *shape in _shapes) {
        shape.labelRect = CGRectNull;
        CGRect frame = shape.bounds;
        CGPoint center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
        if (![shape.path containsPoint:center]) continue;
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:fontSize aimString:shape.region.title];
        if (size.width + 4 > frame.size.width * transform.a || size.height + 4 > frame.size.height * transform.a) continue;
        CGPoint point = CGPointApplyAffineTransform(center, transform);
        CGRect label = CGRectMake(point.x - size.width / 2, point.y - size.height / 2, size.width, size.height);
        CGPoint corners[] = {label.origin, CGPointMake(CGRectGetMaxX(label), CGRectGetMinY(label)),
                             CGPointMake(CGRectGetMinX(label), CGRectGetMaxY(label)),
                             CGPointMake(CGRectGetMaxX(label), CGRectGetMaxY(label))};
        BOOL fits = YES;
        for (NSUInteger i = 0; i < 4; i++) {
            if (![shape.path containsPoint:CGPointApplyAffineTransform(corners[i], inverse)]) {
                fits = NO;
                break;
            }
        }
        if (fits) shape.labelRect = label;
    }
}

/// Cache pixel masks only for complex map outlines and cap all regions at 8 MiB.
- (BOOL)prepareCoverageForTransform:(CGAffineTransform)transform context:(CGContextRef)context {
    if (_projectedVertexCount < 8192) return NO;
    CGAffineTransform device = CGContextGetCTM(context);
    CGFloat scale = device.a;
    if (scale <= 0 || device.b != 0 || device.c != 0 || fabs(device.d) != scale ||
        fabs(device.tx - round(device.tx)) > 0.001 || fabs(device.ty - round(device.ty)) > 0.001) return NO;
    if (_maskScale == scale && CGAffineTransformEqualToTransform(_maskTransform, transform)) return YES;
    _maskScale = scale;
    _maskTransform = transform;
    NSUInteger remaining = 8 * 1024 * 1024;
    CGAffineTransform pixelScale = CGAffineTransformMakeScale(scale, scale);
    CGAffineTransform screenScale = CGAffineTransformInvert(pixelScale);
    __attribute__((objc_precise_lifetime)) NSMutableData *coverage = [NSMutableData dataWithLength:_shapes.count * sizeof(JHMapCoverageJob)];
    JHMapCoverageJob *jobs = coverage.mutableBytes;
    NSUInteger jobCount = 0;
    for (NSUInteger i = 0; i < _shapes.count; i++) {
        JHMapShape *shape = _shapes[i];
        [shape takeFillMask:NULL borderMask:NULL];
        // Allow space for stroke tips at the default miter limit and for antialiased edges.
        CGRect screen = CGRectInset(CGRectApplyAffineTransform(shape.bounds, transform), -5, -5);
        CGRect pixels = CGRectIntegral(CGRectApplyAffineTransform(screen, pixelScale));
        if (CGRectIsEmpty(pixels) || pixels.size.width > 4096 || pixels.size.height > 4096) continue;
        NSUInteger rowBytes = (((NSUInteger)pixels.size.width + 63) / 64) * 64;
        NSUInteger bytes = rowBytes * (NSUInteger)pixels.size.height * 2;
        if (bytes > remaining) continue;
        CGRect frame = CGRectApplyAffineTransform(pixels, screenScale);
        jobs[jobCount++] = (JHMapCoverageJob){i, frame, pixels.size, shape.path.CGPath, NULL, NULL};
        remaining -= bytes;
    }
    NSUInteger workers = jobCount >= 16 ? MIN(4, NSProcessInfo.processInfo.activeProcessorCount) : 1;
    void (^rasterize)(size_t) = ^(size_t worker) {
        for (NSUInteger i = worker; i < jobCount; i += workers) {
            JHMapCoverageJob *job = &jobs[i];
            job->fill = JHMapCreateCoverage(job->path, job->frame, job->pixels, scale, transform, NO);
            job->border = JHMapCreateCoverage(job->path, job->frame, job->pixels, scale, transform, YES);
        }
    };
    // Build independent Core Graphics masks on workers and composite colors and layers in their original order on the main thread.
    if (workers > 1) dispatch_apply(workers, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), rasterize);
    else rasterize(0);
    for (NSUInteger i = 0; i < jobCount; i++) {
        const JHMapCoverageJob *job = &jobs[i];
        JHMapShape *shape = _shapes[job->shapeIndex];
        [shape takeFillMask:job->fill borderMask:job->border];
        shape.maskRect = job->frame;
    }
    return YES;
}

/// Fill and stroke ordinary maps and uncached regions directly with the original projection.
- (void)drawShape:(JHMapShape *)shape transform:(CGAffineTransform)transform context:(CGContextRef)context {
    CGContextSaveGState(context);
    CGContextConcatCTM(context, transform);
    [self.borderColor setStroke];
    CGContextSetLineWidth(context, JHMapBorderWidth / transform.a);
    [shape.fillColor setFill];
    CGContextAddPath(context, shape.path.CGPath);
    CGContextDrawPath(context, kCGPathEOFillStroke);
    CGContextRestoreGState(context);
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw fills and outlines with the projected geometry and render labels in screen coordinates to preserve font size.
- (void)drawChartContentInRect:(CGRect)rect {
    CGRect plot = [self mapRect];
    if (!_shapes.count || plot.size.width <= 0 || plot.size.height <= 0) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGAffineTransform transform = [self transformForRect:plot];
    self.chartOrigin = CGPointMake(CGRectGetMidX(plot), CGRectGetMidY(plot));
    CGColorRef border = self.borderColor.CGColor;
    BOOL hasPatternBorder = border && CGColorGetPattern(border) != NULL;
    BOOL cachedCoverage = !hasPatternBorder && [self prepareCoverageForTransform:transform context:context];
    for (JHMapShape *shape in _shapes) {
        shape.fillColor = [self fillColorForShape:shape];
        CGColorRef fill = shape.fillColor.CGColor;
        BOOL hasPatternFill = fill && CGColorGetPattern(fill) != NULL;
        if (cachedCoverage && shape.fillMask && shape.borderMask && !hasPatternFill) {
            JHMapDrawCoverage(context, shape.maskRect, shape.fillMask, shape.fillColor);
            JHMapDrawCoverage(context, shape.maskRect, shape.borderMask, self.borderColor);
        } else {
            [self drawShape:shape transform:transform context:context];
        }
    }
    if (_showsLabels) {
        [self layoutLabelsWithTransform:transform];
        for (JHMapShape *shape in _shapes) {
            if (CGRectIsNull(shape.labelRect)) continue;
            [self drawText:shape.region.title andContext:context atPoint:shape.labelRect.origin
                 WithColor:[self labelColorForFill:shape.fillColor] andFontSize:self.xDescTextFontSize];
        }
    }
    if (_showsLegend && _hasValues) [self drawLegendBelow:plot context:context];
}

/// Share interpolation between regions and the color scale, using actual domain values in the endpoint labels.
- (void)drawLegendBelow:(CGRect)plot context:(CGContextRef)context {
    CGFloat width = MIN(160, plot.size.width), x = CGRectGetMidX(plot) - width / 2, y = CGRectGetMaxY(plot) + 4;
    for (NSUInteger i = 0; i < 32; i++) {
        UIColor *color = [self colorAtFraction:_colorMaximum == _colorMinimum ? 0.5 : (i + 0.5) / 32];
        CGFloat start = x + width * i / 32, end = x + width * (i + 1) / 32;
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextFillRect(context, CGRectMake(start, y, end - start, 6));
    }
    NSString *first = [NSString stringWithFormat:@"%.4g", _colorMinimum];
    [self drawText:first andContext:context atPoint:CGPointMake(x, y + 8)
         WithColor:self.xAndYLineColor andFontSize:self.xDescTextFontSize];
    if (_colorMaximum != _colorMinimum) {
        NSString *last = [NSString stringWithFormat:@"%.4g", _colorMaximum];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.xDescTextFontSize aimString:last];
        [self drawText:last andContext:context atPoint:CGPointMake(x + width - size.width, y + 8)
             WithColor:self.xAndYLineColor andFontSize:self.xDescTextFontSize];
    }
}

/// Prefer the native label center and search inside concave regions or polygons with holes.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = [self mapRect];
    if (!_shapes.count || CGRectIsEmpty(plot)) return;
    CGAffineTransform transform = [self transformForRect:plot];
    for (JHMapShape *shape in _shapes) {
        if (![layout wantsIndex:shape.sourceIndex]) continue;
        CGRect frame = shape.bounds;
        CGPoint point = [shape overlayAnchor];
        if (!isfinite(point.x)) continue;
        [layout addIndex:shape.sourceIndex secondary:NSNotFound point:CGPointApplyAffineTransform(point,transform)
                   frame:CGRectApplyAffineTransform(frame,transform) value:shape.value];
    }
}
@end
