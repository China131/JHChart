#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHWaterfallChart : JHChart

/// 依次提供增减值。NSNull、非有限数值及累计溢出的步骤保留位置，但不参与累计。
@property (nonatomic, copy, nullable) NSArray *values;
@property (nonatomic, copy, nullable) NSArray<NSString *> *xLabels;

/// 这些位置从零绘制当时的累计值，忽略该位置输入，也不重置累计。
@property (nonatomic, copy, nullable) NSIndexSet *totalIndexes;

@property (nonatomic, strong) UIColor *increaseColor;
@property (nonatomic, strong) UIColor *decreaseColor;
@property (nonatomic, strong) UIColor *totalColor;
@property (nonatomic, assign) BOOL showsConnectors;

/// 最近一次 showAnimation 后每个输入位置的累计值。
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *runningTotals;

@end

NS_ASSUME_NONNULL_END
