#import "JHSankeyChart.h"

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

@interface JHSankeyChart ()
@property (nonatomic, readwrite) JHSankeyLayoutError layoutError;
@property (nonatomic, copy) NSArray<NSString *> *renderedTitles;
@property (nonatomic, copy) NSArray<JHSankeyLink *> *renderedLinks;
@property (nonatomic, copy) NSArray<UIColor *> *renderedColors;
@property (nonatomic, copy) NSArray<JHSankeyPlacement *> *placements;
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *columns;
@property (nonatomic, copy) NSArray<UIBezierPath *> *ribbons;
@property (nonatomic) double maxFlow;
@property (nonatomic) CGRect renderedPlot;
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
    _layoutError = JHSankeyLayoutErrorNone;
    _renderedTitles = nil;
    _renderedLinks = nil;
    _renderedColors = nil;
    _placements = nil;
    _columns = nil;
    _ribbons = nil;
    [self setNeedsDisplay];
}

/// 按输入位置建立边表，统一以最大单笔流量为单位，防止计算总流量时溢出。
- (void)showAnimation {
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
    _renderedTitles = [_nodeTitles copy];
    _renderedLinks = [_links copy];
    _renderedColors = [_nodeColors copy];
    _placements = placements;
    _columns = columns;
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
    }
    _ribbons = paths;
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
    for (NSUInteger i = _ribbons.count; i > 0; i--) {
        if ([_ribbons[i - 1] containsPoint:point]) return i - 1;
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

/// 柔化连带颜色并在连带上方绘制对应节点。
- (void)drawRect:(CGRect)rect {
    [self updateLayout];
    CGContextRef context = UIGraphicsGetCurrentContext();
    for (NSUInteger i = 0; i < _ribbons.count; i++) {
        [[[self colorForNode:_renderedLinks[i].sourceIndex] colorWithAlphaComponent:0.38] setFill];
        [_ribbons[i] fill];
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
