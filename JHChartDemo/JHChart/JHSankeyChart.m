#import "JHSankeyChart.h"
#import "JHChartRenderingInternal.h"

@implementation JHSankeyLink

/// 保存原始端点索引和值，过滤无法绘制的连线。
- (instancetype)initWithSourceIndex:(NSUInteger)sourceIndex targetIndex:(NSUInteger)targetIndex value:(double)value {
    if (sourceIndex == targetIndex || !isfinite(value) || value <= 0) return nil;
    if ((self = [super init])) {
        _sourceIndex = sourceIndex;
        _targetIndex = targetIndex;
        _value = value;
    }
    return self;
}

@end

@interface JHSankeyPlacement : NSObject
@property (nonatomic, strong) NSMutableArray<NSNumber *> *inputs;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *outputs;
@property (nonatomic) double flowIn;
@property (nonatomic) double flowOut;
@property (nonatomic) NSUInteger depth;
@property (nonatomic) CGRect frame;
@end

@implementation JHSankeyPlacement

/// 为每个节点建立独立的前后邻接表。
- (instancetype)init {
    if ((self = [super init])) {
        _inputs = [NSMutableArray array];
        _outputs = [NSMutableArray array];
        _frame = CGRectNull;
    }
    return self;
}

@end

typedef struct {
    CGPathRef path;
    CGRect bounds;
    CGColorRef color;
} JHSankeyRibbonPaint;

typedef struct {
    CGRect frame;
    CGImageRef image;
} JHSankeyRibbonTile;

/// 扩展 sRGB 的常规分量可安全混合，宽色域或超出常规范围的颜色保留矢量绘制。
static BOOL JHSankeyColorFitsSRGB(CGColorRef color) API_AVAILABLE(ios(10.0)) {
    CGColorSpaceRef space = CGColorGetColorSpace(color);
    if (!space || CGColorSpaceGetModel(space) == kCGColorSpaceModelPattern) return NO;
    if (CGColorSpaceIsWideGamutRGB(space)) {
        CFStringRef name = CGColorSpaceCopyName(space);
        BOOL extendedSRGB = name && (CFEqual(name, kCGColorSpaceExtendedSRGB) || CFEqual(name, kCGColorSpaceExtendedLinearSRGB));
        if (name) CFRelease(name);
        if (!extendedSRGB) return NO;
    }
    const CGFloat *components = CGColorGetComponents(color);
    for (size_t i = 0; i + 1 < CGColorGetNumberOfComponents(color); i++) {
        if (components[i] < 0 || components[i] > 1) return NO;
    }
    return YES;
}

/// 用各条连带的原始顺序绘制一个像素对齐的条带。
static CGImageRef JHSankeyCreateTile(CGRect frame, CGFloat scale, CGColorSpaceRef space,
                                    const JHSankeyRibbonPaint *ribbons, NSUInteger count) CF_RETURNS_RETAINED {
    size_t width = (size_t)round(frame.size.width * scale);
    size_t height = (size_t)round(frame.size.height * scale);
    CGContextRef bitmap = CGBitmapContextCreate(NULL, width, height, 8, 0, space, kCGImageAlphaPremultipliedLast);
    if (!bitmap) return NULL;
    CGContextTranslateCTM(bitmap, 0, height);
    CGContextScaleCTM(bitmap, scale, -scale);
    CGContextTranslateCTM(bitmap, -CGRectGetMinX(frame), -CGRectGetMinY(frame));
    CGRect padded = CGRectInset(frame, -1 / scale, -1 / scale);
    for (NSUInteger i = 0; i < count; i++) {
        const JHSankeyRibbonPaint *ribbon = &ribbons[i];
        if (!CGRectIntersectsRect(padded, ribbon->bounds)) continue;
        CGContextSetFillColorWithColor(bitmap, ribbon->color);
        CGContextAddPath(bitmap, ribbon->path);
        CGContextFillPath(bitmap);
    }
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    return image;
}

@interface JHSankeyChart ()
@property (nonatomic, readwrite) JHSankeyLayoutError layoutError;
@property (nonatomic, copy) NSArray<NSString *> *renderedTitles;
@property (nonatomic, copy) NSArray<JHSankeyLink *> *renderedLinks;
@property (nonatomic, copy) NSArray<UIColor *> *renderedColors;
@property (nonatomic, copy) NSArray<JHSankeyPlacement *> *placements;
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *columns;
@property (nonatomic, copy) NSArray<UIBezierPath *> *ribbons;
@property (nonatomic, copy) NSData *ribbonBounds;
@property (nonatomic) double maxFlow;
@property (nonatomic) CGRect renderedPlot;
- (BOOL)drawRibbonTilesWithPalette:(NSArray *)palette context:(CGContextRef)context API_AVAILABLE(ios(10.0));
@end

@implementation JHSankeyChart

/// 初始化程序创建的桑基图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureSankey];
    return self;
}

/// 归档后的桑基图同样支持缩放布局和点击。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureSankey];
    return self;
}

/// 为首末节点标题预留外侧空间，节点和连线共用主题色。
- (void)configureSankey {
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    self.contentInsets = UIEdgeInsetsMake(10, 60, 10, 60);
    self.xDescTextFontSize = 10;
    _nodeColors = @[[UIColor colorWithRed:0.15 green:0.42 blue:0.69 alpha:1],
                    [UIColor colorWithRed:0.10 green:0.50 blue:0.37 alpha:1],
                    [UIColor colorWithRed:0.73 green:0.43 blue:0.20 alpha:1],
                    [UIColor colorWithRed:0.49 green:0.35 blue:0.61 alpha:1]];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)]];
}

/// 清理布局与错误状态，保留下一次可提交的原始输入。
- (void)clear {
    [super clear];
    _layoutError = JHSankeyLayoutErrorNone;
    _renderedTitles = nil;
    _renderedLinks = nil;
    _renderedColors = nil;
    _placements = nil;
    _columns = nil;
    _ribbons = nil;
    _ribbonBounds = nil;
    [self setNeedsDisplay];
}

/// 按输入位置建立边表，统一以最大单笔流量为单位，防止计算总流量时溢出。
- (void)showAnimation {
    if (_columns && _nodeTitles.count == _renderedTitles.count && [_renderedLinks isEqualToArray:_links]) {
        [self updateRenderedAppearance];
        [self presentChartContent:_renderedLinks.count > 0];
        return;
    }
    [self clear];
    if (!_links.count) return;
    NSUInteger count = _nodeTitles.count;
    NSMutableArray<JHSankeyPlacement *> *placements = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) [placements addObject:[JHSankeyPlacement new]];
    double maxFlow = 0;
    for (JHSankeyLink *link in _links) {
        if (![link isKindOfClass:JHSankeyLink.class] || link.sourceIndex >= count || link.targetIndex >= count) {
            _layoutError = JHSankeyLayoutErrorInvalidLink;
            return;
        }
        maxFlow = fmax(maxFlow, link.value);
    }
    for (NSUInteger i = 0; i < _links.count; i++) {
        JHSankeyLink *link = _links[i];
        JHSankeyPlacement *source = placements[link.sourceIndex], *target = placements[link.targetIndex];
        [source.outputs addObject:@(i)];
        [target.inputs addObject:@(i)];
        source.flowOut += link.value / maxFlow;
        target.flowIn += link.value / maxFlow;
    }
    NSArray *columns = [self columnsForPlacements:placements];
    if (!columns) {
        _layoutError = JHSankeyLayoutErrorCycle;
        return;
    }
    _maxFlow = maxFlow;
    _renderedLinks = [_links copy];
    _placements = placements;
    _columns = columns;
    [self updateRenderedAppearance];
    [self presentChartContent:_renderedLinks.count > 0];
}

/// 标签或颜色变化时继续使用已经排版的连带路径。
- (void)updateRenderedAppearance {
    _renderedTitles = [_nodeTitles copy];
    _renderedColors = [_nodeColors copy];
    [self setNeedsDisplay];
}

/// 拓扑遍历得出各节点的最早层级，并将终点放在最右一列。
- (NSArray<NSArray<NSNumber *> *> *)columnsForPlacements:(NSArray<JHSankeyPlacement *> *)placements {
    NSUInteger count = placements.count, visitedCount = 0, activeCount = 0, deepest = 0;
    NSMutableData *data = [NSMutableData dataWithLength:count * sizeof(NSUInteger)];
    NSUInteger *inDegree = data.mutableBytes;
    NSMutableArray<NSNumber *> *ready = [NSMutableArray array];
    for (NSUInteger i = 0; i < count; i++) {
        JHSankeyPlacement *node = placements[i];
        if (!node.inputs.count && !node.outputs.count) continue;
        inDegree[i] = node.inputs.count;
        if (!inDegree[i]) [ready addObject:@(i)];
        activeCount++;
    }
    for (NSUInteger head = 0; head < ready.count; head++) {
        JHSankeyPlacement *source = placements[ready[head].unsignedIntegerValue];
        visitedCount++;
        deepest = MAX(deepest, source.depth);
        for (NSNumber *edge in source.outputs) {
            NSUInteger targetIndex = _links[edge.unsignedIntegerValue].targetIndex;
            JHSankeyPlacement *target = placements[targetIndex];
            target.depth = MAX(target.depth, source.depth + 1);
            if (--inDegree[targetIndex] == 0) [ready addObject:@(targetIndex)];
        }
    }
    if (visitedCount != activeCount) return nil;
    NSMutableArray<NSMutableArray<NSNumber *> *> *columns = [NSMutableArray arrayWithCapacity:deepest + 1];
    for (NSUInteger i = 0; i <= deepest; i++) [columns addObject:[NSMutableArray array]];
    for (NSUInteger i = 0; i < count; i++) {
        JHSankeyPlacement *node = placements[i];
        if (node.inputs.count || node.outputs.count) [columns[node.outputs.count ? node.depth : deepest] addObject:@(i)];
    }
    return columns;
}

/// 让不同列共享同一流量尺度，短列垂直居中，横向根据实际空间留出标题。
- (CGRect)plotRect {
    CGFloat width = CGRectGetWidth(self.bounds);
    UIEdgeInsets insets = self.contentInsets;
    insets.left = MIN(insets.left, width / 4);
    insets.right = MIN(insets.right, width / 4);
    return UIEdgeInsetsInsetRect(self.bounds, insets);
}

/// 放置节点并为每条连线预留与流量成正比的端点高度。
- (void)updateLayout {
    CGRect plot = [self plotRect];
    if (_ribbons && CGRectEqualToRect(plot, _renderedPlot)) return;
    _renderedPlot = plot;
    _ribbons = @[];
    _ribbonBounds = nil;
    for (JHSankeyPlacement *node in _placements) node.frame = CGRectNull;
    if (!_columns.count || plot.size.width <= 0 || plot.size.height <= 0) return;
    NSUInteger biggest = 1;
    for (NSArray *column in _columns) biggest = MAX(biggest, column.count);
    CGFloat gap = biggest > 1 ? MIN(10, plot.size.height * 0.35 / (biggest - 1)) : 0;
    CGFloat columnWidth = plot.size.width / _columns.count;
    CGFloat nodeWidth = MIN(15, columnWidth * 0.55);
    double scale = DBL_MAX;
    for (NSArray<NSNumber *> *column in _columns) {
        double total = 0;
        for (NSNumber *index in column) {
            JHSankeyPlacement *node = _placements[index.unsignedIntegerValue];
            total += fmax(node.flowIn, node.flowOut);
        }
        if (total > 0) scale = fmin(scale, (plot.size.height - gap * (column.count - 1)) / total);
    }
    for (NSUInteger layer = 0; layer < _columns.count; layer++) {
        NSArray<NSNumber *> *column = _columns[layer];
        if (!column.count) continue;
        CGFloat height = gap * (column.count - 1);
        for (NSNumber *index in column) {
            JHSankeyPlacement *node = _placements[index.unsignedIntegerValue];
            height += fmax(node.flowIn, node.flowOut) * scale;
        }
        CGFloat x = plot.origin.x + layer * (plot.size.width - nodeWidth) / (_columns.count - 1);
        CGFloat y = CGRectGetMidY(plot) - height / 2;
        for (NSNumber *index in column) {
            JHSankeyPlacement *node = _placements[index.unsignedIntegerValue];
            CGFloat size = fmax(node.flowIn, node.flowOut) * scale;
            node.frame = CGRectMake(x, y, nodeWidth, size);
            y += size + gap;
        }
    }
    [self buildRibbonsWithScale:scale];
}

/// 连带端点在节点内按对侧的纵坐标排列，避免同一节点的连带相互交叉。
- (void)buildRibbonsWithScale:(double)scale {
    NSUInteger count = _renderedLinks.count;
    NSMutableData *positions = [NSMutableData dataWithLength:count * sizeof(CGPoint)];
    CGPoint *y = positions.mutableBytes;
    for (JHSankeyPlacement *node in _placements) {
        NSArray<NSNumber *> *outputs = [node.outputs sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
            return [self compareLink:a to:b outgoing:YES];
        }];
        NSArray<NSNumber *> *inputs = [node.inputs sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
            return [self compareLink:a to:b outgoing:NO];
        }];
        CGFloat outgoing = CGRectGetMidY(node.frame) - node.flowOut * scale / 2;
        for (NSNumber *edge in outputs) {
            NSUInteger i = edge.unsignedIntegerValue;
            y[i].x = outgoing;
            outgoing += _renderedLinks[i].value / _maxFlow * scale;
        }
        CGFloat incoming = CGRectGetMidY(node.frame) - node.flowIn * scale / 2;
        for (NSNumber *edge in inputs) {
            NSUInteger i = edge.unsignedIntegerValue;
            y[i].y = incoming;
            incoming += _renderedLinks[i].value / _maxFlow * scale;
        }
    }
    NSMutableArray<UIBezierPath *> *paths = [NSMutableArray arrayWithCapacity:count];
    NSMutableData *bounds = [NSMutableData dataWithLength:count * sizeof(CGRect)];
    CGRect *frames = bounds.mutableBytes;
    for (NSUInteger i = 0; i < count; i++) {
        JHSankeyLink *link = _renderedLinks[i];
        CGFloat left = CGRectGetMaxX(_placements[link.sourceIndex].frame), right = CGRectGetMinX(_placements[link.targetIndex].frame);
        CGFloat mid = (left + right) / 2, thickness = link.value / _maxFlow * scale;
        UIBezierPath *path = [UIBezierPath bezierPath];
        [path moveToPoint:CGPointMake(left, y[i].x)];
        [path addCurveToPoint:CGPointMake(right, y[i].y) controlPoint1:CGPointMake(mid, y[i].x)
                 controlPoint2:CGPointMake(mid, y[i].y)];
        [path addLineToPoint:CGPointMake(right, y[i].y + thickness)];
        [path addCurveToPoint:CGPointMake(left, y[i].x + thickness) controlPoint1:CGPointMake(mid, y[i].y + thickness)
                 controlPoint2:CGPointMake(mid, y[i].x + thickness)];
        [path closePath];
        [paths addObject:path];
        frames[i] = path.bounds;
    }
    _ribbons = paths;
    _ribbonBounds = bounds;
}

/// 双向邻接表按对应节点中心排序，纵坐标相同时保留原始边顺序。
- (NSComparisonResult)compareLink:(NSNumber *)a to:(NSNumber *)b outgoing:(BOOL)outgoing {
    JHSankeyLink *one = _renderedLinks[a.unsignedIntegerValue], *two = _renderedLinks[b.unsignedIntegerValue];
    CGFloat first = CGRectGetMidY(_placements[outgoing ? one.targetIndex : one.sourceIndex].frame);
    CGFloat second = CGRectGetMidY(_placements[outgoing ? two.targetIndex : two.sourceIndex].frame);
    return first == second ? NSOrderedSame : (first < second ? NSOrderedAscending : NSOrderedDescending);
}

/// 返还原始节点索引，而非布局后的列内位置。
- (NSUInteger)nodeIndexAtPoint:(CGPoint)point {
    [self updateLayout];
    for (NSUInteger i = 0; i < _placements.count; i++) {
        if (CGRectContainsPoint(_placements[i].frame, point)) return i;
    }
    return NSNotFound;
}

/// 相交处返回最上方的连带，以绘制顺序为准。
- (NSUInteger)linkIndexAtPoint:(CGPoint)point {
    [self updateLayout];
    const CGRect *bounds = _ribbonBounds.bytes;
    CGRect location = (CGRect){point, CGSizeZero};
    for (NSUInteger i = _ribbons.count; i > 0; i--) {
        if (CGRectContainsRect(bounds[i - 1], location) && [_ribbons[i - 1] containsPoint:point]) return i - 1;
    }
    return NSNotFound;
}

/// 节点优先响应点击，连带返回调用方提交时的链接索引。
- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    CGPoint point = [recognizer locationInView:self];
    NSUInteger node = [self nodeIndexAtPoint:point];
    id<JHSankeyChartDelegate> delegate = self.delegate;
    if (node != NSNotFound) {
        if ([delegate respondsToSelector:@selector(sankeyChart:didSelectNodeAtIndex:)]) [delegate sankeyChart:self didSelectNodeAtIndex:node];
        return;
    }
    NSUInteger edge = [self linkIndexAtPoint:point];
    if (edge != NSNotFound && [delegate respondsToSelector:@selector(sankeyChart:didSelectLink:index:)]) {
        [delegate sankeyChart:self didSelectLink:_renderedLinks[edge] index:edge];
    }
}

/// 只在密集连带且设备像素对齐时并行绘制分块，任一分块分配失败时回退到矢量绘制。
- (BOOL)drawRibbonTilesWithPalette:(NSArray *)palette context:(CGContextRef)context {
    NSUInteger ribbonCount = _ribbons.count;
    NSUInteger workers = MIN(4, NSProcessInfo.processInfo.activeProcessorCount);
    NSUInteger paletteCount = palette.count;
    if (ribbonCount < 512 || workers < 2 || !paletteCount) return NO;
    CGAffineTransform device = CGContextGetCTM(context);
    CGFloat scale = device.a;
    if (scale <= 0 || device.b != 0 || device.c != 0 || fabs(device.d) != scale ||
        fabs(device.tx - round(device.tx)) > 0.001 || fabs(device.ty - round(device.ty)) > 0.001) return NO;
    CGRect plot = CGRectIntersection(_renderedPlot, self.bounds);
    CGRect pixels = CGRectIntegral(CGRectApplyAffineTransform(plot, CGAffineTransformMakeScale(scale, scale)));
    if (CGRectIsEmpty(pixels) || pixels.size.width < workers || pixels.size.width * pixels.size.height > 2097152) return NO;

    for (id color in palette) {
        if (!JHSankeyColorFitsSRGB((__bridge CGColorRef)color)) return NO;
    }
    CGColorSpaceRef space = CGBitmapContextGetColorSpace(context);
    if (space) {
        if (CGColorSpaceGetModel(space) != kCGColorSpaceModelRGB) return NO;
        CGColorSpaceRetain(space);
    } else {
        // UIView 的图层录制上下文不暴露目标色域，标准色沿用 sRGB 混合。
        space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        if (!space) return NO;
    }
    __attribute__((objc_precise_lifetime)) NSArray *paintColors = palette;
    __attribute__((objc_precise_lifetime)) NSMutableData *batch = [NSMutableData dataWithLength:ribbonCount * sizeof(JHSankeyRibbonPaint)];
    JHSankeyRibbonPaint *ribbons = batch.mutableBytes;
    const CGRect *bounds = _ribbonBounds.bytes;
    for (NSUInteger i = 0; i < ribbonCount; i++) {
        NSUInteger index = _renderedLinks[i].sourceIndex % paletteCount;
        ribbons[i] = (JHSankeyRibbonPaint){_ribbons[i].CGPath, bounds[i], (__bridge CGColorRef)paintColors[index]};
    }
    JHSankeyRibbonTile tiles[4] = {0};
    JHSankeyRibbonTile *tileData = tiles;
    dispatch_apply(workers, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t tileIndex) {
        CGFloat left = floor(pixels.size.width * tileIndex / workers);
        CGFloat right = floor(pixels.size.width * (tileIndex + 1) / workers);
        CGRect frame = CGRectMake((pixels.origin.x + left) / scale, pixels.origin.y / scale,
                                  (right - left) / scale, pixels.size.height / scale);
        tileData[tileIndex].frame = frame;
        tileData[tileIndex].image = JHSankeyCreateTile(frame, scale, space, ribbons, ribbonCount);
    });
    CGColorSpaceRelease(space);
    BOOL painted = YES;
    for (NSUInteger i = 0; i < workers; i++) if (!tiles[i].image) painted = NO;
    for (NSUInteger i = 0; i < workers; i++) {
        if (!tiles[i].image) continue;
        if (painted) {
            CGRect frame = tiles[i].frame;
            CGContextSaveGState(context);
            CGContextTranslateCTM(context, CGRectGetMinX(frame), CGRectGetMaxY(frame));
            CGContextScaleCTM(context, 1, -1);
            CGContextSetInterpolationQuality(context, kCGInterpolationNone);
            CGContextDrawImage(context, (CGRect){CGPointZero, frame.size}, tiles[i].image);
            CGContextRestoreGState(context);
        }
        CGImageRelease(tiles[i].image);
    }
    return painted;
}

/// 柔化连带颜色并在连带上方绘制对应节点。
- (void)drawRect:(CGRect)rect {
    [self updateLayout];
    CGContextRef context = UIGraphicsGetCurrentContext();
    NSUInteger paletteCount = MAX(_renderedColors.count, 1u);
    NSMutableArray *palette = [NSMutableArray arrayWithCapacity:paletteCount];
    for (NSUInteger i = 0; i < paletteCount; i++) {
        UIColor *color = [[self colorForNode:i] colorWithAlphaComponent:0.38];
        [palette addObject:(__bridge id)color.CGColor];
    }
    BOOL usedTiles = NO;
    if (@available(iOS 10.0, *)) usedTiles = [self drawRibbonTilesWithPalette:palette context:context];
    if (!usedTiles) {
        for (NSUInteger i = 0; i < _ribbons.count; i++) {
            NSUInteger index = _renderedLinks[i].sourceIndex % paletteCount;
            CGContextSetFillColorWithColor(context, (__bridge CGColorRef)palette[index]);
            CGContextAddPath(context, _ribbons[i].CGPath);
            CGContextFillPath(context);
        }
    }
    for (NSUInteger i = 0; i < _placements.count; i++) {
        CGRect node = _placements[i].frame;
        if (CGRectIsEmpty(node)) continue;
        CGContextSetFillColorWithColor(context, [self colorForNode:i].CGColor);
        CGContextFillRect(context, node);
        NSString *title = _renderedTitles[i];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.xDescTextFontSize aimString:title];
        if (size.height > node.size.height + 6) continue;
        CGFloat x = CGRectGetMidX(node) < CGRectGetMidX(_renderedPlot) ? CGRectGetMinX(node) - size.width - 4 : CGRectGetMaxX(node) + 4;
        x = MAX(CGRectGetMinX(self.bounds), MIN(CGRectGetMaxX(self.bounds) - size.width, x));
        [self drawText:title andContext:context atPoint:CGPointMake(x, CGRectGetMidY(node) - size.height / 2)
             WithColor:self.xAndYLineColor andFontSize:self.xDescTextFontSize];
    }
}

/// 按原始节点索引取配色，没有调色板时使用统一的主题蓝色。
- (UIColor *)colorForNode:(NSUInteger)index {
    return _renderedColors.count ? _renderedColors[index % _renderedColors.count] : [UIColor colorWithRed:0.15 green:0.42 blue:0.69 alpha:1];
}

@end
