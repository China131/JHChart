#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// An optional numeric overlay for a progress ring, gauge or any other chart.
/// Set a formatter before the first update. The default displays whole numbers.
@interface JHChartCounterLabel : UILabel
@property (nonatomic, copy, nullable) NSString *(^valueFormatter)(double value);
@property (nonatomic, readonly) double displayedValue;
/// Start from the currently visible number. A zero duration updates the label immediately.
- (void)displayValue:(double)value duration:(NSTimeInterval)duration;
@end

/// Fixed positions use the visible chart, including when it is inside a JHChartViewportView.
typedef NS_ENUM(NSInteger, JHChartPosition) {
    JHChartPositionTopLeft, JHChartPositionTopCenter, JHChartPositionTopRight,
    JHChartPositionLeft, JHChartPositionCenter, JHChartPositionRight,
    JHChartPositionBottomLeft, JHChartPositionBottomCenter, JHChartPositionBottomRight
};

/// A snapshot of one visible mark. Indexes use the same input order as chart selections.
@interface JHChartElement : NSObject
@property (nonatomic, readonly) NSUInteger index;
@property (nonatomic, readonly) NSUInteger secondaryIndex;
/// Anchor in unscaled chart coordinates. A point mark has zero-size bounds.
@property (nonatomic, readonly) CGPoint point;
@property (nonatomic, readonly) CGRect frame;
/// NAN if this mark has no scalar value. formattedValue then returns an empty string.
@property (nonatomic, readonly) double value;
@property (nonatomic, readonly) NSString *formattedValue;
/// Tooltip elements also carry the chart's selection event details, including any model or readout.
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *details;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@end

/// Return nil to skip this mark. Configure the reusable view on every call.
typedef UIView * _Nullable (^JHChartViewProvider)(JHChartElement *element, UIView * _Nullable reusableView);

/// A persistent attachment. Set options on the main thread. The chart owns the attachment until removal.
@interface JHChartOverlay : NSObject
@property (nonatomic, strong, readonly) UIView *view;
@property (nonatomic, copy, nullable) NSString *identifier;
/// Screen points, applied before boundary adjustment.
@property (nonatomic) CGPoint offset;
/// Higher values take priority during collision handling and appear above lower values.
@property (nonatomic) NSInteger zIndex;
@property (nonatomic, getter=isHidden) BOOL hidden;
/// Defaults to NO. Enable for controls or to receive overlay tap events.
@property (nonatomic) BOOL interactionEnabled;
/// Defaults to NO so the view keeps its screen size when a JHChartViewportView zooms.
@property (nonatomic) BOOL scalesWithChart;
/// Defaults to YES for image and PDF exports.
@property (nonatomic) BOOL includedInExport;
/// Try nearby positions, then hide if none fit. Off by default for individual views.
@property (nonatomic) BOOL avoidsCollisions;
/// Detach the view and stop tracking its anchor.
- (void)remove;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@end

NS_ASSUME_NONNULL_END
