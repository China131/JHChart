//
//  JHChart.m
//  JHChartDemo
//
//  Created by Jian Hao on 16/4/10.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHChartAccessibilityInternal.h"
#import "JHChartRenderingInternal.h"

typedef struct {
    NSUInteger indexPlusOne;
    CGFloat x;
} JHHorizontalTick;

/// Size one-line tick labels from their glyph widths and the view bounds.
static CGRect JHHorizontalLabelFrame(NSString *text, UIFont *font, CGPoint anchor, CGRect bounds) {
    CGFloat width = MIN(CGRectGetWidth(bounds), ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width));
    return JHChartFrameInsideBounds(CGRectMake(anchor.x - width / 2, anchor.y, width, ceil(font.lineHeight)), bounds);
}

static NSString * const JHChartAppearanceAnimation = @"JHChart.appearance";

@implementation JHChartPalette

/// Convert a compact palette of RGB triples into immutable UIKit colors.
static NSArray<UIColor *> *JHChartColors(const uint32_t *rgb, NSUInteger count) {
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) {
        uint32_t c = rgb[i];
        [colors addObject:[UIColor colorWithRed:(c >> 16) / 255.0 green:((c >> 8) & 255) / 255.0
                                           blue:(c & 255) / 255.0 alpha:1]];
    }
    return colors.copy;
}

/// Reuse the default plot colors when building many marks.
+ (NSArray<UIColor *> *)categoricalColors {
    static NSArray *colors;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        colors = JHChartColors((uint32_t[]){0x4655C9, 0x078479, 0x9868D1, 0xDD8050, 0x79A6E9, 0xB15271}, 6);
    });
    return colors;
}

/// Order intensity from low to high.
+ (NSArray<UIColor *> *)sequentialColors {
    return JHChartColors((uint32_t[]){0xDCEFFA, 0x9AD7F0, 0x57B2DC, 0x2679B1, 0x17457F}, 5);
}

/// Emphasize the two ends of a scale symmetrically.
+ (NSArray<UIColor *> *)divergingColors {
    return JHChartColors((uint32_t[]){0x68359E, 0xB69EDB, 0xEEEEF0, 0x65C4B6, 0x006D67}, 5);
}
@end

@implementation JHChartSeriesLegend {
    __weak JHChart<JHChartSeriesVisibility> *_chart;
    NSArray *_legendInputs;
}

/// Avoid retaining a chart when its legend outlives it in a separate container.
- (instancetype)initWithChart:(JHChart<JHChartSeriesVisibility> *)chart {
    if ((self = [super initWithFrame:CGRectZero])) {
        _chart = chart;
        self.showsHorizontalScrollIndicator = NO;
    }
    return self;
}

/// Retain the same buttons and VoiceOver focus while names, colors and visibility stay unchanged.
- (void)updateItems:(NSArray<NSArray *> *)style {
    NSArray *inputs = @[style, _chart.hiddenSeriesIndexes ?: [NSIndexSet indexSet]];
    if ([_legendInputs isEqualToArray:inputs]) return;
    _legendInputs = inputs;
    for (UIView *view in self.subviews.copy) {
        if ([view isKindOfClass:UIButton.class]) [view removeFromSuperview];
    }
    CGFloat x = 0;
    for (NSUInteger i = 0; i < style.count; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.tag = i;
        if (@available(iOS 8.2, *)) {
            button.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        } else {
            button.titleLabel.font = [UIFont boldSystemFontOfSize:14];
        }
        NSString *name = style[i][0];
        NSString *label = [@"●  " stringByAppendingString:name];
        BOOL hidden = [_chart.hiddenSeriesIndexes containsIndex:i];
        [button setTitle:label forState:UIControlStateNormal];
        [button setTitleColor:style[i][1] forState:UIControlStateNormal];
        button.alpha = hidden ? 0.45 : 1;
        button.accessibilityLabel = name;
        button.accessibilityValue = hidden ? NSLocalizedString(@"Hidden", nil) : NSLocalizedString(@"Visible", nil);
        [button addTarget:self action:@selector(toggleLegendSeries:) forControlEvents:UIControlEventTouchUpInside];
        CGFloat width = MAX(44, ceil([label sizeWithAttributes:@{NSFontAttributeName:button.titleLabel.font}].width) + 20);
        button.frame = CGRectMake(x, 0, width, 44);
        [self addSubview:button];
        x += width;
    }
    self.contentSize = CGSizeMake(x, 44);
}

/// Apply toggles through the same public visibility property.
- (void)toggleLegendSeries:(UIButton *)button {
    NSMutableIndexSet *hidden = [_chart.hiddenSeriesIndexes mutableCopy] ?: [NSMutableIndexSet indexSet];
    if ([hidden containsIndex:button.tag]) [hidden removeIndex:button.tag];
    else [hidden addIndex:button.tag];
    _chart.hiddenSeriesIndexes = hidden;
    if (_chart.observesChartEvents) [_chart emitChartEvent:JHChartEventLegend
        details:@{@"source":@"series", @"index":@(button.tag), @"hidden":@([hidden containsIndex:button.tag])}];
}
@end

@implementation JHChartDataSelection

/// Store the original data indexes and readings so callers can retain the result.
- (instancetype)initWithIndex:(NSUInteger)index secondaryIndex:(NSUInteger)secondaryIndex
                         title:(NSString *)title readings:(NSDictionary<NSString *,NSNumber *> *)readings {
    if ((self = [super init])) {
        _index = index;
        _secondaryIndex = secondaryIndex;
        _title = [title copy];
        _readings = [readings copy];
    }
    return self;
}
@end

/// Preserve the chart's adjustable data browser while making overlay controls reachable by VoiceOver.
@interface JHOverlayChartElement : UIAccessibilityElement <AXChart>
@end

@implementation JHOverlayChartElement
@synthesize accessibilityChartDescriptor = _accessibilityChartDescriptor;
/// Forward the original data navigation actions to the chart.
- (void)accessibilityIncrement { [self.accessibilityContainer accessibilityIncrement]; }
/// Read the previous value using the existing chart-specific logic.
- (void)accessibilityDecrement { [self.accessibilityContainer accessibilityDecrement]; }
/// Follow the chart's current value, including changes made by a VoiceOver adjustment.
- (NSString *)accessibilityValue { return [self.accessibilityContainer accessibilityValue]; }
/// Keep audio graph generation lazy.
- (AXChartDescriptor *)accessibilityChartDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0)) {
    return _accessibilityChartDescriptor ?: [(id<AXChart>)self.accessibilityContainer accessibilityChartDescriptor];
}
@end

@interface JHChart () <AXChart>
@property (nonatomic, strong) AXChartDescriptor *generatedChartDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0));
@property (nonatomic, strong) UITapGestureRecognizer *inspectionTap;
@property (nonatomic, strong) UILongPressGestureRecognizer *inspectionPress;
@property (nonatomic, strong) JHChartDataSelection *selectedData;
@property (nonatomic, strong) UILabel *inspectionLabel;
@property (nonatomic, strong) UIView *statusOverlay;
@property (nonatomic, strong) UILabel *statusText;
@property (nonatomic, strong) UIActivityIndicatorView *statusSpinner;
@property (nonatomic) CGRect inspectionBounds;
@property (nonatomic) BOOL presentationPending;
@property (nonatomic, strong) CALayer *revealMask;
@property (nonatomic, strong) JHChartEventObserver *eventObserver;
@property (nonatomic) CGRect lastEventBounds;
@property (nonatomic, strong) JHChartOverlayManager *overlayManager;
@property (nonatomic, strong) JHOverlayChartElement *spokenChart;
@property (nonatomic) BOOL dataCleared;
@end

/// Generate one unit path per style, shared across vector markers and dense canvases.
UIBezierPath *JHChartMarkerTemplate(JHChartMarkerShape shape, CGFloat holeRatio) {
    static const CGPoint triangle[] = {{0,-1},{1,1},{-1,1}};
    static const CGPoint diamond[] = {{0,-1},{1,0},{0,1},{-1,0}};
    static const CGPoint plus[] = {{-0.25,-1},{0.25,-1},{0.25,-0.25},{1,-0.25},{1,0.25},{0.25,0.25},
                                   {0.25,1},{-0.25,1},{-0.25,0.25},{-1,0.25},{-1,-0.25},{-0.25,-0.25}};
    static const CGPoint chevron[] = {{0,-0.85},{1,0.25},{0.65,0.65},{0,-0.05},{-0.65,0.65},{-1,0.25}};
    const CGPoint *vertices = NULL;
    NSUInteger count = 0;
    CGRect unit = CGRectMake(-1,-1,2,2);
    UIBezierPath *path = nil;
    switch (shape) {
        case JHChartMarkerShapeSquare: path = [UIBezierPath bezierPathWithRect:unit]; break;
        case JHChartMarkerShapeTriangle: vertices = triangle; count = 3; break;
        case JHChartMarkerShapeDiamond: vertices = diamond; count = 4; break;
        case JHChartMarkerShapePlus:
        case JHChartMarkerShapeCross: vertices = plus; count = 12; break;
        case JHChartMarkerShapeChevronUp:
        case JHChartMarkerShapeChevronDown: vertices = chevron; count = 6; break;
        default:
            if (!(holeRatio > 0)) return nil;
            path = [UIBezierPath bezierPathWithOvalInRect:unit];
            break;
    }
    if (vertices) {
        path = [UIBezierPath bezierPath];
        [path moveToPoint:vertices[0]];
        for (NSUInteger i = 1; i < count; i++) [path addLineToPoint:vertices[i]];
        [path closePath];
        if (shape == JHChartMarkerShapeCross) [path applyTransform:CGAffineTransformMakeRotation(M_PI_4)];
        if (shape == JHChartMarkerShapeChevronDown) [path applyTransform:CGAffineTransformMakeScale(1,-1)];
    }
    if (isfinite(holeRatio) && holeRatio > 0 && shape <= JHChartMarkerShapeDiamond) {
        CGFloat ratio = MIN(holeRatio, 0.95);
        UIBezierPath *hole = path.copy;
        [hole applyTransform:CGAffineTransformMakeScale(ratio, ratio)];
        [path appendPath:hole];
        path.usesEvenOddFillRule = YES;
    }
    return path;
}

/// Map normalized marker vertices into the existing data point's exact hit frame.
static CGAffineTransform JHMarkerTransform(CGRect bounds) {
    return CGAffineTransformMake(bounds.size.width / 2, 0, 0, bounds.size.height / 2,
                                 CGRectGetMidX(bounds), CGRectGetMidY(bounds));
}

/// Preserve winding order when combining same-color opaque marks.
void JHChartAppendMarker(CGMutablePathRef path, UIBezierPath *shape, CGRect bounds) {
    if (!shape) {
        CGPathAddEllipseInRect(path, NULL, bounds);
        return;
    }
    CGAffineTransform transform = JHMarkerTransform(bounds);
    CGPathAddPath(path, &transform, shape.CGPath);
}

/// Project a sparse mark without adding a mask layer per point.
void JHChartSetMarker(CAShapeLayer *layer, UIBezierPath *shape, CGRect bounds) {
    if (!shape) {
        layer.path = [UIBezierPath bezierPathWithOvalInRect:bounds].CGPath;
        return;
    }
    CGAffineTransform transform = JHMarkerTransform(bounds);
    CGPathRef path = CGPathCreateCopyByTransformingPath(shape.CGPath, &transform);
    layer.path = path;
    if (shape.usesEvenOddFillRule) layer.fillRule = kCAFillRuleEvenOdd;
    CGPathRelease(path);
}

/// Paint one dense marker in source order, keeping translucent overlaps and hollow shapes intact.
void JHChartPaintMarker(CGContextRef context, UIBezierPath *shape, CGRect bounds) {
    if (!shape) {
        CGContextFillEllipseInRect(context, bounds);
        return;
    }
    CGContextSaveGState(context);
    CGContextConcatCTM(context, JHMarkerTransform(bounds));
    CGContextAddPath(context, shape.CGPath);
    CGContextEOFillPath(context);
    CGContextRestoreGState(context);
}

@implementation JHChartCanvasLayer
/// Avoid allocating a screen-sized bitmap when every mark is already a sublayer.
- (void)display {
    JHChart *chart = (JHChart *)self.delegate;
    if ([chart isKindOfClass:JHChart.class] && !chart.observesChartEvents && !chart.needsChartCanvas) {
        self.contents = nil;
        self.backgroundColor = chart.backgroundColor.CGColor;
        return;
    }
    [super display];
}
@end

@implementation JHChart

@synthesize accessibilityChartDescriptor = _accessibilityChartDescriptor;

/// Subclasses opt out only when the root canvas has no labels, axes or other decorations.
- (BOOL)needsChartCanvas { return YES; }

/// Set common rendering defaults for programmatically created charts.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureChartDefaults];
    return self;
}

/// Restore the default font, colors, and insets when decoding a chart.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureChartDefaults];
    return self;
}

/// Configure rendering defaults for both initializers.
- (void)configureChartDefaults {
    _xDescTextFontSize = _yDescTextFontSize = 8;
    _xAndYLineColor = UIColor.darkGrayColor;
    _contentInsets = UIEdgeInsetsMake(10, 20, 10, 10);
    _chartOrigin = CGPointMake(CGRectGetMinX(self.bounds) + _contentInsets.left, CGRectGetMaxY(self.bounds) - _contentInsets.bottom);
    _animationDuration = 2;
    _maximumVisibleOverlays = 100;
    _includesOverlaysInExport = YES;
}

/// Filter ticks by X coordinate and allocate nonoverlapping space for their labels.
- (void)drawHorizontalTicks:(NSArray *)ticks
                     origin:(CGPoint)origin
                      width:(CGFloat)width
                 labelOffset:(CGFloat)labelOffset
                   position:(CGFloat (^)(NSUInteger index))position
                    context:(CGContextRef)context {
    if (!ticks.count || !position || !isfinite(width) || width <= 0 || !isfinite(origin.x)) return;
    CGFloat spacing = MAX(2, width / 4096);
    NSUInteger count = (NSUInteger)floor(MAX(0, width) / spacing) + 1;
    __attribute__((objc_precise_lifetime)) NSMutableData *slotsData =
        [NSMutableData dataWithLength:count * sizeof(JHHorizontalTick)];
    JHHorizontalTick *slots = slotsData.mutableBytes;
    NSUInteger first = NSNotFound, last = 0;
    JHHorizontalTick rightmost = {0};
    for (NSUInteger i = 0; i < ticks.count; i++) {
        CGFloat x = position(i);
        if (!isfinite(x)) continue;
        NSUInteger slot = (NSUInteger)MIN(count - 1, MAX(0, floor((x - origin.x) / spacing)));
        if (!slots[slot].indexPlusOne || x < slots[slot].x) slots[slot] = (JHHorizontalTick){i + 1, x};
        first = MIN(first, slot);
        if (!rightmost.indexPlusOne || x > rightmost.x) {
            rightmost = (JHHorizontalTick){i + 1, x};
            last = slot;
        }
    }
    if (first == NSNotFound) return;

    UIFont *font = [UIFont systemFontOfSize:self.xDescTextFontSize];
    CGRect bounds = self.bounds;
    CGFloat labelY = origin.y + labelOffset;
    CGFloat lastLabelLeft = CGFLOAT_MAX;
    if (first != last) {
        NSString *lastLabel = [ticks[rightmost.indexPlusOne - 1] description];
        lastLabelLeft = CGRectGetMinX(JHHorizontalLabelFrame(lastLabel, font, CGPointMake(rightmost.x, labelY), bounds));
        slots[last] = rightmost;
    }

    UIColor *color = self.xAndYLineColor;
    CGFloat lastTick = -CGFLOAT_MAX, labelEnd = -CGFLOAT_MAX;
    for (NSUInteger i = first; i <= last; i++) {
        JHHorizontalTick tick = slots[i];
        if (!tick.indexPlusOne) continue;
        BOOL endpoint = i == first || i == last;
        NSString *label = nil;
        CGRect labelFrame = CGRectZero;
        if (bounds.size.height >= font.lineHeight && tick.x >= labelEnd && (endpoint || tick.x < lastLabelLeft)) {
            label = [ticks[tick.indexPlusOne - 1] description];
            labelFrame = JHHorizontalLabelFrame(label, font, CGPointMake(tick.x, labelY), bounds);
            if (CGRectGetMinX(labelFrame) < labelEnd || (!endpoint && CGRectGetMaxX(labelFrame) + 2 > lastLabelLeft)) label = nil;
        }
        if (endpoint || label || (tick.x - lastTick >= 2 && rightmost.x - tick.x >= 2)) {
            [self drawLineWithContext:context andStarPoint:CGPointMake(tick.x, origin.y)
                          andEndPoint:CGPointMake(tick.x, origin.y - 3) andIsDottedLine:NO andColor:color];
            lastTick = tick.x;
        }
        if (label) {
            [self drawBoundedAxisLabel:label frame:labelFrame color:color font:font context:context];
            labelEnd = CGRectGetMaxX(labelFrame) + 2;
        }
    }
}

/// Draw one line when it fits and truncate long labels at a glyph boundary.
- (void)drawBoundedAxisLabel:(NSString *)text frame:(CGRect)frame color:(UIColor *)color
                        font:(UIFont *)font context:(CGContextRef)context {
    if (frame.size.height < font.lineHeight || CGRectIsEmpty(frame)) return;
    if ([text sizeWithAttributes:@{NSFontAttributeName:font}].width <= frame.size.width) {
        [self drawText:text andContext:context atPoint:frame.origin WithColor:color andFontSize:font.pointSize];
    } else {
        NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
        paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
        [text drawInRect:frame withAttributes:@{NSFontAttributeName:font, NSForegroundColorAttributeName:color,
                                               NSParagraphStyleAttributeName:paragraph}];
    }
}

#pragma mark - Chart overlays

/// Expose the chart and its controls as siblings when the chart normally speaks as one element.
- (BOOL)isAccessibilityElement {
    return [super isAccessibilityElement] && !_statusOverlay && !_overlayManager.subviews.count;
}

/// Preserve the chart summary, traits and descriptor alongside the original UIKit controls.
- (NSArray *)accessibilityElements {
    if (_statusOverlay) return @[_statusOverlay];
    NSArray *elements = [super accessibilityElements];
    if (!_overlayManager.subviews.count) return elements;
    if (elements) return [@[_overlayManager] arrayByAddingObjectsFromArray:elements];
    if (![super isAccessibilityElement]) return nil;
    if (!_spokenChart) _spokenChart = [[JHOverlayChartElement alloc] initWithAccessibilityContainer:self];
    _spokenChart.accessibilityLabel = self.accessibilityLabel;
    _spokenChart.accessibilityHint = self.accessibilityHint;
    _spokenChart.accessibilityTraits = self.accessibilityTraits;
    _spokenChart.accessibilityFrame = UIAccessibilityConvertFrameToScreenCoordinates(self.bounds,self);
    return @[_overlayManager,_spokenChart];
}

/// Lazily attach a single canvas so charts without overlays keep their existing view tree.
- (JHChartOverlayManager *)ensureOverlayManager {
    if (!_overlayManager) {
        _overlayManager = [[JHChartOverlayManager alloc] initWithChart:self];
        if (_dataCleared) [_overlayManager clearData];
    }
    return _overlayManager;
}

/// Exclude touches on interactive overlay controls from the chart's own recognizers.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (_statusOverlay) return NO;
    if (_overlayManager && [_overlayManager hitTest:[gesture locationInView:_overlayManager] withEvent:nil]) return NO;
    return [super gestureRecognizerShouldBegin:gesture];
}

/// Attach a control or decoration to the visible chart.
- (JHChartOverlay *)addOverlayView:(UIView *)view position:(JHChartPosition)position {
    return [[self ensureOverlayManager] attach:view position:position index:NSNotFound secondary:NSNotFound];
}

/// Select the first visible mark at an original input index.
- (JHChartOverlay *)addOverlayView:(UIView *)view atIndex:(NSUInteger)index {
    return [self addOverlayView:view atIndex:index secondaryIndex:NSNotFound];
}

/// Preserve both original indexes across scrolling, filtering and resubmission.
- (JHChartOverlay *)addOverlayView:(UIView *)view atIndex:(NSUInteger)index secondaryIndex:(NSUInteger)secondary {
    return [[self ensureOverlayManager] attach:view position:-1 index:index secondary:secondary];
}

/// Look up a caller-supplied identifier without creating the manager.
- (JHChartOverlay *)overlayForIdentifier:(NSString *)identifier {
    return [_overlayManager overlayForIdentifier:identifier];
}

/// Keep reuse pools isolated across provider changes.
- (void)setOverlayViewProvider:(JHChartViewProvider)provider {
    _overlayViewProvider = [provider copy];
    if (provider) [self ensureOverlayManager];
    [_overlayManager resetProvider];
}

/// Adjust the batch budget without discarding individual views.
- (void)setMaximumVisibleOverlays:(NSUInteger)limit {
    _maximumVisibleOverlays = limit;
    [_overlayManager resetProvider];
}

/// Keep application event handlers independent from the tooltip's selection subscription.
- (void)setTooltipViewProvider:(JHChartViewProvider)provider {
    _tooltipViewProvider = [provider copy];
    if (provider) {
        [self ensureOverlayManager];
        [_inspectionLabel removeFromSuperview];
    }
    [_overlayManager resetTooltip];
    [self chartEventObservationDidChange];
}

/// Refresh provider contents after a model or theme change.
- (void)reloadOverlays { [_overlayManager reload]; }
/// Dismiss the custom selection view.
- (void)dismissTooltip { [_overlayManager dismissTooltip]; }

/// Release all framework-owned overlay views and the caller's provider blocks.
- (void)removeAllOverlays {
    _overlayViewProvider = nil;
    _tooltipViewProvider = nil;
    JHChartOverlayManager *manager = _overlayManager;
    _overlayManager = nil;
    _spokenChart = nil;
    [manager removeAll];
    [self chartEventObservationDidChange];
}

/// Rebind to the final input order after submission or insertion of historical data.
- (void)refreshSubmittedOverlays { [_overlayManager prepareForSubmission]; }

/// Charts that keep a native selection over a submission can supply its current identity.
- (NSDictionary *)retainedTooltipDetails { return nil; }

/// Access the active selection without re-emitting a gesture or waking an idle chart.
- (NSDictionary *)activeTooltipDetails { return _overlayManager.selection; }

/// A repeated hit may reopen a dismissed tooltip without notifying selection delegates again.
- (void)restoreTooltipIfNeeded:(NSDictionary *)details {
    if (_tooltipViewProvider && !_overlayManager.selection) [_overlayManager selectElement:details];
}

/// Schedule one geometry update per layout pass, independently of event logging.
- (void)invalidateOverlayPositions { [_overlayManager setNeedsLayout]; }

/// Invalidate only the affected provider view when a live chart replaces one value.
- (void)reloadOverlayAtIndex:(NSUInteger)index details:(NSDictionary *)details {
    [_overlayManager reloadIndex:index details:details];
}

/// Ordinary parent scroll views move the entire chart as a unit.
- (CGRect)overlayBounds { return self.bounds; }

/// Concrete charts supply the same coordinates as their rendered marks.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {}

/// Most selections use the same projected element as an individual attachment.
- (BOOL)resolveTooltip:(NSDictionary *)details frame:(CGRect *)frame { return NO; }

/// Financial charts bind dates to their submitted candles.
- (BOOL)resolveCandleDate:(NSDate *)date price:(double)price point:(CGPoint *)point { return NO; }

#pragma mark - Rendering lifecycle

/// Changing the callback must not replace or multiply active gesture recognizers.
- (void)setEventHandler:(JHChartEventHandler)eventHandler {
    _eventHandler = [eventHandler copy];
    [self updateEventObservation];
}

/// Diagnostics work without an application callback.
- (void)setDebugEnabled:(BOOL)debugEnabled {
    _debugEnabled = debugEnabled;
    [self updateEventObservation];
}

/// Keep idle charts free of observation overhead and leave their own recognizers intact.
- (void)updateEventObservation {
    BOOL needed = _eventHandler != nil || _debugEnabled;
    if (needed == (_eventObserver != nil)) return;
    if (needed) {
        _lastEventBounds = CGRectNull;
        _eventObserver = [[JHChartEventObserver alloc] initWithChart:self];
    } else {
        [_eventObserver detach];
        _eventObserver = nil;
    }
    [self chartEventObservationDidChange];
}

/// Let chart-specific handlers skip payload construction when nobody is listening.
- (BOOL)observesChartEvents { return _eventObserver != nil || _tooltipViewProvider != nil; }

/// Subclasses with delegate-gated hit testing can update it when observation changes.
- (void)chartEventObservationDidChange {}

/// Discrete actions have a single completed phase.
- (void)emitChartEvent:(JHChartEventType)type details:(NSDictionary *)details {
    if (_tooltipViewProvider) {
        if (details && [type isEqual:JHChartEventSelection]) [_overlayManager selectElement:details];
        if ([type isEqual:JHChartEventDeselection]) [self dismissTooltip];
    }
    [_eventObserver emit:type phase:UIGestureRecognizerStateEnded details:details];
}

/// Publish the phase only after the associated state is available.
- (void)emitChartEvent:(JHChartEventType)type phase:(UIGestureRecognizerState)phase details:(NSDictionary *)details {
    [_eventObserver emit:type phase:phase details:details];
}

/// Bracket a submission once, including empty input, cached paths and derived charts.
- (void)showAnimation {
    if (_revealMask) [self finishReveal];
    [_eventObserver emit:JHChartEventSubmit phase:UIGestureRecognizerStateBegan details:nil];
    _dataCleared = NO;
    [self submitChartContent];
    [self refreshSubmittedOverlays];
    [_eventObserver emit:JHChartEventSubmit phase:UIGestureRecognizerStateEnded details:nil];
}

/// Subclasses prepare their immutable data or layer tree here.
- (void)submitChartContent {}

/// Distinguish a drawing pass from submission, which may precede or skip painting.
- (void)performChartRender:(NSString *)source drawing:(void (^)(void))drawing {
    if (!_eventObserver) { drawing(); return; }
    NSDictionary *details = @{@"source":source, @"size":[NSValue valueWithCGSize:self.bounds.size]};
    [_eventObserver emit:JHChartEventRender phase:UIGestureRecognizerStateBegan details:details];
    drawing();
    [_eventObserver emit:JHChartEventRender phase:UIGestureRecognizerStateEnded details:details];
}

/// Internal rebuilding must not report that the caller cleared the chart.
- (void)clear {
    _dataCleared = YES;
    if (_revealMask) [self finishReveal];
    [self clearChartContent];
    [_overlayManager clearData];
    [self emitChartEvent:JHChartEventClear details:nil];
}

/// Cancel the framework's animations and readouts while preserving caller-owned layers and animations.
- (void)clearChartContent {
    [self hideStatusMessage];
    _presentationPending = NO;
    [self cancelChartAppearanceOnLayer:self.layer];
    [self clearDataSelection];
}

/// Respect UIKit's Reduce Motion setting and disabled animation transactions.
- (NSTimeInterval)effectiveAnimationDuration {
    return isfinite(_animationDuration) && _animationDuration > 0 && !UIAccessibilityIsReduceMotionEnabled() &&
        UIView.areAnimationsEnabled ? _animationDuration : 0;
}

/// Clear the previous selection and start the entrance animation once content is submitted.
- (void)presentChartContent:(BOOL)hasContent {
    [self clearDataSelection];
    _presentationPending = hasContent && CGRectIsEmpty(self.bounds) && [self effectiveAnimationDuration] > 0;
    if (hasContent && !_presentationPending) [self animateChartLayer:self.layer];
    else [self cancelChartAppearanceOnLayer:self.layer];
}

/// Defer the entrance animation until Auto Layout supplies the chart size.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_revealMask && !CGRectEqualToRect(_revealMask.frame, self.bounds)) [self finishReveal];
    if (_overlayManager) {
        _overlayManager.frame = self.bounds;
        _overlayManager.bounds = self.bounds;
        if (self.subviews.lastObject != _overlayManager && !_statusOverlay) [self bringSubviewToFront:_overlayManager];
        [_overlayManager setNeedsLayout];
    }
    if (_eventObserver && !CGRectEqualToRect(_lastEventBounds, self.bounds)) {
        _lastEventBounds = self.bounds;
        [self emitChartEvent:JHChartEventLayout details:@{@"size":[NSValue valueWithCGSize:self.bounds.size]}];
    }
    if (_statusOverlay) {
        // UIKit hit testing uses subview order, independently of CALayer.zPosition.
        if (self.subviews.lastObject != _statusOverlay) [self bringSubviewToFront:_statusOverlay];
        _statusOverlay.frame = self.bounds;
        CGRect area = _statusOverlay.bounds;
        CGFloat offset = _statusSpinner.isAnimating ? 17 : 0;
        _statusText.frame = CGRectMake(6, CGRectGetMidY(area) - 24 + offset, MAX(0, area.size.width - 12), 48);
        _statusSpinner.center = CGPointMake(CGRectGetMidX(area), CGRectGetMidY(area) - 22);
    }
    if (_selectedData && !CGRectEqualToRect(_inspectionBounds, self.bounds)) [self clearDataSelection];
    if (_presentationPending && !CGRectIsEmpty(self.bounds)) {
        _presentationPending = NO;
        [self animateChartLayer:self.layer];
    }
}

/// Animate a temporary mask from the lower left. The full-size model mask keeps snapshots complete.
- (BOOL)revealWithHorizontalDuration:(NSTimeInterval)horizontal verticalDuration:(NSTimeInterval)vertical {
    [self layoutIfNeeded];
    if (_revealMask) [self finishReveal];
    if (self.layer.mask || CGRectIsEmpty(self.bounds) || UIAccessibilityIsReduceMotionEnabled() ||
        !UIView.areAnimationsEnabled || !isfinite(horizontal) || !isfinite(vertical) ||
        horizontal < 0 || vertical < 0 || (horizontal == 0 && vertical == 0)) return NO;

    CALayer *mask = [CALayer layer];
    mask.backgroundColor = UIColor.blackColor.CGColor;
    mask.anchorPoint = CGPointMake(0, 1);
    mask.frame = self.bounds;
    _revealMask = mask;
    __weak typeof(self) weakSelf = self;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [CATransaction setCompletionBlock:^{
        JHChart *chart = weakSelf;
        if (chart.revealMask == mask) [chart finishReveal];
    }];
    self.layer.mask = mask;
    [self revealDimension:@"bounds.size.width" length:mask.bounds.size.width duration:horizontal];
    [self revealDimension:@"bounds.size.height" length:mask.bounds.size.height duration:vertical];
    [CATransaction commit];
    return YES;
}

/// Leave an axis fully visible if the caller only wants the other dimension animated.
- (void)revealDimension:(NSString *)key length:(CGFloat)length duration:(NSTimeInterval)duration {
    if (duration <= 0) return;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:key];
    animation.fromValue = @0;
    animation.toValue = @(length);
    animation.duration = duration;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_revealMask addAnimation:animation forKey:key];
}

/// A caller-supplied replacement mask belongs to the app, even if a prior reveal is completing.
- (void)finishReveal {
    CALayer *mask = _revealMask;
    _revealMask = nil;
    if (self.layer.mask == mask) self.layer.mask = nil;
    [mask removeAllAnimations];
}

/// Fade the presentation layer while preserving model state and hit coordinates.
- (void)animateChartLayer:(CALayer *)layer {
    NSTimeInterval duration = [self effectiveAnimationDuration];
    [self cancelChartAppearanceOnLayer:layer];
    if (duration <= 0) return;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
    animation.fromValue = @(0.2 * layer.opacity);
    animation.toValue = @(layer.opacity);
    animation.duration = duration;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [layer addAnimation:animation forKey:JHChartAppearanceAnimation];
}

/// Cancel the framework's fade-in on the specified layer.
- (void)cancelChartAppearanceOnLayer:(CALayer *)layer {
    [layer removeAnimationForKey:JHChartAppearanceAnimation];
}

#pragma mark - Data inspection

/// Install the recognizers when the caller enables data readouts.
- (void)setDataInspectionEnabled:(BOOL)enabled {
    if (enabled == _dataInspectionEnabled) return;
    _dataInspectionEnabled = enabled;
    if (enabled) {
        _inspectionTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(inspectChartData:)];
        _inspectionPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(inspectChartData:)];
        _inspectionTap.cancelsTouchesInView = NO;
        _inspectionPress.cancelsTouchesInView = NO;
        [_inspectionTap requireGestureRecognizerToFail:_inspectionPress];
        [self addGestureRecognizer:_inspectionTap];
        [self addGestureRecognizer:_inspectionPress];
    } else {
        [self removeGestureRecognizer:_inspectionTap];
        [self removeGestureRecognizer:_inspectionPress];
        _inspectionTap = nil;
        _inspectionPress = nil;
        [self clearDataSelection];
    }
}

/// Read data when a long press starts or moves, or when a tap ends.
- (void)inspectChartData:(UIGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateCancelled) {
        [self clearDataSelection];
    } else if (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged ||
               ([gesture isKindOfClass:UITapGestureRecognizer.class] && gesture.state == UIGestureRecognizerStateEnded)) {
        [self selectDataAtPoint:[gesture locationInView:self]];
    }
}

/// Subclasses without a common readout can provide their own selection API.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point { return nil; }

/// Use the same highlighted readout for hit tests and gestures.
- (BOOL)selectDataAtPoint:(CGPoint)point {
    if (_statusOverlay) return NO;
    JHChartDataSelection *selection = [self dataSelectionAtPoint:point];
    if (!selection) {
        [self clearDataSelection];
        return NO;
    }
    BOOL changed = !_selectedData || _selectedData.index != selection.index ||
        _selectedData.secondaryIndex != selection.secondaryIndex || ![_selectedData.readings isEqualToDictionary:selection.readings];
    _selectedData = selection;
    if (!_tooltipViewProvider) [self displayDataSelection:selection nearPoint:point];
    else _inspectionBounds = self.bounds;
    if (changed && _dataSelectionHandler) _dataSelectionHandler(self, selection);
    if ((changed && self.observesChartEvents) || (_tooltipViewProvider && !_overlayManager.selection)) {
        NSDictionary *details = @{@"source":@"readout", @"index":@(selection.index),
                                  @"secondaryIndex":@(selection.secondaryIndex), @"selection":selection};
        if (changed) [self emitChartEvent:JHChartEventSelection details:details];
        else [_overlayManager selectElement:details];
    }
    return YES;
}

/// Convert ancestor clipping bounds to chart coordinates to account for scrolling and zooming.
- (CGRect)visibleReadoutBounds {
    CGRect bounds = self.bounds;
    for (UIView *view = self.superview; view && !CGRectIsEmpty(bounds); view = view.superview) {
        if (view.clipsToBounds) bounds = CGRectIntersection(bounds, [self convertRect:view.bounds fromView:view]);
    }
    return bounds;
}

/// Create the readout label and reuse it across selections.
- (UILabel *)makeInspectionLabel {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.94];
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:12];
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.userInteractionEnabled = NO;
    label.layer.zPosition = 6;
    label.accessibilityIdentifier = @"chart-data-readout";
    label.layer.cornerRadius = 5;
    label.clipsToBounds = YES;
    return label;
}

/// Format localized readings in a stable field order.
static NSString *JHChartReadoutText(JHChartDataSelection *selection) {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    if (selection.title.length) [lines addObject:selection.title];
    for (NSString *key in [selection.readings.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSString *value = [NSString localizedStringWithFormat:@"%.8g", selection.readings[key].doubleValue];
        [lines addObject:[NSString stringWithFormat:@"%@  %@", NSLocalizedString(key, nil), value]];
    }
    return [lines componentsJoinedByString:@"\n"];
}

/// Prefer placing the readout above the touch and keep it inside the visible area.
- (void)displayDataSelection:(JHChartDataSelection *)selection nearPoint:(CGPoint)point {
    if (!_inspectionLabel) _inspectionLabel = [self makeInspectionLabel];
    if (!_inspectionLabel.superview) [self addSubview:_inspectionLabel];
    NSString *custom = _dataReadoutFormatter ? _dataReadoutFormatter(selection) : nil;
    _inspectionLabel.text = custom ?: JHChartReadoutText(selection);
    CGRect visibleBounds = [self visibleReadoutBounds];
    if (CGRectIsEmpty(visibleBounds) || visibleBounds.size.width <= 8 || visibleBounds.size.height <= 8) {
        _inspectionLabel.hidden = YES;
        return;
    }
    CGRect area = CGRectInset(visibleBounds, 4, 4);
    CGSize fitted = [_inspectionLabel sizeThatFits:area.size];
    CGSize size = CGSizeMake(MIN(area.size.width, fitted.width + 16), MIN(area.size.height, fitted.height + 8));
    CGFloat x = MAX(CGRectGetMinX(area), MIN(CGRectGetMaxX(area) - size.width, point.x - size.width / 2));
    CGFloat y = point.y - size.height - 14;
    if (y < CGRectGetMinY(area)) y = point.y + 14;
    y = MAX(CGRectGetMinY(area), MIN(CGRectGetMaxY(area) - size.height, y));
    _inspectionBounds = self.bounds;
    _inspectionLabel.frame = (CGRect){CGPointMake(x, y), size};
    _inspectionLabel.hidden = NO;
}

/// Detach the reusable readout so the next selection sits above any replacement chart layers.
- (void)clearDataSelection {
    JHChartDataSelection *previous = _selectedData;
    _selectedData = nil;
    [_inspectionLabel removeFromSuperview];
    if (previous && self.observesChartEvents) [self emitChartEvent:JHChartEventDeselection
        details:@{@"source":@"readout", @"index":@(previous.index), @"selection":previous}];
}

#pragma mark - Status and export

/// Cover the previous plot while a request is pending or no records are available.
- (void)showStatusMessage:(NSString *)message loading:(BOOL)loading {
    [self clearDataSelection];
    [self dismissTooltip];
    if (!_statusOverlay) {
        _statusOverlay = [[UIView alloc] initWithFrame:self.bounds];
        _statusOverlay.accessibilityViewIsModal = YES;
        _statusOverlay.clipsToBounds = YES;
        _statusOverlay.layer.zPosition = 10;
        _statusText = [UILabel new];
        _statusText.numberOfLines = 2;
        _statusText.font = [UIFont systemFontOfSize:14];
        _statusText.textAlignment = NSTextAlignmentCenter;
        _statusText.accessibilityIdentifier = @"chart-status";
        _statusSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        [_statusOverlay addSubview:_statusText];
        [_statusOverlay addSubview:_statusSpinner];
        [self addSubview:_statusOverlay];
    }
    _statusOverlay.backgroundColor = UIColor.whiteColor;
    _statusText.textColor = UIColor.darkGrayColor;
    _statusText.text = message;
    if (loading) [_statusSpinner startAnimating];
    else [_statusSpinner stopAnimating];
    [self setNeedsLayout];
    if (_eventObserver) [self emitChartEvent:JHChartEventStatus details:@{@"source":loading ? @"loading" : @"message"}];
}

/// Release the temporary overlay and its activity indicator together.
- (void)hideStatusMessage {
    if (!_statusOverlay) return;
    [_statusSpinner stopAnimating];
    [_statusOverlay removeFromSuperview];
    _statusOverlay = nil;
    _statusText = nil;
    _statusSpinner = nil;
    if (_eventObserver) [self emitChartEvent:JHChartEventStatus details:@{@"source":@"hidden"}];
}

/// Keep snapshots within a bounded bitmap allocation and reject invalid sizes before creating a context.
- (BOOL)canExportAtScale:(CGFloat)scale {
    if (!NSThread.isMainThread || !isfinite(scale) || scale <= 0) return NO;
    [self layoutIfNeeded];
    CGFloat width = ceil(self.bounds.size.width * scale), height = ceil(self.bounds.size.height * scale);
    return width > 0 && height > 0 && width <= 16384 && height <= 16384 && width * height <= 16777216;
}

/// Use model layers so exports during an entrance animation show the full chart.
- (void)renderChartForExport {
    [self.layer displayIfNeeded];
    if (_overlayManager) {
        [_overlayManager performExport:^{ [self.layer renderInContext:UIGraphicsGetCurrentContext()]; }];
    } else [self.layer renderInContext:UIGraphicsGetCurrentContext()];
}

/// Report one result per public export, even when a PNG reuses the bitmap implementation.
- (void)reportExport:(NSString *)format success:(BOOL)success {
    if (NSThread.isMainThread && _eventObserver) [self emitChartEvent:JHChartEventExport
        phase:success ? UIGestureRecognizerStateEnded : UIGestureRecognizerStateFailed
        details:@{@"source":format, @"success":@(success)}];
}

/// Capture transparent backgrounds and let the caller choose the pixel scale.
- (UIImage *)chartImageWithScale:(CGFloat)scale {
    UIImage *image = [self snapshotAtScale:scale];
    [self reportExport:@"image" success:image != nil];
    return image;
}

/// Build the bitmap without duplicating a public export event.
- (UIImage *)snapshotAtScale:(CGFloat)scale {
    if (![self canExportAtScale:scale]) return nil;
    UIGraphicsBeginImageContextWithOptions(self.bounds.size, NO, scale);
    [self renderChartForExport];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

/// Preserve alpha when exporting a chart to PNG.
- (NSData *)chartPNGDataWithScale:(CGFloat)scale {
    UIImage *image = [self snapshotAtScale:scale];
    NSData *data = image ? UIImagePNGRepresentation(image) : nil;
    [self reportExport:@"png" success:data != nil];
    return data;
}

/// Flatten transparent pixels onto white for JPEG output.
- (NSData *)chartJPEGDataWithScale:(CGFloat)scale quality:(CGFloat)quality {
    if (!isfinite(quality) || quality < 0 || quality > 1 || ![self canExportAtScale:scale]) {
        [self reportExport:@"jpeg" success:NO];
        return nil;
    }
    UIGraphicsBeginImageContextWithOptions(self.bounds.size, YES, scale);
    [UIColor.whiteColor setFill];
    UIRectFill((CGRect){CGPointZero, self.bounds.size});
    [self renderChartForExport];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    NSData *data = image ? UIImageJPEGRepresentation(image, quality) : nil;
    [self reportExport:@"jpeg" success:data != nil];
    return data;
}

/// Render one chart per PDF page at its current dimensions.
- (NSData *)chartPDFData {
    if (![self canExportAtScale:1]) {
        [self reportExport:@"pdf" success:NO];
        return nil;
    }
    NSMutableData *pdf = [NSMutableData data];
    UIGraphicsBeginPDFContextToData(pdf, (CGRect){CGPointZero, self.bounds.size}, nil);
    UIGraphicsBeginPDFPage();
    [self renderChartForExport];
    UIGraphicsEndPDFContext();
    [self reportExport:@"pdf" success:pdf.length > 0];
    return pdf;
}

/// Encode each field separately so commas, quotes and embedded newlines survive spreadsheet import.
+ (NSData *)CSVDataForRows:(NSArray<NSArray *> *)rows {
    NSMutableString *csv = [NSMutableString string];
    NSCharacterSet *formula = [NSCharacterSet characterSetWithCharactersInString:@"=+-@"];
    for (NSArray *row in rows) {
        NSMutableArray *fields = [NSMutableArray arrayWithCapacity:row.count];
        for (id cell in row) {
            if (cell == NSNull.null || [cell isKindOfClass:NSNumber.class]) {
                [fields addObject:cell != NSNull.null && isfinite([cell doubleValue]) ? [cell stringValue] : @""];
                continue;
            }
            NSString *value = [cell description];
            NSString *trimmed = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (trimmed.length && [formula characterIsMember:[trimmed characterAtIndex:0]]) value = [@"'" stringByAppendingString:value];
            value = [value stringByReplacingOccurrencesOfString:@"\"" withString:@"\"\""];
            [fields addObject:[NSString stringWithFormat:@"\"%@\"", value]];
        }
        [csv appendFormat:@"%@\r\n", [fields componentsJoinedByString:@","]];
    }
    return [csv dataUsingEncoding:NSUTF8StringEncoding];
}

#pragma mark - Drawing helpers

/// Use a default guide line width. Line charts can supply a separate axis width.
- (CGFloat)chartStrokeWidth {
    return 0.3;
}

/// Draw a segment at the chart's stroke width and restore the caller's stroke state.
- (void)drawLineWithContext:(CGContextRef)context andStarPoint:(CGPoint)start andEndPoint:(CGPoint)end
            andIsDottedLine:(BOOL)isDotted andColor:(UIColor *)color {
    CGContextSaveGState(context);
    CGContextSetLineDash(context, 0, NULL, 0);
    CGContextMoveToPoint(context, start.x, start.y);
    CGContextAddLineToPoint(context, end.x, end.y);
    CGContextSetLineWidth(context, [self chartStrokeWidth]);
    [color setStroke];

    if (isDotted) {
        const CGFloat dashLengths[] = {1.5, 2};
        CGContextSetLineDash(context, 0, dashLengths, 2);
    }
    CGContextMoveToPoint(context, end.x, end.y);
    CGContextDrawPath(context, kCGPathFillStroke);
    CGContextRestoreGState(context);
}

/// Draw a single line of text at the origin with the specified font size and color.
- (void)drawText:(NSString *)text andContext:(CGContextRef)context atPoint:(CGPoint)point
       WithColor:(UIColor *)color andFontSize:(CGFloat)fontSize {
    NSDictionary *attributes = @{NSFontAttributeName:[UIFont systemFontOfSize:fontSize],
                                 NSForegroundColorAttributeName:color};
    [[NSString stringWithFormat:@"%@", text] drawAtPoint:point withAttributes:attributes];
    [color setFill];
    CGContextDrawPath(context, kCGPathFill);
}

/// Draw text in a rectangle using the given font.
- (void)drawText:(NSString *)text context:(CGContextRef)context atPoint:(CGRect)rect
       WithColor:(UIColor *)color font:(UIFont *)font {
    NSDictionary *attributes = @{NSFontAttributeName:font, NSForegroundColorAttributeName:color};
    [[NSString stringWithFormat:@"%@", text] drawInRect:rect withAttributes:attributes];
    [color setFill];
    CGContextDrawPath(context, kCGPathFill);
}

/// Measure text with the legacy API's default font size and size constraints.
- (CGFloat)getTextWithWhenDrawWithText:(NSString *)text {
    NSDictionary *attributes = @{NSFontAttributeName:[UIFont systemFontOfSize:7]};
    CGRect bounds = [[NSString stringWithFormat:@"%@", text] boundingRectWithSize:CGSizeMake(100, 15)
                                               options:NSStringDrawingUsesLineFragmentOrigin
                                            attributes:attributes context:nil];
    return bounds.size.width;
}

/// Draw the legacy API's fixed-size color swatch at the given origin.
- (void)drawQuartWithColor:(UIColor *)color andBeginPoint:(CGPoint)point andContext:(CGContextRef)context {
    CGContextAddRect(context, CGRectMake(point.x, point.y, 10, 10));
    [color setFill];
    [color setStroke];
    CGContextDrawPath(context, kCGPathFillStroke);
}

/// Draw a circular marker with the specified radius.
- (void)drawPointWithRedius:(CGFloat)radius andColor:(UIColor *)color andPoint:(CGPoint)point
                  andContext:(CGContextRef)context {
    CGContextAddArc(context, point.x, point.y, radius, 0, M_PI * 2, YES);
    [color setFill];
    CGContextDrawPath(context, kCGPathFill);
}

/// Measure text for the given font size and space, including wrapping and last-line truncation.
- (CGSize)sizeOfStringWithMaxSize:(CGSize)maxSize textFont:(CGFloat)fontSize aimString:(NSString *)text {
    NSStringDrawingOptions options = NSStringDrawingUsesFontLeading | NSStringDrawingUsesLineFragmentOrigin |
        NSStringDrawingTruncatesLastVisibleLine;
    NSDictionary *attributes = @{NSFontAttributeName:[UIFont systemFontOfSize:fontSize]};
    return [[NSString stringWithFormat:@"%@", text] boundingRectWithSize:maxSize
                                              options:options attributes:attributes context:nil].size;
}

#pragma mark - Accessibility

/// Invalidate the accessibility descriptor after the title or data changes.
- (void)invalidateGeneratedDescriptor {
    if (@available(iOS 15.0, macCatalyst 15.0, *)) _generatedChartDescriptor = nil;
}

/// Reset VoiceOver navigation to the summary when data or the summary changes.
- (void)invalidateChartAccessibility {
    [self invalidateGeneratedDescriptor];
    if ([super isAccessibilityElement]) self.accessibilityValue = _chartAccessibilitySummary;
}

/// Refresh the generated audio graph descriptor when the chart title changes.
- (void)setChartTitle:(NSString *)title {
    _chartTitle = [title copy];
    [self invalidateGeneratedDescriptor];
}

/// Use the new summary for both standard announcements and audio graphs.
- (void)setChartAccessibilitySummary:(NSString *)summary {
    _chartAccessibilitySummary = [summary copy];
    [self invalidateChartAccessibility];
}

/// Regenerate the X-axis descriptor when its title changes.
- (void)setChartAccessibilityXTitle:(NSString *)title {
    _chartAccessibilityXTitle = [title copy];
    [self invalidateGeneratedDescriptor];
}

/// Regenerate the Y-axis descriptor when its title changes.
- (void)setChartAccessibilityYTitle:(NSString *)title {
    _chartAccessibilityYTitle = [title copy];
    [self invalidateGeneratedDescriptor];
}

/// Store the series names for both spoken readouts and chart descriptions.
- (void)setChartAccessibilitySeriesNames:(NSArray<NSString *> *)names {
    _chartAccessibilitySeriesNames = [names copy];
    [self invalidateGeneratedDescriptor];
}

/// Prefer the descriptor provided by the caller.
- (AXChartDescriptor *)accessibilityChartDescriptor {
    if (_accessibilityChartDescriptor) return _accessibilityChartDescriptor;
    if (!_generatedChartDescriptor) _generatedChartDescriptor = [self makeChartAccessibilityDescriptor];
    _generatedChartDescriptor.contentFrame = [self convertRect:JHChartInsetPlot(self.bounds, self.contentInsets) toView:self.superview];
    return _generatedChartDescriptor;
}

/// Charts without a default data representation can still supply a custom descriptor.
- (AXChartDescriptor *)makeChartAccessibilityDescriptor {
    return nil;
}

/// Prefer caller-supplied series names for spoken output.
- (NSString *)accessibilityNameForSeries:(NSUInteger)series {
    return series < _chartAccessibilitySeriesNames.count ? _chartAccessibilitySeriesNames[series] :
        [NSString localizedStringWithFormat:NSLocalizedString(@"Series %lu", nil), (unsigned long)series + 1];
}

/// Keep ordered extrema in each audio graph bucket to limit accessibility objects for large datasets.
- (AXChartDescriptor *)descriptorWithXValues:(NSArray *)xValues
                                   direction:(AXChartDescriptorContentDirection)direction
                                 seriesCount:(NSUInteger)seriesCount continuous:(BOOL)continuous
                                     xLabels:(NSString *(^)(NSUInteger index))xLabels
                                      values:(double (^)(NSUInteger series, NSUInteger index))values {
    if (!xValues.count || !seriesCount) return nil;
    id first = xValues.firstObject;
    BOOL dates = [first isKindOfClass:NSDate.class];
    BOOL numeric = dates || [first isKindOfClass:NSNumber.class];
    NSMutableArray<AXDataSeriesDescriptor *> *series = [NSMutableArray array];
    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    double minimum = INFINITY, maximum = -INFINITY;
    NSUInteger bucketSize = MAX((NSUInteger)1, (xValues.count + 255) / 256);
    for (NSUInteger m = 0; m < seriesCount; m++) {
        NSMutableArray<AXDataPoint *> *points = [NSMutableArray array];
        BOOL inGap = NO, hasValue = NO;
        NSUInteger cursor = 0;
        while (cursor < xValues.count) {
            NSUInteger end = MIN(cursor - cursor % bucketSize + bucketSize, xValues.count);
            NSUInteger low = NSNotFound, high = NSNotFound;
            double lowValue = INFINITY, highValue = -INFINITY;
            for (; cursor < end; cursor++) {
                double value = values(m, cursor);
                if (!isfinite(value)) {
                    if (!continuous) continue;
                    // Emit extrema before the gap, then record the break on the next pass so buckets stay on one side of the gap.
                    if (low != NSNotFound) break;
                    if (!inGap) {
                        AXDataPointValue *x = [self accessibilityXValue:xValues[cursor] numeric:numeric dates:dates index:cursor];
                        [points addObject:[[AXDataPoint alloc] initWithX:x y:nil]];
                        [used addIndex:cursor];
                    }
                    inGap = YES;
                    continue;
                }
                inGap = NO;
                hasValue = YES;
                if (value < lowValue) { lowValue = value; low = cursor; }
                if (value > highValue) { highValue = value; high = cursor; }
            }
            if (low == NSNotFound) continue;
            minimum = MIN(minimum, lowValue);
            maximum = MAX(maximum, highValue);
            NSUInteger indexes[] = {MIN(low, high), MAX(low, high)};
            for (NSUInteger j = 0; j < (low == high ? 1 : 2); j++) {
                NSUInteger i = indexes[j];
                AXDataPointValue *xValue = [self accessibilityXValue:xValues[i] numeric:numeric dates:dates index:i];
                AXDataPointValue *yValue = [AXDataPointValue valueWithNumber:values(m, i)];
                [points addObject:[[AXDataPoint alloc] initWithX:xValue y:yValue additionalValues:nil label:xLabels(i)]];
                [used addIndex:i];
            }
        }
        if (hasValue) {
            NSString *name = [self accessibilityNameForSeries:m];
            [series addObject:[[AXDataSeriesDescriptor alloc] initWithName:name isContinuous:continuous dataPoints:points]];
        }
    }
    if (!series.count || !isfinite(minimum)) return nil;
    NSString *xTitle = _chartAccessibilityXTitle ?: NSLocalizedString(@"X axis", nil);
    id<AXDataAxisDescriptor> xAxis;
    if (numeric) {
        double a = [self accessibilityXValue:first numeric:YES dates:dates index:0].number;
        double b = [self accessibilityXValue:xValues.lastObject numeric:YES dates:dates index:xValues.count - 1].number;
        xAxis = [[AXNumericDataAxisDescriptor alloc] initWithTitle:xTitle lowerBound:MIN(a,b) upperBound:MAX(a,b)
                                                 gridlinePositions:nil valueDescriptionProvider:^NSString *(double value) {
            if (dates) return [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:value]
                                                              dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
            return [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
        }];
    } else {
        NSMutableOrderedSet *labels = [NSMutableOrderedSet orderedSet];
        [used enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
            [labels addObject:[xValues[index] description]];
        }];
        xAxis = [[AXCategoricalDataAxisDescriptor alloc] initWithTitle:xTitle categoryOrder:labels.array];
    }
    AXNumericDataAxisDescriptor *yAxis = [[AXNumericDataAxisDescriptor alloc]
        initWithTitle:_chartAccessibilityYTitle ?: NSLocalizedString(@"Values", nil)
        lowerBound:minimum upperBound:maximum gridlinePositions:nil valueDescriptionProvider:^NSString *(double value) {
            return [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
        }];
    AXChartDescriptor *descriptor = [[AXChartDescriptor alloc] initWithTitle:self.chartTitle ?: self.accessibilityLabel
        summary:_chartAccessibilitySummary xAxisDescriptor:xAxis yAxisDescriptor:yAxis series:series];
    descriptor.contentDirection = direction;
    return descriptor;
}

/// Convert an accessibility sample coordinate for the axis type.
- (AXDataPointValue *)accessibilityXValue:(id)value numeric:(BOOL)numeric dates:(BOOL)dates index:(NSUInteger)index
    API_AVAILABLE(ios(15.0), macCatalyst(15.0)) {
    if (!numeric) return [AXDataPointValue valueWithCategory:[value description]];
    double coordinate = dates ? [value timeIntervalSinceReferenceDate] : [value doubleValue];
    return [AXDataPointValue valueWithNumber:isfinite(coordinate) ? coordinate : index];
}
@end
