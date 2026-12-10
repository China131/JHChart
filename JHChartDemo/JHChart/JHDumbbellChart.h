#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

/// One category with independently labeled first and second measurements.
@interface JHDumbbellItem : NSObject
- (instancetype)initWithTitle:(NSString *)title firstValue:(double)first secondValue:(double)second;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, readonly) double firstValue;
@property (nonatomic, readonly) double secondValue;
@end

/// Horizontal paired-value comparison. The color follows the endpoint identity.
@interface JHDumbbellChart : JHChart
@property (nonatomic, copy) NSArray<JHDumbbellItem *> *items;
@property (nonatomic, copy, nullable) NSString *firstTitle;
@property (nonatomic, copy, nullable) NSString *secondTitle;
@property (nonatomic, strong, nullable) UIColor *firstColor;
@property (nonatomic, strong, nullable) UIColor *secondColor;
@property (nonatomic, copy, nullable) void (^itemSelectionHandler)(JHDumbbellChart *, NSUInteger, JHDumbbellItem *);
/// Returns the original row index.
- (NSUInteger)itemIndexAtPoint:(CGPoint)point;
@end

NS_ASSUME_NONNULL_END
