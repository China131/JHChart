#import "JHFinancialChart.h"

NS_ASSUME_NONNULL_BEGIN

/// 以完整数据源的索引为分组起点，只裁剪可见窗口两端。
static inline NSUInteger JHFinancialBucketCount(NSRange range, NSUInteger stride) {
    return range.length ? (NSMaxRange(range) - 1) / stride - range.location / stride + 1 : 0;
}

/// 返回指定分组与可见窗口的交集。
static inline NSRange JHFinancialBucketRange(NSRange range, NSUInteger stride, NSUInteger bucket) {
    NSUInteger start = (range.location / stride + bucket) * stride;
    NSUInteger end = start + MIN(stride, NSMaxRange(range) - start);
    start = MAX(range.location, start);
    return NSMakeRange(start, end - start);
}

/// 调整缓存并返回当前窗口中可以直接复用的连续分组。
NSRange JHFinancialReuseBuckets(NSMutableData *data, NSUInteger itemSize, NSRange previous,
                                NSRange current, NSUInteger stride, NSUInteger dirtyFrom);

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
    NSUInteger valueCount;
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
