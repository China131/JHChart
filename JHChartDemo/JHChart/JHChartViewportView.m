#import "JHChartViewportView.h"

@interface JHChartViewportView () <UIScrollViewDelegate>
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIView *canvas;
@property (nonatomic) CGSize laidOutChartSize;
@end

@implementation JHChartViewportView

/// 直接复用 UIKit 位移和捏合识别器，图表按照未放大的坐标布局。
- (instancetype)initWithChart:(JHChart *)chart {
    if ((self = [super initWithFrame:chart.frame])) {
        _chart = chart;
        _maximumZoomScale = 4;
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

/// 设置未缩放尺寸，零值依照容器布局。
- (void)setChartSize:(CGSize)chartSize {
    if (!isfinite(chartSize.width) || !isfinite(chartSize.height) || chartSize.width < 0 || chartSize.height < 0) return;
    if (CGSizeEqualToSize(_chartSize, chartSize)) return;
    _chartSize = chartSize;
    [self setNeedsLayout];
}

/// 保持捏合倍率与 UIKit 约束一致。
- (void)setMaximumZoomScale:(CGFloat)maximumZoomScale {
    if (!isfinite(maximumZoomScale) || maximumZoomScale < 1) return;
    _maximumZoomScale = maximumZoomScale;
    _scrollView.maximumZoomScale = maximumZoomScale;
    if (_scrollView.zoomScale > maximumZoomScale) [_scrollView setZoomScale:maximumZoomScale animated:NO];
}

/// 视口大小改变时保留倍率及归一化中心。
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize viewport = self.bounds.size;
    CGSize size = CGSizeMake(_chartSize.width ?: viewport.width, _chartSize.height ?: viewport.height);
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

/// UIKit 对整个画布执行缩放，命中坐标由 UIView 转换。
- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView { return _canvas; }

/// 内容小于视口时居中，放大后由滚动范围决定边界。
- (void)scrollViewDidZoom:(UIScrollView *)scrollView {
    CGSize view = scrollView.bounds.size, content = scrollView.contentSize;
    _canvas.center = CGPointMake(MAX(view.width, content.width) / 2, MAX(view.height, content.height) / 2);
}

/// 返回当前的滚动位置和放大倍率。
- (CGPoint)contentOffset { return _scrollView.contentOffset; }
- (CGFloat)zoomScale { return _scrollView.zoomScale; }

/// 显式定位时不依赖 UIKit 的反弹回调。
- (void)setContentOffset:(CGPoint)contentOffset {
    if (!isfinite(contentOffset.x) || !isfinite(contentOffset.y)) return;
    [self layoutIfNeeded];
    [self applyClampedContentOffset:contentOffset];
}

/// 按当前已布局的滚动范围限制偏移，也供布局恢复中心点时使用。
- (void)applyClampedContentOffset:(CGPoint)contentOffset {
    CGSize size = _scrollView.contentSize, viewport = _scrollView.bounds.size;
    CGFloat x = MAX(0, MIN(contentOffset.x, size.width - viewport.width));
    CGFloat y = MAX(0, MIN(contentOffset.y, size.height - viewport.height));
    _scrollView.contentOffset = CGPointMake(x, y);
}

/// 将锚点换算到未缩放画布，再请求 UIKit 跳转到对应矩形。
- (BOOL)setZoomScale:(CGFloat)scale anchoredAtPoint:(CGPoint)point animated:(BOOL)animated {
    [self layoutIfNeeded];
    if (!isfinite(scale) || scale < 1 || scale > _maximumZoomScale ||
        !CGRectContainsPoint(self.bounds, point) || CGRectIsEmpty(_canvas.bounds)) return NO;
    CGPoint location = [self convertPoint:point toView:_canvas];
    CGSize size = CGSizeMake(self.bounds.size.width / scale, self.bounds.size.height / scale);
    CGRect area = CGRectMake(location.x - (point.x - self.bounds.origin.x) / scale,
                             location.y - (point.y - self.bounds.origin.y) / scale, size.width, size.height);
    [_scrollView zoomToRect:area animated:animated && !UIAccessibilityIsReduceMotionEnabled()];
    return YES;
}

/// 复位到未缩放的左上方。
- (void)resetViewportAnimated:(BOOL)animated {
    [self layoutIfNeeded];
    BOOL motion = animated && !UIAccessibilityIsReduceMotionEnabled();
    [_scrollView setZoomScale:1 animated:motion];
    [_scrollView setContentOffset:CGPointZero animated:motion];
}

@end
