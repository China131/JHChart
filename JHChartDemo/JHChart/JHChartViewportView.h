#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, JHChartZoomAxis) {
    JHChartZoomAxisBoth,
    JHChartZoomAxisHorizontal,
    JHChartZoomAxisVertical
};

/// Optional viewport for charts that need sheet-like scrolling and pinch zoom.
/// The contained chart keeps its normal API, gestures, and local coordinate space.
@interface JHChartViewportView : UIView

@property (nonatomic, strong, readonly) JHChart *chart;
/// Unzoomed size in points. A zero component fits the corresponding viewport dimension.
@property (nonatomic) CGSize chartSize;
/// Both axes magnify the canvas. One axis reflows the chart along that dimension, preserving font sizes.
/// Changing the axis resets zoom and scrolling to the initial position.
@property (nonatomic) JHChartZoomAxis zoomAxis;
/// Allowed scale is 1 through maximumZoomScale. Defaults to 4.
@property (nonatomic) CGFloat maximumZoomScale;
@property (nonatomic, readonly) CGFloat zoomScale;
/// Offset in the zoomed scroll content. Assignments are clamped to available content.
@property (nonatomic) CGPoint contentOffset;

/// Takes ownership of the chart's layout while it is embedded.
- (instancetype)initWithChart:(JHChart *)chart NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

/// Magnifies around an anchor in viewport coordinates. Returns NO for invalid input.
- (BOOL)setZoomScale:(CGFloat)scale anchoredAtPoint:(CGPoint)point animated:(BOOL)animated;
- (void)resetViewportAnimated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
