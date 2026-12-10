#import "JHIntervalChart.h"
#import "JHChartRenderingInternal.h"

/// 在排序后的样本之间线性插值，最小值和最大值分别对应 0 和 1。
static double JHIntervalQuantile(NSArray<NSNumber *> *sorted, double fraction) {
    double position = (sorted.count - 1) * fraction;
    NSUInteger index = (NSUInteger)floor(position);
    double weight = position - index, value = sorted[index].doubleValue;
    if (weight == 0) return value;
    return value * (1 - weight) + sorted[index + 1].doubleValue * weight;
}

@implementation JHIntervalSample

/// 保存已经通过顺序检查的区间、中心点和离群值。
- (instancetype)initWithLower:(double)lower upper:(double)upper estimate:(double)estimate
                  lowQuartile:(double)low highQuartile:(double)high outliers:(NSArray<NSNumber *> *)outliers {
    if ((self = [super init])) {
        _lowerValue = lower;
        _upperValue = upper;
        _estimate = estimate;
        _lowerQuartile = low;
        _upperQuartile = high;
        _outliers = [outliers copy];
    }
    return self;
}

/// 创建没有中心值的区间，支持两端相等。
+ (instancetype)rangeFrom:(double)lower to:(double)upper {
    if (!isfinite(lower) || !isfinite(upper) || lower > upper) return nil;
    return [[self alloc] initWithLower:lower upper:upper estimate:NAN lowQuartile:NAN highQuartile:NAN outliers:@[]];
}

/// 将观测值与置信区间绑定，中心必须落在区间内。
+ (instancetype)rangeFrom:(double)lower to:(double)upper estimate:(double)estimate {
    if (!isfinite(lower) || !isfinite(upper) || !isfinite(estimate) || lower > estimate || estimate > upper) return nil;
    return [[self alloc] initWithLower:lower upper:upper estimate:estimate lowQuartile:NAN highQuartile:NAN outliers:@[]];
}

/// 允许中位数、四分位数与胡须共用同一个值，过滤胡须内及非有限的离群值。
+ (instancetype)boxFrom:(double)lowerWhisker lowerQuartile:(double)lowerQuartile median:(double)median
           upperQuartile:(double)upperQuartile to:(double)upperWhisker outliers:(NSArray<NSNumber *> *)outliers {
    if (!isfinite(lowerWhisker) || !isfinite(lowerQuartile) || !isfinite(median) || !isfinite(upperQuartile) ||
        !isfinite(upperWhisker) || lowerWhisker > lowerQuartile || lowerQuartile > median ||
        median > upperQuartile || upperQuartile > upperWhisker) return nil;
    NSMutableArray *validOutliers = [NSMutableArray array];
    for (NSNumber *number in outliers) {
        if (![number isKindOfClass:NSNumber.class]) continue;
        double value = number.doubleValue;
        if (isfinite(value) && (value < lowerWhisker || value > upperWhisker)) [validOutliers addObject:number];
    }
    return [[self alloc] initWithLower:lowerWhisker upper:upperWhisker estimate:median
                         lowQuartile:lowerQuartile highQuartile:upperQuartile outliers:validOutliers];
}

/// 从原始样本计算 Tukey 胡须及离群值，跳过缺失与非有限样本。
+ (instancetype)boxWithValues:(NSArray<NSNumber *> *)values {
    NSMutableArray<NSNumber *> *valid = [NSMutableArray array];
    for (NSNumber *number in values) {
        if ([number isKindOfClass:NSNumber.class] && isfinite(number.doubleValue)) [valid addObject:number];
    }
    if (!valid.count) return nil;
    [valid sortUsingSelector:@selector(compare:)];
    double lowerQuartile = JHIntervalQuantile(valid, 0.25), upperQuartile = JHIntervalQuantile(valid, 0.75);
    double spread = (upperQuartile - lowerQuartile) * 1.5;
    double lowerFence = lowerQuartile - spread, upperFence = upperQuartile + spread;
    NSUInteger first = 0, last = valid.count - 1;
    while (valid[first].doubleValue < lowerFence) first++;
    while (valid[last].doubleValue > upperFence) last--;
    NSMutableArray *outliers = [NSMutableArray arrayWithArray:[valid subarrayWithRange:NSMakeRange(0, first)]];
    if (last + 1 < valid.count) {
        [outliers addObjectsFromArray:[valid subarrayWithRange:NSMakeRange(last + 1, valid.count - last - 1)]];
    }
    return [self boxFrom:fmin(valid[first].doubleValue, lowerQuartile) lowerQuartile:lowerQuartile
                   median:JHIntervalQuantile(valid, 0.5) upperQuartile:upperQuartile
                       to:fmax(valid[last].doubleValue, upperQuartile) outliers:outliers];
}

@end

/// 把区间值映射到可用的高度，异号的极端值先缩小再计算跨度。
static double JHIntervalFraction(double value, double lower, double upper) {
    double length = upper - lower;
    return isfinite(length) ? (value - lower) / length : (value / 2 - lower / 2) / (upper / 2 - lower / 2);
}

/// 用新的子路径添加区间边界线，避免不同数据项被连接。
static void JHIntervalAppendLine(UIBezierPath *path, CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2) {
    [path moveToPoint:CGPointMake(x1, y1)];
    [path addLineToPoint:CGPointMake(x2, y2)];
}

@interface JHIntervalTile : NSObject
@property (nonatomic) CGRect clip;
@property (nonatomic, strong) UIBezierPath *fill;
@property (nonatomic, strong) UIBezierPath *outline;
@end

@implementation JHIntervalTile
@end

@interface JHIntervalGeometryLayer : CALayer
@property (nonatomic, copy) NSArray<JHIntervalTile *> *tiles;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic) BOOL drawsOutline;
@end

@implementation JHIntervalGeometryLayer

/// 相邻块共享边缘附近的几何，但每个像素只在所属块内填充或描边一次。
- (void)drawInContext:(CGContextRef)context {
    if (!_color) return;
    if (_drawsOutline) {
        CGContextSetStrokeColorWithColor(context, _color.CGColor);
        CGContextSetLineWidth(context, 1.25);
    } else {
        CGContextSetFillColorWithColor(context, _color.CGColor);
    }
    CGRect visible = CGContextGetClipBoundingBox(context);
    for (JHIntervalTile *tile in _tiles) {
        if (!CGRectIntersectsRect(visible, tile.clip)) continue;
        CGContextSaveGState(context);
        CGContextClipToRect(context, tile.clip);
        CGContextAddPath(context, (_drawsOutline ? tile.outline : tile.fill).CGPath);
        CGContextDrawPath(context, _drawsOutline ? kCGPathStroke : kCGPathFill);
        CGContextRestoreGState(context);
    }
}

@end

@interface JHIntervalChart ()
@property (nonatomic, copy) NSArray *renderedSamples;
@property (nonatomic, copy) NSArray<NSString *> *renderedLabels;
@property (nonatomic) JHIntervalChartStyle renderedStyle;
@property (nonatomic, strong) UIColor *renderedLineColor;
@property (nonatomic, strong) UIColor *renderedFillColor;
@property (nonatomic) double yMinimum;
@property (nonatomic) double yMaximum;
@property (nonatomic) CGRect renderedPlot;
@property (nonatomic, strong) CALayer *fillLayer;
@property (nonatomic, strong) CALayer *lineLayer;
@end

@implementation JHIntervalChart

/// 配置通过代码初始化的区间图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureIntervalChart];
    return self;
}

/// 通过归档初始化时也应用默认边距和颜色。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureIntervalChart];
    return self;
}

/// 统一设置四种区间样式的坐标轴边距。
- (void)configureIntervalChart {
    self.contentInsets = UIEdgeInsetsMake(14, 44, 24, 14);
    self.backgroundColor = UIColor.whiteColor;
    _lineColor = [UIColor colorWithRed:0.11 green:0.41 blue:0.69 alpha:1];
}

/// 清除本轮几何及其缓存。
- (void)removeGeometryLayers {
    [_fillLayer removeFromSuperlayer];
    [_lineLayer removeFromSuperlayer];
    _fillLayer = nil;
    _lineLayer = nil;
}

/// 清理已提交的数据及图层，保留调用方配置。
- (void)clear {
    [super clear];
    [self removeGeometryLayers];
    _renderedSamples = nil;
    _renderedLabels = nil;
    [self setNeedsDisplay];
}

/// 取可绘制的模型。箱线图需要完整的四分位数，非法位置按缺测处理。
- (JHIntervalSample *)sampleAtIndex:(NSUInteger)index {
    id value = _renderedSamples[index];
    if (![value isKindOfClass:JHIntervalSample.class]) return nil;
    JHIntervalSample *sample = value;
    return _renderedStyle == JHIntervalChartStyleBoxPlot && !isfinite(sample.lowerQuartile) ? nil : sample;
}

/// 一次性计算可见数据的轴域。箱线图的轴同时包含胡须和离群点。
- (void)showAnimation {
    [self clearDataSelection];
    _renderedSamples = [_samples copy];
    _renderedStyle = _style;
    _renderedLineColor = _lineColor;
    _renderedFillColor = _fillColor ?: [_lineColor colorWithAlphaComponent:_style == JHIntervalChartStyleRangeColumn ? 0.68 : 0.22];
    double lower = INFINITY, upper = -INFINITY;
    NSMutableArray<NSString *> *labels = [NSMutableArray array];
    for (NSUInteger i = 0; i < _renderedSamples.count; i++) {
        [labels addObject:i < _xLabels.count ? _xLabels[i] : [@(i + 1) stringValue]];
        JHIntervalSample *sample = [self sampleAtIndex:i];
        if (!sample) continue;
        lower = fmin(lower, sample.lowerValue);
        upper = fmax(upper, sample.upperValue);
        if (_renderedStyle == JHIntervalChartStyleBoxPlot) {
            for (NSNumber *number in sample.outliers) {
                lower = fmin(lower, number.doubleValue);
                upper = fmax(upper, number.doubleValue);
            }
        }
    }
    if (!isfinite(lower)) {
        [self clear];
        return;
    }
    if (lower == upper) {
        double pad = fmax(0.5, fabs(lower) * 0.05);
        lower = fmax(-DBL_MAX, lower - pad);
        upper = fmin(DBL_MAX, upper + pad);
    }
    _renderedLabels = labels;
    _yMinimum = lower;
    _yMaximum = upper;
    [self renderWithDuration:[self effectiveAnimationDuration]];
}

/// 容器在零尺寸时也可接受数据，待布局后生成同一份数据的几何。
- (CGRect)plotRect {
    CGRect bounds = self.bounds;
    UIEdgeInsets insets = self.contentInsets;
    return CGRectMake(bounds.origin.x + insets.left, bounds.origin.y + insets.top,
                      MAX(0, bounds.size.width - insets.left - insets.right),
                      MAX(0, bounds.size.height - insets.top - insets.bottom));
}

/// 所有类型都使用类别中心与同一套数值坐标。
- (CGFloat)xAtIndex:(NSUInteger)index {
    return _renderedPlot.origin.x + (index + 0.5) * _renderedPlot.size.width / _renderedSamples.count;
}

/// 根据数值轴域计算视图上的纵坐标。
- (CGFloat)yForValue:(double)value {
    return CGRectGetMaxY(_renderedPlot) - JHIntervalFraction(value, _yMinimum, _yMaximum) * _renderedPlot.size.height;
}

/// 每段连续区间由上界正序和下界逆序闭合。可选的中心曲线单独处理缺测。
- (void)appendAreaToFill:(UIBezierPath *)fill lines:(UIBezierPath *)lines range:(NSRange)range {
    NSUInteger limit = NSMaxRange(range);
    for (NSUInteger i = range.location; i < limit;) {
        JHIntervalSample *sample = [self sampleAtIndex:i];
        if (!sample) {
            i++;
            continue;
        }
        NSUInteger start = i;
        UIBezierPath *band = [UIBezierPath bezierPath];
        [band moveToPoint:CGPointMake([self xAtIndex:i], [self yForValue:sample.upperValue])];
        BOOL connectsEstimate = NO;
        do {
            CGFloat x = [self xAtIndex:i];
            if (i > start) [band addLineToPoint:CGPointMake(x, [self yForValue:sample.upperValue])];
            if (isfinite(sample.estimate)) {
                CGPoint center = CGPointMake(x, [self yForValue:sample.estimate]);
                if (connectsEstimate) [lines addLineToPoint:center];
                else [lines moveToPoint:center];
            }
            connectsEstimate = isfinite(sample.estimate);
            i++;
            sample = i < limit ? [self sampleAtIndex:i] : nil;
        } while (sample);
        for (NSUInteger j = i; j > start; j--) {
            JHIntervalSample *point = [self sampleAtIndex:j - 1];
            [band addLineToPoint:CGPointMake([self xAtIndex:j - 1], [self yForValue:point.lowerValue])];
        }
        [band closePath];
        [fill appendPath:band];
        [lines appendPath:band];
    }
}

/// 生成独立类别的浮动柱、误差棒或箱体，以及各自的端点标记。
- (void)appendMarksToFill:(UIBezierPath *)fill lines:(UIBezierPath *)lines range:(NSRange)range {
    CGFloat halfWidth = MIN(24, _renderedPlot.size.width / _renderedSamples.count * 0.30);
    for (NSUInteger i = range.location; i < NSMaxRange(range); i++) {
        JHIntervalSample *sample = [self sampleAtIndex:i];
        if (!sample) continue;
        CGFloat x = [self xAtIndex:i], lower = [self yForValue:sample.lowerValue], upper = [self yForValue:sample.upperValue];
        if (_renderedStyle == JHIntervalChartStyleRangeColumn) {
            CGRect bar = CGRectMake(x - halfWidth, upper, 2 * halfWidth, lower - upper);
            if (lower > upper) {
                UIBezierPath *box = [UIBezierPath bezierPathWithRect:bar];
                [fill appendPath:box];
                [lines appendPath:box];
            } else {
                JHIntervalAppendLine(lines, x - halfWidth, lower, x + halfWidth, lower);
            }
            continue;
        }
        CGFloat cap = halfWidth * 0.65;
        JHIntervalAppendLine(lines, x - cap, lower, x + cap, lower);
        JHIntervalAppendLine(lines, x - cap, upper, x + cap, upper);
        if (_renderedStyle == JHIntervalChartStyleErrorBar) {
            JHIntervalAppendLine(lines, x, lower, x, upper);
            if (isfinite(sample.estimate)) {
                CGFloat y = [self yForValue:sample.estimate], radius = MIN(3, halfWidth);
                [fill appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - radius, y - radius, 2 * radius, 2 * radius)]];
            }
            continue;
        }
        CGFloat q1 = [self yForValue:sample.lowerQuartile], q3 = [self yForValue:sample.upperQuartile];
        CGFloat median = [self yForValue:sample.estimate];
        JHIntervalAppendLine(lines, x, lower, x, q1);
        JHIntervalAppendLine(lines, x, q3, x, upper);
        if (q1 > q3) {
            UIBezierPath *box = [UIBezierPath bezierPathWithRect:CGRectMake(x - halfWidth, q3, 2 * halfWidth, q1 - q3)];
            [fill appendPath:box];
            [lines appendPath:box];
        }
        JHIntervalAppendLine(lines, x - halfWidth, median, x + halfWidth, median);
        for (NSNumber *number in sample.outliers) {
            CGFloat y = [self yForValue:number.doubleValue], radius = MIN(2, halfWidth);
            [lines appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - radius, y - radius, 2 * radius, 2 * radius)]];
        }
    }
}

/// 按原始类别范围构建填充与描边，普通尺寸与密集尺寸共用同一套几何。
- (JHIntervalTile *)geometryForRange:(NSRange)range clip:(CGRect)clip {
    JHIntervalTile *tile = [JHIntervalTile new];
    tile.clip = clip;
    tile.fill = [UIBezierPath bezierPath];
    tile.outline = [UIBezierPath bezierPath];
    if (_renderedStyle == JHIntervalChartStyleRangeArea) {
        [self appendAreaToFill:tile.fill lines:tile.outline range:range];
    } else {
        [self appendMarksToFill:tile.fill lines:tile.outline range:range];
    }
    return tile;
}

/// 用物理像素对齐裁剪边界，给描边接合和连续区间填充留出邻域。
- (NSArray<JHIntervalTile *> *)geometryTilesWithSlotWidth:(CGFloat)slotWidth scale:(CGFloat)scale {
    CGRect bounds = self.bounds;
    CGFloat plotStart = CGRectGetMinX(_renderedPlot);
    BOOL area = _renderedStyle == JHIntervalChartStyleRangeArea;
    CGFloat tileWidth = ceil(MAX(area ? 16 : 4, CGRectGetWidth(_renderedPlot) / (area ? 128 : 512)) * scale) / scale;
    CGFloat inset = (area ? 7 : 1) + slotWidth;
    CGFloat start = MAX(CGRectGetMinX(bounds), plotStart - inset);
    CGFloat end = MIN(CGRectGetMaxX(bounds), CGRectGetMaxX(_renderedPlot) + inset);
    NSUInteger count = _renderedSamples.count;
    NSMutableArray<JHIntervalTile *> *tiles = [NSMutableArray array];
    CGFloat anchor = CGRectGetMinX(bounds);
    CGFloat x = anchor + floor((start - anchor) * scale) / scale;
    while (x < end) {
        CGFloat right = MIN(CGRectGetMaxX(bounds), x + tileWidth);
        NSUInteger first = (NSUInteger)MIN(count, MAX(0, floor((x - inset - plotStart) / slotWidth)));
        NSUInteger last = (NSUInteger)MIN(count, MAX(0, ceil((right + inset - plotStart) / slotWidth)));
        CGRect clip = CGRectMake(x, CGRectGetMinY(bounds), right - x, CGRectGetHeight(bounds));
        [tiles addObject:[self geometryForRange:NSMakeRange(first, last - first) clip:clip]];
        x = right;
    }
    return tiles;
}

/// 两层分别存储区间色带和轮廓，数据刷新不会累积旧图层。
- (void)renderWithDuration:(NSTimeInterval)duration {
    _renderedPlot = [self plotRect];
    self.chartOrigin = CGPointMake(CGRectGetMinX(_renderedPlot), CGRectGetMaxY(_renderedPlot));
    [self setNeedsDisplay];
    if (CGRectIsEmpty(_renderedPlot)) {
        [self removeGeometryLayers];
        return;
    }
    NSUInteger count = _renderedSamples.count;
    CGFloat slotWidth = CGRectGetWidth(_renderedPlot) / count;
    CGFloat scale = MAX(1, self.contentScaleFactor);
    BOOL tiled = count >= 128 && slotWidth < 3;
    Class geometryClass = tiled ? JHIntervalGeometryLayer.class : CAShapeLayer.class;
    if (![_fillLayer isKindOfClass:geometryClass]) {
        [self removeGeometryLayers];
        _fillLayer = [geometryClass layer];
        _lineLayer = [geometryClass layer];
        [self.layer addSublayer:_fillLayer];
        [self.layer addSublayer:_lineLayer];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fillLayer.frame = _lineLayer.frame = self.bounds;
    _fillLayer.bounds = _lineLayer.bounds = self.bounds;
    UIColor *fillColor = _renderedStyle == JHIntervalChartStyleErrorBar ? _renderedLineColor : _renderedFillColor;
    if (tiled) {
        NSArray<JHIntervalTile *> *tiles = [self geometryTilesWithSlotWidth:slotWidth scale:scale];
        JHIntervalGeometryLayer *fill = (JHIntervalGeometryLayer *)_fillLayer;
        JHIntervalGeometryLayer *line = (JHIntervalGeometryLayer *)_lineLayer;
        fill.contentsScale = line.contentsScale = scale;
        fill.tiles = line.tiles = tiles;
        fill.color = fillColor;
        line.color = _renderedLineColor;
        line.drawsOutline = YES;
        [fill setNeedsDisplay];
        [line setNeedsDisplay];
    } else {
        JHIntervalTile *geometry = [self geometryForRange:NSMakeRange(0, count) clip:CGRectNull];
        CAShapeLayer *fill = (CAShapeLayer *)_fillLayer;
        CAShapeLayer *line = (CAShapeLayer *)_lineLayer;
        fill.path = geometry.fill.CGPath;
        fill.fillColor = fillColor.CGColor;
        line.path = geometry.outline.CGPath;
        line.fillColor = nil;
        line.strokeColor = _renderedLineColor.CGColor;
        line.lineWidth = 1.25;
    }
    [_fillLayer removeAllAnimations];
    [_lineLayer removeAllAnimations];
    [CATransaction commit];
    if (duration > 0) {
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @0;
        fade.toValue = @1;
        fade.duration = duration;
        [_fillLayer addAnimation:fade forKey:@"fade"];
        [_lineLayer addAnimation:fade forKey:@"fade"];
    }
}

/// 宽度变化时重新投影已提交的数据和样式。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_renderedSamples && (!CGRectEqualToRect(_renderedPlot, [self plotRect]) ||
        ([_fillLayer isKindOfClass:JHIntervalGeometryLayer.class] && _fillLayer.contentsScale != MAX(1, self.contentScaleFactor)))) {
        [self renderWithDuration:0];
    }
}

/// 使用与区间数据同一套坐标绘制刻度。
- (void)drawRect:(CGRect)rect {
    CGRect plot = _renderedPlot;
    if (!_renderedSamples.count || CGRectIsEmpty(plot)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIColor *color = self.xAndYLineColor;
    CGPoint origin = self.chartOrigin;
    [self drawLineWithContext:context andStarPoint:origin andEndPoint:plot.origin andIsDottedLine:NO andColor:color];
    [self drawLineWithContext:context andStarPoint:origin andEndPoint:CGPointMake(CGRectGetMaxX(plot), origin.y)
             andIsDottedLine:NO andColor:color];
    CGFloat lineHeight = ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight);
    NSUInteger steps = MAX(1, MIN(5, (NSUInteger)(plot.size.height / lineHeight)));
    for (NSUInteger i = 0; i <= steps; i++) {
        double t = i / (double)steps;
        NSString *label = [NSString stringWithFormat:@"%.5g", _yMinimum * (1 - t) + _yMaximum * t];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:label];
        CGPoint position = CGPointMake(origin.x - size.width - 4, origin.y - plot.size.height * t - size.height / 2);
        [self drawText:label andContext:context atPoint:position WithColor:color andFontSize:self.yDescTextFontSize];
    }
    [self drawHorizontalTicks:_renderedLabels origin:origin width:plot.size.width labelOffset:5 position:^CGFloat(NSUInteger index) {
        return [self xAtIndex:index];
    } context:context];
}

/// 区间图统一按类别交付上下界及可用统计量。
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    NSUInteger index = JHChartSlotAtPoint(point, [self plotRect], _renderedSamples.count, NO);
    if (index == NSNotFound) return nil;
    JHIntervalSample *sample = [self sampleAtIndex:index];
    if (!sample) return nil;
    NSMutableDictionary *readings = [@{@"Lower":@(sample.lowerValue), @"Upper":@(sample.upperValue)} mutableCopy];
    if (isfinite(sample.estimate)) readings[_renderedStyle == JHIntervalChartStyleBoxPlot ? @"Median" : @"Estimate"] = @(sample.estimate);
    if (isfinite(sample.lowerQuartile)) readings[@"Q1"] = @(sample.lowerQuartile);
    if (isfinite(sample.upperQuartile)) readings[@"Q3"] = @(sample.upperQuartile);
    return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound
        title:_renderedLabels[index] readings:readings];
}

@end
