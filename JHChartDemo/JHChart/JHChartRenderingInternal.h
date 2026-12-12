#import "JHChart.h"
#import "JHChartOverlayInternal.h"

NS_ASSUME_NONNULL_BEGIN

/// Only charts with an observer or diagnostics need secondary gesture recognition.
@interface JHChartEventObserver : NSObject
- (instancetype)initWithChart:(JHChart *)chart;
- (void)detach;
- (void)emit:(JHChartEventType)type phase:(UIGestureRecognizerState)phase details:(nullable NSDictionary *)details;
@end

/// Shared rendering lifecycle for chart implementations.
@interface JHChart (RenderingInternal)
@property (nonatomic, readonly) BOOL observesChartEvents;
- (void)chartEventObservationDidChange;
- (void)emitChartEvent:(JHChartEventType)type details:(nullable NSDictionary *)details;
- (void)emitChartEvent:(JHChartEventType)type phase:(UIGestureRecognizerState)phase details:(nullable NSDictionary *)details;
- (void)submitChartContent;
- (void)clearChartContent;
- (void)performChartRender:(NSString *)source drawing:(void (^)(void))drawing;
- (NSTimeInterval)effectiveAnimationDuration;
- (void)presentChartContent:(BOOL)hasContent;
- (void)animateChartLayer:(CALayer *)layer;
- (void)cancelChartAppearanceOnLayer:(nullable CALayer *)layer;
- (void)drawBoundedAxisLabel:(NSString *)text frame:(CGRect)frame color:(UIColor *)color
                        font:(UIFont *)font context:(CGContextRef)context;
@end

/// Return an empty plot when insets consume the available space, since CGRect normalizes negative dimensions.
static inline CGRect JHChartInsetPlot(CGRect bounds, UIEdgeInsets insets) {
    CGRect plot = UIEdgeInsetsInsetRect(bounds, insets);
    plot.size.width = MAX(0, plot.size.width);
    plot.size.height = MAX(0, plot.size.height);
    return plot;
}

/// Keep the label aligned to its anchor and shrink its frame to fit the canvas.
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
