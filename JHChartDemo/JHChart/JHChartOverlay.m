#import "JHChartRenderingInternal.h"
#import "JHChartViewportView.h"

@interface JHChartCounterLabel ()
@property (nonatomic, strong) CADisplayLink *clock;
@property (nonatomic) double startValue;
@property (nonatomic) double targetValue;
@property (nonatomic) CFTimeInterval startTime;
@property (nonatomic) NSTimeInterval duration;
@end

@implementation JHChartCounterLabel

/// Replace the existing transition without jumping back to its original starting value.
- (void)displayValue:(double)value duration:(NSTimeInterval)duration {
    if (!isfinite(value)) {
        NSLog(@"JHChartCounterLabel: ignored nonfinite value");
        return;
    }
    [_clock invalidate];
    _clock = nil;
    _targetValue = value;
    if (!self.window || value == _displayedValue || !(duration > 0) || !isfinite(duration) ||
        UIAccessibilityIsReduceMotionEnabled() || !UIView.areAnimationsEnabled) {
        [self updateText:value];
        return;
    }
    _startValue = _displayedValue;
    _duration = duration;
    _startTime = CACurrentMediaTime();
    [self updateText:_startValue];
    _clock = [CADisplayLink displayLinkWithTarget:self selector:@selector(advance:)];
    [_clock addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

/// Use elapsed time so slow frames cannot extend the transition.
- (void)advance:(CADisplayLink *)sender {
    double t = MAX(0, (sender.timestamp - _startTime) / _duration);
    if (t >= 1 || UIAccessibilityIsReduceMotionEnabled()) {
        [self displayValue:_targetValue duration:0];
        return;
    }
    [self updateText:_startValue * (1 - t) + _targetValue * t];
}

/// Keep the numeric state and accessible label in sync.
- (void)updateText:(double)value {
    _displayedValue = value;
    self.text = _valueFormatter ? _valueFormatter(value) : [NSString stringWithFormat:@"%.0f", value];
}

/// Detaching the chart releases the display link and leaves the final reading ready for reuse.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window && _clock) [self displayValue:_targetValue duration:0];
}

@end

@interface JHChartElement ()
@property (nonatomic) NSUInteger index;
@property (nonatomic) NSUInteger secondaryIndex;
@property (nonatomic) CGPoint point;
@property (nonatomic) CGRect frame;
@property (nonatomic) double value;
@property (nonatomic, copy) NSDictionary *details;
@end

@implementation JHChartElement
/// Preserve the chart's original indexes and geometry without retaining the view.
- (instancetype)initWithIndex:(NSUInteger)index secondary:(NSUInteger)secondary point:(CGPoint)point
                        frame:(CGRect)frame value:(double)value {
    if ((self = [super init])) {
        _index = index;
        _secondaryIndex = secondary;
        _point = point;
        _frame = frame;
        _value = value;
        _details = @{};
    }
    return self;
}

/// Keep nonnumeric nodes usable without inventing a numeric reading.
- (NSString *)formattedValue {
    return isfinite(_value) ? [NSString stringWithFormat:@"%.8g", _value] : @"";
}
@end

/// Use a pair of source indexes so clipping and series visibility never renumber an attachment.
static NSIndexPath *JHElementKey(NSUInteger index, NSUInteger secondary) {
    NSUInteger indexes[] = {index, secondary};
    return [NSIndexPath indexPathWithIndexes:indexes length:2];
}

@interface JHOverlayLayout ()
@property (nonatomic) CGRect visibleRect;
@property (nonatomic, strong) NSMutableIndexSet *requested;
@property (nonatomic, strong) NSMutableIndexSet *firstMatch;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *,NSMutableIndexSet *> *columns;
@property (nonatomic, strong) NSMutableDictionary<NSIndexPath *, JHChartElement *> *elements;
@property (nonatomic) NSUInteger remaining;
@property (nonatomic, strong) NSIndexPath *lastSkipped;
@property (nonatomic, copy) BOOL (^provide)(NSIndexPath *, JHChartElement *);
@end

@implementation JHOverlayLayout
/// A pass visits only explicit anchors unless a batch provider still needs visible views.
- (instancetype)init {
    if ((self = [super init])) {
        _requested = [NSMutableIndexSet indexSet];
        _elements = [NSMutableDictionary dictionary];
    }
    return self;
}

/// Track requests for a first match separately from exact row/column pairs.
- (void)requestIndex:(NSUInteger)index secondary:(NSUInteger)secondary {
    if (index >= NSNotFound || secondary > NSNotFound) return;
    [_requested addIndex:index];
    if (secondary == NSNotFound) {
        if (!_firstMatch) _firstMatch = [NSMutableIndexSet indexSet];
        [_firstMatch addIndex:index];
    } else {
        if (!_columns) _columns = [NSMutableDictionary dictionary];
        if (!_columns[@(index)]) _columns[@(index)] = [NSMutableIndexSet indexSet];
        [_columns[@(index)] addIndex:secondary];
    }
}

/// Skip directly to remaining single anchors once the visible view limit has been reached.
- (void)enumerateRange:(NSRange)range usingBlock:(void (^)(NSUInteger))block {
    NSUInteger end = NSMaxRange(range);
    for (NSUInteger i = range.location; i < end; i++) {
        if (!_remaining) {
            i = [_requested indexGreaterThanOrEqualToIndex:i];
            if (i == NSNotFound || i >= end) break;
        }
        block(i);
    }
}

/// A single pin on a wide grid does not require scanning the entire row.
- (void)enumerateColumns:(NSRange)range row:(NSUInteger)row usingBlock:(void (^)(NSUInteger))block {
    NSIndexSet *columns = _columns[@(row)];
    NSUInteger end = NSMaxRange(range);
    for (NSUInteger j = range.location; j < end; j++) {
        if (!_remaining && ![_firstMatch containsIndex:row]) {
            if (!columns) break;
            j = [columns indexGreaterThanOrEqualToIndex:j];
            if (j == NSNotFound || j >= end) break;
        }
        block(j);
    }
}

/// Avoid expensive projections for unrelated elements.
- (BOOL)wantsIndex:(NSUInteger)index {
    return _remaining || [_requested containsIndex:index];
}

/// Add a one-dimensional data point.
- (void)addIndex:(NSUInteger)index point:(CGPoint)point value:(double)value {
    [self addIndex:index secondary:NSNotFound point:point value:value];
}

/// For a point, the zero-area frame retains the point's chart coordinates.
- (void)addIndex:(NSUInteger)index secondary:(NSUInteger)secondary point:(CGPoint)point value:(double)value {
    [self addIndex:index secondary:secondary point:point frame:(CGRect){point,CGSizeZero} value:value];
}

/// Filter before allocating snapshots. Multiple paths for the same datum share one attachment.
- (void)addIndex:(NSUInteger)index secondary:(NSUInteger)secondary point:(CGPoint)point frame:(CGRect)frame value:(double)value {
    if (index == NSNotFound || ![self wantsIndex:index] || !isfinite(point.x) || !isfinite(point.y) ||
        !CGRectContainsPoint(CGRectInset(_visibleRect,-0.01,-0.01),point)) return;
    BOOL first = [_firstMatch containsIndex:index];
    BOOL requested = first || (_columns && [_columns[@(index)] containsIndex:secondary]);
    if (!_remaining && !requested) return;
    NSIndexPath *key = JHElementKey(index, secondary);
    if (_elements[key] || [_lastSkipped isEqual:key]) return;
    JHChartElement *element = [[JHChartElement alloc] initWithIndex:index secondary:secondary point:point frame:frame value:value];
    BOOL accepted = _remaining && _provide(key,element);
    if (accepted) _remaining--;
    if (accepted || requested) _elements[key] = element;
    else _lastSkipped = key; // Adjacent paths can represent a single category, e.g. waffle tiles.
    if (first) {
        _elements[JHElementKey(index,NSNotFound)] = element;
        [_firstMatch removeIndex:index];
    }
}
@end

@interface JHChartOverlayManager () <UIGestureRecognizerDelegate>
@property (nonatomic, weak) JHChart *chart;
@property (nonatomic, strong) NSMutableArray<JHChartOverlay *> *attachments;
@property (nonatomic, strong) NSMutableDictionary<NSIndexPath *, JHChartOverlay *> *batch;
@property (nonatomic, strong) NSMutableArray<JHChartOverlay *> *pool;
@property (nonatomic, strong) JHChartOverlay *tooltip;
@property (nonatomic, copy) NSDictionary *selection;
@property (nonatomic) BOOL tooltipDirty;
@property (nonatomic) BOOL cleared;
@property (nonatomic) BOOL batchInvalidated;
- (void)detach:(JHChartOverlay *)overlay;
- (void)report:(NSString *)action overlay:(nullable JHChartOverlay *)overlay;
@end

@interface JHChartOverlay ()
@property (nonatomic, weak) JHChartOverlayManager *manager;
@property (nonatomic, strong) UIView *slot;
@property (nonatomic) NSInteger position;
@property (nonatomic) NSUInteger index;
@property (nonatomic) NSUInteger secondary;
@property (nonatomic) BOOL automaticSize;
@property (nonatomic) CGSize measuredSize;
@property (nonatomic) CGSize measurementArea;
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@end

@implementation JHChartOverlay
@synthesize alignment = _alignment, candleDate = _candleDate, price = _price;

/// Isolate UIKit transforms, hit testing and export visibility from the caller's view.
- (instancetype)initWithView:(UIView *)view manager:(JHChartOverlayManager *)manager {
    if ((self = [super init])) {
        _view = view;
        _manager = manager;
        _position = -1;
        _alignment = JHChartPositionCenter;
        _index = _secondary = NSNotFound;
        _includedInExport = YES;
        _automaticSize = CGRectIsEmpty(view.bounds);
        _slot = [UIView new];
        _slot.userInteractionEnabled = NO;
        _slot.hidden = YES;
        [_slot addSubview:view];
        [manager addSubview:_slot];
    }
    return self;
}

/// Remove only this attachment. Calling remove twice is safe.
- (void)remove { [_manager detach:self]; }
/// Apply the offset in screen points at the next UIKit layout.
- (void)setOffset:(CGPoint)offset { _offset = offset; [_manager setNeedsLayout]; }
/// Reorder for both display and hit testing.
- (void)setZIndex:(NSInteger)zIndex { _zIndex = zIndex; [_manager setNeedsLayout]; }
/// Keep manual visibility independent of the anchor moving outside the viewport.
- (void)setHidden:(BOOL)hidden { _hidden = hidden; [_manager setNeedsLayout]; }
/// Choose between a constant screen size and following viewport magnification.
- (void)setScalesWithChart:(BOOL)scales { _scalesWithChart = scales; [_manager setNeedsLayout]; }
/// Recalculate nearby candidates when overlap is disallowed.
- (void)setAvoidsCollisions:(BOOL)avoid { _avoidsCollisions = avoid; [_manager setNeedsLayout]; }

/// Opt into touches without cancelling UIButton actions or changing the caller's gesture delegates.
- (void)setInteractionEnabled:(BOOL)enabled {
    if (_interactionEnabled == enabled) return;
    _interactionEnabled = enabled;
    _slot.userInteractionEnabled = enabled;
    if (enabled) {
        _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
        _tap.cancelsTouchesInView = NO;
        _tap.delegate = _manager;
        [_slot addGestureRecognizer:_tap];
    } else {
        [_slot removeGestureRecognizer:_tap];
        _tap = nil;
    }
}

/// Publish a tap independently of the original control action.
- (void)tapped:(UITapGestureRecognizer *)gesture { [_manager report:@"tap" overlay:self]; }

/// Use an explicit size when supplied and measure self-sizing content only on demand.
- (CGSize)sizeForArea:(CGSize)area {
    if (!_automaticSize) {
        // A previous pass may have clamped the view. Only an external resize changes its preferred size.
        if (CGSizeEqualToSize(_measuredSize,CGSizeZero) || !CGSizeEqualToSize(_view.bounds.size,_slot.bounds.size))
            _measuredSize = _view.bounds.size;
        return _measuredSize;
    }
    if (area.width <= 0 || area.height <= 0) return CGSizeZero;
    if (!CGSizeEqualToSize(_measurementArea,area)) {
        _measurementArea = area;
        _measuredSize = [_view sizeThatFits:area];
        if (_measuredSize.width <= 0 || _measuredSize.height <= 0)
            _measuredSize = [_view systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
    }
    return _measuredSize;
}
@end

/// Map the nine public positions onto a rectangular anchor or available layout area.
static CGPoint JHOverlayPosition(CGRect area, NSInteger position) {
    return CGPointMake(area.origin.x + area.size.width * (position % 3) * 0.5,
                       area.origin.y + area.size.height * (position / 3) * 0.5);
}

/// Search a small bounded set of alternatives so dense views do not trigger unbounded layout work.
static CGRect JHOverlayPlacement(CGRect area, CGRect frame, NSArray<NSValue *> *occupied, BOOL avoid) {
    CGFloat dy = frame.size.height + 3, dx = frame.size.width + 3;
    CGPoint moves[] = {{0,0},{0,-dy},{0,dy},{dx,0},{-dx,0}};
    for (NSUInteger i = 0; i < (avoid ? 5 : 1); i++) {
        CGRect candidate = JHChartFrameInsideBounds(CGRectOffset(frame,moves[i].x,moves[i].y),area);
        BOOL clear = YES;
        if (avoid) for (NSValue *prior in occupied) {
            if (CGRectIntersectsRect(candidate,prior.CGRectValue)) { clear = NO; break; }
        }
        if (clear) return candidate;
    }
    return CGRectNull;
}

@implementation JHChartOverlayManager

/// Keep the container above chart marks and below the loading overlay.
- (instancetype)initWithChart:(JHChart *)chart {
    if ((self = [super initWithFrame:chart.bounds])) {
        _chart = chart;
        self.bounds = chart.bounds;
        self.layer.zPosition = 4;
        self.clipsToBounds = YES;
        _attachments = [NSMutableArray array];
        _batch = [NSMutableDictionary dictionary];
        _pool = [NSMutableArray array];
        [chart addSubview:self];
    }
    return self;
}

/// Empty space and display-only overlays stay transparent to the chart's recognizers.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || !self.userInteractionEnabled || ![self pointInside:point withEvent:event]) return nil;
    UIView *hit = nil;
    CGFloat highest = -CGFLOAT_MAX;
    for (JHChartOverlay *item in _attachments) {
        if (!item.interactionEnabled || item.hidden || item.view.hidden || item.view.alpha <= 0.01 ||
            item.slot.layer.zPosition < highest) continue;
        UIView *target = [item.slot hitTest:[self convertPoint:point toView:item.slot] withEvent:event];
        if (target == item.slot && item.view.userInteractionEnabled) continue;
        if (target) { hit = target; highest = item.slot.layer.zPosition; }
    }
    return hit;
}

/// Respect a custom view's own recognizers.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
        shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return [other.view isDescendantOfView:self];
}

/// Emit through the chart's existing event and debug pipeline without logging view contents.
- (void)report:(NSString *)action overlay:(JHChartOverlay *)overlay {
    if (!_chart.eventHandler && !_chart.debugEnabled) return;
    NSMutableDictionary *details = [@{@"source":action} mutableCopy];
    if (overlay.identifier) details[@"identifier"] = overlay.identifier;
    if (overlay && overlay.index != NSNotFound) details[@"index"] = @(overlay.index);
    if (overlay && overlay.secondary != NSNotFound) details[@"secondaryIndex"] = @(overlay.secondary);
    [_chart emitChartEvent:JHChartEventOverlay details:details];
}

/// A view has a single owner even if the caller changes its anchor.
- (JHChartOverlay *)attach:(UIView *)view position:(NSInteger)position index:(NSUInteger)index secondary:(NSUInteger)secondary {
    JHChartOverlayManager *owner = (id)view.superview.superview;
    BOOL automaticSize = CGRectIsEmpty(view.bounds);
    if ([owner isKindOfClass:JHChartOverlayManager.class]) {
        for (JHChartOverlay *existing in owner.attachments.copy) {
            if (existing.view != view) continue;
            automaticSize = existing.automaticSize;
            [owner detach:existing];
            break;
        }
    }
    JHChartOverlay *item = [[JHChartOverlay alloc] initWithView:view manager:self];
    item.automaticSize = automaticSize;
    item.index = index;
    item.secondary = secondary;
    item.position = position;
    [_attachments addObject:item];
    [self setNeedsLayout];
    [self report:@"add" overlay:item];
    return item;
}

/// The most recently registered matching identifier wins.
- (JHChartOverlay *)overlayForIdentifier:(NSString *)identifier {
    for (JHChartOverlay *item in _attachments.reverseObjectEnumerator) {
        if ([item.identifier isEqualToString:identifier]) return item;
    }
    return nil;
}

/// Return a standalone view to the caller without disturbing other marks.
- (void)detach:(JHChartOverlay *)item {
    if (item.manager != self) return;
    if (item.view.superview == item.slot) {
        if (!item.automaticSize) item.view.bounds = (CGRect){item.view.bounds.origin,[item sizeForArea:CGSizeZero]};
        [item.view removeFromSuperview];
    }
    [item.slot removeFromSuperview];
    item.manager = nil;
    [_attachments removeObject:item];
    [self setNeedsLayout];
    [self report:@"remove" overlay:item];
}

/// Return offscreen content to a small, per-provider reuse pool.
- (void)recycle:(JHChartOverlay *)item {
    [item.slot removeFromSuperview];
    [item.view removeFromSuperview];
    if (_pool.count < _chart.maximumVisibleOverlays) [_pool addObject:item];
}

/// Reset after an input change. Cached views can be reused with the next snapshot.
- (void)reload {
    _batchInvalidated = YES;
    for (JHChartOverlay *item in _attachments) item.measurementArea = CGSizeZero;
    for (JHChartOverlay *item in _batch.allValues) [self recycle:item];
    [_batch removeAllObjects];
    _tooltipDirty = YES;
    [self setNeedsLayout];
}

/// Refresh a one-dimensional live sample without rebuilding other visible labels.
- (void)reloadIndex:(NSUInteger)index details:(NSDictionary *)details {
    NSIndexPath *key = JHElementKey(index,NSNotFound);
    JHChartOverlay *item = _batch[key];
    if (item) {
        [self recycle:item];
        [_batch removeObjectForKey:key];
    }
    if ([_selection[@"index"] isEqual:@(index)]) {
        NSMutableDictionary *updated = _selection.mutableCopy;
        [updated addEntriesFromDictionary:details];
        [self selectElement:updated];
    }
    [self setNeedsLayout];
}

/// Do not pass a view from a previous provider to the new provider.
- (void)resetProvider {
    [self reload];
    [_pool removeAllObjects];
}

/// Forget previous selection details when replacing the tooltip provider.
- (void)resetTooltip {
    [self dismissTooltip];
    [_tooltip.slot removeFromSuperview];
    [_tooltip.view removeFromSuperview];
    _tooltip = nil;
}

/// Rebind the registered anchors after every explicit submission.
- (void)prepareForSubmission {
    _cleared = NO;
    if (_selection) {
        NSDictionary *details = [_chart retainedTooltipDetails];
        if (details) [self selectElement:details];
        else [self dismissTooltip];
    }
    [self reload];
}

/// Clearing a chart immediately hides data views while preserving fixed controls and registrations.
- (void)clearData {
    _cleared = YES;
    for (JHChartOverlay *item in _attachments) if (item.position < 0) item.slot.hidden = YES;
    [self dismissTooltip];
    [self reload];
}

/// Detach the container after the chart has released its providers.
- (void)removeAll {
    [self resetTooltip];
    [self resetProvider];
    for (JHChartOverlay *item in _attachments.copy) [self detach:item];
    [self removeFromSuperview];
}

/// Keep the last tooltip view to reconfigure for the next hit.
- (void)dismissTooltip {
    if (!_selection) return;
    _selection = nil;
    _tooltip.slot.hidden = YES;
    [self report:@"tooltipDismiss" overlay:_tooltip];
}

/// Select by original index, with chart-specific fields available to the provider.
- (void)selectElement:(NSDictionary *)details {
    _selection = details;
    _tooltipDirty = YES;
    [self setNeedsLayout];
}

/// Lay out the chart using the visible viewport while maintaining constant screen size by default.
- (CGFloat)configureViewport:(JHOverlayLayout *)layout {
    layout.visibleRect = [_chart overlayBounds];
    for (UIView *v = _chart.superview; v; v = v.superview) {
        if ([v isKindOfClass:JHChartViewportView.class]) {
            layout.visibleRect = CGRectIntersection(layout.visibleRect,[_chart convertRect:v.bounds fromView:v]);
            JHChartViewportView *viewport = (JHChartViewportView *)v;
            // A single-axis viewport reflows chart geometry. Only UIKit's uniform zoom scales the overlay slot.
            return viewport.zoomAxis == JHChartZoomAxisBoth ? MAX(1, viewport.zoomScale) : 1;
        }
    }
    return 1;
}

/// Preserve the caller's transform by scaling only the slot.
- (void)place:(JHChartOverlay *)item frame:(CGRect)frame scale:(CGFloat)scale {
    if (CGRectIsNull(frame) || CGRectIsEmpty(frame)) {
        item.slot.hidden = YES;
        return;
    }
    CGSize size = CGSizeMake(frame.size.width / scale, frame.size.height / scale);
    item.slot.bounds = (CGRect){CGPointZero,size};
    item.slot.transform = CGAffineTransformMakeScale(scale,scale);
    item.slot.center = JHOverlayCenter(frame);
    item.view.bounds = (CGRect){item.view.bounds.origin,size};
    item.view.center = JHOverlayCenter(item.slot.bounds);
    item.slot.hidden = NO;
}

/// Anchor an individual or provider view, then clamp it to the visible area.
- (void)position:(JHChartOverlay *)item element:(JHChartElement *)element layout:(JHOverlayLayout *)layout
            zoom:(CGFloat)zoom occupied:(NSMutableArray<NSValue *> *)occupied {
    CGRect area = layout.visibleRect;
    CGFloat scale = item.scalesWithChart ? 1 : 1 / zoom;
    CGSize size = [item sizeForArea:CGSizeMake(area.size.width / scale,area.size.height / scale)];
    size = CGSizeMake(size.width * scale,size.height * scale);
    CGRect frame = CGRectNull;
    if (!item.hidden && !CGRectIsEmpty(area) && size.width > 0 && size.height > 0) {
        if (item.position >= 0) {
            CGRect travel = {area.origin,{MAX(0,area.size.width - size.width),MAX(0,area.size.height - size.height)}};
            frame = (CGRect){JHOverlayPosition(travel,item.position),size};
        } else if (!_cleared) {
            CGPoint p = element.point;
            BOOL found = element != nil;
            if (item.candleDate) found = [_chart resolveCandleDate:item.candleDate price:item.price point:&p];
            if (element && item.alignment != JHChartPositionCenter) p = JHOverlayPosition(element.frame,item.alignment);
            if (found && CGRectContainsPoint(CGRectInset(area,-0.01,-0.01),p))
                frame = CGRectMake(p.x-size.width/2,p.y-size.height/2,size.width,size.height);
        }
    }
    if (!CGRectIsNull(frame)) {
        frame = CGRectOffset(frame,item.offset.x/zoom,item.offset.y/zoom);
        frame = JHOverlayPlacement(area,frame,occupied,item.avoidsCollisions);
        if (!CGRectIsNull(frame) && !item.view.hidden && item.view.alpha > 0.01)
            [occupied addObject:[NSValue valueWithCGRect:frame]];
    }
    BOOL wasVisible = !item.slot.hidden;
    [self place:item frame:frame scale:scale];
    if (wasVisible && item.slot.hidden) [self report:@"hide" overlay:item];
}

/// Reuse a view for a newly visible mark. Existing marks only change their position during scrolling.
- (BOOL)provide:(JHChartElement *)element key:(NSIndexPath *)key next:(NSMutableDictionary *)next {
    JHChartOverlay *item = _batch[key];
    if (!item) {
        JHChartOverlay *candidate = _pool.lastObject;
        JHChartViewProvider provider = _chart.overlayViewProvider;
        UIView *view = provider ? provider(element,candidate.view) : nil;
        if (!view || _batchInvalidated) return NO;
        if (candidate.view == view) {
            item = candidate;
            [_pool removeLastObject];
            item.measurementArea = CGSizeZero;
            [item.slot addSubview:view];
            [self addSubview:item.slot];
        } else {
            item = [[JHChartOverlay alloc] initWithView:view manager:self];
            item.avoidsCollisions = YES;
        }
        item.index = element.index;
        item.secondary = element.secondaryIndex;
    }
    next[key] = item;
    return YES;
}

/// Place the selection above its mark, flipping below it near the top edge.
- (void)layoutTooltip:(JHOverlayLayout *)layout zoom:(CGFloat)zoom {
    if (!_selection || !_chart.tooltipViewProvider) return;
    NSUInteger index = _selection[@"index"] ? [_selection[@"index"] unsignedIntegerValue] : NSNotFound;
    NSUInteger secondary = _selection[@"secondaryIndex"] ? [_selection[@"secondaryIndex"] unsignedIntegerValue] : NSNotFound;
    CGRect frame = CGRectNull;
    BOOL custom = [_chart resolveTooltip:_selection frame:&frame];
    JHChartElement *mark = custom ? nil : layout.elements[JHElementKey(index,secondary)];
    if (mark) frame = mark.frame;
    CGPoint anchor = mark ? mark.point : JHOverlayCenter(frame);
    if (CGRectIsNull(frame) || !CGRectContainsPoint(CGRectInset(layout.visibleRect,-0.01,-0.01),anchor)) {
        _tooltip.slot.hidden = YES;
        return;
    }
    BOOL configured = _tooltipDirty;
    if (configured) {
        _tooltipDirty = NO;
        double value = mark ? mark.value : ([_selection[@"value"] isKindOfClass:NSNumber.class] ? [_selection[@"value"] doubleValue] : NAN);
        JHChartElement *element = [[JHChartElement alloc] initWithIndex:index secondary:secondary point:anchor frame:frame value:value];
        NSDictionary *selection = _selection;
        element.details = selection;
        UIView *view = _chart.tooltipViewProvider(element,_tooltip.view);
        if (_selection != selection) return;
        if (!view) { [self dismissTooltip]; return; }
        if (_tooltip.view != view) {
            [_tooltip.slot removeFromSuperview];
            [_tooltip.view removeFromSuperview];
            _tooltip = [[JHChartOverlay alloc] initWithView:view manager:self];
        }
        _tooltip.measurementArea = CGSizeZero;
        _tooltip.index = index;
        _tooltip.secondary = secondary;
        _tooltip.slot.layer.zPosition = 3;
    }
    CGRect area = layout.visibleRect;
    CGSize size = [_tooltip sizeForArea:CGSizeMake(area.size.width*zoom,area.size.height*zoom)];
    CGFloat w = size.width / zoom, h = size.height / zoom;
    CGFloat y = anchor.y - h - 12/zoom;
    if (y < CGRectGetMinY(area)) y = anchor.y + 12/zoom;
    frame = CGRectMake(anchor.x - w/2,y,w,h);
    [self place:_tooltip frame:JHChartFrameInsideBounds(frame,area) scale:1/zoom];
    // Event handlers can immediately dismiss or replace a newly presented tooltip.
    if (configured) [self report:@"tooltip" overlay:_tooltip];
}

/// UIKit coalesces scroll, zoom and layout invalidations. Never call application providers from drawRect.
- (void)layoutSubviews {
    [super layoutSubviews];
    JHChart *chart = _chart;
    if (!chart || (!_attachments.count && !chart.overlayViewProvider && !_selection)) return;
    JHOverlayLayout *layout = [JHOverlayLayout new];
    CGFloat zoom = [self configureViewport:layout];
    NSArray<JHChartOverlay *> *items = [_attachments sortedArrayWithOptions:NSSortStable usingComparator:
        ^NSComparisonResult(JHChartOverlay *a, JHChartOverlay *b) {
            if (a.zIndex == b.zIndex) return NSOrderedSame;
            return a.zIndex > b.zIndex ? NSOrderedAscending : NSOrderedDescending;
        }];
    for (JHChartOverlay *item in items) {
        if (!item.hidden) [layout requestIndex:item.index secondary:item.secondary];
    }
    if (_selection[@"index"]) [layout requestIndex:[_selection[@"index"] unsignedIntegerValue]
        secondary:_selection[@"secondaryIndex"] ? [_selection[@"secondaryIndex"] unsignedIntegerValue] : NSNotFound];
    NSMutableDictionary *next = [NSMutableDictionary dictionary];
    _batchInvalidated = NO;
    if (chart.overlayViewProvider) {
        layout.remaining = chart.maximumVisibleOverlays;
        layout.provide = ^BOOL(NSIndexPath *key, JHChartElement *element) {
            return !self->_batchInvalidated && [self provide:element key:key next:next];
        };
    }
    if (!_cleared && !CGRectIsEmpty(layout.visibleRect) && (layout.requested.count || layout.remaining))
        [chart collectOverlayElements:layout];
    for (NSIndexPath *key in _batch) if (!next[key]) [self recycle:_batch[key]];
    _batch = next;
    // A provider can withdraw while configuring a view. Discard any partial results from that pass.
    if (_batchInvalidated) {
        [self resetProvider];
        return;
    }
    NSMutableArray *occupied = [NSMutableArray array];
    NSUInteger order = items.count;
    for (JHChartOverlay *item in items) {
        JHChartElement *element = item.index == NSNotFound ? nil : layout.elements[JHElementKey(item.index,item.secondary)];
        item.slot.layer.zPosition = 1 + (CGFloat)order-- / (items.count+1);
        [self position:item element:element layout:layout zoom:zoom occupied:occupied];
    }
    for (NSIndexPath *key in [next.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        [self position:next[key] element:layout.elements[key] layout:layout zoom:zoom occupied:occupied];
    }
    [self layoutTooltip:layout zoom:zoom];
    [self report:@"layout" overlay:nil];
}

/// Temporarily exclude opted-out views without changing their public visibility or removing constraints.
- (void)performExport:(void (^)(void))render {
    [self layoutIfNeeded];
    if (!_chart.includesOverlaysInExport) {
        BOOL hidden = self.hidden;
        self.hidden = YES;
        @try { render(); }
        @finally { self.hidden = hidden; }
        return;
    }
    NSMutableArray *excluded = [NSMutableArray array];
    for (JHChartOverlay *item in _attachments) if (!item.includedInExport && !item.slot.hidden) {
        [excluded addObject:item.slot];
        item.slot.hidden = YES;
    }
    @try { render(); }
    @finally { for (UIView *slot in excluded) slot.hidden = NO; }
}
@end
