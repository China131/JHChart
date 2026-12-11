#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHHistogramChart : JHChart

/// Ignore nonfinite source samples. Call showAnimation after assignment to bin and draw them.
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *samples;

/// Optional strictly increasing edges. Bins include the left edge and exclude the right, except for the final bin. Ignore samples outside the range.
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *binEdges;

/// Requested bin count for automatic binning. The default of 0 uses Sturges' rule. Equal samples use one bin.
/// Create at most 4096 bins and merge adjacent edges that floating-point precision cannot distinguish.
@property (nonatomic, assign) NSUInteger binCount;

/// YES shows probability density normalized by bin width and the number of in-range samples. By default, show counts.
@property (nonatomic, assign) BOOL showsProbabilityDensity;

@property (nonatomic, strong) UIColor *barColor;

/// Bin edges and original counts from the last draw.
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *resolvedBinEdges;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *binCounts;

@end

NS_ASSUME_NONNULL_END
