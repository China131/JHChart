#import "JHChart.h"

/// One labelled measurement; range endpoints are absolute and ascending.
@interface JHBulletItem : NSObject
- (instancetype)initWithTitle:(NSString *)title value:(double)value target:(double)target
                  rangeLimits:(NSArray<NSNumber *> *)rangeLimits;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, readonly) double value;
@property (nonatomic, readonly) double target;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *rangeLimits;
@end

/// Compares actuals and targets against qualitative bands on a shared scale.
@interface JHBulletChart : JHChart
@property (nonatomic, copy) NSArray<JHBulletItem *> *items;
@property (nonatomic, copy) NSArray<UIColor *> *bandColors;
@property (nonatomic, strong) UIColor *valueColor;
@property (nonatomic, strong) UIColor *targetColor;
/// Returns the original row or NSNotFound.
- (NSUInteger)itemIndexAtPoint:(CGPoint)point;
@end
