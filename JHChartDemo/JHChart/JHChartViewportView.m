#import "JHChartViewportView.h"
#import "JHChartRenderingInternal.h"

@interface JHChartViewportView () <UIScrollViewDelegate>
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIView *canvas;
@property (nonatomic) CGSize laidOutChartSize;
@property (nonatomic, strong) UIPinchGestureRecognizer *axisPinch;
@property (nonatomic) CGFloat axisScale;
@property (nonatomic) CGFloat pinchStartScale;
@end

@implementation JHChartViewportView

/// Use UIKit's pan and pinch gestures while laying out the chart at its unzoomed size.
- (instancetype)initWithChart:(JHChart *)chart {
    if ((self = [super initWithFrame:chart.frame])) {
        _chart = chart;
        _maximumZoomScale = 4;
        _axisScale = 1;
        _scrollView = [[UIScrollView alloc] initWithFrame:self.bounds];
        _scrollView.delegate = self;
        _scrollView.minimumZoomScale = 1;
        _scrollView.maximumZoomScale = _maximumZoomScale;
        if (@available(iOS 11.0, *)) _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _canvas = [[UIView alloc] initWithFrame:CGRectZero];
        [_canvas addSubview:chart];
        [_scrollView addSubview:_canvas];
        [self addSubview:_scrollView];
    }
    return self;
}

/// Set the unzoomed size. A zero dimension follows the container's size.
- (void)setChartSize:(CGSize)chartSize {
    if (!isfinite(chartSize.width) || !isfinite(chartSize.height) || chartSize.width < 0 || chartSize.height < 0) return;
    if (CGSizeEqualToSize(_chartSize, chartSize)) return;
    _chartSize = chartSize;
    [self setNeedsLayout];
}

/// Use UIKit's standard zoom for both axes. A single axis needs layout changes instead of a uniform transform.
- (void)setZoomAxis:(JHChartZoomAxis)zoomAxis {
    if (_zoomAxis == zoomAxis) return;
    [self resetViewportAnimated:NO];
    _zoomAxis = zoomAxis;
    BOOL single = zoomAxis != JHChartZoomAxisBoth;
    _scrollView.maximumZoomScale = single ? 1 : _maximumZoomScale;
    _scrollView.pinchGestureRecognizer.enabled = !single;
    if (single && !_axisPinch) {
        _axisPinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handleAxisPinch:)];
        [self addGestureRecognizer:_axisPinch];
    }
    _axisPinch.enabled = single;
    [_chart invalidateOverlayPositions];
}

/// Preserve the normalized location under the pinch while leaving the other dimension unchanged.
- (void)handleAxisPinch:(UIPinchGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) _pinchStartScale = _axisScale;
    if (gesture.state != UIGestureRecognizerStateChanged) return;
    CGFloat scale = MIN(_maximumZoomScale, MAX(1, _pinchStartScale * gesture.scale));
    [self setZoomScale:scale anchoredAtPoint:[gesture locationInView:self] animated:NO];
}

/// Keep the zoom scale within UIKit's limits.
- (void)setMaximumZoomScale:(CGFloat)maximumZoomScale {
    if (!isfinite(maximumZoomScale) || maximumZoomScale < 1) return;
    _maximumZoomScale = maximumZoomScale;
    if (_zoomAxis != JHChartZoomAxisBoth) {
        if (_axisScale > maximumZoomScale) {
            _axisScale = maximumZoomScale;
            [self setNeedsLayout];
        }
        return;
    }
    _scrollView.maximumZoomScale = maximumZoomScale;
    if (_scrollView.zoomScale > maximumZoomScale) [_scrollView setZoomScale:maximumZoomScale animated:NO];
}

/// Preserve the zoom scale and normalized center when the viewport resizes.
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize viewport = self.bounds.size;
    CGSize size = CGSizeMake(_chartSize.width ?: viewport.width, _chartSize.height ?: viewport.height);
    if (_zoomAxis == JHChartZoomAxisHorizontal) size.width *= _axisScale;
    if (_zoomAxis == JHChartZoomAxisVertical) size.height *= _axisScale;
    if (CGSizeEqualToSize(_laidOutChartSize, size) && CGRectEqualToRect(_scrollView.frame, self.bounds)) return;
    BOOL hasLayout = _laidOutChartSize.width > 0 && _laidOutChartSize.height > 0;
    CGPoint center = CGPointMake(CGRectGetMidX(_scrollView.bounds), CGRectGetMidY(_scrollView.bounds));
    CGPoint local = [_scrollView convertPoint:center toView:_canvas];
    CGPoint fraction = CGPointMake(_laidOutChartSize.width ? local.x / _laidOutChartSize.width : 0.5,
                                   _laidOutChartSize.height ? local.y / _laidOutChartSize.height : 0.5);
    CGFloat zoom = _scrollView.zoomScale;
    [_scrollView setZoomScale:1 animated:NO];
    _scrollView.frame = self.bounds;
    _canvas.frame = (CGRect){CGPointZero, size};
    _chart.frame = _canvas.bounds;
    _scrollView.contentSize = size;
    _laidOutChartSize = size;
    [_scrollView setZoomScale:zoom animated:NO];
    [self scrollViewDidZoom:_scrollView];
    CGPoint target = CGPointMake(_canvas.frame.origin.x + fraction.x * size.width * zoom - viewport.width / 2,
                                 _canvas.frame.origin.y + fraction.y * size.height * zoom - viewport.height / 2);
    [self applyClampedContentOffset:hasLayout ? target : CGPointZero];
}

/// Let UIKit zoom the whole canvas and convert hit coordinates with UIView.
- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView { return _canvas; }

/// Center content smaller than the viewport and use the scroll range when zoomed in.
- (void)scrollViewDidZoom:(UIScrollView *)scrollView {
    CGSize view = scrollView.bounds.size, content = scrollView.contentSize;
    _canvas.center = CGPointMake(MAX(view.width, content.width) / 2, MAX(view.height, content.height) / 2);
    [self reportViewport:@"zoom"];
}

/// Include inertial and programmatic movement as well as finger-driven scrolling.
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self reportViewport:@"scroll"];
}

/// Route the viewport through its own chart's observer without changing the scroll delegate.
- (void)reportViewport:(NSString *)source {
    [_chart invalidateOverlayPositions];
    if (_chart.observesChartEvents) [_chart emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
        details:@{@"source":source, @"offset":[NSValue valueWithCGPoint:self.contentOffset], @"scale":@(self.zoomScale)}];
}

/// Return the current content offset and zoom scale.
- (CGPoint)contentOffset { return _scrollView.contentOffset; }
/// Return the active layout or transform scale.
- (CGFloat)zoomScale { return _zoomAxis == JHChartZoomAxisBoth ? _scrollView.zoomScale : _axisScale; }

/// Apply an explicit position without waiting for UIKit's bounce callback.
- (void)setContentOffset:(CGPoint)contentOffset {
    if (!isfinite(contentOffset.x) || !isfinite(contentOffset.y)) return;
    [self layoutIfNeeded];
    [self applyClampedContentOffset:contentOffset];
}

/// Clamp the offset to the laid-out scroll range, including when restoring the previous center.
- (void)applyClampedContentOffset:(CGPoint)contentOffset {
    CGSize size = _scrollView.contentSize, viewport = _scrollView.bounds.size;
    CGFloat x = MAX(0, MIN(contentOffset.x, size.width - viewport.width));
    CGFloat y = MAX(0, MIN(contentOffset.y, size.height - viewport.height));
    _scrollView.contentOffset = CGPointMake(x, y);
}

/// Convert the anchor to unzoomed canvas coordinates and ask UIKit to zoom to the matching rectangle.
- (BOOL)setZoomScale:(CGFloat)scale anchoredAtPoint:(CGPoint)point animated:(BOOL)animated {
    [self layoutIfNeeded];
    if (!isfinite(scale) || scale < 1 || scale > _maximumZoomScale ||
        !CGRectContainsPoint(self.bounds, point) || CGRectIsEmpty(_canvas.bounds)) return NO;
    CGPoint location = [self convertPoint:point toView:_canvas];
    if (_zoomAxis != JHChartZoomAxisBoth) {
        CGFloat u = location.x / _laidOutChartSize.width, v = location.y / _laidOutChartSize.height;
        void (^change)(void) = ^{
            self.axisScale = scale;
            [self setNeedsLayout];
            [self layoutIfNeeded];
            CGRect frame = self.canvas.frame;
            CGPoint offset = CGPointMake(frame.origin.x + u * frame.size.width - point.x + self.bounds.origin.x,
                                         frame.origin.y + v * frame.size.height - point.y + self.bounds.origin.y);
            [self applyClampedContentOffset:offset];
        };
        if (animated && !UIAccessibilityIsReduceMotionEnabled()) [UIView animateWithDuration:0.25 animations:change];
        else change();
        return YES;
    }
    CGSize size = CGSizeMake(self.bounds.size.width / scale, self.bounds.size.height / scale);
    CGRect area = CGRectMake(location.x - (point.x - self.bounds.origin.x) / scale,
                             location.y - (point.y - self.bounds.origin.y) / scale, size.width, size.height);
    [_scrollView zoomToRect:area animated:animated && !UIAccessibilityIsReduceMotionEnabled()];
    return YES;
}

/// Reset to the unzoomed top-left corner.
- (void)resetViewportAnimated:(BOOL)animated {
    [self layoutIfNeeded];
    BOOL motion = animated && !UIAccessibilityIsReduceMotionEnabled();
    if (_zoomAxis != JHChartZoomAxisBoth && _axisScale != 1) {
        _axisScale = 1;
        [self setNeedsLayout];
        [self layoutIfNeeded];
    }
    [_scrollView setZoomScale:1 animated:motion];
    [_scrollView setContentOffset:CGPointZero animated:motion];
}

@end
