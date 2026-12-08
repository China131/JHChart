#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, JHFinancialChartStyle) {
    JHFinancialChartStyleCandlestick,
    JHFinancialChartStyleOHLC NS_SWIFT_NAME(ohlc)
};

typedef NS_ENUM(NSInteger, JHFinancialPriceScaleMode) {
    JHFinancialPriceScaleModeLinear,
    JHFinancialPriceScaleModeLogarithmic,
    JHFinancialPriceScaleModePercentage
};

typedef NS_OPTIONS(NSUInteger, JHFinancialIndicators) {
    JHFinancialIndicatorNone = 0,
    JHFinancialIndicatorMACD NS_SWIFT_NAME(macd) = 1 << 0,
    JHFinancialIndicatorRSI NS_SWIFT_NAME(rsi) = 1 << 1,
    JHFinancialIndicatorEMA NS_SWIFT_NAME(ema) = 1 << 2,
    JHFinancialIndicatorBollingerBands NS_SWIFT_NAME(bollingerBands) = 1 << 3,
    JHFinancialIndicatorKDJ NS_SWIFT_NAME(kdj) = 1 << 4,
    JHFinancialIndicatorVWAP NS_SWIFT_NAME(vwap) = 1 << 5,
    JHFinancialIndicatorATR NS_SWIFT_NAME(atr) = 1 << 6,
    JHFinancialIndicatorOBV NS_SWIFT_NAME(obv) = 1 << 7,
    JHFinancialIndicatorDMI NS_SWIFT_NAME(dmi) = 1 << 8,
    JHFinancialIndicatorSupertrend NS_SWIFT_NAME(supertrend) = 1 << 9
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

/// 时间、价格和成交量须为有限值；开收盘价超出高低区间或成交量为负时返回 nil。
- (nullable instancetype)initWithDate:(NSDate *)date open:(double)open high:(double)high low:(double)low
                                 close:(double)close volume:(double)volume NS_DESIGNATED_INITIALIZER;

@end

@interface JHFinancialPriceLine : NSObject
@property (nonatomic, readonly) double price;
@property (nonatomic, copy, readonly, nullable) NSString *title;
@property (nonatomic, strong, readonly) UIColor *color;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
/// 价格须为有限值。未设置标题时，标签显示该价格。
- (nullable instancetype)initWithPrice:(double)price title:(nullable NSString *)title color:(UIColor *)color NS_DESIGNATED_INITIALIZER;
@end

typedef NS_ENUM(NSInteger, JHFinancialMarkerStyle) {
    JHFinancialMarkerStyleBuy,
    JHFinancialMarkerStyleSell,
    JHFinancialMarkerStyleEvent
};

@interface JHFinancialMarker : NSObject
@property (nonatomic, copy, readonly) NSDate *candleDate;
@property (nonatomic, readonly) double price;
@property (nonatomic, readonly) JHFinancialMarkerStyle style;
@property (nonatomic, copy, readonly, nullable) NSString *title;
@property (nonatomic, strong, readonly) UIColor *color;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
/// 使用原始开盘时间和价格定位。成交时间应由调用方先对齐到所属 K 线。
- (nullable instancetype)initWithCandleDate:(NSDate *)date price:(double)price style:(JHFinancialMarkerStyle)style
                                    title:(nullable NSString *)title color:(UIColor *)color NS_DESIGNATED_INITIALIZER;
@end

@class JHFinancialChart;

/// nil 表示本次加载失败，可在下一次拖动时重试。空数组表示请求成功但没有更早的数据。
typedef void (^JHFinancialHistoryCompletion)(NSArray<JHFinancialSample *> * _Nullable samples, BOOL hasMore);

@protocol JHFinancialChartDelegate <NSObject>
@optional
/// 选中变化时返回原始数据和其在完整数据源中的索引。
- (void)financialChart:(JHFinancialChart *)chart didSelectSample:(JHFinancialSample *)sample index:(NSUInteger)index;
/// 向历史端拖到边界时请求早于 date 的升序数据。同一请求完成前不会重复发起。
- (void)financialChart:(JHFinancialChart *)chart loadHistoryBeforeDate:(NSDate *)date
             completion:(JHFinancialHistoryCompletion)completion;
@end

/// UIKit 视图与行情更新方法在主线程使用。历史加载 completion 可从任意线程调用。
@interface JHFinancialChart : JHChart

/// 按时间升序提交等交易周期数据，调用 showAnimation 刷新。读取时返回不可变快照。
@property (nonatomic, copy, nullable) NSArray<JHFinancialSample *> *samples;
@property (nonatomic, assign) JHFinancialChartStyle style;
@property (nonatomic, assign) BOOL showsVolume;
/// 在最新一根可见时显示收盘价横线及标签。默认关闭。
@property (nonatomic, assign) BOOL showsLatestPrice;
/// 为十字线显示价格和时间轴标签，以及涨跌幅和振幅。默认关闭。
@property (nonatomic, assign) BOOL showsCrosshairLabels;
/// 价格轴和读数的小数位。默认 -1 自动格式化，可设置 0 到 18。
@property (nonatomic, assign) NSInteger priceDecimalPlaces;
/// 默认线性。对数模式遇到非正价格域时使用线性坐标。百分比以窗口首根有效 K 线的收盘价为基准。
@property (nonatomic, assign) JHFinancialPriceScaleMode priceScaleMode;
/// K 线数据右侧的留白，单位为点，默认为零。最多占绘图区宽度的一半。
@property (nonatomic, assign) CGFloat rightMargin;
@property (nonatomic, assign) BOOL gesturesEnabled;
@property (nonatomic, strong) UIColor *risingColor;
@property (nonatomic, strong) UIColor *fallingColor;
@property (nonatomic, strong) UIColor *flatColor;
@property (nonatomic, copy) NSDateFormatter *dateFormatter;
@property (nonatomic, weak, nullable) id<JHFinancialChartDelegate> delegate;
/// 标注独立绘制，修改时不重画蜡烛。越出价格范围的标注隐藏。
@property (nonatomic, copy) NSArray<JHFinancialPriceLine *> *priceLines;
/// 标记按开盘时间定位，密集窗口每个显示分组最多保留每种样式的一个点。
@property (nonatomic, copy) NSArray<JHFinancialMarker *> *markers;

/// 简单移动平均的周期数，单位为 K 线根数。空数组隐藏均线，缺少完整周期的点留空。
@property (nonatomic, copy) NSArray<NSNumber *> *priceMovingAveragePeriods;
@property (nonatomic, copy) NSArray<NSNumber *> *volumeMovingAveragePeriods;
/// 可同时启用主图叠加和副图指标，默认均关闭。大批量数据的指标在后台重算。
@property (nonatomic, assign) JHFinancialIndicators indicators;
/// 默认 12、26、9。周期须为正且快线小于慢线。
@property (nonatomic, readonly) NSUInteger macdFastPeriod;
@property (nonatomic, readonly) NSUInteger macdSlowPeriod;
@property (nonatomic, readonly) NSUInteger macdSignalPeriod;
- (BOOL)setMACDFastPeriod:(NSUInteger)fast slowPeriod:(NSUInteger)slow signalPeriod:(NSUInteger)signal;
/// 默认 14。设为零时保留现有配置。
@property (nonatomic) NSUInteger rsiPeriod;
/// 同时叠加最多六条 EMA，默认 @[@20, @50]。过滤零、非整数和重复周期。
@property (nonatomic, copy) NSArray<NSNumber *> *emaPeriods;
/// 布林带默认 20 根，宽度为两倍总体标准差。周期支持 2 到 512，倍数须为有限正数。
@property (nonatomic, readonly) NSUInteger bollingerPeriod;
@property (nonatomic, readonly) double bollingerDeviationMultiplier;
- (BOOL)setBollingerPeriod:(NSUInteger)period deviationMultiplier:(double)multiplier;
/// VWAP 以本时区的日历日重置，默认 UTC。成交价使用每根 K 线的 (H + L + C) / 3。
@property (nonatomic, copy) NSTimeZone *vwapTimeZone;

/// 有更早数据可加载时为 YES。默认开启，历史请求完成后根据 hasMore 更新。
@property (nonatomic, assign) BOOL hasMoreHistory;

/// 读取已显示的范围。设置时 location 为 NSNotFound 表示跟随最新数据，length 为 0 表示全量。
/// 默认跟随最近 60 根。范围自动裁到数据源内，横向拖动和捏合也会更新。
@property (nonatomic, assign) NSRange visibleRange;

@property (nonatomic, readonly) NSUInteger selectedSampleIndex;

/// 切换交易对或周期时提交新数据，重置为最近 60 根并使旧的历史回调失效。
/// 大批量数据先更新蜡烛，指标在后台重算完成后显示。
- (void)resetWithSamples:(nullable NSArray<JHFinancialSample *> *)samples;

/// 同开盘时间替换末根，较新时间追加。已提交的空数据也可以追加，较早的更新返回 NO。
- (BOOL)upsertSample:(JHFinancialSample *)sample;

/// 前插升序历史并保留可见时间范围。忽略和当前数据重叠的尾段，返回实际插入数量。
/// 数据和选中索引立即更新。较长历史的递推指标会在后台重算，完成前暂时留空。
- (NSUInteger)prependSamples:(NSArray<JHFinancialSample *> *)samples;

/// 保持当前缩放并回到最新行情，继续跟随新增 K 线。
- (void)scrollToLatest;

/// 保持当前窗口长度，定位并选中目标时间或其后的第一根已加载 K 线。
/// 晚于历史末尾时选择末根。数据为空或日期无效时返回 NO。
- (BOOL)scrollToDate:(NSDate *)date;

/// 展示已加载数据中开盘时间处于闭区间的 K 线，固定窗口以便回看。
/// 区间无数据或日期无效时返回 NO，并保留原窗口。
- (BOOL)showDateRangeFrom:(NSDate *)startDate through:(NSDate *)endDate;

/// 固定主图价格轴的原始价格范围，不影响成交量和副图。仅接受有限且严格递增的上下界。
/// 在价格轴区域上下拖动也可固定范围，双击价格轴恢复自动缩放。
- (BOOL)setPriceRangeFrom:(double)minimum to:(double)maximum NS_SWIFT_NAME(setPriceRange(from:to:));

/// 恢复随可见数据自动计算价格范围，保留缩放模式和时间窗口。
- (void)resetPriceRange;

/// 设置某个副图的偏好高度（点）。零折叠副图并保留指标，实际高度受绘图区限制。
/// 支持 MACD、RSI、KDJ、ATR、OBV、DMI 中的单个指标。
- (BOOL)setPanelHeight:(CGFloat)height forIndicator:(JHFinancialIndicators)indicator;

/// 恢复所有指标副图的默认高度，包括此前折叠的副图。
- (void)resetIndicatorPanelHeights;

/// 显示指定可见样本的十字光标。传 NSNotFound 或不可见的索引清除选中。
- (void)selectSampleAtIndex:(NSUInteger)index;

@end

NS_ASSUME_NONNULL_END
