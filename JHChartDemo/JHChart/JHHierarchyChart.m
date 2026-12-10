#import "JHHierarchyChart.h"
#import "JHChartRenderingInternal.h"

@implementation JHHierarchyNode

/// 保存叶节点的非负权重。
- (instancetype)initWithTitle:(NSString *)title weight:(double)weight {
    if (!isfinite(weight) || weight < 0) return nil;
    return [self initWithTitle:title weight:weight children:@[]];
}

/// 以子节点之和作为父节点权重，保持两个布局的面积和角度一致。
- (instancetype)initWithTitle:(NSString *)title children:(NSArray<JHHierarchyNode *> *)children {
    double total = 0;
    for (JHHierarchyNode *child in children) {
        if (![child isKindOfClass:JHHierarchyNode.class]) return nil;
        total += child.weight;
        if (!isfinite(total)) return nil;
    }
    return [self initWithTitle:title weight:total children:children];
}

/// 保存不可变节点，布局不修改调用方的树结构。
- (instancetype)initWithTitle:(NSString *)title weight:(double)weight children:(NSArray<JHHierarchyNode *> *)children {
    if ((self = [super init])) {
        _title = [title copy];
        _weight = weight;
        _children = [children copy];
    }
    return self;
}

@end

@interface JHHierarchyRegion : NSObject
@property (nonatomic, strong) JHHierarchyNode *node;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, strong) UIBezierPath *path;
@property (nonatomic) CGRect bounds;
@property (nonatomic) CGPoint labelCenter;
@property (nonatomic) BOOL labelsNode;
@end
@implementation JHHierarchyRegion
@end

/// 权重降序且稳定地排列同级节点，同权重保留输入次序。
static NSArray<JHHierarchyNode *> *JHHierarchyVisibleNodes(NSArray<JHHierarchyNode *> *input) {
    NSMutableArray *visible = [NSMutableArray arrayWithCapacity:input.count];
    for (JHHierarchyNode *node in input) if (node.weight > 0) [visible addObject:node];
    return [visible sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(JHHierarchyNode *a, JHHierarchyNode *b) {
        if (a.weight == b.weight) return NSOrderedSame;
        return a.weight > b.weight ? NSOrderedAscending : NSOrderedDescending;
    }];
}

/// Squarified 排版比较加入节点之前和之后的最差长宽比。
static double JHHierarchyWorstAspect(double side, double sum, double smallest, double largest) {
    if (side <= 0 || smallest <= 0 || sum <= 0) return INFINITY;
    double ratio = (side / sum) * side / sum;
    return fmax(ratio * largest, 1 / (ratio * smallest));
}

/// 以广度遍历求实际展示层数，可在当前屏幕不够再显示一层时提前结束。
static NSUInteger JHHierarchyDepth(NSArray<JHHierarchyNode *> *nodes, NSUInteger limit) {
    NSUInteger depth = 0;
    NSArray<JHHierarchyNode *> *level = nodes;
    while (level.count && depth < limit) {
        depth++;
        NSMutableArray *next = [NSMutableArray array];
        for (JHHierarchyNode *node in level) {
            for (JHHierarchyNode *child in node.children) if (child.weight > 0) [next addObject:child];
        }
        level = next;
    }
    return depth;
}

/// 构造真实的环形扇区路径，使点击和颜色使用完全相同的边界。
static UIBezierPath *JHHierarchySector(CGPoint center, CGFloat inner, CGFloat outer, CGFloat start, CGFloat end) {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path addArcWithCenter:center radius:outer startAngle:start endAngle:end clockwise:YES];
    [path addArcWithCenter:center radius:inner startAngle:end endAngle:start clockwise:NO];
    [path closePath];
    path.usesEvenOddFillRule = YES;
    return path;
}

@interface JHHierarchyChart ()
@property (nonatomic, strong) JHHierarchyNode *renderedRoot;
@property (nonatomic, copy) NSArray<UIColor *> *renderedColors;
@property (nonatomic) JHHierarchyChartStyle renderedStyle;
@property (nonatomic) NSUInteger renderedMaximumDepth;
@property (nonatomic, strong) NSMutableArray<JHHierarchyRegion *> *regions;
@property (nonatomic) CGRect layoutPlot;
@property (nonatomic) CGFloat centerRadius;
@property (nonatomic) CGFloat measuredLabelFontSize;
@property (nonatomic, strong) NSCache<NSString *, NSValue *> *labelSizes;
@property (nonatomic, copy) NSDictionary *labelMeasurementAttributes;
@end

@implementation JHHierarchyChart

/// 以默认主题创建层级图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureHierarchy];
    return self;
}

/// 解档后也应用同样的边距和选择手势。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureHierarchy];
    return self;
}

/// 颜色在同一个顶层分支内保持一致，白色分隔线标明节点边界。
- (void)configureHierarchy {
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    self.contentInsets = UIEdgeInsetsMake(6, 6, 6, 6);
    self.xDescTextFontSize = 10;
    _showsLabels = YES;
    _groupColors = @[[UIColor colorWithRed:0.15 green:0.41 blue:0.66 alpha:1],
                     [UIColor colorWithRed:0.12 green:0.50 blue:0.38 alpha:1],
                     [UIColor colorWithRed:0.70 green:0.40 blue:0.16 alpha:1],
                     [UIColor colorWithRed:0.50 green:0.35 blue:0.65 alpha:1]];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)]];
}

/// 提交同一棵树的展示设置，等待实际布局尺寸后生成路径。
- (void)showAnimation {
    _renderedRoot = _root.weight > 0 ? _root : nil;
    _renderedColors = [_groupColors copy];
    _renderedStyle = _style;
    _renderedMaximumDepth = _maximumDepth;
    _regions = nil;
    [self setNeedsDisplay];
    [self presentChartContent:_renderedRoot != nil];
}

/// 清理已提交的树和路径，保留调用方的输入。
- (void)clear {
    [super clear];
    _renderedRoot = nil;
    _regions = nil;
    _centerRadius = 0;
    [self setNeedsDisplay];
}

/// 将外观、原始节点和命中形状保存在同一个绘制单元。
- (void)appendRegionForNode:(JHHierarchyNode *)node path:(UIBezierPath *)path bounds:(CGRect)bounds color:(UIColor *)color
                 labelCenter:(CGPoint)position showsLabel:(BOOL)showsLabel {
    JHHierarchyRegion *region = [JHHierarchyRegion new];
    region.node = node;
    region.path = path;
    region.bounds = bounds;
    region.color = color;
    region.labelCenter = position;
    region.labelsNode = showsLabel;
    [_regions addObject:region];
}

/// 没有自定义颜色时顶层分组也会显示，后代复用同一颜色。
- (UIColor *)colorForGroup:(NSUInteger)index {
    if (!_renderedColors.count) return [UIColor colorWithRed:0.15 green:0.41 blue:0.66 alpha:1];
    return _renderedColors[index % _renderedColors.count];
}

/// 按屏幕尺寸重建布局。绘制与点击共用这些路径。
- (void)updateLayout {
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    if (_regions && CGRectEqualToRect(plot, _layoutPlot)) return;
    _layoutPlot = plot;
    _regions = [NSMutableArray array];
    _centerRadius = 0;
    if (!_renderedRoot || plot.size.width <= 0 || plot.size.height <= 0) return;
    self.chartOrigin = CGPointMake(CGRectGetMidX(plot), CGRectGetMidY(plot));
    NSArray *nodes = _renderedRoot.children.count ? JHHierarchyVisibleNodes(_renderedRoot.children) : @[_renderedRoot];
    NSUInteger limit = _renderedMaximumDepth ?: NSUIntegerMax;
    if (_renderedStyle == JHHierarchyChartStyleTreemap) {
        [self arrangeTreemap:nodes total:_renderedRoot.weight plot:plot depth:limit inheritedColor:nil];
    } else {
        CGFloat radius = MIN(plot.size.width, plot.size.height) / 2;
        _centerRadius = radius * 0.23;
        NSUInteger layers = JHHierarchyDepth(nodes, MIN(limit, (NSUInteger)MAX(1, floor((radius - _centerRadius) / 2))));
        if (!layers) return;
        [self arrangeSunburst:nodes total:_renderedRoot.weight start:-M_PI_2 end:M_PI * 1.5
                       inner:_centerRadius ringWidth:(radius - _centerRadius) / layers depth:layers inheritedColor:nil];
    }
}

/// 将同级矩形分成若干条，加入下一个节点会使长宽比恶化时封闭该条。
- (void)arrangeTreemap:(NSArray<JHHierarchyNode *> *)nodes total:(double)total plot:(CGRect)plot
                 depth:(NSUInteger)depth inheritedColor:(UIColor *)inheritedColor {
    double area = plot.size.width * plot.size.height;
    CGRect remaining = plot;
    for (NSUInteger start = 0; start < nodes.count && !CGRectIsEmpty(remaining);) {
        BOOL vertical = remaining.size.width >= remaining.size.height;
        double side = vertical ? remaining.size.height : remaining.size.width;
        double largest = nodes[start].weight / total * area;
        double rowArea = largest, smallest = largest;
        NSUInteger end = start + 1;
        while (end < nodes.count) {
            double next = nodes[end].weight / total * area;
            if (JHHierarchyWorstAspect(side, rowArea + next, next, largest) >
                JHHierarchyWorstAspect(side, rowArea, smallest, largest)) break;
            rowArea += next;
            smallest = next;
            end++;
        }
        CGFloat extent = vertical ? remaining.size.width : remaining.size.height;
        CGFloat thickness = end == nodes.count ? extent : MIN(extent, rowArea / side);
        if (thickness > 0 && rowArea > 0) {
            CGFloat offset = 0;
            for (NSUInteger i = start; i < end; i++) {
                JHHierarchyNode *node = nodes[i];
                double nodeArea = node.weight / total * area;
                CGFloat length = i + 1 == end ? side - offset : MIN(side - offset, side * nodeArea / rowArea);
                CGRect cell = vertical ? CGRectMake(remaining.origin.x, remaining.origin.y + offset, thickness, length)
                                       : CGRectMake(remaining.origin.x + offset, remaining.origin.y, length, thickness);
                offset += length;
                if (CGRectIsEmpty(cell)) continue;
                UIColor *color = inheritedColor ?: [self colorForGroup:i];
                BOOL expands = depth > 1 && node.children.count && cell.size.width > 3 && cell.size.height > 3;
                CGPoint label = CGPointMake(CGRectGetMidX(cell), CGRectGetMidY(cell));
                [self appendRegionForNode:node path:nil bounds:cell color:color labelCenter:label showsLabel:!expands];
                if (expands) {
                    [self arrangeTreemap:JHHierarchyVisibleNodes(node.children) total:node.weight plot:CGRectInset(cell, 1, 1)
                                   depth:depth - 1 inheritedColor:color];
                }
            }
        }
        if (vertical) {
            remaining.origin.x += thickness;
            remaining.size.width -= thickness;
        } else {
            remaining.origin.y += thickness;
            remaining.size.height -= thickness;
        }
        start = end;
    }
}

/// 将每个节点的后代限制在父节点的角区间内，并向外增加一层。
- (void)arrangeSunburst:(NSArray<JHHierarchyNode *> *)nodes total:(double)total start:(CGFloat)start end:(CGFloat)end
                 inner:(CGFloat)inner ringWidth:(CGFloat)width depth:(NSUInteger)depth inheritedColor:(UIColor *)inheritedColor {
    CGPoint center = self.chartOrigin;
    CGFloat angle = start;
    for (NSUInteger i = 0; i < nodes.count; i++) {
        JHHierarchyNode *node = nodes[i];
        CGFloat next = i + 1 == nodes.count ? end : MIN(end, angle + (end - start) * (node.weight / total));
        if (next <= angle) continue;
        UIColor *color = inheritedColor ?: [self colorForGroup:i];
        CGFloat midAngle = (angle + next) / 2, labelRadius = inner + width / 2;
        CGPoint label = CGPointMake(center.x + labelRadius * cos(midAngle), center.y + labelRadius * sin(midAngle));
        UIBezierPath *sector = JHHierarchySector(center, inner, inner + width, angle, next);
        [self appendRegionForNode:node path:sector bounds:sector.bounds color:color labelCenter:label showsLabel:YES];
        if (depth > 1 && node.children.count) {
            [self arrangeSunburst:JHHierarchyVisibleNodes(node.children) total:node.weight start:angle end:next
                           inner:inner + width ringWidth:width depth:depth - 1 inheritedColor:color];
        }
        angle = next;
    }
}

/// 从画面最上层向内查找命中的节点。
- (JHHierarchyNode *)nodeAtPoint:(CGPoint)point {
    [self updateLayout];
    CGRect location = (CGRect){point, CGSizeZero};
    for (JHHierarchyRegion *region in _regions.reverseObjectEnumerator) {
        if (CGRectContainsRect(region.bounds, location) && (!region.path || [region.path containsPoint:point])) return region.node;
    }
    if (_centerRadius > 0 && hypot(point.x - self.chartOrigin.x, point.y - self.chartOrigin.y) < _centerRadius) return _renderedRoot;
    return nil;
}

/// 仅在命中有效节点时通知代理。
- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    JHHierarchyNode *node = [self nodeAtPoint:[recognizer locationInView:self]];
    id<JHHierarchyChartDelegate> delegate = self.delegate;
    if (node && [delegate respondsToSelector:@selector(hierarchyChart:didSelectNode:)]) {
        [delegate hierarchyChart:self didSelectNode:node];
    }
}

/// 绘制矩形或扇区，空间不足的节点保留可点击区域。
- (void)drawRect:(CGRect)rect {
    [self updateLayout];
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (_showsLabels) [self prepareLabelMeasurement];
    [self.backgroundColor setStroke];
    CGContextSetLineWidth(context, 0.7);
    for (JHHierarchyRegion *region in _regions) {
        [region.color setFill];
        if (region.path) {
            CGContextAddPath(context, region.path.CGPath);
            CGContextDrawPath(context, kCGPathEOFillStroke);
        } else {
            CGContextFillRect(context, region.bounds);
            CGContextStrokeRect(context, region.bounds);
        }
        if (_showsLabels && region.labelsNode) [self drawRegionLabel:region context:context];
    }
    if (_showsLabels && _centerRadius > 0) {
        NSString *title = _renderedRoot.title;
        CGSize size = [self sizeForHierarchyLabel:title];
        if (hypot(size.width, size.height) < _centerRadius * 2) {
            CGPoint point = CGPointMake(self.chartOrigin.x - size.width / 2, self.chartOrigin.y - size.height / 2);
            [self drawText:title andContext:context atPoint:point WithColor:self.xAndYLineColor andFontSize:self.xDescTextFontSize];
        }
    }
}

/// 标签的测量只在字号或文字变化时重做，树更新和视口尺寸变化继续复用。
- (void)prepareLabelMeasurement {
    if (_labelSizes && _measuredLabelFontSize == self.xDescTextFontSize) return;
    _labelSizes = [NSCache new];
    _labelSizes.countLimit = 2048;
    _labelSizes.totalCostLimit = 192 * 1024;
    _measuredLabelFontSize = self.xDescTextFontSize;
    _labelMeasurementAttributes = @{NSFontAttributeName:[UIFont systemFontOfSize:_measuredLabelFontSize]};
}

/// 测量结果与节点所在矩形或扇区无关。
- (CGSize)sizeForHierarchyLabel:(NSString *)title {
    title = title ?: @"(null)";
    NSValue *cached = [_labelSizes objectForKey:title];
    if (cached) return cached.CGSizeValue;
    CGSize size = [title boundingRectWithSize:XORYLINEMAXSIZE
                                      options:NSStringDrawingUsesFontLeading | NSStringDrawingUsesLineFragmentOrigin |
                                              NSStringDrawingTruncatesLastVisibleLine
                                   attributes:_labelMeasurementAttributes context:nil].size;
    [_labelSizes setObject:[NSValue valueWithCGSize:size] forKey:title cost:sizeof(CGSize) + title.length * sizeof(unichar)];
    return size;
}

/// 只有文字矩形完整落在节点内时才绘制，避免覆盖相邻的窄扇区。
- (void)drawRegionLabel:(JHHierarchyRegion *)region context:(CGContextRef)context {
    NSString *title = region.node.title;
    CGFloat fontSize = self.xDescTextFontSize;
    CGSize size = [self sizeForHierarchyLabel:title];
    CGRect label = CGRectMake(region.labelCenter.x - size.width / 2, region.labelCenter.y - size.height / 2, size.width, size.height);
    if (!CGRectContainsRect(region.bounds, label)) return;
    if (region.path) {
        CGPoint corners[] = {label.origin, CGPointMake(CGRectGetMaxX(label), label.origin.y),
                             CGPointMake(label.origin.x, CGRectGetMaxY(label)), CGPointMake(CGRectGetMaxX(label), CGRectGetMaxY(label))};
        for (NSUInteger i = 0; i < 4; i++) if (![region.path containsPoint:corners[i]]) return;
    }
    [self drawText:title andContext:context atPoint:label.origin WithColor:UIColor.whiteColor andFontSize:fontSize];
}

@end
