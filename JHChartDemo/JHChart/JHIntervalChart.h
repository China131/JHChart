#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, JHIntervalChartStyle) {
    JHIntervalChartStyleRangeColumn,
    JHIntervalChartStyleRangeArea,
    JHIntervalChartStyleErrorBar,
    JHIntervalChartStyleBoxPlot
};

/// A category's interval or statistics. All factory methods validate values and ordering.
@interface JHIntervalSample : NSObject

@property (nonatomic, readonly) double lowerValue;
@property (nonatomic, readonly) double upperValue;
@property (nonatomic, readonly) double estimate; // NAN when the interval has no center value.
@property (nonatomic, readonly) double lowerQuartile;
@property (nonatomic, readonly) double upperQuartile;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *outliers;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

+ (nullable instancetype)rangeFrom:(double)lower to:(double)upper;
+ (nullable instancetype)rangeFrom:(double)lower to:(double)upper estimate:(double)estimate;

/// The box plot endpoints are whiskers. Outliers beyond them are optional.
+ (nullable instancetype)boxFrom:(double)lowerWhisker
                   lowerQuartile:(double)lowerQuartile
                          median:(double)median
                   upperQuartile:(double)upperQuartile
                              to:(double)upperWhisker
                        outliers:(nullable NSArray<NSNumber *> *)outliers;

/// Compute inclusive quartiles by linear interpolation. Each whisker reaches the farthest sample within 1.5×IQR, or the adjacent quartile if none extends beyond it.
+ (nullable instancetype)boxWithValues:(NSArray<NSNumber *> *)values;

@end

@interface JHIntervalChart : JHChart

@property (nonatomic, assign) JHIntervalChartStyle style;

/// Each entry is a JHIntervalSample. NSNull preserves the category position and breaks the interval band.
@property (nonatomic, copy, nullable) NSArray *samples;
@property (nonatomic, copy, nullable) NSArray<NSString *> *xLabels;
@property (nonatomic, strong) UIColor *lineColor;

/// When omitted, use lineColor at the default opacity for the current style.
@property (nonatomic, strong, nullable) UIColor *fillColor;

@end

NS_ASSUME_NONNULL_END
