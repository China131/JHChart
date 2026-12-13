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

/// Derive chronological Heikin-Ashi candles. Return nil for invalid or unsorted input.
+ (nullable NSArray<JHFinancialSample *> *)heikinAshiFromSamples:(NSArray<JHFinancialSample *> *)samples;
/// Close-only Renko with fixed boxes and two-box reversals. Each brick uses the triggering date and zero volume.
/// Returns nil for invalid input, unrepresentable prices or more than 100,000 bricks.
+ (nullable NSArray<JHFinancialSample *> *)renkoFromSamples:(NSArray<JHFinancialSample *> *)samples boxSize:(double)boxSize;

/// Time, prices, and volume must be finite. Return nil if an open or close falls outside the high-low range or volume is negative.
- (nullable instancetype)initWithDate:(NSDate *)date open:(double)open high:(double)high low:(double)low
                                 close:(double)close volume:(double)volume NS_DESIGNATED_INITIALIZER;

@end

@interface JHFinancialPriceLine : NSObject
@property (nonatomic, readonly) double price;
@property (nonatomic, copy, readonly, nullable) NSString *title;
@property (nonatomic, strong, readonly) UIColor *color;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
/// The price must be finite. If the title is omitted, the label shows the price.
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
/// Position the marker by original opening time and price. Callers should align trade times to their candle first.
- (nullable instancetype)initWithCandleDate:(NSDate *)date price:(double)price style:(JHFinancialMarkerStyle)style
                                    title:(nullable NSString *)title color:(UIColor *)color NS_DESIGNATED_INITIALIZER;
@end

@class JHFinancialChart;

/// Pass nil for a failed load that may be retried on the next drag. An empty array means the request succeeded and no earlier data exists.
typedef void (^JHFinancialHistoryCompletion)(NSArray<JHFinancialSample *> * _Nullable samples, BOOL hasMore);

@protocol JHFinancialChartDelegate <NSObject>
@optional
/// Report the original sample and its index in the full data source when selection changes.
- (void)financialChart:(JHFinancialChart *)chart didSelectSample:(JHFinancialSample *)sample index:(NSUInteger)index;
/// At the historical edge, request data before date in ascending order. Only one request may be outstanding.
- (void)financialChart:(JHFinancialChart *)chart loadHistoryBeforeDate:(NSDate *)date
             completion:(JHFinancialHistoryCompletion)completion;
@end

/// Use the UIKit view and quote update methods on the main thread. The history completion can run on any thread.
@interface JHFinancialChart : JHChart
/// Draw axis lines, ticks and their labels. Defaults to YES. Set before showAnimation.
@property (nonatomic) BOOL showsAxes;
/// Follow an exact candle opening time and price when history is prepended.
- (JHChartOverlay *)addOverlayView:(UIView *)view date:(NSDate *)date price:(double)price;


/// Submit equal-period data in ascending time order and call showAnimation to refresh. Reads return an immutable snapshot.
@property (nonatomic, copy, nullable) NSArray<JHFinancialSample *> *samples;
@property (nonatomic, assign) JHFinancialChartStyle style;
@property (nonatomic, assign) BOOL showsVolume;
/// Show the closing price line and label when the latest candle is visible. Off by default.
@property (nonatomic, assign) BOOL showsLatestPrice;
/// Show price and time labels, percentage change, and range for the crosshair. Off by default.
@property (nonatomic, assign) BOOL showsCrosshairLabels;
/// Decimal places for the price axis and readout. The default of -1 formats automatically. Valid explicit values are 0 through 18.
@property (nonatomic, assign) NSInteger priceDecimalPlaces;
/// Defaults to linear. A logarithmic axis falls back to linear for a nonpositive price range. Percentages use the first valid candle's close in the window.
@property (nonatomic, assign) JHFinancialPriceScaleMode priceScaleMode;
/// Right padding after the candle data, in points. Defaults to zero and is capped at half the plot width.
@property (nonatomic, assign) CGFloat rightMargin;
@property (nonatomic, assign) BOOL gesturesEnabled;
@property (nonatomic, strong) UIColor *risingColor;
@property (nonatomic, strong) UIColor *fallingColor;
@property (nonatomic, strong) UIColor *flatColor;
@property (nonatomic, copy) NSDateFormatter *dateFormatter;
@property (nonatomic, weak, nullable) id<JHFinancialChartDelegate> delegate;
/// Annotations render independently of candles and are hidden outside the price range.
@property (nonatomic, copy) NSArray<JHFinancialPriceLine *> *priceLines;
/// Place markers by opening time. Dense windows show at most one marker per style in each display group.
@property (nonatomic, copy) NSArray<JHFinancialMarker *> *markers;

/// Simple moving average periods in candles. An empty array hides averages. Points without a full period are omitted.
@property (nonatomic, copy) NSArray<NSNumber *> *priceMovingAveragePeriods;
@property (nonatomic, copy) NSArray<NSNumber *> *volumeMovingAveragePeriods;
/// Price overlays and study panels can be enabled together. All are off by default. Large datasets recompute indicators in the background.
@property (nonatomic, assign) JHFinancialIndicators indicators;
/// Defaults to 12, 26, and 9. Periods must be positive, and the fast period must be shorter than the slow period.
@property (nonatomic, readonly) NSUInteger macdFastPeriod;
@property (nonatomic, readonly) NSUInteger macdSlowPeriod;
@property (nonatomic, readonly) NSUInteger macdSignalPeriod;
- (BOOL)setMACDFastPeriod:(NSUInteger)fast slowPeriod:(NSUInteger)slow signalPeriod:(NSUInteger)signal;
/// Defaults to 14. Setting zero keeps the current period.
@property (nonatomic) NSUInteger rsiPeriod;
/// Overlay up to six EMAs. Defaults to @[@20, @50]. Ignore zero, fractional, and duplicate periods.
@property (nonatomic, copy) NSArray<NSNumber *> *emaPeriods;
/// Bollinger Bands default to 20 candles and two population standard deviations. Periods range from 2 to 512, with a finite positive multiplier.
@property (nonatomic, readonly) NSUInteger bollingerPeriod;
@property (nonatomic, readonly) double bollingerDeviationMultiplier;
- (BOOL)setBollingerPeriod:(NSUInteger)period deviationMultiplier:(double)multiplier;
/// VWAP resets on calendar days in this time zone, UTC by default. Each candle uses (H + L + C) / 3 as its trade price.
@property (nonatomic, copy) NSTimeZone *vwapTimeZone;

/// YES when earlier data may be loaded. Initially enabled and updated from hasMore after a history request.
@property (nonatomic, assign) BOOL hasMoreHistory;

/// Read the visible range. When setting it, use NSNotFound for location to follow the latest data or zero for length to show all data.
/// Follows the latest 60 candles by default. The range is clamped to the data and also updates on pan or pinch.
@property (nonatomic, assign) NSRange visibleRange;

@property (nonatomic, readonly) NSUInteger selectedSampleIndex;

/// Submit new data when switching instruments or periods, reset to the latest 60 candles, and invalidate old history callbacks.
/// For large datasets, refresh the candles first and display indicators once background computation finishes.
- (void)resetWithSamples:(nullable NSArray<JHFinancialSample *> *)samples;

/// Replace the last candle at the same opening time or append a later one. Appending to a submitted empty dataset is valid. Earlier updates return NO.
- (BOOL)upsertSample:(JHFinancialSample *)sample;

/// Prepend history in ascending order and keep the visible time range. Skip any overlapping suffix and return the inserted count.
/// Update the data and selection indexes immediately. For long histories, compute recursive indicators in the background and leave them blank until ready.
- (NSUInteger)prependSamples:(NSArray<JHFinancialSample *> *)samples;

/// Return to the latest quotes at the current zoom and resume following new candles.
- (void)scrollToLatest;

/// Keep the window length and select the first loaded candle at or after the requested time.
/// Select the last candle for a date beyond the loaded history. Return NO for empty data or an invalid date.
- (BOOL)scrollToDate:(NSDate *)date;

/// Show loaded candles whose opening times fall within the closed interval and keep the window fixed for review.
/// Return NO and keep the old window for an invalid date or an interval with no data.
- (BOOL)showDateRangeFrom:(NSDate *)startDate through:(NSDate *)endDate;

/// Fix the raw price range of the main panel without affecting volume or study panels. Both bounds must be finite and strictly increasing.
/// Drag vertically on the price axis to fix its range, or double-tap the axis to restore autoscaling.
- (BOOL)setPriceRangeFrom:(double)minimum to:(double)maximum NS_SWIFT_NAME(setPriceRange(from:to:));

/// Restore automatic price bounds from visible data while keeping the zoom mode and time window.
- (void)resetPriceRange;

/// Set a study panel's preferred height in points. Zero collapses the panel without disabling the indicator. Actual height is constrained by the plot.
/// Accepts a single MACD, RSI, KDJ, ATR, OBV, or DMI study.
- (BOOL)setPanelHeight:(CGFloat)height forIndicator:(JHFinancialIndicators)indicator;

/// Restore default heights for all study panels, including collapsed panels.
- (void)resetIndicatorPanelHeights;

/// Show the crosshair for a visible sample. Pass NSNotFound or an index outside the visible range to clear selection.
- (void)selectSampleAtIndex:(NSUInteger)index;

@end

NS_ASSUME_NONNULL_END
