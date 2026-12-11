#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

/// Shared rendering lifecycle for chart implementations.
@interface JHChart (RenderingInternal)
- (NSTimeInterval)effectiveAnimationDuration;
- (void)presentChartContent:(BOOL)hasContent;
- (void)animateChartLayer:(CALayer *)layer;
- (void)cancelChartAppearanceOnLayer:(nullable CALayer *)layer;
- (void)drawBoundedAxisLabel:(NSString *)text frame:(CGRect)frame color:(UIColor *)color
                        font:(UIFont *)font context:(CGContextRef)context;
@end

/// 边距耗尽可用空间时返回零面积，避免 CGRect 将负宽高解释成反向绘图区。
static inline CGRect JHChartInsetPlot(CGRect bounds, UIEdgeInsets insets) {
    CGRect plot = UIEdgeInsetsInsetRect(bounds, insets);
    plot.size.width = MAX(0, plot.size.width);
    plot.size.height = MAX(0, plot.size.height);
    return plot;
}

/// 让标签以原锚点对齐，并在可用画布不足时缩短标签框。
static inline CGRect JHChartFrameInsideBounds(CGRect frame, CGRect bounds) {
    frame.size.width = MIN(frame.size.width, bounds.size.width);
    frame.size.height = MIN(frame.size.height, bounds.size.height);
    frame.origin.x = MAX(CGRectGetMinX(bounds), MIN(frame.origin.x, CGRectGetMaxX(bounds) - frame.size.width));
    frame.origin.y = MAX(CGRectGetMinY(bounds), MIN(frame.origin.y, CGRectGetMaxY(bounds) - frame.size.height));
    return frame;
}

/// Maps a point to a submitted row or column with uniform spacing.
static inline NSUInteger JHChartSlotAtPoint(CGPoint point, CGRect plot, NSUInteger count, BOOL vertical) {
    if (!count || plot.size.width <= 0 || plot.size.height <= 0 || !CGRectContainsPoint(plot, point)) return NSNotFound;
    CGFloat fraction = vertical ? (point.y - CGRectGetMinY(plot)) / plot.size.height
                                : (point.x - CGRectGetMinX(plot)) / plot.size.width;
    return MIN(count - 1, (NSUInteger)(fraction * count));
}

NS_ASSUME_NONNULL_END
