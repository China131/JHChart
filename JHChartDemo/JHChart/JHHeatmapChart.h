#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHHeatmapChart : JHChart

/// 第一维为行，第二维为列。NSNull、非有限值和缺失位置使用 missingColor。
@property (nonatomic, copy, nullable) NSArray<NSArray *> *values;
@property (nonatomic, copy, nullable) NSArray<NSString *> *xLabels;
@property (nonatomic, copy, nullable) NSArray<NSString *> *yLabels;

/// 可选的最小值与最大值。超出区间的值使用最接近的端点颜色，nil 时使用数据范围。
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *colorDomain;
@property (nonatomic, strong) UIColor *minimumColor;
@property (nonatomic, strong) UIColor *maximumColor;
@property (nonatomic, strong) UIColor *missingColor;
@property (nonatomic, assign) BOOL showsColorScale;

/// 将日期按 calendar 的时区和每周起始日分到周列。区间包含首尾，当天多项数据取最新一项。
/// 完成配置后调用 showAnimation。直接设置 values 可切回普通矩阵，自动生成的日期标签会被清除。
- (void)setCalendarValues:(NSDictionary<NSDate *, NSNumber *> *)values
                 fromDate:(NSDate *)startDate
              throughDate:(NSDate *)endDate
                 calendar:(NSCalendar *)calendar;

/// 日历样式中的有效日期按行、列返回当天起点。范围外与普通矩阵返回 nil。
- (nullable NSDate *)dateForRow:(NSUInteger)row column:(NSUInteger)column;

@end

NS_ASSUME_NONNULL_END
