#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHGaugeBand : NSObject
@property (nonatomic, readonly) double upperBound;
@property (nonatomic, strong, readonly) UIColor *color;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
- (nullable instancetype)initWithUpperBound:(double)upperBound color:(UIColor *)color NS_DESIGNATED_INITIALIZER;
@end

@interface JHGaugeChart : JHChart

/// Finite, strictly increasing value bounds. Default range is 0 to 100.
@property (nonatomic, assign) double minimumValue;
@property (nonatomic, assign) double maximumValue;

/// Clamp the needle to the nearest endpoint. Hide the needle and reading for nonfinite values.
@property (nonatomic, assign) double value;
@property (nonatomic, copy, nullable) NSString *unit;

/// Supply bands in ascending upper-bound order from minimumValue. Use trackColor after the final band.
@property (nonatomic, copy, nullable) NSArray<JHGaugeBand *> *bands;
@property (nonatomic, strong) UIColor *trackColor;
@property (nonatomic, strong) UIColor *needleColor;

/// Number of tick intervals to request, defaulting to 5. Use 0 to hide ticks. Narrow layouts use fewer intervals.
@property (nonatomic, assign) NSUInteger tickCount;

/// Reading used for drawing after the latest submission, or NAN if invalid.
@property (nonatomic, readonly) double displayedValue;

@end

NS_ASSUME_NONNULL_END
