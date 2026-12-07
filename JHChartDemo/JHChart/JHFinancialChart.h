#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, JHFinancialChartStyle) {
    JHFinancialChartStyleCandlestick,
    JHFinancialChartStyleOHLC NS_SWIFT_NAME(ohlc)
};

@interface JHFinancialSample : NSObject

@property (nonatomic, copy, readonly) NSDate *date;
@property (nonatomic, readonly) double open;
@property (nonatomic, readonly) double high;
@property (nonatomic, readonly) double low;
@property (nonatomic, readonly) double close;
@property (nonatomic, readonly) double volume;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// 非有限值、越过最高／最低的开收盘价或负成交量会使初始化返回 nil。
- (nullable instancetype)initWithDate:(NSDate *)date open:(double)open high:(double)high low:(double)low
                                 close:(double)close volume:(double)volume NS_DESIGNATED_INITIALIZER;

@end

@class JHFinancialChart;

@protocol JHFinancialChartDelegate <NSObject>
@optional
/// 选中变化时返回原始数据和其在完整数据源中的索引。
- (void)financialChart:(JHFinancialChart *)chart didSelectSample:(JHFinancialSample *)sample index:(NSUInteger)index;
@end

@interface JHFinancialChart : JHChart

/// 按时间升序提交等交易周期数据，调用 showAnimation 刷新。
@property (nonatomic, copy, nullable) NSArray<JHFinancialSample *> *samples;
@property (nonatomic, assign) JHFinancialChartStyle style;
@property (nonatomic, assign) BOOL showsVolume;
@property (nonatomic, assign) BOOL gesturesEnabled;
@property (nonatomic, strong) UIColor *risingColor;
@property (nonatomic, strong) UIColor *fallingColor;
@property (nonatomic, strong) UIColor *flatColor;
@property (nonatomic, copy) NSDateFormatter *dateFormatter;
@property (nonatomic, weak, nullable) id<JHFinancialChartDelegate> delegate;

/// 读取已显示的范围。设置时 location 为 NSNotFound 表示跟随最新数据，length 为 0 表示全量。
/// 默认跟随最近 60 根。范围自动裁到数据源内，横向拖动和捏合也会更新。
@property (nonatomic, assign) NSRange visibleRange;

@property (nonatomic, readonly) NSUInteger selectedSampleIndex;

/// 显示指定可见样本的十字光标。传 NSNotFound 或不可见的索引清除选中。
- (void)selectSampleAtIndex:(NSUInteger)index;

@end

NS_ASSUME_NONNULL_END
