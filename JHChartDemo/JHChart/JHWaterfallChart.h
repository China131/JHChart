#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHWaterfallChart : JHChart

/// Supply increases and decreases in order. NSNull, nonfinite values, and steps that would overflow keep their positions without changing the total.
@property (nonatomic, copy, nullable) NSArray *values;
@property (nonatomic, copy, nullable) NSArray<NSString *> *xLabels;

/// Draw the current total from zero at these positions, ignoring the supplied value and preserving the running total.
@property (nonatomic, copy, nullable) NSIndexSet *totalIndexes;

@property (nonatomic, strong) UIColor *increaseColor;
@property (nonatomic, strong) UIColor *decreaseColor;
@property (nonatomic, strong) UIColor *totalColor;
@property (nonatomic, assign) BOOL showsConnectors;

/// Running total for each input position after the most recent showAnimation call.
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *runningTotals;

@end

NS_ASSUME_NONNULL_END
