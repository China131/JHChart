#import "JHNetworkChart.h"
#import "JHChartRenderingInternal.h"

static const NSUInteger JHNetworkDenseEdgeCount = 2000;
static const CGFloat JHNetworkNodeRadius = 4.5;
static const CGFloat JHNetworkSelectedRadius = 7;

@implementation JHNetworkLink

/// Store the original node indexes and validate them during layout.
- (instancetype)initWithSourceIndex:(NSUInteger)sourceIndex targetIndex:(NSUInteger)targetIndex {
    if (!(self = [super init])) return nil;
    _sourceIndex = sourceIndex;
    _targetIndex = targetIndex;
    return self;
}
@end

@interface JHNetworkChart ()
@property (nonatomic, copy) NSArray<NSString *> *displayTitles;
@property (nonatomic, copy) NSArray<JHNetworkLink *> *displayLinks;
@property (nonatomic, strong) NSData *positions;
@property (nonatomic, copy) NSArray<NSValue *> *submittedNodePositions;
@property (nonatomic) JHNetworkLayout submittedLayout;
@property (nonatomic) CGFloat magnification;
@property (nonatomic) CGPoint translation;
@property (nonatomic) CGPoint panOrigin;
@property (nonatomic) CGFloat pinchOrigin;
@property (nonatomic) CGPoint pinchWorldAnchor;
@property (nonatomic) NSUInteger selectedNode;
@property (nonatomic, strong) UIImage *overviewImage;
@property (nonatomic) CGSize overviewSize;
@property (nonatomic) BOOL navigating;
@end

@implementation JHNetworkChart

/// Initialize the viewport and touch handling, clipping nodes outside the canvas.
- (void)configureNetwork {
    _magnification = 1;
    _selectedNode = NSNotFound;
    _showsLabels = YES;
    self.contentMode = UIViewContentModeRedraw;
    self.clipsToBounds = YES;
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panNetwork:)];
    pan.maximumNumberOfTouches = 1;
    [self addGestureRecognizer:pan];
    [self addGestureRecognizer:[[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinchNetwork:)]];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapNetwork:)]];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureNetwork];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureNetwork];
    return self;
}

/// Use breadth-first layout with undirected adjacency lists, visiting each edge and node a fixed number of times.
- (void)positionLayeredNodes:(CGPoint *)points count:(NSUInteger)count {
    NSMutableArray<NSMutableArray<NSNumber *> *> *neighbors = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) [neighbors addObject:[NSMutableArray array]];
    for (JHNetworkLink *edge in _displayLinks) {
        [neighbors[edge.sourceIndex] addObject:@(edge.targetIndex)];
        if (edge.sourceIndex != edge.targetIndex) [neighbors[edge.targetIndex] addObject:@(edge.sourceIndex)];
    }
    NSMutableData *depthData = [NSMutableData dataWithLength:count * sizeof(NSUInteger)];
    NSMutableData *queueData = [NSMutableData dataWithLength:count * sizeof(NSUInteger)];
    NSMutableData *totalsData = [NSMutableData dataWithLength:count * sizeof(NSUInteger)];
    NSUInteger *depth = depthData.mutableBytes, *queue = queueData.mutableBytes, *totals = totalsData.mutableBytes;
    NSUInteger read = 0, end = 0, deepest = 0;
    for (NSUInteger root = 0; root < count; root++) {
        if (depth[root]) continue;
        depth[root] = 1;
        queue[end++] = root;
        while (read < end) {
            NSUInteger node = queue[read++], layer = depth[node] - 1;
            totals[layer]++;
            deepest = MAX(deepest, layer);
            for (NSNumber *index in neighbors[node]) {
                NSUInteger next = index.unsignedIntegerValue;
                if (depth[next]) continue;
                depth[next] = depth[node] + 1;
                queue[end++] = next;
            }
        }
    }
    NSUInteger *cursor = queueData.mutableBytes;
    memset(cursor, 0, queueData.length);
    for (NSUInteger i = 0; i < count; i++) {
        NSUInteger layer = depth[i] - 1;
        CGFloat x = deepest ? 0.08 + 0.84 * layer / deepest : 0.5;
        CGFloat y = 0.08 + 0.84 * (++cursor[layer]) / (totals[layer] + 1);
        points[i] = CGPointMake(x, y);
    }
}

/// Identify overview edges by ordered source and target indexes so callers can supply equivalent edge objects.
- (BOOL)hasSameEdgesAs:(NSArray<JHNetworkLink *> *)links {
    if (_displayLinks.count != links.count) return NO;
    for (NSUInteger i = 0; i < links.count; i++) {
        JHNetworkLink *previous = _displayLinks[i], *next = links[i];
        if (previous != next && (previous.sourceIndex != next.sourceIndex || previous.targetIndex != next.targetIndex)) return NO;
    }
    return YES;
}

/// Project manual or automatic layouts onto a unit square to snapshot nodes independently of screen size.
- (NSData *)positionsForNodeCount:(NSUInteger)count {
    NSMutableData *data = [NSMutableData dataWithLength:count * sizeof(CGPoint)];
    CGPoint *points = data.mutableBytes;
    BOOL manual = _nodePositions.count == count;
    if (manual) {
        for (NSUInteger i = 0; i < count; i++) {
            CGPoint p = _nodePositions[i].CGPointValue;
            if (!isfinite(p.x) || !isfinite(p.y) || p.x < 0 || p.x > 1 || p.y < 0 || p.y > 1) {
                manual = NO;
                break;
            }
            points[i] = p;
        }
    }
    if (!manual && _networkLayout == JHNetworkLayoutLayered) {
        [self positionLayeredNodes:points count:count];
    } else if (!manual) {
        for (NSUInteger i = 0; i < count; i++) {
            double angle = (2 * M_PI * i / count) - M_PI_2;
            points[i] = count == 1 ? CGPointMake(0.5, 0.5) : CGPointMake(0.5 + 0.39 * cos(angle), 0.5 + 0.39 * sin(angle));
        }
    }
    return data;
}

/// Reuse the submitted layout and overview when positions, layout, and edges are unchanged.
- (void)submitChartContent {
    NSUInteger count = _nodeTitles.count;
    NSMutableArray *links = [NSMutableArray arrayWithCapacity:_links.count];
    for (JHNetworkLink *link in _links) {
        if (link.sourceIndex < count && link.targetIndex < count) [links addObject:link];
    }
    BOOL sameEdges = [self hasSameEdgesAs:links];
    BOOL sameLayout = _positions && sameEdges && count == _displayTitles.count && _networkLayout == _submittedLayout &&
        (_nodePositions == _submittedNodePositions || [_nodePositions isEqualToArray:_submittedNodePositions]);
    _displayTitles = [_nodeTitles copy];
    _displayLinks = links;
    if (!sameLayout) {
        _positions = [self positionsForNodeCount:count];
        _submittedLayout = _networkLayout;
        _submittedNodePositions = [_nodePositions copy];
        _overviewImage = nil;
    }
    if (_directed && _selectedNode != NSNotFound) _overviewImage = nil;
    _selectedNode = NSNotFound;
    [self setNeedsDisplay];
    [self presentChartContent:_displayTitles.count > 0];
}

/// Update overview arrowheads when edge direction changes.
- (void)setDirected:(BOOL)directed {
    _directed = directed;
    _overviewImage = nil;
    [self setNeedsDisplay];
}

/// Repaint the cached overview when the node color changes.
- (void)setNodeColor:(UIColor *)color {
    _nodeColor = color;
    _overviewImage = nil;
    [self setNeedsDisplay];
}

/// Repaint the cached overview when the edge color changes.
- (void)setLinkColor:(UIColor *)color {
    _linkColor = color;
    _overviewImage = nil;
    [self setNeedsDisplay];
}

/// Repaint the colored bitmap when dynamic colors change with the system appearance.
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            _overviewImage = nil;
            [self setNeedsDisplay];
        }
    }
}

/// Clear the render snapshot and reset the viewport.
- (void)clearChartContent {
    [super clearChartContent];
    _displayTitles = nil;
    _displayLinks = nil;
    _positions = nil;
    _submittedNodePositions = nil;
    _overviewImage = nil;
    _selectedNode = NSNotFound;
    [self resetViewport];
}

/// Calculate the transform from normalized layout to local viewport coordinates.
- (CGAffineTransform)networkTransform {
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    CGFloat x = CGRectGetMinX(plot) + _translation.x, y = CGRectGetMinY(plot) + _translation.y;
    return CGAffineTransformMake(plot.size.width * _magnification, 0, 0,
                                 plot.size.height * _magnification, x, y);
}

/// Use the overview bitmap for dense graphs during gestures and at low zoom. Hit testing uses the same dimensions.
- (BOOL)usesOverview {
    return _displayLinks.count > JHNetworkDenseEdgeCount && (_navigating || _magnification <= 1.7);
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Reuse edge paths and draw visible nodes with a single fill path.
- (void)drawChartContentInRect:(CGRect)rect {
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    if (CGRectIsEmpty(plot) || !_positions.length) return;
    CGAffineTransform transform = [self networkTransform];
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextClipToRect(context, plot);
    const CGPoint *points = _positions.bytes;
    NSUInteger count = _positions.length / sizeof(CGPoint);
    BOOL dense = _displayLinks.count > JHNetworkDenseEdgeCount;
    if ([self usesOverview]) {
        UIImage *overview = [self overviewForSize:plot.size points:points count:count];
        [overview drawInRect:CGRectMake(transform.tx, transform.ty, transform.a, transform.d)];
        if (_selectedNode < count) {
            CGPoint focus = CGPointApplyAffineTransform(points[_selectedNode], transform);
            CGContextSetFillColorWithColor(context, (_nodeColor ?: UIColor.blueColor).CGColor);
            CGFloat r = JHNetworkSelectedRadius;
            CGContextFillEllipseInRect(context, CGRectMake(focus.x - r, focus.y - r, 2 * r, 2 * r));
        }
    } else {
        [self drawGraphInContext:context plot:plot transform:transform points:points count:count dense:dense overview:NO];
    }
    if (_showsLabels) {
        UIFont *font = [UIFont systemFontOfSize:10];
        // Give the selected node's label priority in small viewports. Zoom in to reveal other labels.
        NSMutableArray<NSValue *> *used = [NSMutableArray array];
        NSUInteger labelCount = count <= 60 ? count : (_selectedNode < count ? 1 : 0);
        for (NSUInteger slot = 0; slot < labelCount; slot++) {
            NSUInteger i = slot;
            if (_selectedNode < count) {
                if (slot == 0) i = _selectedNode;
                else if (slot <= _selectedNode) i = slot - 1;
            }
            CGPoint point = CGPointApplyAffineTransform(points[i], transform);
            if (!CGRectContainsPoint(plot, point)) continue;
            NSString *title = _displayTitles[i];
            CGFloat width = MIN(plot.size.width, ceil([title sizeWithAttributes:@{NSFontAttributeName:font}].width) + 1);
            CGFloat x = point.x + 6;
            if (x + width > CGRectGetMaxX(plot)) x = point.x - width - 6;
            CGFloat height = ceil(font.lineHeight);
            CGRect frame = JHChartFrameInsideBounds(CGRectMake(x, point.y - height / 2, width, height), plot);
            BOOL free = YES;
            for (NSValue *previous in used) {
                if (CGRectIntersectsRect(previous.CGRectValue, frame)) { free = NO; break; }
            }
            if (!free) continue;
            [self drawBoundedAxisLabel:title frame:frame color:UIColor.darkGrayColor font:font context:context];
            [used addObject:[NSValue valueWithCGRect:CGRectInset(frame, -2, -1)]];
        }
    }
    CGContextRestoreGState(context);
}

/// Cache a full overview of dense graphs and pan or scale that image during continuous gestures.
- (UIImage *)overviewForSize:(CGSize)size points:(const CGPoint *)points count:(NSUInteger)count {
    if (_overviewImage && CGSizeEqualToSize(_overviewSize, size)) return _overviewImage;
    UIGraphicsBeginImageContextWithOptions(size, NO, 1);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context) {
        CGAffineTransform projection = CGAffineTransformMakeScale(size.width, size.height);
        [self drawGraphInContext:context plot:(CGRect){CGPointZero, size}
                       transform:projection points:points count:count dense:YES overview:YES];
        _overviewImage = UIGraphicsGetImageFromCurrentImageContext();
    }
    UIGraphicsEndImageContext();
    _overviewSize = size;
    return _overviewImage;
}

/// Batch visible nodes and preserve vector detail for closer zoom levels.
- (void)drawGraphInContext:(CGContextRef)context plot:(CGRect)plot transform:(CGAffineTransform)transform
                   points:(const CGPoint *)points count:(NSUInteger)count dense:(BOOL)dense overview:(BOOL)overview {
    CGContextSaveGState(context);
    BOOL antialias = !dense || (!overview && _magnification > 3);
    CGContextSetShouldAntialias(context, antialias);
    [self drawNetworkLinksInContext:context visiblePlot:plot transform:transform points:points
                     showAllArrows:!dense || (!overview && _magnification > 2)];
    CGColorRef nodeColor = (_nodeColor ?: UIColor.blueColor).CGColor;
    CGContextSetFillColorWithColor(context, nodeColor);
    // Fill opaque circles individually when antialiasing is disabled. Identical overlaps avoid Quartz path-union work.
    BOOL fillIndividually = !antialias && CGColorGetAlpha(nodeColor) == 1 && !CGColorGetPattern(nodeColor);
    CGRect visible = CGRectInset(plot, -7, -7);
    for (NSUInteger i = 0; i < count; i++) {
        CGPoint point = CGPointApplyAffineTransform(points[i], transform);
        if (!CGRectContainsPoint(visible, point)) continue;
        CGFloat radius = i == _selectedNode && !overview ? JHNetworkSelectedRadius : JHNetworkNodeRadius;
        CGRect disc = CGRectMake(point.x - radius, point.y - radius, radius * 2, radius * 2);
        CGContextAddEllipseInRect(context, disc);
        if (fillIndividually || (dense && i % 128 == 127)) CGContextFillPath(context);
    }
    CGContextFillPath(context);
    CGContextRestoreGState(context);
}

/// Stroke intersecting edges in small batches to avoid expensive intersections in a single large Quartz path.
- (void)drawNetworkLinksInContext:(CGContextRef)context visiblePlot:(CGRect)plot
                       transform:(CGAffineTransform)transform points:(const CGPoint *)points showAllArrows:(BOOL)showAllArrows {
    UIColor *color = _linkColor ?: UIColor.lightGrayColor;
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1);
    CGRect padded = CGRectInset(plot, -16, -16);
    NSUInteger edges = 0;
    for (JHNetworkLink *edge in _displayLinks) {
        CGPoint a = CGPointApplyAffineTransform(points[edge.sourceIndex], transform);
        CGPoint b = CGPointApplyAffineTransform(points[edge.targetIndex], transform);
        if (MAX(a.x,b.x) < CGRectGetMinX(padded) || MIN(a.x,b.x) > CGRectGetMaxX(padded) ||
            MAX(a.y,b.y) < CGRectGetMinY(padded) || MIN(a.y,b.y) > CGRectGetMaxY(padded)) continue;
        if (edge.sourceIndex == edge.targetIndex) {
            CGRect loop = CGRectMake(a.x, a.y - 11, 13, 13);
            CGContextAddEllipseInRect(context, loop);
            if (_directed) {
                CGFloat x = CGRectGetMidX(loop), y = CGRectGetMinY(loop);
                CGContextMoveToPoint(context, x - 4, y - 3);
                CGContextAddLineToPoint(context, x, y);
                CGContextAddLineToPoint(context, x - 4, y + 3);
            }
        } else {
            CGContextMoveToPoint(context, a.x, a.y);
            CGContextAddLineToPoint(context, b.x, b.y);
            if (_directed && (showAllArrows || edge.sourceIndex == _selectedNode || edge.targetIndex == _selectedNode) &&
                CGRectContainsPoint(padded, b)) [self addArrowFrom:a to:b context:context];
        }
        if (++edges % 32 == 0) CGContextStrokePath(context);
    }
    CGContextStrokePath(context);
}

/// Draw directional arrows on edges long enough to fit them.
- (void)addArrowFrom:(CGPoint)a to:(CGPoint)b context:(CGContextRef)context {
    CGFloat length = hypot(b.x - a.x, b.y - a.y);
    if (length < 16) return;
    CGFloat dx = (b.x - a.x) / length, dy = (b.y - a.y) / length;
    CGPoint tip = CGPointMake(b.x - dx * 6, b.y - dy * 6);
    CGContextMoveToPoint(context, tip.x - dx * 6 - dy * 3, tip.y - dy * 6 + dx * 3);
    CGContextAddLineToPoint(context, tip.x, tip.y);
    CGContextAddLineToPoint(context, tip.x - dx * 6 + dy * 3, tip.y - dy * 6 - dx * 3);
}

/// Hit-test the closest visible node.
- (NSUInteger)nodeIndexAtPoint:(CGPoint)point {
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    if (CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return NSNotFound;
    CGAffineTransform transform = [self networkTransform];
    const CGPoint *points = _positions.bytes;
    NSUInteger selected = NSNotFound;
    CGFloat best = 14 * 14;
    CGFloat nodeRadius = JHNetworkNodeRadius * ([self usesOverview] ? _magnification : 1);
    for (NSUInteger i = 0; i < _positions.length / sizeof(CGPoint); i++) {
        CGPoint p = CGPointApplyAffineTransform(points[i], transform);
        CGFloat dx = p.x - point.x, dy = p.y - point.y;
        CGFloat distance = dx * dx + dy * dy;
        if (distance >= best) continue;
        CGFloat outsideX = MAX(0, MAX(CGRectGetMinX(plot) - p.x, p.x - CGRectGetMaxX(plot)));
        CGFloat outsideY = MAX(0, MAX(CGRectGetMinY(plot) - p.y, p.y - CGRectGetMaxY(plot)));
        CGFloat radius = i == _selectedNode ? MAX(JHNetworkSelectedRadius, nodeRadius) : nodeRadius;
        if (outsideX * outsideX + outsideY * outsideY >= radius * radius) continue;
        best = distance;
        selected = i;
    }
    return selected;
}

/// Report the node index and update the highlight.
- (void)tapNetwork:(UITapGestureRecognizer *)gesture {
    NSUInteger node = [self nodeIndexAtPoint:[gesture locationInView:self]];
    if (_directed && node != _selectedNode) _overviewImage = nil;
    NSUInteger previous = _selectedNode;
    _selectedNode = node;
    if (node != NSNotFound && _selectionHandler) _selectionHandler(self, node);
    if (self.observesChartEvents && (node != NSNotFound || previous != NSNotFound)) {
        BOOL cleared = node == NSNotFound;
        [self emitChartEvent:cleared ? JHChartEventDeselection : JHChartEventSelection
            details:@{@"source":@"node", @"index":@(cleared ? previous : node)}];
    }
    [self setNeedsDisplay];
}

/// Pan by reusing the existing data coordinates.
- (void)panNetwork:(UIPanGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _panOrigin = _translation;
        _navigating = YES;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        CGPoint offset = [gesture translationInView:self];
        _translation = CGPointMake(_panOrigin.x + offset.x, _panOrigin.y + offset.y);
        [self setNeedsDisplay];
    }
    [self finishNavigationIfNeeded:gesture];
}

/// Anchor pinch zoom at the node coordinate under the midpoint between the fingers.
- (void)pinchNetwork:(UIPinchGestureRecognizer *)gesture {
    CGPoint touch = [gesture locationInView:self];
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    if (CGRectIsEmpty(plot)) return;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _navigating = YES;
        _pinchOrigin = _magnification;
        _pinchWorldAnchor = CGPointApplyAffineTransform(touch, CGAffineTransformInvert([self networkTransform]));
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        _magnification = MAX(0.5, MIN(24, _pinchOrigin * gesture.scale));
        _translation = CGPointMake(touch.x - CGRectGetMinX(plot) - _pinchWorldAnchor.x * plot.size.width * _magnification,
                                   touch.y - CGRectGetMinY(plot) - _pinchWorldAnchor.y * plot.size.height * _magnification);
        [self setNeedsDisplay];
    }
    [self finishNavigationIfNeeded:gesture];
}

/// Report the effective transform after clamping the pinch or applying a translation.
- (void)reportNetworkViewport {
    [self invalidateOverlayPositions];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
        details:@{@"source":@"network", @"scale":@(_magnification), @"offset":[NSValue valueWithCGPoint:_translation]}];
}

/// Restore edge and node detail at the current zoom when the gesture ends.
- (void)finishNavigationIfNeeded:(UIGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateChanged) [self reportNetworkViewport];
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled ||
        gesture.state == UIGestureRecognizerStateFailed) {
        _navigating = NO;
        [self setNeedsDisplay];
    }
}

/// Let callers synchronize the viewports of multiple network charts.
- (BOOL)setViewportScale:(CGFloat)scale translation:(CGPoint)translation {
    if (!isfinite(scale) || scale < 0.5 || scale > 24 ||
        !isfinite(translation.x) || !isfinite(translation.y)) return NO;
    if (scale == _magnification && CGPointEqualToPoint(translation, _translation)) return YES;
    _magnification = scale;
    _translation = translation;
    [self setNeedsDisplay];
    [self reportNetworkViewport];
    return YES;
}

/// Restore the initial viewport.
- (void)resetViewport {
    [self setViewportScale:1 translation:CGPointZero];
}

/// Keep labels attached to the original nodes across overview and detail transforms.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = JHChartInsetPlot(self.bounds,self.contentInsets);
    if (CGRectIsEmpty(plot)) return;
    CGAffineTransform transform = [self networkTransform];
    const CGPoint *points = _positions.bytes;
    [layout enumerateRange:NSMakeRange(0,_positions.length/sizeof(CGPoint)) usingBlock:^(NSUInteger i) {
        CGPoint p = CGPointApplyAffineTransform(points[i],transform);
        if (CGRectContainsPoint(plot,p)) [layout addIndex:i point:p value:NAN];
    }];
}
@end
