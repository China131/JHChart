#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHHeatmapChart : JHChart

/// The first dimension is rows and the second is columns. NSNull, nonfinite values, and missing cells use missingColor.
@property (nonatomic, copy, nullable) NSArray<NSArray *> *values;
@property (nonatomic, copy, nullable) NSArray<NSString *> *xLabels;
@property (nonatomic, copy, nullable) NSArray<NSString *> *yLabels;

/// Optional minimum and maximum. Values outside the domain use the nearest endpoint color. Pass nil to use the data range.
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *colorDomain;
@property (nonatomic, strong) UIColor *minimumColor;
@property (nonatomic, strong) UIColor *maximumColor;
@property (nonatomic, strong) UIColor *missingColor;
@property (nonatomic, assign) BOOL showsColorScale;

/// Pairwise Pearson correlations, with one array per variable. Undefined cells are missing.
- (void)setCorrelationSeries:(NSArray<NSArray *> *)series labels:(nullable NSArray<NSString *> *)labels;

/// Group dates into week columns using the calendar's time zone and first weekday. Both endpoints are included. The latest entry wins for a day.
/// Call showAnimation after configuration. Set values directly to return to a matrix and clear generated date labels.
- (void)setCalendarValues:(NSDictionary<NSDate *, NSNumber *> *)values
                 fromDate:(NSDate *)startDate
              throughDate:(NSDate *)endDate
                 calendar:(NSCalendar *)calendar;

/// Return the start of the calendar day at the indicated row and column. Out-of-range positions and regular matrices return nil.
- (nullable NSDate *)dateForRow:(NSUInteger)row column:(NSUInteger)column;

@end

NS_ASSUME_NONNULL_END
