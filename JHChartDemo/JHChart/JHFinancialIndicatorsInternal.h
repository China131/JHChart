#import "JHFinancialChart.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, JHFinancialLine) {
    JHFinancialLineMACD, JHFinancialLineSignal, JHFinancialLineHistogram, JHFinancialLineRSI,
    JHFinancialLineEMA20, JHFinancialLineEMA50,
    JHFinancialLineBollingerMiddle, JHFinancialLineBollingerUpper, JHFinancialLineBollingerLower,
    JHFinancialLineK, JHFinancialLineD, JHFinancialLineJ, JHFinancialLineVWAP,
    JHFinancialLineATR, JHFinancialLineOBV, JHFinancialLinePlusDI, JHFinancialLineMinusDI,
    JHFinancialLineADX, JHFinancialLineTrendUp, JHFinancialLineTrendDown,
    JHFinancialLineCount
};

typedef struct {
    double low, high;
    NSUInteger lowIndex, highIndex;
} JHFinancialExtrema;

@interface JHFinancialIndicatorSeries : NSObject

/// 缺少种子、处于另一趋势方向或遇到无效样本时，连续缓存中的对应值为 NaN。
@property (nonatomic, strong, readonly) NSMutableData *values;
- (void)rebuildSummaries;
- (void)updateTail:(double)value replacing:(BOOL)replacing;
- (JHFinancialExtrema)extremaInRange:(NSRange)range;
- (const JHFinancialExtrema *)denseExtremaInRange:(NSRange)range stride:(NSUInteger)stride;

@end

@interface JHFinancialIndicatorValues : NSObject

- (instancetype)initWithIndicators:(JHFinancialIndicators)indicators timeZone:(NSTimeZone *)timeZone;
- (nullable JHFinancialIndicatorSeries *)seriesForLine:(JHFinancialLine)line;
- (double)valueForLine:(JHFinancialLine)line atIndex:(NSUInteger)index;
- (void)rebuildWithSamples:(nullable NSArray *)samples;
- (void)updateTail:(JHFinancialSample *)sample replacing:(BOOL)replacing;

@end

NS_ASSUME_NONNULL_END
