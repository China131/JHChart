#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHHistogramChart : JHChart

/// 原始数值样本，非有限值忽略。设置后调用 showAnimation 分箱及绘制。
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *samples;

/// 可选的严格递增边界。区间左闭右开，最后一个区间包含右端点，范围外的样本忽略。
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *binEdges;

/// 自动分箱的区间数。默认为 0，按 Sturges 规则选择。相同值只使用一个区间。
/// 最多生成 4096 个区间，浮点数无法区分的邻接边界合并。
@property (nonatomic, assign) NSUInteger binCount;

/// YES 时显示概率密度，按区间宽度和落在有效范围内的样本数归一化。默认绘制计数。
@property (nonatomic, assign) BOOL showsProbabilityDensity;

@property (nonatomic, strong) UIColor *barColor;

/// 最近一次绘制使用的区间边界与原始计数。
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *resolvedBinEdges;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *binCounts;

@end

NS_ASSUME_NONNULL_END
