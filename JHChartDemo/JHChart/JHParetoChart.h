#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

/// Descending category bars with a separate 0–100% cumulative axis.
@interface JHParetoChart : JHChart
@property (nonatomic, copy) NSArray<NSString *> *categoryTitles;
@property (nonatomic, copy) NSArray<NSNumber *> *categoryValues;
@property (nonatomic, strong, nullable) UIColor *barColor;
@property (nonatomic, strong, nullable) UIColor *cumulativeColor;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *sortedCategoryIndexes;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *cumulativePercentages;
/// Reports the category's original index. A tap on the line reports the same category as its bar.
@property (nonatomic, copy, nullable) void (^categorySelectionHandler)(JHParetoChart *, NSUInteger, double, double);
- (NSUInteger)categoryIndexAtPoint:(CGPoint)point;
@end

NS_ASSUME_NONNULL_END
