#import "JHMapChart.h"
#import "JHChartRenderingInternal.h"

NSString *const JHMapChartErrorDomain = @"JHMapChart";
static const CGFloat JHMapBorderWidth = 0.8;

/// 统一拒绝非有限值和 GeoJSON 中的布尔值。
static double JHMapNumber(id number) {
    if (![number isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)number) == CFBooleanGetTypeID()) return NAN;
    double value = [number doubleValue];
    return isfinite(value) ? value : NAN;
}

/// 将 GeoJSON 闭环解析成紧凑的经纬度数组。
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

/// 缓存区域标识和已经验证的经纬度，避免反复解析 GeoJSON。
- (instancetype)initWithIdentifier:(NSString *)identifier title:(NSString *)title polygons:(NSArray<NSArray<NSData *> *> *)polygons {
    if ((self = [super init])) {
        _identifier = [identifier copy];
        _title = [title copy];
        _polygons = [polygons copy];
    }
    return self;
}

/// 在数据边界明确区分格式、标识和几何错误。
+ (NSArray<JHMapRegion *> *)invalidWithCode:(JHMapChartError)code message:(NSString *)message error:(NSError **)error {
    if (error) *error = [NSError errorWithDomain:JHMapChartErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey:message}];
    return nil;
}

/// 同一 Feature 中的多个多边形和孔洞保留为一个可查询区域。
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
@property (nonatomic, strong) UIColor *fillColor;
@property (nonatomic) double value;
@property (nonatomic) CGRect maskRect;
@property (nonatomic, readonly) CGImageRef fillMask;
@property (nonatomic, readonly) CGImageRef borderMask;
- (void)takeFillMask:(CGImageRef)fillMask borderMask:(CGImageRef)borderMask;
@end
@implementation JHMapShape

/// 托管以 Create 规则生成的两个遮罩，尺寸变化时释放上一组。
- (void)takeFillMask:(CGImageRef)fillMask borderMask:(CGImageRef)borderMask {
    if (_fillMask) CGImageRelease(_fillMask);
    if (_borderMask) CGImageRelease(_borderMask);
    _fillMask = fillMask;
    _borderMask = borderMask;
}

/// 删除区域时一并释放其像素覆盖。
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

/// 对同一条投影路径分别记录奇偶填充和边线覆盖，颜色可独立更新。
static CGImageRef JHMapCreateCoverage(CGPathRef path, CGRect frame, CGSize pixels, CGFloat scale,
                                     CGAffineTransform projection, BOOL border) CF_RETURNS_RETAINED {
    CGContextRef bitmap = CGBitmapContextCreate(NULL, (size_t)pixels.width, (size_t)pixels.height, 8, 0, NULL, kCGImageAlphaOnly);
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

/// 遮罩与目标像素对齐，保持区域和边线原有的透明度与叠放顺序。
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

/// 纬度向北对应屏幕向上。墨卡托裁剪到不会发散的极区边界。
static CGPoint JHMapProject(CGPoint degrees, JHMapChartProjection projection) {
    if (projection == JHMapChartProjectionEquirectangular) return CGPointMake(degrees.x, -degrees.y);
    double latitude = fmin(85.05112878, fmax(-85.05112878, degrees.y));
    return CGPointMake(degrees.x, -log(tan(M_PI / 4 + latitude * M_PI / 360)) * 180 / M_PI);
}

/// 将色域以外的值限制到最近的颜色端点。
static double JHMapFraction(double value, double minimum, double maximum) {
    if (value < minimum) return 0;
    if (value > maximum) return 1;
    if (minimum == maximum) return 0.5;
    double span = maximum - minimum;
    return isfinite(span) ? (value - minimum) / span : (value / 2 - minimum / 2) / (maximum / 2 - minimum / 2);
}

/// sRGB 的亮度用于在深浅分区上选取对比度更高的文字。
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

/// 初始化程序创建的地图图表。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureMap];
    return self;
}

/// 解档后的地图同样在调整尺寸时重绘。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureMap];
    return self;
}

/// 默认使用墨卡托投影和连续色阶，不请求远程底图。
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

/// 区域数据不可变，仅在区域或投影变化时重建路径。
- (void)updateProjectedShapes {
    if (_shapes && _renderedProjection == _projection && _projectedRegions == _regions) return;
    _projectedRegions = _regions;
    _renderedProjection = _projection;
    _hasLabelLayout = NO;
    _projectedVertexCount = 0;
    _maskScale = 0;
    NSMutableArray<JHMapShape *> *shapes = [NSMutableArray arrayWithCapacity:_regions.count];
    CGRect bounds = CGRectNull;
    for (JHMapRegion *region in _regions) {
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
        shape.path = path;
        shape.bounds = pathBounds;
        bounds = CGRectUnion(bounds, pathBounds);
        [shapes addObject:shape];
    }
    _projectedBounds = bounds;
    _shapes = shapes;
}

/// 刷新每个区域的数值和色阶，共用未变更的地图路径。
- (void)showAnimation {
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

/// 清除已投影的区域与图例，输入可再次提交。
- (void)clear {
    [super clear];
    _shapes = nil;
    _projectedRegions = nil;
    _projectedBounds = CGRectNull;
    _hasValues = NO;
    _hasLabelLayout = NO;
    _maskScale = 0;
    [self setNeedsDisplay];
}

/// 地图等比缩放并居中，下方可保留色阶图例空间。
- (CGRect)mapRect {
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    if (_showsLegend && _hasValues) plot.size.height -= 24;
    return plot;
}

/// 同一个投影变换既用于绘制，也用于点击的逆变换。
- (CGAffineTransform)transformForRect:(CGRect)plot {
    CGFloat scale = MIN(CGRectGetWidth(plot) / CGRectGetWidth(_projectedBounds),
                        CGRectGetHeight(plot) / CGRectGetHeight(_projectedBounds));
    return CGAffineTransformMake(scale, 0, 0, scale, CGRectGetMidX(plot) - CGRectGetMidX(_projectedBounds) * scale,
                                 CGRectGetMidY(plot) - CGRectGetMidY(_projectedBounds) * scale);
}

/// 多多边形与孔洞用同一条奇偶填充路径命中。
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

/// 点击区域时返回 GeoJSON 的稳定标识和原始区域。
- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    JHMapRegion *region = [self regionAtPoint:[recognizer locationInView:self]];
    id<JHMapChartDelegate> delegate = self.delegate;
    if (region && [delegate respondsToSelector:@selector(mapChart:didSelectRegion:)]) [delegate mapChart:self didSelectRegion:region];
}

/// 在 RGB 分量上计算分区颜色；图例使用同一取色方法。
- (UIColor *)colorAtFraction:(double)fraction {
    CGFloat low[4], high[4];
    if (![_minimumColor getRed:&low[0] green:&low[1] blue:&low[2] alpha:&low[3]] ||
        ![_maximumColor getRed:&high[0] green:&high[1] blue:&high[2] alpha:&high[3]]) {
        return fraction < 0.5 ? _minimumColor : _maximumColor;
    }
    for (NSUInteger i = 0; i < 4; i++) low[i] += (high[i] - low[i]) * fraction;
    return [UIColor colorWithRed:low[0] green:low[1] blue:low[2] alpha:low[3]];
}

/// 参与绘制和区域文字对比度计算的颜色使用同一数值映射。
- (UIColor *)fillColorForShape:(JHMapShape *)shape {
    return isfinite(shape.value) ? [self colorAtFraction:JHMapFraction(shape.value, _colorMinimum, _colorMaximum)] : _missingColor;
}

/// 考虑半透明填色在背景上的显示结果，再选择黑色或白色区域标题。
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

/// 标题布局只依赖投影、视口和字号，换色时复用原有落点。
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

/// 只为轮廓复杂的地图保留像素遮罩，所有区域合计最多占用 8 MiB。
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
        // 预留默认斜接上限下的描边尖角和抗锯齿边缘。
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
    // 仅把独立的 Core Graphics 遮罩分到工作线程，颜色与图层仍按原顺序在主线程合成。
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

/// 普通地图和未缓存的区域直接按原投影填色和描边。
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

/// 用地理路径绘制分区和轮廓，文本在屏幕坐标下绘制以保持字体大小。
- (void)drawRect:(CGRect)rect {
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

/// 色阶条与区域复用颜色插值，端点文案使用实际数值域。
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

@end
