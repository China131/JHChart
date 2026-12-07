#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHFunnelChart : JHChart

/// 按流程发生顺序传入阶段数值，零值和无效值保留位置。
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *values;
@property (nonatomic, copy, nullable) NSArray<NSString *> *stageLabels;
@property (nonatomic, copy, nullable) NSArray<UIColor *> *stageColors;
@property (nonatomic, assign) BOOL showsLabels;

/// 默认显示相对第一阶段的比例。第一阶段为零或缺失时仅显示各阶段的绝对值。
@property (nonatomic, assign) BOOL showsConversion;

@end

NS_ASSUME_NONNULL_END
