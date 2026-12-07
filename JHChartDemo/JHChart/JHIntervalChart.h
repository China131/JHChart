#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, JHIntervalChartStyle) {
    JHIntervalChartStyleRangeColumn,
    JHIntervalChartStyleRangeArea,
    JHIntervalChartStyleErrorBar,
    JHIntervalChartStyleBoxPlot
};

/// 一个类别的区间或统计量。所有工厂方法都会验证数值及顺序。
@interface JHIntervalSample : NSObject

@property (nonatomic, readonly) double lowerValue;
@property (nonatomic, readonly) double upperValue;
@property (nonatomic, readonly) double estimate; // 区间没有中心值时为 NAN。
@property (nonatomic, readonly) double lowerQuartile;
@property (nonatomic, readonly) double upperQuartile;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *outliers;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

+ (nullable instancetype)rangeFrom:(double)lower to:(double)upper;
+ (nullable instancetype)rangeFrom:(double)lower to:(double)upper estimate:(double)estimate;

/// 箱线图的两端是胡须，可额外传入胡须外的离群点。
+ (nullable instancetype)boxFrom:(double)lowerWhisker
                   lowerQuartile:(double)lowerQuartile
                          median:(double)median
                   upperQuartile:(double)upperQuartile
                              to:(double)upperWhisker
                        outliers:(nullable NSArray<NSNumber *> *)outliers;

/// 以含端点的线性插值求四分位数，胡须取 1.5×IQR 内最远的样本，最短到相邻四分位数。
+ (nullable instancetype)boxWithValues:(NSArray<NSNumber *> *)values;

@end

@interface JHIntervalChart : JHChart

@property (nonatomic, assign) JHIntervalChartStyle style;

/// 每项为一个 JHIntervalSample，NSNull 保留该类别位置并断开区间带。
@property (nonatomic, copy, nullable) NSArray *samples;
@property (nonatomic, copy, nullable) NSArray<NSString *> *xLabels;
@property (nonatomic, strong) UIColor *lineColor;

/// 省略时按当前样式取 lineColor 的默认透明度。
@property (nonatomic, strong, nullable) UIColor *fillColor;

@end

NS_ASSUME_NONNULL_END
