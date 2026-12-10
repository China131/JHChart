#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

/// Shared rendering lifecycle for chart implementations.
@interface JHChart (RenderingInternal)
- (NSTimeInterval)effectiveAnimationDuration;
- (void)presentChartContent:(BOOL)hasContent;
- (void)animateChartLayer:(CALayer *)layer;
- (void)cancelChartAppearanceOnLayer:(nullable CALayer *)layer;
@end

/// Maps a point to a submitted row or column with uniform spacing.
static inline NSUInteger JHChartSlotAtPoint(CGPoint point, CGRect plot, NSUInteger count, BOOL vertical) {
    if (!count || CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return NSNotFound;
    CGFloat fraction = vertical ? (point.y - CGRectGetMinY(plot)) / plot.size.height
                                : (point.x - CGRectGetMinX(plot)) / plot.size.width;
    return MIN(count - 1, (NSUInteger)(fraction * count));
}

NS_ASSUME_NONNULL_END
