#import "JHFinancialChart.h"

NS_ASSUME_NONNULL_BEGIN

/// Anchor buckets to the full data indexes and clip only the visible window's ends.
static inline NSUInteger JHFinancialBucketCount(NSRange range, NSUInteger stride) {
    return range.length ? (NSMaxRange(range) - 1) / stride - range.location / stride + 1 : 0;
}

/// Return the intersection of the requested bucket and the visible window.
static inline NSRange JHFinancialBucketRange(NSRange range, NSUInteger stride, NSUInteger bucket) {
    NSUInteger start = (range.location / stride + bucket) * stride;
    NSUInteger end = start + MIN(stride, NSMaxRange(range) - start);
    start = MAX(range.location, start);
    return NSMakeRange(start, end - start);
}

/// Update the cache and return the consecutive buckets the current window can reuse.
NSRange JHFinancialReuseBuckets(NSMutableData *data, NSUInteger itemSize, NSRange previous,
                                NSRange current, NSUInteger stride, NSUInteger dirtyFrom);

typedef NS_ENUM(NSUInteger, JHFinancialLine) {
    JHFinancialLineMACD, JHFinancialLineSignal, JHFinancialLineHistogram, JHFinancialLineRSI,
    JHFinancialLineEMA20, JHFinancialLineEMA50,
    JHFinancialLineBollingerMiddle, JHFinancialLineBollingerUpper, JHFinancialLineBollingerLower,
    JHFinancialLineK, JHFinancialLineD, JHFinancialLineJ, JHFinancialLineVWAP,
    JHFinancialLineATR, JHFinancialLineOBV, JHFinancialLinePlusDI, JHFinancialLineMinusDI,
    JHFinancialLineADX, JHFinancialLineTrendUp, JHFinancialLineTrendDown,
    JHFinancialLineEMA3, JHFinancialLineEMA4, JHFinancialLineEMA5, JHFinancialLineEMA6,
    JHFinancialLineCount
};

enum { JHFinancialEMALimit = 6, JHFinancialBollingerLimit = 512 };

/// Keep the first two EMA output slots and append more configurable periods.
static inline JHFinancialLine JHFinancialEMALine(NSUInteger index) {
    return index < 2 ? JHFinancialLineEMA20 + index : JHFinancialLineEMA3 + index - 2;
}

typedef struct {
    NSUInteger macdFast, macdSlow, macdSignal, rsi;
    NSUInteger emaCount, ema[JHFinancialEMALimit];
    NSUInteger bollinger;
    double bollingerMultiplier;
} JHFinancialIndicatorParameters;

FOUNDATION_EXPORT const JHFinancialIndicatorParameters JHFinancialDefaultIndicatorParameters;

typedef struct {
    double low, high;
    NSUInteger lowIndex, highIndex;
    NSUInteger valueCount;
} JHFinancialExtrema;

@interface JHFinancialIndicatorSeries : NSObject

/// Store NaN when a value has no seed, belongs to the other trend direction, or comes from an invalid sample.
@property (nonatomic, strong, readonly) NSMutableData *values;
- (void)rebuildSummaries;
- (void)updateTail:(double)value replacing:(BOOL)replacing;
- (JHFinancialExtrema)extremaInRange:(NSRange)range;
- (const JHFinancialExtrema *)denseExtremaInRange:(NSRange)range stride:(NSUInteger)stride;

@end

@interface JHFinancialIndicatorValues : NSObject

@property (nonatomic, readonly) JHFinancialIndicatorParameters parameters;
- (instancetype)initWithIndicators:(JHFinancialIndicators)indicators timeZone:(NSTimeZone *)timeZone;
- (instancetype)initWithIndicators:(JHFinancialIndicators)indicators timeZone:(NSTimeZone *)timeZone
                        parameters:(JHFinancialIndicatorParameters)parameters;
/// Replace recalculated configurable indicators in place while reusing other series and their dense rendering caches.
- (void)applyRebuiltParametersFrom:(JHFinancialIndicatorValues *)values;
- (nullable JHFinancialIndicatorSeries *)seriesForLine:(JHFinancialLine)line;
- (double)valueForLine:(JHFinancialLine)line atIndex:(NSUInteger)index;
- (void)rebuildWithSamples:(nullable NSArray *)samples;
- (void)updateTail:(JHFinancialSample *)sample replacing:(BOOL)replacing;

@end

NS_ASSUME_NONNULL_END
