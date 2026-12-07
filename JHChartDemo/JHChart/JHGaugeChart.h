#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHGaugeBand : NSObject
@property (nonatomic, readonly) double upperBound;
@property (nonatomic, strong, readonly) UIColor *color;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
- (nullable instancetype)initWithUpperBound:(double)upperBound color:(UIColor *)color NS_DESIGNATED_INITIALIZER;
@end

@interface JHGaugeChart : JHChart

/// 有限且严格递增的数值范围，默认 0 到 100。
@property (nonatomic, assign) double minimumValue;
@property (nonatomic, assign) double maximumValue;

/// 指针取值。越界时显示最近端点，非有限值时隐藏指针和读数。
@property (nonatomic, assign) double value;
@property (nonatomic, copy, nullable) NSString *unit;

/// 按上界递增排列的色段，从 minimumValue 开始，最后一个色段后的弧线使用 trackColor。
@property (nonatomic, copy, nullable) NSArray<JHGaugeBand *> *bands;
@property (nonatomic, strong) UIColor *trackColor;
@property (nonatomic, strong) UIColor *needleColor;

/// 请求的刻度间隔数，默认 5，传 0 隐藏刻度。窄布局时自动减少刻度。
@property (nonatomic, assign) NSUInteger tickCount;

/// 最后一次提交后用于绘制的读数，无有效值时为 NAN。
@property (nonatomic, readonly) double displayedValue;

@end

NS_ASSUME_NONNULL_END
