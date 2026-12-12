#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class JHChart;

/// Chart lifecycle, recognized input and the resulting changes are independent events.
typedef NSString *JHChartEventType NS_TYPED_EXTENSIBLE_ENUM;
FOUNDATION_EXPORT JHChartEventType const JHChartEventSubmit;
FOUNDATION_EXPORT JHChartEventType const JHChartEventRender;
FOUNDATION_EXPORT JHChartEventType const JHChartEventLayout;
FOUNDATION_EXPORT JHChartEventType const JHChartEventClear;
FOUNDATION_EXPORT JHChartEventType const JHChartEventTap;
FOUNDATION_EXPORT JHChartEventType const JHChartEventDoubleTap;
FOUNDATION_EXPORT JHChartEventType const JHChartEventLongPress;
FOUNDATION_EXPORT JHChartEventType const JHChartEventPan;
FOUNDATION_EXPORT JHChartEventType const JHChartEventPinch;
FOUNDATION_EXPORT JHChartEventType const JHChartEventRotation;
FOUNDATION_EXPORT JHChartEventType const JHChartEventSwipe;
FOUNDATION_EXPORT JHChartEventType const JHChartEventSelection;
FOUNDATION_EXPORT JHChartEventType const JHChartEventDeselection;
FOUNDATION_EXPORT JHChartEventType const JHChartEventViewport;
FOUNDATION_EXPORT JHChartEventType const JHChartEventRange;
FOUNDATION_EXPORT JHChartEventType const JHChartEventLegend;
FOUNDATION_EXPORT JHChartEventType const JHChartEventExpansion;
FOUNDATION_EXPORT JHChartEventType const JHChartEventFilter;
FOUNDATION_EXPORT JHChartEventType const JHChartEventHistory;
FOUNDATION_EXPORT JHChartEventType const JHChartEventStatus;
FOUNDATION_EXPORT JHChartEventType const JHChartEventExport;
/// Overlay lifecycle and interaction. Check details[@"source"] for the action.
FOUNDATION_EXPORT JHChartEventType const JHChartEventOverlay;

/// A retained snapshot. Neither the chart nor a live gesture recognizer is retained.
@interface JHChartEvent : NSObject
@property (nonatomic, copy, readonly) JHChartEventType type;
/// Continuous events use began, changed, ended and cancelled. Discrete events use ended.
@property (nonatomic, readonly) UIGestureRecognizerState phase;
/// Gesture coordinates in chart points. Other events use CGPointZero.
@property (nonatomic, readonly) CGPoint location;
/// Pan movement from the beginning of the gesture, in chart points.
@property (nonatomic, readonly) CGPoint translation;
/// Pinch ratio from the beginning of the gesture. Defaults to one.
@property (nonatomic, readonly) CGFloat scale;
/// Rotation since the gesture began, in radians.
@property (nonatomic, readonly) CGFloat rotation;
@property (nonatomic, readonly) UISwipeGestureRecognizerDirection swipeDirection;
/// Type-specific fields such as the source index, selected model or viewport bounds.
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *details;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@end

/// Delivered synchronously on the main thread. Use the chart parameter to avoid a retain cycle.
typedef void (^JHChartEventHandler)(JHChart *chart, JHChartEvent *event);
typedef void (^JHChartDebugLogHandler)(NSString *message);

NS_ASSUME_NONNULL_END
