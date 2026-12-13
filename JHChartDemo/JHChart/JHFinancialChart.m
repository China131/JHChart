#import "JHFinancialChart.h"
#import "JHChartRenderingInternal.h"
#import "JHChartAccessibilityInternal.h"
#import "JHFinancialIndicatorsInternal.h"

// Process small batches synchronously and send long-history calculations and summaries to the background.
static const NSUInteger JHFinancialBackgroundThreshold = 4096;
static const NSUInteger JHFinancialBarSummarySize = 16;
static const CGFloat JHFinancialWickWidth = 1.1;

@implementation JHFinancialSample

/// Preserve dates and volumes while deriving synthetic OHLC values from the previous smoothed candle.
+ (NSArray<JHFinancialSample *> *)heikinAshiFromSamples:(NSArray<JHFinancialSample *> *)samples {
    NSMutableArray<JHFinancialSample *> *result = [NSMutableArray arrayWithCapacity:samples.count];
    for (JHFinancialSample *raw in samples) {
        JHFinancialSample *previous = result.lastObject;
        if (![raw isKindOfClass:JHFinancialSample.class] ||
            (previous && [raw.date compare:previous.date] != NSOrderedDescending)) return nil;
        JHFinancialSample *base = previous ?: raw;
        double open = base.open * 0.5 + base.close * 0.5;
        double close = raw.open * 0.25 + raw.high * 0.25 + raw.low * 0.25 + raw.close * 0.25;
        JHFinancialSample *item = [[JHFinancialSample alloc] initWithDate:raw.date open:open
            high:MAX(raw.high,MAX(open,close)) low:MIN(raw.low,MIN(open,close)) close:close volume:raw.volume];
        if (!item) return nil;
        [result addObject:item];
    }
    return [result copy];
}

/// Work in integer box coordinates relative to the first close to avoid cumulative price drift.
+ (NSArray<JHFinancialSample *> *)renkoFromSamples:(NSArray<JHFinancialSample *> *)samples boxSize:(double)boxSize {
    if (!isfinite(boxSize) || boxSize <= 0) return nil;
    NSMutableArray *result = [NSMutableArray array];
    NSDate *previous = nil;
    double anchor = 0;
    const NSUInteger maxBricks = 100000;
    NSInteger level = 0, direction = 0;
    for (JHFinancialSample *raw in samples) {
        if (![raw isKindOfClass:JHFinancialSample.class] ||
            (previous && [raw.date compare:previous] != NSOrderedDescending)) return nil;
        if (!previous) anchor = raw.close;
        previous = raw.date;
        double coordinate = (raw.close - anchor) / boxSize;
        if (!isfinite(coordinate)) return nil;
        // Correct subtraction noise at decimal box boundaries but never invent a half-box move.
        double tolerance = MIN(1e-7, 4 * DBL_EPSILON * MAX(fabs(raw.close),fabs(anchor)) / boxSize);
        if (fabs(coordinate - round(coordinate)) <= tolerance) coordinate = round(coordinate);
        NSInteger step = coordinate >= level ? 1 : -1;
        BOOL reversal = direction && step != direction;
        double completed = floor(fabs(coordinate - level)) - (reversal ? 1 : 0);
        if (completed <= 0) continue;
        // Check the bounded output count before converting a large price move to an integer.
        if (completed > maxBricks - result.count) {
#if DEBUG
            NSLog(@"JHChart: Renko output exceeds 100,000 bricks. Increase the box size.");
#endif
            return nil;
        }
        if (reversal) level += step;
        for (NSUInteger i = 0; i < (NSUInteger)completed; i++) {
            double open = fma(level,boxSize,anchor);
            level += step;
            double close = fma(level,boxSize,anchor);
            if (close == open) return nil;
            JHFinancialSample *brick = [[JHFinancialSample alloc] initWithDate:raw.date open:open
                high:MAX(open,close) low:MIN(open,close) close:close volume:0];
            if (!brick) return nil;
            [result addObject:brick];
        }
        direction = step;
    }
    return [result copy];
}

/// Store an immutable quote sample and reject invalid price ranges.
- (instancetype)initWithDate:(NSDate *)date open:(double)open high:(double)high low:(double)low
                        close:(double)close volume:(double)volume {
    if (!date || !isfinite(date.timeIntervalSinceReferenceDate) || !isfinite(open) || !isfinite(high) || !isfinite(low) || !isfinite(close) || !isfinite(volume) ||
        low > fmin(open, close) || high < fmax(open, close) || volume < 0) return nil;
    if ((self = [super init])) {
        _date = [date copy];
        _open = open;
        _high = high;
        _low = low;
        _close = close;
        _volume = volume;
    }
    return self;
}

@end

@implementation JHFinancialPriceLine

/// Store the original price and style as an immutable annotation.
- (instancetype)initWithPrice:(double)price title:(NSString *)title color:(UIColor *)color {
    if (!isfinite(price) || !color) return nil;
    if ((self = [super init])) {
        _price = price;
        _title = [title copy];
        _color = color;
    }
    return self;
}

@end

@implementation JHFinancialMarker

/// Accept only a valid opening time, price, and drawable marker style.
- (instancetype)initWithCandleDate:(NSDate *)date price:(double)price style:(JHFinancialMarkerStyle)style
                            title:(NSString *)title color:(UIColor *)color {
    if (!date || !isfinite(date.timeIntervalSinceReferenceDate) || !isfinite(price) ||
        style < JHFinancialMarkerStyleBuy || style > JHFinancialMarkerStyleEvent || !color) return nil;
    if ((self = [super init])) {
        _candleDate = [date copy];
        _price = price;
        _style = style;
        _title = [title copy];
        _color = color;
    }
    return self;
}

@end

/// Clamp the requested display window to the valid sample range.
static NSRange JHFinancialWindow(NSRange requested, NSUInteger count) {
    NSUInteger length = requested.length ? MIN(count, requested.length) : count;
    NSUInteger limit = count - length;
    NSUInteger start = requested.location == NSNotFound ? limit : MIN(limit, requested.location);
    return NSMakeRange(start, length);
}

/// Map values across the full price domain, scaling first if the span would overflow a double.
static double JHFinancialFraction(double value, double lower, double upper) {
    double span = upper - lower;
    return isfinite(span) ? (value - lower) / span : (value / 2 - lower / 2) / (upper / 2 - lower / 2);
}

/// Limit projected coordinates for manual axis ranges and let the plot clip off-axis points.
static CGFloat JHFinancialY(double value, double lower, double upper, CGRect plot) {
    double fraction = fmin(8, fmax(-7, JHFinancialFraction(value, lower, upper)));
    return CGRectGetMaxY(plot) - fraction * plot.size.height;
}

/// Draw the separate strokes of a price marker that share one color.
static void JHFinancialStroke(CGContextRef context, CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2) {
    CGContextMoveToPoint(context, x1, y1);
    CGContextAddLineToPoint(context, x2, y2);
}

/// Preserve gaps in legacy data. The live API accepts only valid samples.
static JHFinancialSample *JHFinancialSampleAt(NSArray *samples, NSUInteger index) {
    if (index >= samples.count) return nil;
    id sample = samples[index];
    return [sample isKindOfClass:JHFinancialSample.class] ? sample : nil;
}

/// Find a date's lower or upper bound, allowing gaps in legacy data.
static NSUInteger JHFinancialDateBound(NSArray *samples, NSDate *date, BOOL exclusive) {
    NSUInteger first = 0, end = samples.count, result = samples.count;
    while (first < end) {
        NSUInteger middle = first + (end - first) / 2;
        NSUInteger index = middle;
        JHFinancialSample *sample = nil;
        while (index < end && !(sample = JHFinancialSampleAt(samples, index))) index++;
        if (!sample) {
            end = middle;
            continue;
        }
        NSComparisonResult order = [sample.date compare:date];
        if (order == NSOrderedAscending || (exclusive && order == NSOrderedSame)) {
            first = index + 1;
        } else {
            result = index;
            end = middle;
        }
    }
    return result;
}

/// Search markers sorted by style, skipping offscreen markers and duplicates in a dense bucket.
static NSUInteger JHFinancialMarkerBound(NSArray<JHFinancialMarker *> *markers, NSUInteger start, NSDate *date) {
    NSUInteger end = markers.count;
    while (start < end) {
        NSUInteger middle = start + (end - start) / 2;
        if ([markers[middle].candleDate compare:date] == NSOrderedAscending) start = middle + 1;
        else end = middle;
    }
    return start;
}

typedef struct {
    NSTimeInterval time;
    NSUInteger index;
} JHFinancialMarkerOrder;

/// Sort by opening time and preserve submission order for equal times.
static int JHFinancialCompareMarkers(const void *left, const void *right) {
    const JHFinancialMarkerOrder *a = left, *b = right;
    if (a->time != b->time) return a->time < b->time ? -1 : 1;
    return (a->index > b->index) - (a->index < b->index);
}

/// Read timestamps from unsorted input once so sorting does not query dates again.
static NSArray<JHFinancialMarker *> *JHFinancialSortMarkers(NSArray<JHFinancialMarker *> *group) {
    NSMutableData *data = [NSMutableData dataWithLength:group.count * sizeof(JHFinancialMarkerOrder)];
    JHFinancialMarkerOrder *order = data.mutableBytes;
    NSUInteger index = 0;
    for (JHFinancialMarker *marker in group) {
        order[index] = (JHFinancialMarkerOrder){marker.candleDate.timeIntervalSinceReferenceDate, index};
        index++;
    }
    qsort(order, group.count, sizeof(*order), JHFinancialCompareMarkers);
    NSMutableArray *sorted = [NSMutableArray arrayWithCapacity:group.count];
    for (NSUInteger i = 0; i < group.count; i++) [sorted addObject:group[order[i].index]];
    return sorted;
}

/// Compare marker references in bulk to recognize unchanged mutable input without sharing its snapshot.
static BOOL JHFinancialSameMarkers(NSArray *input, NSArray *snapshot) {
    if (input == snapshot) return YES;
    if (input.count != snapshot.count) return NO;
    __unsafe_unretained id current[128], previous[128];
    for (NSUInteger offset = 0; offset < input.count; offset += 128) {
        NSRange range = NSMakeRange(offset, MIN(128, input.count - offset));
        [input getObjects:current range:range];
        [snapshot getObjects:previous range:range];
        if (memcmp(current, previous, range.length * sizeof(id))) return NO;
    }
    return YES;
}

typedef struct {
    double open, high, low, close, volume;
} JHFinancialBar;

/// Merge ordered summaries while keeping the earliest open and the latest close.
static inline void JHFinancialMergeBar(JHFinancialBar *bar, JHFinancialBar later) {
    if (!isfinite(later.open)) return;
    if (!isfinite(bar->open)) bar->open = later.open;
    bar->high = fmax(bar->high, later.high);
    bar->low = fmin(bar->low, later.low);
    bar->close = later.close;
    bar->volume = fmax(bar->volume, later.volume);
}

/// Combine candles that are too narrow to distinguish, keeping the first open, last close, high, low, and peak individual volume.
static JHFinancialBar JHFinancialBarInRange(NSArray *samples, NSRange range, const JHFinancialBar *summaries) {
    JHFinancialBar bar = {NAN, -INFINITY, INFINITY, NAN, 0};
    NSUInteger i = range.location, end = NSMaxRange(range);
    NSUInteger prefix = (JHFinancialBarSummarySize - i % JHFinancialBarSummarySize) % JHFinancialBarSummarySize;
    NSUInteger firstBlock = summaries ? MIN(end, i + prefix) : end;
    for (; i < end; i++) {
        if (i == firstBlock) {
            for (; end - i >= JHFinancialBarSummarySize; i += JHFinancialBarSummarySize) {
                JHFinancialMergeBar(&bar, summaries[i / JHFinancialBarSummarySize]);
            }
            if (i == end) break;
        }
        JHFinancialSample *sample = JHFinancialSampleAt(samples, i);
        if (!sample) continue;
        if (!isfinite(bar.open)) bar.open = sample.open;
        bar.high = fmax(bar.high, sample.high);
        bar.low = fmin(bar.low, sample.low);
        bar.close = sample.close;
        bar.volume = fmax(bar.volume, sample.volume);
    }
    return bar;
}

/// Rebuild all summaries or update only the trailing blocks affected by replacements and appends.
static void JHFinancialRefreshBarSummaries(NSMutableData *data, NSArray *samples, NSUInteger firstChanged) {
    NSUInteger count = samples.count;
    NSUInteger blocks = (count + JHFinancialBarSummarySize - 1) / JHFinancialBarSummarySize;
    data.length = blocks * sizeof(JHFinancialBar);
    JHFinancialBar *summaries = data.mutableBytes;
    for (NSUInteger block = firstChanged / JHFinancialBarSummarySize; block < blocks; block++) {
        NSUInteger start = block * JHFinancialBarSummarySize;
        NSUInteger length = MIN(JHFinancialBarSummarySize, count - start);
        summaries[block] = JHFinancialBarInRange(samples, NSMakeRange(start, length), NULL);
    }
}

typedef NS_OPTIONS(NSUInteger, JHFinancialAverageChanges) {
    JHFinancialAverageChangePrice = 1 << 0,
    JHFinancialAverageChangeVolume = 1 << 1
};

typedef struct {
    double sum;
    double correction;
    NSUInteger count;
} JHFinancialAverageWindow;

typedef struct {
    double close;
    double volume;
} JHFinancialAverageInput;

/// Scale by the period first, then use compensated summation to reduce rolling error and overflow.
static inline void JHFinancialAdjustAverage(JHFinancialAverageWindow *window, double value, double scale, BOOL adding) {
    if (!isfinite(value)) return;
    value *= adding ? scale : -scale;
    double sum = window->sum + value;
    if (fabs(window->sum) >= fabs(value)) {
        window->correction += (window->sum - sum) + value;
    } else {
        window->correction += (value - sum) + window->sum;
    }
    window->sum = sum;
    if (adding) window->count++; else window->count--;
}

/// Omit incomplete windows and keep the unscaled average finite.
static inline double JHFinancialAverageValue(JHFinancialAverageWindow window, NSUInteger period) {
    if (window.count != period) return NAN;
    return 2 * fmax(-DBL_MAX * 0.5, fmin(DBL_MAX * 0.5, window.sum + window.correction));
}

/// Store each moving average in a contiguous double buffer so quote updates write only at the end.
@interface JHFinancialAverage : NSObject
@property (nonatomic) NSUInteger period;
@property (nonatomic) BOOL volume;
@property (nonatomic, strong) JHFinancialIndicatorSeries *series;
@property (nonatomic, readonly) NSMutableData *values;
@property (nonatomic) JHFinancialAverageWindow tail;
- (void)rebuildPrefix:(NSUInteger)end inputs:(const JHFinancialAverageInput *)inputs count:(NSUInteger)count;
- (void)updateAtIndex:(NSUInteger)index samples:(NSArray *)samples replacing:(nullable JHFinancialSample *)previous;
- (void)prependCount:(NSUInteger)added inputs:(const JHFinancialAverageInput *)inputs count:(NSUInteger)count;
@end

@implementation JHFinancialAverage

/// Keep data available to both readouts and the rolling window.
- (NSMutableData *)values {
    return _series.values;
}

/// Calculate the full series initially or recalculate only the prefix affected by prepended history.
- (void)rebuildPrefix:(NSUInteger)end inputs:(const JHFinancialAverageInput *)inputs count:(NSUInteger)count {
    _series.values.length = count * sizeof(double);
    double *values = _series.values.mutableBytes;
    const NSUInteger period = _period;
    const BOOL volume = _volume;
    const double scale = 0.5 / period;
    JHFinancialAverageWindow window = {0};
    for (NSUInteger i = 0; i < end; i++) {
        if (i >= period) {
            JHFinancialAverageInput outgoing = inputs[i - period];
            JHFinancialAdjustAverage(&window, volume ? outgoing.volume : outgoing.close, scale, NO);
        }
        JHFinancialAverageInput incoming = inputs[i];
        JHFinancialAdjustAverage(&window, volume ? incoming.volume : incoming.close, scale, YES);
        values[i] = JHFinancialAverageValue(window, period);
    }
    if (end == count) _tail = window;
    [_series rebuildSummaries];
}

/// Replace the last candle in the same period, or advance the rolling window by dropping the expired value and adding the new sample.
- (void)updateAtIndex:(NSUInteger)index samples:(NSArray *)samples replacing:(JHFinancialSample *)previous {
    JHFinancialSample *outgoing = previous ?: (index >= _period ? JHFinancialSampleAt(samples, index - _period) : nil);
    JHFinancialSample *incoming = JHFinancialSampleAt(samples, index);
    double scale = 0.5 / _period;
    if (outgoing) JHFinancialAdjustAverage(&_tail, _volume ? outgoing.volume : outgoing.close, scale, NO);
    if (incoming) JHFinancialAdjustAverage(&_tail, _volume ? incoming.volume : incoming.close, scale, YES);
    [_series updateTail:JHFinancialAverageValue(_tail, _period) replacing:previous != nil];
}

/// Shift existing full-window values and compute only the new page and the earliest period - 1 old points.
- (void)prependCount:(NSUInteger)added inputs:(const JHFinancialAverageInput *)inputs count:(NSUInteger)count {
    NSUInteger length = _series.values.length;
    _series.values.length = count * sizeof(double);
    void *bytes = _series.values.mutableBytes;
    memmove((uint8_t *)bytes + added * sizeof(double), bytes, length);
    [self rebuildPrefix:added + MIN(count - added, _period - 1) inputs:inputs count:count];
}

@end

/// Preserve valid period order and create one moving average per distinct period.
static NSArray<JHFinancialAverage *> *JHFinancialAveragesForPeriods(NSArray<NSNumber *> *periods, BOOL volume) {
    NSMutableArray<JHFinancialAverage *> *averages = [NSMutableArray array];
    NSMutableSet<NSNumber *> *seen = [NSMutableSet set];
    for (id entry in periods) {
        if (![entry isKindOfClass:NSNumber.class]) continue;
        double value = [entry doubleValue];
        if (value < 1 || value >= (double)NSUIntegerMax || value != floor(value)) continue;
        NSUInteger period = (NSUInteger)value;
        NSNumber *key = @(period);
        if ([seen containsObject:key]) continue;
        [seen addObject:key];
        JHFinancialAverage *average = [JHFinancialAverage new];
        average.period = period;
        average.volume = volume;
        average.series = [JHFinancialIndicatorSeries new];
        [averages addObject:average];
    }
    return averages;
}

/// Read sample objects once and share contiguous inputs across price and volume averages.
static void JHFinancialRebuildAverages(NSArray<JHFinancialAverage *> *averages, NSArray *samples, NSUInteger added) {
    if (!averages.count) return;
    NSUInteger count = samples.count, length = count;
    if (added) {
        NSUInteger maximumPeriod = 1;
        for (JHFinancialAverage *average in averages) maximumPeriod = MAX(maximumPeriod, average.period);
        length = added + MIN(count - added, maximumPeriod - 1);
    }
    NSMutableData *data = [NSMutableData dataWithLength:length * sizeof(JHFinancialAverageInput)];
    JHFinancialAverageInput *inputs = data.mutableBytes;
    NSUInteger index = 0;
    for (id entry in samples) {
        if (index == length) break;
        JHFinancialSample *sample = [entry isKindOfClass:JHFinancialSample.class] ? entry : nil;
        inputs[index++] = sample ? (JHFinancialAverageInput){sample.close, sample.volume} : (JHFinancialAverageInput){NAN, NAN};
    }
    for (JHFinancialAverage *average in averages) {
        if (added) [average prependCount:added inputs:inputs count:count];
        else [average rebuildPrefix:count inputs:inputs count:count];
    }
}

typedef struct {
    JHFinancialIndicators indicator;
    NSString * __unsafe_unretained names[3];
    JHFinancialLine lines[3];
    NSUInteger count;
} JHFinancialPanelDefinition;

static const JHFinancialPanelDefinition JHFinancialPanelDefinitions[] = {
    {JHFinancialIndicatorMACD, {@"MACD", @"Sig", @"Hist"}, {JHFinancialLineMACD, JHFinancialLineSignal, JHFinancialLineHistogram}, 3},
    {JHFinancialIndicatorRSI, {@"RSI14"}, {JHFinancialLineRSI}, 1},
    {JHFinancialIndicatorKDJ, {@"K", @"D", @"J"}, {JHFinancialLineK, JHFinancialLineD, JHFinancialLineJ}, 3},
    {JHFinancialIndicatorATR, {@"ATR14"}, {JHFinancialLineATR}, 1},
    {JHFinancialIndicatorOBV, {@"OBV"}, {JHFinancialLineOBV}, 1},
    {JHFinancialIndicatorDMI, {@"+DI", @"−DI", @"ADX"}, {JHFinancialLinePlusDI, JHFinancialLineMinusDI, JHFinancialLineADX}, 3}
};
enum { JHFinancialPanelCount = sizeof(JHFinancialPanelDefinitions) / sizeof(JHFinancialPanelDefinitions[0]) };

typedef struct { CGRect price, volume, studies[JHFinancialPanelCount]; } JHFinancialPanels;

/// Accept a single indicator when configuring a study panel.
static NSUInteger JHFinancialPanelIndex(JHFinancialIndicators indicator) {
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) {
        if (JHFinancialPanelDefinitions[i].indicator == indicator) return i;
    }
    return NSNotFound;
}

typedef struct {
    JHFinancialLine line;
    NSString * __unsafe_unretained name;
    NSUInteger color;
} JHFinancialOverlay;

static const JHFinancialOverlay JHFinancialOverlays[] = {
    {JHFinancialLineEMA20, @"EMA20", 3}, {JHFinancialLineEMA50, @"EMA50", 4},
    {JHFinancialLineVWAP, @"VWAP", 2},
    {JHFinancialLineBollingerMiddle, @"BOLL", 5}, {JHFinancialLineBollingerUpper, @"UP", 5},
    {JHFinancialLineBollingerLower, @"LOW", 5},
    {JHFinancialLineTrendUp, @"ST", 6}, {JHFinancialLineTrendDown, @"ST", 7},
    {JHFinancialLineEMA3, nil, 1}, {JHFinancialLineEMA4, nil, 2},
    {JHFinancialLineEMA5, nil, 0}, {JHFinancialLineEMA6, nil, 5}
};
enum { JHFinancialOverlayCount = sizeof(JHFinancialOverlays) / sizeof(JHFinancialOverlays[0]) };

static const JHFinancialIndicators JHFinancialOverlayFlags = JHFinancialIndicatorEMA | JHFinancialIndicatorBollingerBands |
    JHFinancialIndicatorVWAP | JHFinancialIndicatorSupertrend;

@interface JHFinancialReadoutView : UIView
@property (nonatomic, weak) JHFinancialChart *chart;
@end

@interface JHFinancialAnnotationView : UIView
@property (nonatomic, weak) JHFinancialChart *chart;
@end

/// Compact charts keep price marks on a transparent surface, below annotations and crosshairs.
@interface JHFinancialPriceLayer : CALayer
@property (nonatomic, weak) JHFinancialChart *chart;
@end

@interface JHFinancialChart () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) NSMutableArray<JHFinancialSample *> *renderedSamples;
@property (nonatomic, copy) NSArray<JHFinancialSample *> *pendingSamples;
@property (nonatomic) BOOL hasPendingSamples;
@property (nonatomic) BOOL showingSamples;
@property (nonatomic) BOOL needsScale;
@property (nonatomic, copy) NSArray<JHFinancialAverage *> *priceAverages;
@property (nonatomic, copy) NSArray<JHFinancialAverage *> *volumeAverages;
@property (nonatomic, strong) JHFinancialIndicatorValues *indicatorValues;
@property (nonatomic) JHFinancialIndicatorParameters indicatorParameters;
@property (nonatomic) JHFinancialIndicators pendingIndicatorChanges;
@property (nonatomic) JHFinancialAverageChanges pendingAverageChanges;
@property (nonatomic, copy) NSArray<JHFinancialAverage *> *prependedPriceAverages;
@property (nonatomic, copy) NSArray<JHFinancialAverage *> *prependedVolumeAverages;
@property (nonatomic) NSUInteger prependedAverageCount;
@property (nonatomic) BOOL pendingBarSummaries;
@property (nonatomic, strong) NSObject *indicatorRebuildRequest;
@property (nonatomic) BOOL indicatorRebuildRunning;
@property (nonatomic, strong) JHFinancialReadoutView *readout;
@property (nonatomic, strong) JHFinancialAnnotationView *annotationView;
@property (nonatomic, copy) NSArray<NSArray<JHFinancialMarker *> *> *markersByStyle;
@property (nonatomic, strong) NSObject *historyRequest;
@property (nonatomic) BOOL requestedHistoryThisPan;
@property (nonatomic) BOOL panning;
@property (nonatomic) double panOrigin;
@property (nonatomic) double panShift;
@property (nonatomic) NSRange requestedRange;
@property (nonatomic) NSRange gestureStartRange;
@property (nonatomic) double pinchAnchor;
@property (nonatomic) double priceMinimum;
@property (nonatomic) double priceMaximum;
@property (nonatomic) double automaticPriceMinimum;
@property (nonatomic) double automaticPriceMaximum;
@property (nonatomic) double fixedPriceMinimum;
@property (nonatomic) double fixedPriceMaximum;
@property (nonatomic) BOOL fixedPriceRange;
@property (nonatomic) BOOL logarithmicPriceAxis;
@property (nonatomic) double axisMinimum;
@property (nonatomic) double axisMaximum;
@property (nonatomic) double percentageBase;
@property (nonatomic) BOOL adjustingPriceAxis;
@property (nonatomic) JHFinancialIndicators resizingIndicatorPanel;
@property (nonatomic) CGFloat gesturePanelHeight;
@property (nonatomic) double gestureAxisMinimum;
@property (nonatomic) double gestureAxisMaximum;
@property (nonatomic) double gestureAxisAnchor;
@property (nonatomic) BOOL gestureAxisIsLogarithmic;
@property (nonatomic) double volumeMaximum;
@property (nonatomic, strong) NSMutableData *barSummaries;
@property (nonatomic, strong) NSMutableData *denseBars;
@property (nonatomic) NSRange denseBarRange;
@property (nonatomic) NSUInteger denseBarStride;
@property (nonatomic) NSUInteger denseBarDirtyFrom;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@property (nonatomic) CGPoint panTouchStart;
@property (nonatomic, strong) UIPinchGestureRecognizer *pinch;
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@property (nonatomic, strong) UITapGestureRecognizer *resetAxisTap;
@property (nonatomic, strong) UILongPressGestureRecognizer *longPress;
@property (nonatomic, strong) JHFinancialPriceLayer *priceLayer;
- (void)drawChartContentInRect:(CGRect)rect;
- (BOOL)displayPricePaths;
- (void)drawReadout;
- (void)drawAnnotations;
@end

@implementation JHFinancialPriceLayer
/// Submit independent line segments directly when neighboring price slots do not overlap.
- (void)display {
    self.sublayers = nil;
    if ([_chart displayPricePaths]) self.contents = nil;
    else [super display];
}

/// Reuse all price, indicator and clipping logic from the labelled renderer.
- (void)drawInContext:(CGContextRef)context {
    UIGraphicsPushContext(context);
    [_chart drawChartContentInRect:self.bounds];
    UIGraphicsPopContext();
}
@end

@implementation JHFinancialAnnotationView
/// Refresh annotations independently, with the crosshair and readout drawn above them.
- (void)drawRect:(CGRect)rect {
    JHFinancialChart *chart = self.chart;
    [chart performChartRender:@"annotations" drawing:^{ [chart drawAnnotations]; }];
}
@end

@implementation JHFinancialReadoutView
/// Update crosshairs and legends in a separate layer so tracking a touch does not redraw candles and indicator curves.
- (void)drawRect:(CGRect)rect {
    JHFinancialChart *chart = self.chart;
    [chart performChartRender:@"crosshair" drawing:^{ [chart drawReadout]; }];
}
@end

@implementation JHFinancialChart {
    CGFloat _indicatorPanelHeights[JHFinancialPanelCount];
}

@synthesize visibleRange = _visibleRange;

/// Preserve UIKit drawing for apps that subclass the financial chart to draw custom decorations.
+ (Class)layerClass {
    return JHCanvasLayerClass(self, JHFinancialChart.class);
}

/// A price-only view can leave the root layer free of a duplicate screen-sized bitmap.
- (BOOL)needsChartCanvas { return !_priceLayer; }

/// Retain normal draw events whenever an observer is active.
- (void)chartEventObservationDidChange {
    [self updatePriceSurface];
}

/// Compact charts use the same data and coordinates as the labelled version.
- (void)setShowsAxes:(BOOL)showsAxes {
    if (_showsAxes == showsAxes) return;
    _showsAxes = showsAxes;
    [self updatePriceSurface];
}

/// Insert price marks behind all existing annotations, including when switching modes after a submission.
- (void)updatePriceSurface {
    BOOL compact = !_showsAxes && !self.observesChartEvents && [self.layer isKindOfClass:JHChartCanvasLayer.class];
    if (compact && !_priceLayer) {
        _priceLayer = [JHFinancialPriceLayer layer];
        _priceLayer.chart = self;
        _priceLayer.needsDisplayOnBoundsChange = YES;
        _priceLayer.contentsScale = self.contentScaleFactor;
        _priceLayer.bounds = self.bounds;
        _priceLayer.frame = self.bounds;
        [self.layer insertSublayer:_priceLayer atIndex:0];
    } else if (!compact) {
        [_priceLayer removeFromSuperlayer];
        _priceLayer = nil;
    }
    [self setNeedsDisplay];
}

/// Initialize a programmatically created financial chart.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureFinancialChart];
    return self;
}

/// Restore the same viewport, colors, and gestures when decoding a financial chart.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureFinancialChart];
    return self;
}

/// Configure the default viewport, navigation gestures, and separate readout layer.
- (void)configureFinancialChart {
    self.contentInsets = UIEdgeInsetsMake(24, 46, 22, 12);
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    _requestedRange = NSMakeRange(NSNotFound, 60);
    _selectedSampleIndex = NSNotFound;
    _showsAxes = YES;
    _showsVolume = YES;
    _hasMoreHistory = YES;
    _priceMovingAveragePeriods = @[];
    _volumeMovingAveragePeriods = @[];
    _indicatorParameters = JHFinancialDefaultIndicatorParameters;
    _emaPeriods = @[@20, @50];
    _priceLines = @[];
    _markers = @[];
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) _indicatorPanelHeights[i] = -1;
    _priceDecimalPlaces = -1;
    _automaticPriceMinimum = INFINITY;
    _automaticPriceMaximum = -INFINITY;
    _denseBarDirtyFrom = NSNotFound;
    _vwapTimeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    _gesturesEnabled = YES;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = NSLocalizedString(@"Candlestick chart", nil);
    self.accessibilityTraits |= UIAccessibilityTraitAdjustable;
    _risingColor = [UIColor colorWithRed:0.12 green:0.58 blue:0.40 alpha:1];
    _fallingColor = [UIColor colorWithRed:0.79 green:0.26 blue:0.24 alpha:1];
    _flatColor = UIColor.darkGrayColor;
    _dateFormatter = [NSDateFormatter new];
    _dateFormatter.dateStyle = NSDateFormatterShortStyle;
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    _pan.maximumNumberOfTouches = 1;
    _pan.delegate = self;
    [self addGestureRecognizer:_pan];
    _pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handlePinch:)];
    [self addGestureRecognizer:_pinch];
    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    [_tap requireGestureRecognizerToFail:_pan];
    [self addGestureRecognizer:_tap];
    _resetAxisTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleResetAxisTap:)];
    _resetAxisTap.numberOfTapsRequired = 2;
    _resetAxisTap.delegate = self;
    [_tap requireGestureRecognizerToFail:_resetAxisTap];
    [self addGestureRecognizer:_resetAxisTap];
    _longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
    _longPress.minimumPressDuration = 0.35;
    _longPress.delegate = self;
    [_tap requireGestureRecognizerToFail:_longPress];
    [self addGestureRecognizer:_longPress];
    _readout = [[JHFinancialReadoutView alloc] initWithFrame:self.bounds];
    _readout.chart = self;
    _readout.userInteractionEnabled = NO;
    _readout.opaque = NO;
    _readout.hidden = YES;
    _readout.contentMode = UIViewContentModeRedraw;
    [self addSubview:_readout];
}

/// Keep the original property behavior before submission and build an up-to-date snapshot from incremental data on demand.
- (NSArray<JHFinancialSample *> *)samples {
    return _hasPendingSamples ? _pendingSamples : [_renderedSamples copy];
}

/// Submit new data in showAnimation so assigning the data alone does not move the visible viewport.
- (void)setSamples:(NSArray<JHFinancialSample *> *)samples {
    _pendingSamples = [samples copy];
    _hasPendingSamples = YES;
}

/// Recalculate price-axis layout after display settings change.
- (void)setShowsLatestPrice:(BOOL)showsLatestPrice {
    _showsLatestPrice = showsLatestPrice;
    [self setNeedsDisplay];
}

/// Reallocate panel space when volume is toggled.
- (void)setShowsVolume:(BOOL)showsVolume {
    _showsVolume = showsVolume;
    [self setNeedsDisplay];
}

/// Use the same layout for axis labels and the readout layer.
- (void)setShowsCrosshairLabels:(BOOL)showsCrosshairLabels {
    _showsCrosshairLabels = showsCrosshairLabels;
    [self setNeedsDisplay];
}

/// Set price precision, keeping significant-digit formatting when the value is -1.
- (void)setPriceDecimalPlaces:(NSInteger)priceDecimalPlaces {
    _priceDecimalPlaces = MAX(-1, MIN(18, priceDecimalPlaces));
    [self setNeedsDisplay];
}

/// Reproject prices when the axis mode changes while reusing candle and indicator caches.
- (void)setPriceScaleMode:(JHFinancialPriceScaleMode)mode {
    if (mode < JHFinancialPriceScaleModeLinear || mode > JHFinancialPriceScaleModePercentage) return;
    if (_priceScaleMode == mode) return;
    _priceScaleMode = mode;
    [self updatePriceProjection];
    [self updatePercentageBase];
    [self setNeedsDisplay];
}

/// Change the available data width while preserving the window's source indexes and follow state.
- (void)setRightMargin:(CGFloat)rightMargin {
    CGFloat margin = isfinite(rightMargin) ? MAX(0, rightMargin) : 0;
    if (_rightMargin == margin) return;
    _rightMargin = margin;
    [self setNeedsDisplay];
}

/// Store manual bounds in raw prices and reuse them when the price axis mode changes.
- (BOOL)setPriceRangeFrom:(double)minimum to:(double)maximum {
    if (!isfinite(minimum) || !isfinite(maximum) || minimum >= maximum) return NO;
    if (_fixedPriceRange && minimum == _fixedPriceMinimum && maximum == _fixedPriceMaximum) return YES;
    _fixedPriceRange = YES;
    _fixedPriceMinimum = minimum;
    _fixedPriceMaximum = maximum;
    [self updatePriceProjection];
    [self setNeedsDisplay];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
        details:@{@"source":@"price", @"minimum":@(minimum), @"maximum":@(maximum)}];
    return YES;
}

/// Restore automatic price bounds without changing the horizontal viewport.
- (void)resetPriceRange {
    if (!_fixedPriceRange) return;
    _fixedPriceRange = NO;
    [self updatePriceProjection];
    [self setNeedsDisplay];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventViewport details:@{@"source":@"automaticPrice"}];
}

/// Build a reusable projection from automatic or manual bounds and keep nonpositive quotes visible.
- (void)updatePriceProjection {
    _priceMinimum = _fixedPriceRange ? _fixedPriceMinimum : _automaticPriceMinimum;
    _priceMaximum = _fixedPriceRange ? _fixedPriceMaximum : _automaticPriceMaximum;
    if (_priceMinimum == _priceMaximum) {
        BOOL positiveLog = _priceScaleMode == JHFinancialPriceScaleModeLogarithmic && _priceMinimum > 0;
        double pad = fabs(_priceMinimum) * 0.025;
        if (!positiveLog) pad = fmax(0.01, pad);
        _priceMinimum = fmax(positiveLog ? nextafter(0, 1) : -DBL_MAX, _priceMinimum - pad);
        _priceMaximum = fmin(DBL_MAX, _priceMaximum + pad);
        if (_priceMinimum == _priceMaximum && positiveLog) _priceMaximum = nextafter(_priceMaximum, INFINITY);
    }
    _logarithmicPriceAxis = NO;
    _axisMinimum = _priceMinimum;
    _axisMaximum = _priceMaximum;
    if (_priceScaleMode == JHFinancialPriceScaleModeLogarithmic &&
        _automaticPriceMinimum > 0 && _priceMinimum > 0 && isfinite(_priceMaximum)) {
        double minimum = log(_priceMinimum), maximum = log(_priceMaximum);
        if (minimum < maximum) {
            _axisMinimum = minimum;
            _axisMaximum = maximum;
            _logarithmicPriceAxis = YES;
        }
    }
}

/// Compute small updates synchronously. On large updates, show candles first and rebuild indicators in the background.
- (void)rebuildIndicators {
    _indicatorRebuildRequest = nil;
    _indicatorValues = nil;
    _pendingIndicatorChanges = 0;
    [self rebuildIndicatorParameters:_indicators];
}

/// Recompute only indicators affected by parameter changes when the source data is unchanged.
- (void)rebuildIndicatorParameters:(JHFinancialIndicators)changes {
    changes &= _indicators;
    if (_renderedSamples.count >= JHFinancialBackgroundThreshold) {
        if (changes) _pendingIndicatorChanges |= _indicatorValues ? changes : _indicators;
        if (_pendingIndicatorChanges || _pendingAverageChanges || _pendingBarSummaries) {
            _indicatorRebuildRequest = [NSObject new];
            [self startPendingIndicatorRebuild];
        }
    } else if (changes) {
        JHFinancialIndicatorValues *values = [[JHFinancialIndicatorValues alloc]
            initWithIndicators:_indicatorValues ? changes : _indicators timeZone:_vwapTimeZone parameters:_indicatorParameters];
        [values rebuildWithSamples:_renderedSamples];
        if (_indicatorValues) [_indicatorValues applyRebuiltParametersFrom:values];
        else _indicatorValues = values;
    }
    _needsScale = YES;
    [self setNeedsDisplay];
}

/// Use one background task and one snapshot to rebuild missing moving averages, indicators, and candle summaries.
- (void)startPendingIndicatorRebuild {
    NSObject *request = _indicatorRebuildRequest;
    if (!request || _indicatorRebuildRunning) return;
    _indicatorRebuildRunning = YES;
    NSArray<JHFinancialSample *> *snapshot = [_renderedSamples copy];
    JHFinancialIndicators indicators = _pendingIndicatorChanges;
    JHFinancialIndicatorParameters parameters = _indicatorParameters;
    NSTimeZone *timeZone = _vwapTimeZone;
    NSArray<NSNumber *> *pricePeriods = _pendingAverageChanges & JHFinancialAverageChangePrice ? _priceMovingAveragePeriods : nil;
    NSArray<NSNumber *> *volumePeriods = _pendingAverageChanges & JHFinancialAverageChangeVolume ? _volumeMovingAveragePeriods : nil;
    NSArray<JHFinancialAverage *> *oldPrice = _prependedPriceAverages;
    NSArray<JHFinancialAverage *> *oldVolume = _prependedVolumeAverages;
    NSUInteger prepended = _prependedAverageCount;
    _prependedPriceAverages = nil;
    _prependedVolumeAverages = nil;
    _prependedAverageCount = 0;
    BOOL rebuildBarSummaries = _pendingBarSummaries;
    __weak JHFinancialChart *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (!weakSelf) return;
        NSArray *newPrice = !oldPrice && pricePeriods ? JHFinancialAveragesForPeriods(pricePeriods, NO) : nil;
        NSArray *newVolume = !oldVolume && volumePeriods ? JHFinancialAveragesForPeriods(volumePeriods, YES) : nil;
        NSMutableData *summaries = rebuildBarSummaries ? [NSMutableData data] : nil;
        JHFinancialIndicatorValues *values = indicators ? [[JHFinancialIndicatorValues alloc]
            initWithIndicators:indicators timeZone:timeZone parameters:parameters] : nil;
        NSMutableArray<dispatch_block_t> *work = [NSMutableArray arrayWithCapacity:3];
        if (oldPrice.count || oldVolume.count || newPrice.count || newVolume.count) {
            [work addObject:[^{
                JHFinancialRebuildAverages([(oldPrice ?: @[]) arrayByAddingObjectsFromArray:oldVolume ?: @[]], snapshot, prepended);
                JHFinancialRebuildAverages([(newPrice ?: @[]) arrayByAddingObjectsFromArray:newVolume ?: @[]], snapshot, 0);
            } copy]];
        }
        if (summaries) [work addObject:[^{ JHFinancialRefreshBarSummaries(summaries, snapshot, 0); } copy]];
        if (values) [work addObject:[^{ [values rebuildWithSamples:snapshot]; } copy]];
        // Share read-only quotes among three jobs and return their results together to the main thread for catch-up updates.
        if (snapshot.count >= 16384 && work.count > 1) {
            dispatch_apply(work.count, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t index) {
                work[index]();
            });
        } else {
            for (dispatch_block_t build in work) build();
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            JHFinancialChart *chart = weakSelf;
            if (!chart) return;
            chart.indicatorRebuildRunning = NO;
            if (chart.indicatorRebuildRequest != request) {
                [chart startPendingIndicatorRebuild];
                return;
            }
            chart.indicatorRebuildRequest = nil;
            chart.pendingIndicatorChanges = 0;
            chart.pendingAverageChanges = 0;
            chart.pendingBarSummaries = NO;
            [chart applyRebuiltPriceAverages:oldPrice ?: newPrice volumeAverages:oldVolume ?: newVolume
                               barSummaries:summaries snapshot:snapshot];
            if (values) [chart applyRebuiltIndicatorValues:values snapshot:snapshot];
        });
    });
}

/// Apply trailing revisions and appends received during computation before publishing averages and candle summaries.
- (void)applyRebuiltPriceAverages:(NSArray<JHFinancialAverage *> *)price
                  volumeAverages:(NSArray<JHFinancialAverage *> *)volume
                    barSummaries:(NSMutableData *)summaries
                        snapshot:(NSArray<JHFinancialSample *> *)snapshot {
    if (!price && !volume && !summaries) return;
    NSUInteger count = snapshot.count;
    JHFinancialSample *replacement = count && snapshot.lastObject != _renderedSamples[count - 1] ? snapshot.lastObject : nil;
    NSUInteger first = replacement ? count - 1 : count;
    for (JHFinancialAverage *average in [(price ?: @[]) arrayByAddingObjectsFromArray:volume ?: @[]]) {
        for (NSUInteger i = first; i < _renderedSamples.count; i++) {
            [average updateAtIndex:i samples:_renderedSamples replacing:i == first ? replacement : nil];
        }
    }
    if (price) _priceAverages = price;
    if (volume) _volumeAverages = volume;
    if (summaries) {
        if (first < _renderedSamples.count) JHFinancialRefreshBarSummaries(summaries, _renderedSamples, first);
        _barSummaries = summaries;
    }
    _needsScale = YES;
    [self setNeedsDisplay];
}

/// Replay trailing revisions and new candles before publishing to preserve recursive state.
- (void)applyRebuiltIndicatorValues:(JHFinancialIndicatorValues *)values
                            snapshot:(NSArray<JHFinancialSample *> *)snapshot {
    NSUInteger count = snapshot.count;
    if (count && snapshot.lastObject != _renderedSamples[count - 1]) {
        [values updateTail:_renderedSamples[count - 1] replacing:YES];
    }
    for (NSUInteger i = count; i < _renderedSamples.count; i++) {
        [values updateTail:_renderedSamples[i] replacing:NO];
    }
    if (_indicatorValues) [_indicatorValues applyRebuiltParametersFrom:values];
    else _indicatorValues = values;
    _needsScale = YES;
    [self setNeedsDisplay];
}

/// Return the requested MACD periods. Their output updates when background work completes.
- (NSUInteger)macdFastPeriod { return _indicatorParameters.macdFast; }
- (NSUInteger)macdSlowPeriod { return _indicatorParameters.macdSlow; }
- (NSUInteger)macdSignalPeriod { return _indicatorParameters.macdSignal; }

/// Submit all three MACD periods together to avoid partial parameter updates.
- (BOOL)setMACDFastPeriod:(NSUInteger)fast slowPeriod:(NSUInteger)slow signalPeriod:(NSUInteger)signal {
    if (!fast || fast >= slow || !signal) return NO;
    if (fast == self.macdFastPeriod && slow == self.macdSlowPeriod && signal == self.macdSignalPeriod) return YES;
    _indicatorParameters.macdFast = fast;
    _indicatorParameters.macdSlow = slow;
    _indicatorParameters.macdSignal = signal;
    [self rebuildIndicatorParameters:JHFinancialIndicatorMACD];
    return YES;
}

/// A change to the RSI period affects only its Wilder smoothing.
- (NSUInteger)rsiPeriod { return _indicatorParameters.rsi; }

- (void)setRsiPeriod:(NSUInteger)period {
    if (!period || period == _indicatorParameters.rsi) return;
    _indicatorParameters.rsi = period;
    [self rebuildIndicatorParameters:JHFinancialIndicatorRSI];
}

/// Preserve valid period order and build all configured EMA overlays together.
- (void)setEmaPeriods:(NSArray<NSNumber *> *)periods {
    NSMutableOrderedSet<NSNumber *> *valid = [NSMutableOrderedSet orderedSet];
    for (NSNumber *period in periods) {
        if (![period isKindOfClass:NSNumber.class]) continue;
        double value = period.doubleValue;
        if (!(value >= 1 && value < (double)NSUIntegerMax && value == floor(value))) continue;
        [valid addObject:@((NSUInteger)value)];
        if (valid.count == JHFinancialEMALimit) break;
    }
    if ([_emaPeriods isEqualToArray:valid.array]) return;
    _emaPeriods = [valid.array copy];
    _indicatorParameters.emaCount = _emaPeriods.count;
    for (NSUInteger i = 0; i < _emaPeriods.count; i++) _indicatorParameters.ema[i] = _emaPeriods[i].unsignedIntegerValue;
    [self rebuildIndicatorParameters:JHFinancialIndicatorEMA];
}

/// Return the requested Bollinger window and standard deviation multiplier.
- (NSUInteger)bollingerPeriod { return _indicatorParameters.bollinger; }
- (double)bollingerDeviationMultiplier { return _indicatorParameters.bollingerMultiplier; }

/// Update the Bollinger window and bandwidth while reusing other price overlays.
- (BOOL)setBollingerPeriod:(NSUInteger)period deviationMultiplier:(double)multiplier {
    if (period < 2 || period > JHFinancialBollingerLimit || !isfinite(multiplier) || multiplier <= 0) return NO;
    if (period == self.bollingerPeriod && multiplier == self.bollingerDeviationMultiplier) return YES;
    _indicatorParameters.bollinger = period;
    _indicatorParameters.bollingerMultiplier = multiplier;
    [self rebuildIndicatorParameters:JHFinancialIndicatorBollingerBands];
    return YES;
}

/// Rebuild the indicator set only when its configuration changes.
- (void)setIndicators:(JHFinancialIndicators)indicators {
    indicators &= JHFinancialOverlayFlags | JHFinancialIndicatorMACD | JHFinancialIndicatorRSI |
                  JHFinancialIndicatorKDJ | JHFinancialIndicatorATR | JHFinancialIndicatorOBV | JHFinancialIndicatorDMI;
    if (_indicators == indicators) return;
    _indicators = indicators;
    [self rebuildIndicators];
}

/// Recalculate loaded intraday values when the VWAP day boundary changes.
- (void)setVwapTimeZone:(NSTimeZone *)vwapTimeZone {
    NSTimeZone *timeZone = vwapTimeZone ?: [NSTimeZone timeZoneForSecondsFromGMT:0];
    if ([_vwapTimeZone isEqual:timeZone]) return;
    _vwapTimeZone = [timeZone copy];
    if (_indicators & JHFinancialIndicatorVWAP) [self rebuildIndicators];
}

/// Update the legend when the price panel redraws and invalidate only the readout layer when the crosshair moves.
- (void)setNeedsDisplay {
    [super setNeedsDisplay];
    [_priceLayer setNeedsDisplay];
    [self invalidateOverlayPositions];
    [_annotationView setNeedsDisplay];
    [self refreshReadout];
}

/// UIKit may invalidate a subregion without going through setNeedsDisplay.
- (void)setNeedsDisplayInRect:(CGRect)rect {
    [super setNeedsDisplayInRect:rect];
    [_priceLayer setNeedsDisplayInRect:rect];
}

/// Refresh compact price paths on a light or dark appearance change.
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous])
            [_priceLayer setNeedsDisplay];
    }
}

/// Do not allocate or composite a second transparent screen when there is no live legend or crosshair.
- (void)refreshReadout {
    BOOL visible = _visibleRange.length && (_selectedSampleIndex != NSNotFound ||
        _priceAverages.count || (_showsVolume && _volumeAverages.count) || _indicators);
    _readout.hidden = !visible;
    if (visible) [_readout setNeedsDisplay];
}

/// Keep the readout layer in the main panel's coordinate system, including rotation and custom bounds origins.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_priceLayer && _priceLayer.contentsScale != self.contentScaleFactor) {
        _priceLayer.contentsScale = self.contentScaleFactor;
        [_priceLayer setNeedsDisplay];
    }
    _priceLayer.bounds = self.bounds;
    _priceLayer.frame = self.bounds;
    _readout.bounds = self.bounds;
    _readout.frame = self.bounds;
    _annotationView.bounds = self.bounds;
    _annotationView.frame = self.bounds;
}

/// Submit price lines and refresh only the annotation canvas.
- (void)setPriceLines:(NSArray<JHFinancialPriceLine *> *)priceLines {
    NSMutableArray *lines = [NSMutableArray array];
    for (id line in priceLines) {
        if ([line isKindOfClass:JHFinancialPriceLine.class]) [lines addObject:line];
    }
    _priceLines = [lines copy];
    [self refreshAnnotationView];
}

/// Index markers by style and time once, then query only visible dates during panning.
- (void)setMarkers:(NSArray<JHFinancialMarker *> *)markers {
    if (JHFinancialSameMarkers(markers, _markers)) return;
    NSArray<NSMutableArray<JHFinancialMarker *> *> *groups = @[
        [NSMutableArray array], [NSMutableArray array], [NSMutableArray array]
    ];
    NSTimeInterval lastTime[] = {-INFINITY, -INFINITY, -INFINITY};
    BOOL needsSort[] = {NO, NO, NO};
    BOOL hasInvalidMarker = NO;
    for (JHFinancialMarker *marker in markers) {
        if (![marker isKindOfClass:JHFinancialMarker.class]) {
            hasInvalidMarker = YES;
            continue;
        }
        JHFinancialMarkerStyle style = marker.style;
        NSTimeInterval time = marker.candleDate.timeIntervalSinceReferenceDate;
        needsSort[style] |= time < lastTime[style];
        lastTime[style] = time;
        [groups[style] addObject:marker];
    }
    NSMutableArray *sorted = [NSMutableArray arrayWithCapacity:groups.count];
    for (NSUInteger style = JHFinancialMarkerStyleBuy; style <= JHFinancialMarkerStyleEvent; style++) {
        [sorted addObject:needsSort[style] ? JHFinancialSortMarkers(groups[style]) : groups[style]];
    }
    _markersByStyle = sorted;
    _markers = hasInvalidMarker ? [markers filteredArrayUsingPredicate:
        [NSPredicate predicateWithBlock:^BOOL(id marker, NSDictionary *bindings) {
            return [marker isKindOfClass:JHFinancialMarker.class];
        }]] : [markers copy] ?: @[];
    [self refreshAnnotationView];
}

/// Release the annotation canvas when empty and preserve existing crosshair gesture behavior when annotations are present.
- (void)refreshAnnotationView {
    if (!_priceLines.count && !_markers.count) {
        [_annotationView removeFromSuperview];
        _annotationView = nil;
        return;
    }
    if (!_annotationView) {
        _annotationView = [[JHFinancialAnnotationView alloc] initWithFrame:self.bounds];
        _annotationView.bounds = self.bounds;
        _annotationView.chart = self;
        _annotationView.opaque = NO;
        _annotationView.userInteractionEnabled = NO;
        _annotationView.contentMode = UIViewContentModeRedraw;
        [self insertSubview:_annotationView belowSubview:_readout];
    }
    [_annotationView setNeedsDisplay];
}

/// Rebuild price average caches only when the corresponding settings change.
- (void)setPriceMovingAveragePeriods:(NSArray<NSNumber *> *)periods {
    if ([_priceMovingAveragePeriods isEqualToArray:periods]) return;
    _priceMovingAveragePeriods = [periods copy] ?: @[];
    [self rebuildMovingAveragesForVolume:NO];
}

/// Configure volume moving averages independently of price averages.
- (void)setVolumeMovingAveragePeriods:(NSArray<NSNumber *> *)periods {
    if ([_volumeMovingAveragePeriods isEqualToArray:periods]) return;
    _volumeMovingAveragePeriods = [periods copy] ?: @[];
    [self rebuildMovingAveragesForVolume:YES];
}

/// Share long-history period changes with other background work and retain unchanged averages.
- (void)rebuildMovingAveragesForVolume:(BOOL)volume {
    NSArray<NSNumber *> *periods = volume ? _volumeMovingAveragePeriods : _priceMovingAveragePeriods;
    NSArray<JHFinancialAverage *> *averages = nil;
    if (_renderedSamples.count >= JHFinancialBackgroundThreshold) {
        if (volume) _prependedVolumeAverages = nil;
        else _prependedPriceAverages = nil;
        _pendingAverageChanges |= volume ? JHFinancialAverageChangeVolume : JHFinancialAverageChangePrice;
    } else {
        averages = JHFinancialAveragesForPeriods(periods, volume);
        JHFinancialRebuildAverages(averages, _renderedSamples, 0);
    }
    if (volume) _volumeAverages = averages;
    else _priceAverages = averages;
    [self rebuildIndicatorParameters:0];
}

/// Update derived quote data on reset or history prepend. Keep incremental average updates for short histories.
- (void)rebuildDatasetsAfterPrepending:(NSUInteger)count {
    _denseBars = nil;
    _barSummaries = nil;
    _pendingAverageChanges = 0;
    _prependedPriceAverages = nil;
    _prependedVolumeAverages = nil;
    _prependedAverageCount = 0;
    _pendingBarSummaries = _renderedSamples.count >= JHFinancialBackgroundThreshold;
    if (_pendingBarSummaries) {
        if (_priceMovingAveragePeriods.count) _pendingAverageChanges |= JHFinancialAverageChangePrice;
        if (_volumeMovingAveragePeriods.count) _pendingAverageChanges |= JHFinancialAverageChangeVolume;
        // Transfer old series to the background for one catch-up pass and leave them untouched on the main thread until publication.
        if (count) {
            _prependedPriceAverages = _priceAverages;
            _prependedVolumeAverages = _volumeAverages;
            _prependedAverageCount = count;
        }
        _priceAverages = nil;
        _volumeAverages = nil;
    } else {
        if (!count) {
            _priceAverages = JHFinancialAveragesForPeriods(_priceMovingAveragePeriods, NO);
            _volumeAverages = JHFinancialAveragesForPeriods(_volumeMovingAveragePeriods, YES);
        }
        JHFinancialRebuildAverages([_priceAverages arrayByAddingObjectsFromArray:_volumeAverages], _renderedSamples, count);
    }
    [self rebuildIndicators];
}

/// When built-in gestures are disabled, use visibleRange and selectSampleAtIndex: to control the chart.
- (void)setGesturesEnabled:(BOOL)gesturesEnabled {
    if (_gesturesEnabled == gesturesEnabled) return;
    _gesturesEnabled = gesturesEnabled;
    _pan.enabled = gesturesEnabled;
    _pinch.enabled = gesturesEnabled;
    _tap.enabled = gesturesEnabled;
    _resetAxisTap.enabled = gesturesEnabled;
    _longPress.enabled = gesturesEnabled;
    [self setNeedsDisplay];
}

/// Read valid snapshot entries while keeping indexes stable between refreshes and taps.
- (JHFinancialSample *)sampleAtIndex:(NSUInteger)index {
    return JHFinancialSampleAt(_renderedSamples, index);
}

/// Follow appended data in the latest window and preserve position when browsing history.
- (void)submitChartContent {
    if (_hasPendingSamples) {
        NSDate *selectionDate = [self sampleAtIndex:_selectedSampleIndex].date;
        _renderedSamples = [_pendingSamples mutableCopy];
        _pendingSamples = nil;
        _hasPendingSamples = NO;
        [self cancelPendingHistory];
        [self rebuildDatasetsAfterPrepending:0];
        NSDate *currentDate = [self sampleAtIndex:_selectedSampleIndex].date;
        if (!currentDate || ![currentDate isEqualToDate:selectionDate]) _selectedSampleIndex = NSNotFound;
    }
    _showingSamples = YES;
    [self setVisibleRange:_requestedRange];
    [self presentChartContent:_visibleRange.length > 0];
}

/// Reset selection, history requests, and the gesture anchor when switching periods.
- (void)resetWithSamples:(NSArray<JHFinancialSample *> *)samples {
    self.samples = samples;
    _requestedRange = NSMakeRange(NSNotFound, 60);
    _gestureStartRange = NSMakeRange(0, 0);
    _panning = NO;
    _adjustingPriceAxis = NO;
    _resizingIndicatorPanel = JHFinancialIndicatorNone;
    _fixedPriceRange = NO;
    _selectedSampleIndex = NSNotFound;
    _hasMoreHistory = YES;
    [self showAnimation];
}

/// Update the last candle at the same time in place and skip unrelated redraws while browsing history.
- (BOOL)upsertSample:(JHFinancialSample *)sample {
    if (!sample || !_showingSamples || _hasPendingSamples) return NO;
    NSUInteger count = _renderedSamples.count;
    BOOL latestPriceWasVisible = _showsLatestPrice && count && NSMaxRange(_visibleRange) == count;
    JHFinancialSample *last = count ? [self sampleAtIndex:count - 1] : nil;
    NSComparisonResult order = last ? [sample.date compare:last.date] : NSOrderedDescending;
    if (count && (!last || order == NSOrderedAscending)) return NO;
    if (!_renderedSamples) _renderedSamples = [NSMutableArray array];
    JHFinancialSample *previous = order == NSOrderedSame ? last : nil;
    if (previous) _renderedSamples[count - 1] = sample;
    else [_renderedSamples addObject:sample];
    // A prepend task that has not captured its snapshot must rebuild the entire average to include the revised last candle.
    _prependedAverageCount = 0;
    NSUInteger tail = _renderedSamples.count - 1;
    if (previous && NSLocationInRange(tail,_visibleRange) && (self.overlayViewProvider || self.tooltipViewProvider)) {
        [self reloadOverlayAtIndex:tail details:@{@"sample":sample}];
    }
    _denseBarDirtyFrom = MIN(_denseBarDirtyFrom, tail);
    if (_barSummaries) JHFinancialRefreshBarSummaries(_barSummaries, _renderedSamples, tail);
    for (JHFinancialAverage *average in _priceAverages) [average updateAtIndex:tail samples:_renderedSamples replacing:previous];
    for (JHFinancialAverage *average in _volumeAverages) [average updateAtIndex:tail samples:_renderedSamples replacing:previous];
    [_indicatorValues updateTail:sample replacing:previous != nil];
    NSRange next = previous ? _visibleRange : JHFinancialWindow(_requestedRange, _renderedSamples.count);
    if (!NSEqualRanges(next, _visibleRange) || NSMaxRange(next) == _renderedSamples.count) {
        [self applyVisibleRange:next];
    } else if (latestPriceWasVisible) {
        [self setNeedsDisplay];
    }
    return YES;
}

/// Validate the ascending history page before prepending it and shifting indexes.
- (NSUInteger)prependSamples:(NSArray<JHFinancialSample *> *)samples {
    if (!samples.count || !_showingSamples || _hasPendingSamples) return 0;
    NSDate *boundary = [self sampleAtIndex:0].date;
    if (_renderedSamples.count && !boundary) return 0;
    NSUInteger count = 0;
    NSDate *previous = nil;
    for (id entry in samples) {
        if (![entry isKindOfClass:JHFinancialSample.class]) return 0;
        NSDate *date = ((JHFinancialSample *)entry).date;
        if (previous && [date compare:previous] != NSOrderedDescending) return 0;
        if (!boundary || [date compare:boundary] == NSOrderedAscending) count++;
        previous = date;
    }
    if (!count) return 0;
    if (!boundary) {
        self.samples = samples;
        [self showAnimation];
        return count;
    }
    [_renderedSamples insertObjects:[samples subarrayWithRange:NSMakeRange(0, count)]
                         atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, count)]];
    [self rebuildDatasetsAfterPrepending:count];
    if (_selectedSampleIndex != NSNotFound) _selectedSampleIndex += count;
    if (_panning) _panOrigin = _visibleRange.location + count + _panShift;
    _pinchAnchor += count;
    NSRange shifted = NSMakeRange(_visibleRange.location + count, _visibleRange.length);
    if (_requestedRange.location != NSNotFound) _requestedRange.location = shifted.location;
    [self applyVisibleRange:shifted];
    [self refreshSubmittedOverlays];
    return count;
}

/// Return to the right edge without changing the zoomed window size.
- (void)scrollToLatest {
    [self setVisibleRange:NSMakeRange(NSNotFound, _requestedRange.length)];
}

/// Locate the date in submitted data, retaining zoom and selecting the original sample.
- (BOOL)scrollToDate:(NSDate *)date {
    if (!_showingSamples || !_visibleRange.length || !date || !isfinite(date.timeIntervalSinceReferenceDate)) return NO;
    NSUInteger index = JHFinancialDateBound(_renderedSamples, date, NO);
    if (index == _renderedSamples.count) {
        while (index && ![self sampleAtIndex:index - 1]) index--;
        if (!index) return NO;
        index--;
    }
    NSUInteger half = _visibleRange.length / 2;
    self.visibleRange = NSMakeRange(index > half ? index - half : 0, _visibleRange.length);
    [self selectSampleAtIndex:index];
    return YES;
}

/// Use only loaded candles in the time interval, including samples at either endpoint.
- (BOOL)showDateRangeFrom:(NSDate *)startDate through:(NSDate *)endDate {
    if (!_showingSamples || !startDate || !endDate ||
        !isfinite(startDate.timeIntervalSinceReferenceDate) || !isfinite(endDate.timeIntervalSinceReferenceDate) ||
        [startDate compare:endDate] == NSOrderedDescending) return NO;
    NSUInteger start = JHFinancialDateBound(_renderedSamples, startDate, NO);
    NSUInteger end = JHFinancialDateBound(_renderedSamples, endDate, YES);
    while (end > start && ![self sampleAtIndex:end - 1]) end--;
    if (start >= end) return NO;
    self.visibleRange = NSMakeRange(start, end - start);
    return YES;
}

/// Update the interactive window immediately and defer axis range calculations for live updates until the next draw.
- (void)setVisibleRange:(NSRange)visibleRange {
    _requestedRange = visibleRange;
    [self applyVisibleRange:JHFinancialWindow(visibleRange, _showingSamples ? _renderedSamples.count : 0)];
}

/// Submit the clamped window without changing following, full-range, or zoom settings.
- (void)applyVisibleRange:(NSRange)range {
    BOOL changed = !NSEqualRanges(_visibleRange, range);
    _visibleRange = range;
    if (!NSLocationInRange(_selectedSampleIndex, range)) [self selectSampleAtIndex:NSNotFound];
    [self refreshFinancialAccessibility];
    _needsScale = YES;
    [self setNeedsDisplay];
    if (changed && self.observesChartEvents) [self emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
        details:@{@"source":@"candles", @"start":@(range.location), @"length":@(range.length)}];
}

/// Aggregate candles for drawing only when they are too narrow to distinguish.
- (NSUInteger)strideForPlot:(CGRect)plot {
    CGFloat slotWidth = [self dataWidthInPlot:plot] / _visibleRange.length;
    return (NSUInteger)MIN(_visibleRange.length, MAX(1, ceil(1.2 / slotWidth)));
}

/// Bucket candles by full data indexes and reuse aggregates that remain visible during panning.
- (const JHFinancialBar *)denseBarsForStride:(NSUInteger)stride {
    if (stride <= 1) return NULL;
    NSRange previous = _denseBars && _denseBarStride == stride ? _denseBarRange : NSMakeRange(0, 0);
    if (!_denseBars) _denseBars = [NSMutableData data];
    NSRange reusable = JHFinancialReuseBuckets(_denseBars, sizeof(JHFinancialBar), previous, _visibleRange, stride, _denseBarDirtyFrom);
    _denseBarRange = _visibleRange;
    _denseBarStride = stride;
    _denseBarDirtyFrom = NSNotFound;
    NSUInteger count = JHFinancialBucketCount(_visibleRange, stride);
    JHFinancialBar *bars = _denseBars.mutableBytes;
    const JHFinancialBar *summaries = _barSummaries.bytes;
    for (NSUInteger i = 0; i < count; i++) {
        if (i == reusable.location) i = NSMaxRange(reusable);
        if (i == count) break;
        bars[i] = JHFinancialBarInRange(_renderedSamples, JHFinancialBucketRange(_visibleRange, stride, i), summaries);
    }
    return bars;
}

/// Scan visible candles and moving averages. Dense views read aggregated highs, lows, and peaks directly.
- (void)updateVisibleScaleInPlot:(CGRect)plot {
    if (!_needsScale) return;
    _needsScale = NO;
    double minimum = INFINITY, maximum = -INFINITY;
    _volumeMaximum = 0;
    NSUInteger stride = [self strideForPlot:plot];
    const JHFinancialBar *bars = [self denseBarsForStride:stride];
    if (bars) {
        NSUInteger count = JHFinancialBucketCount(_visibleRange, stride);
        for (NSUInteger i = 0; i < count; i++) {
            minimum = fmin(minimum, bars[i].low);
            maximum = fmax(maximum, bars[i].high);
            _volumeMaximum = fmax(_volumeMaximum, bars[i].volume);
        }
    } else {
        for (NSUInteger i = _visibleRange.location; i < NSMaxRange(_visibleRange); i++) {
            JHFinancialSample *sample = [self sampleAtIndex:i];
            if (!sample) continue;
            minimum = fmin(minimum, sample.low);
            maximum = fmax(maximum, sample.high);
            _volumeMaximum = fmax(_volumeMaximum, sample.volume);
        }
    }
    for (JHFinancialAverage *average in _priceAverages) {
        JHFinancialExtrema extrema = [average.series extremaInRange:_visibleRange];
        minimum = fmin(minimum, extrema.low);
        maximum = fmax(maximum, extrema.high);
    }
    for (JHFinancialAverage *average in _volumeAverages) {
        JHFinancialExtrema extrema = [average.series extremaInRange:_visibleRange];
        _volumeMaximum = fmax(_volumeMaximum, extrema.high);
    }
    for (NSUInteger i = 0; i < JHFinancialOverlayCount; i++) {
        JHFinancialIndicatorSeries *series = [_indicatorValues seriesForLine:JHFinancialOverlays[i].line];
        if (!series) continue;
        JHFinancialExtrema extrema = [series extremaInRange:_visibleRange];
        minimum = fmin(minimum, extrema.low);
        maximum = fmax(maximum, extrema.high);
    }
    _automaticPriceMinimum = minimum;
    _automaticPriceMaximum = maximum;
    [self updatePriceProjection];
    [self updatePercentageBase];
}

/// Use the window's first valid close as the percentage base. Linear and logarithmic modes need no lookup.
- (void)updatePercentageBase {
    _percentageBase = 0;
    if (_priceScaleMode == JHFinancialPriceScaleModePercentage) {
        for (NSUInteger i = _visibleRange.location; i < NSMaxRange(_visibleRange); i++) {
            JHFinancialSample *sample = [self sampleAtIndex:i];
            if (!sample) continue;
            _percentageBase = sample.close;
            break;
        }
    }
}

/// Clear rendered content and selection while retaining input and the requested window.
- (void)clearChartContent {
    [super clearChartContent];
    _showingSamples = NO;
    [self cancelPendingHistory];
    _panning = NO;
    _adjustingPriceAxis = NO;
    _resizingIndicatorPanel = JHFinancialIndicatorNone;
    _visibleRange = NSMakeRange(0, 0);
    _selectedSampleIndex = NSNotFound;
    [self refreshFinancialAccessibility];
    [self setNeedsDisplay];
}

/// A prepend shifts the crosshair index. Always use the model in the latest submitted window.
- (NSDictionary *)retainedTooltipDetails {
    JHFinancialSample *sample = [self sampleAtIndex:_selectedSampleIndex];
    if (!sample) return nil;
    return @{@"source":@"candle", @"index":@(_selectedSampleIndex), @"sample":sample};
}

/// Drive the crosshair solely from the original index within the visible range.
- (void)selectSampleAtIndex:(NSUInteger)index {
    JHFinancialSample *sample = NSLocationInRange(index, _visibleRange) ? [self sampleAtIndex:index] : nil;
    NSUInteger selection = sample ? index : NSNotFound;
    if (selection == _selectedSampleIndex) {
        if (sample && self.tooltipViewProvider) [self restoreTooltipIfNeeded:[self retainedTooltipDetails]];
        return;
    }
    NSUInteger previous = _selectedSampleIndex;
    _selectedSampleIndex = selection;
    [self updateSpokenCandle];
    [self refreshReadout];
    if (sample && [_delegate respondsToSelector:@selector(financialChart:didSelectSample:index:)]) {
        [_delegate financialChart:self didSelectSample:sample index:selection];
    }
    if (self.observesChartEvents) {
        if (sample) [self emitChartEvent:JHChartEventSelection
            details:@{@"source":@"candle", @"index":@(selection), @"sample":sample}];
        else [self emitChartEvent:JHChartEventDeselection details:@{@"source":@"candle", @"index":@(previous)}];
    }
}

/// Share the time axis across price and study panels. Reserve space for two lines of text and axis labels when full readouts are enabled.
- (CGRect)plotRect {
    CGRect bounds = self.bounds;
    UIEdgeInsets insets = self.contentInsets;
    CGFloat wideLabel = MIN(96, bounds.size.width * 0.28);
    if (_priceDecimalPlaces > 6) insets.left = MAX(insets.left, wideLabel);
    if (_showsLatestPrice || _showsCrosshairLabels) {
        CGFloat labelWidth = _priceDecimalPlaces > 6 ? wideLabel : MIN(64, bounds.size.width * 0.25);
        insets.right = MAX(insets.right, labelWidth);
    }
    if (_showsCrosshairLabels) insets.top = MAX(insets.top, ceil([UIFont systemFontOfSize:self.xDescTextFontSize].lineHeight) * 3 + 4);
    insets.top += [self overlayLegendRows] * ceil([UIFont systemFontOfSize:self.xDescTextFontSize].lineHeight);
    return CGRectMake(bounds.origin.x + insets.left, bounds.origin.y + insets.top,
                      MAX(0, bounds.size.width - insets.left - insets.right),
                      MAX(0, bounds.size.height - insets.top - insets.bottom));
}

/// Include the padding in the plot and use the same data width for every panel and touch calculation.
- (CGFloat)dataWidthInPlot:(CGRect)plot {
    return plot.size.width - MIN(_rightMargin, plot.size.width * 0.5);
}

/// Reserve an extra legend row when several price overlays are active on a narrow screen.
- (NSUInteger)overlayLegendRows {
    if (!(_indicators & JHFinancialOverlayFlags)) return 0;
    NSUInteger rows = self.bounds.size.width < 320 && (_indicators & JHFinancialIndicatorEMA) &&
                     (_indicators & JHFinancialIndicatorBollingerBands) ? 3 : 2;
    NSUInteger emaCount = _indicatorValues ? _indicatorValues.parameters.emaCount : _indicatorParameters.emaCount;
    if (_indicators & JHFinancialIndicatorEMA && emaCount > 2) rows += (emaCount - 1) / 2;
    return rows;
}

/// Keep the default layout and limit custom heights plus volume to 60 percent of the plot.
- (JHFinancialPanels)panelsInPlot:(CGRect)plot {
    NSUInteger count = (NSUInteger)_showsVolume;
    BOOL custom = NO;
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) {
        if (!(_indicators & JHFinancialPanelDefinitions[i].indicator)) continue;
        if (_indicatorPanelHeights[i] != 0) count++;
        custom |= _indicatorPanelHeights[i] >= 0;
    }
    JHFinancialPanels panels = { .price = plot };
    if (!count) return panels;
    CGFloat legendHeight = ceil([UIFont systemFontOfSize:self.xDescTextFontSize].lineHeight) + 1;
    BOOL needsLegend = count > (NSUInteger)_showsVolume || (_showsVolume && _volumeMovingAveragePeriods.count);
    CGFloat gap = MIN(needsLegend ? MAX(10, legendHeight) : 10, plot.size.height * 0.08);
    CGFloat height = plot.size.height * (count == 1 ? 0.24 : count == 2 ? 0.18 : 0.14);
    if (count > 3) {
        gap = MIN(legendHeight, plot.size.height * 0.22 / count);
        height = plot.size.height * 0.60 / count - gap;
    }
    CGFloat requested[JHFinancialPanelCount] = {0};
    CGFloat sum = _showsVolume ? height : 0;
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) {
        if (!(_indicators & JHFinancialPanelDefinitions[i].indicator)) continue;
        CGFloat preference = _indicatorPanelHeights[i];
        requested[i] = preference < 0 ? height : MIN(plot.size.height, preference);
        sum += requested[i];
    }
    CGFloat available = MAX(0, plot.size.height * 0.60 - count * gap);
    CGFloat ratio = custom && sum > available ? available / sum : 1;
    panels.price.size.height = plot.size.height - count * gap - sum * ratio;
    CGRect next = CGRectMake(plot.origin.x, CGRectGetMaxY(panels.price) + gap, plot.size.width, height * ratio);
    if (_showsVolume) {
        panels.volume = next;
        next.origin.y = CGRectGetMaxY(panels.volume) + gap;
    }
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) {
        if (!requested[i]) continue;
        next.size.height = requested[i] * ratio;
        panels.studies[i] = next;
        next.origin.y += next.size.height + gap;
    }
    return panels;
}

/// Store the preferred indicator pane height. The indicator keeps updating when the pane is collapsed.
- (BOOL)setPanelHeight:(CGFloat)height forIndicator:(JHFinancialIndicators)indicator {
    NSUInteger index = JHFinancialPanelIndex(indicator);
    if (index == NSNotFound || !isfinite(height) || height < 0) return NO;
    if (_indicatorPanelHeights[index] == height) return YES;
    _indicatorPanelHeights[index] = height;
    [self setNeedsDisplay];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
        details:@{@"source":@"panel", @"indicator":@(indicator), @"height":@(height)}];
    return YES;
}

/// Restore the original height allocation for all studies.
- (void)resetIndicatorPanelHeights {
    _resizingIndicatorPanel = JHFinancialIndicatorNone;
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) _indicatorPanelHeights[i] = -1;
    [self setNeedsDisplay];
}

/// Locate the original sample on the shared time axis. Clamp a held drag that leaves the plot to the nearest end candle.
- (void)selectSampleAtX:(CGFloat)x plot:(CGRect)plot {
    if (!_visibleRange.length || CGRectIsEmpty(plot)) return;
    double relative = fmax(0, fmin(1, (x - plot.origin.x) / [self dataWidthInPlot:plot]));
    NSUInteger offset = MIN(_visibleRange.length - 1, (NSUInteger)(relative * _visibleRange.length));
    [self selectSampleAtIndex:_visibleRange.location + offset];
}

/// Tap outside the plot to clear the readout. Taps in any study panel select the same candle.
- (void)selectSampleAtPoint:(CGPoint)point {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || !CGRectContainsPoint(plot, point) ||
        point.x >= plot.origin.x + [self dataWidthInPlot:plot]) {
        [self selectSampleAtIndex:NSNotFound];
        return;
    }
    [self selectSampleAtX:point.x plot:plot];
}

/// Tap the plot to inspect price and volume.
- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    [self selectSampleAtPoint:[recognizer locationInView:self]];
}

/// Track horizontal movement after a long press and retain the last readout after release.
- (void)handleLongPress:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateBegan || recognizer.state == UIGestureRecognizerStateChanged) {
        [self selectSampleAtX:[recognizer locationInView:self].x plot:[self plotRect]];
    }
}

/// Handle vertical drags and double taps only in the price scale area left of the main plot.
- (BOOL)isPriceAxisPoint:(CGPoint)point {
    if (!_visibleRange.length || !CGRectContainsPoint(self.bounds, point)) return NO;
    CGRect price = [self panelsInPlot:[self plotRect]].price;
    return point.x < CGRectGetMinX(price) && point.y >= CGRectGetMinY(price) && point.y < CGRectGetMaxY(price);
}

/// Hit-test the top-right study divider while keeping normal panning and readouts elsewhere.
- (NSUInteger)panelHandleAtPoint:(CGPoint)point {
    if (!_visibleRange.length) return NSNotFound;
    JHFinancialPanels panels = [self panelsInPlot:[self plotRect]];
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) {
        CGRect panel = panels.studies[i];
        if (CGRectIsEmpty(panel) || point.x < CGRectGetMaxX(panel) - MIN(48, panel.size.width / 3) ||
            point.x > CGRectGetMaxX(panel)) continue;
        if (fabs(point.y - CGRectGetMinY(panel)) <= 5) return i;
    }
    return NSNotFound;
}

/// Keep single-tap readout queries responsive on the plot.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    if (recognizer == _pan) _panTouchStart = [touch locationInView:self];
    if (recognizer != _resetAxisTap) return YES;
    CGPoint point = [touch locationInView:self];
    return [self isPriceAxisPoint:point] || [self panelHandleAtPoint:point] != NSNotFound;
}

/// Hit-test the narrow handle using the initial touch so crossing the recognition threshold does not miss it.
- (CGPoint)startPointForPan:(UIPanGestureRecognizer *)recognizer {
    if (recognizer == _pan) return _panTouchStart;
    CGPoint location = [recognizer locationInView:self], translation = [recognizer translationInView:self];
    return CGPointMake(location.x - translation.x, location.y - translation.y);
}

/// Double-tap the main price scale to restore autoscaling.
- (void)handleResetAxisTap:(UITapGestureRecognizer *)recognizer {
    NSUInteger panel = [self panelHandleAtPoint:[recognizer locationInView:self]];
    if (panel == NSNotFound) [self resetPriceRange];
    else [self setPanelHeight:0 forIndicator:JHFinancialPanelDefinitions[panel].indicator];
}

/// Pan on horizontal plot drags and zoom on vertical price-axis drags. Let the outer container handle other vertical swipes.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    if (![super gestureRecognizerShouldBegin:recognizer]) return NO;
    if (recognizer == _longPress) {
        return _visibleRange.length > 0 && CGRectContainsPoint([self plotRect], [recognizer locationInView:self]);
    }
    if (recognizer != _pan) return YES;
    CGPoint velocity = [_pan velocityInView:self];
    if (fabs(velocity.y) > fabs(velocity.x)) {
        CGPoint point = [self startPointForPan:_pan];
        return [self isPriceAxisPoint:point] || [self panelHandleAtPoint:point] != NSNotFound;
    }
    return _visibleRange.length > 0 && fabs(velocity.x) > fabs(velocity.y);
}

/// Save the zoom anchor on the price axis and update only the price projection during the drag.
- (void)beginPriceAxisAdjustmentInPricePlot:(CGRect)price atPoint:(CGPoint)point {
    [self updateVisibleScaleInPlot:[self plotRect]];
    if (!isfinite(_axisMinimum) || !isfinite(_axisMaximum) || CGRectIsEmpty(price)) return;
    _adjustingPriceAxis = YES;
    _gestureAxisMinimum = _axisMinimum;
    _gestureAxisMaximum = _axisMaximum;
    _gestureAxisIsLogarithmic = _logarithmicPriceAxis;
    _gestureAxisAnchor = fmin(1, fmax(0, (CGRectGetMaxY(price) - point.y) / price.size.height));
}

/// Convert total drag distance to bounds around the anchor to avoid accumulating floating-point error.
- (void)adjustPriceAxisBy:(CGFloat)translation height:(CGFloat)height {
    if (height <= 0) return;
    double factor = exp(fmax(-4, fmin(4, translation / height * 2)));
    double lowerWeight = _gestureAxisAnchor * (1 - factor);
    double upperWeight = 1 - (1 - _gestureAxisAnchor) * (1 - factor);
    double minimum = _gestureAxisMinimum * (1 - lowerWeight) + _gestureAxisMaximum * lowerWeight;
    double maximum = _gestureAxisMinimum * (1 - upperWeight) + _gestureAxisMaximum * upperWeight;
    if (_gestureAxisIsLogarithmic) {
        minimum = exp(minimum);
        maximum = exp(maximum);
        if (minimum <= 0) return;
    }
    [self setPriceRangeFrom:minimum to:maximum];
}

/// Pan from the window at drag start, moving one period for each candle crossed.
- (void)handlePan:(UIPanGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateBegan) {
        CGPoint point = [self startPointForPan:recognizer], velocity = [recognizer velocityInView:self];
        if (fabs(velocity.y) > fabs(velocity.x) && [self isPriceAxisPoint:point]) {
            [self beginPriceAxisAdjustmentInPricePlot:[self panelsInPlot:[self plotRect]].price atPoint:point];
            return;
        }
        NSUInteger panel = fabs(velocity.y) > fabs(velocity.x) ? [self panelHandleAtPoint:point] : NSNotFound;
        if (panel != NSNotFound) {
            _resizingIndicatorPanel = JHFinancialPanelDefinitions[panel].indicator;
            [self setGesturePanelHeightFromIndex:panel];
            return;
        }
        _gestureStartRange = _visibleRange;
        _panning = YES;
        _panOrigin = _visibleRange.location;
        _panShift = 0;
        _requestedHistoryThisPan = NO;
        return;
    }
    if (recognizer.state != UIGestureRecognizerStateChanged) {
        _panning = NO;
        _adjustingPriceAxis = NO;
        _resizingIndicatorPanel = JHFinancialIndicatorNone;
        return;
    }
    if (_adjustingPriceAxis) {
        [self adjustPriceAxisBy:[recognizer translationInView:self].y height:[self panelsInPlot:[self plotRect]].price.size.height];
        return;
    }
    if (_resizingIndicatorPanel) {
        CGFloat height = MAX(12, _gesturePanelHeight - [recognizer translationInView:self].y);
        [self setPanelHeight:height forIndicator:_resizingIndicatorPanel];
        return;
    }
    CGFloat width = [self dataWidthInPlot:[self plotRect]];
    if (!_panning || width <= 0 || !_gestureStartRange.length) return;
    _panShift = [recognizer translationInView:self].x * _gestureStartRange.length / width;
    [self moveViewportTo:_panOrigin - _panShift length:_gestureStartRange.length];
    if (_panShift > 0 && _visibleRange.location == 0) [self requestOlderSamples];
}

/// Read the study's actual height before dragging, including compression of the preferred height on narrow screens.
- (void)setGesturePanelHeightFromIndex:(NSUInteger)index {
    JHFinancialPanels panels = [self panelsInPlot:[self plotRect]];
    _gesturePanelHeight = panels.studies[index].size.height;
}

/// Balance the outstanding request on clear or symbol change. Late completions stay silent.
- (void)cancelPendingHistory {
    if (!_historyRequest) return;
    _historyRequest = nil;
    [self emitChartEvent:JHChartEventHistory phase:UIGestureRecognizerStateCancelled details:nil];
}

/// Request history once per drag to the historical edge and ignore responses from an old data source.
- (void)requestOlderSamples {
    id<JHFinancialChartDelegate> delegate = _delegate;
    NSDate *date = [self sampleAtIndex:0].date;
    if (_requestedHistoryThisPan || _historyRequest || !_hasMoreHistory || !date ||
        ![delegate respondsToSelector:@selector(financialChart:loadHistoryBeforeDate:completion:)]) return;
    _requestedHistoryThisPan = YES;
    NSObject *request = [NSObject new];
    _historyRequest = request;
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventHistory phase:UIGestureRecognizerStateBegan
        details:@{@"source":@"history", @"date":date}];
    if (_historyRequest != request) return;
    __weak JHFinancialChart *weakSelf = self;
    [delegate financialChart:self loadHistoryBeforeDate:date completion:^(NSArray<JHFinancialSample *> *samples, BOOL hasMore) {
        NSArray<JHFinancialSample *> *page = [samples copy];
        dispatch_block_t apply = ^{
            JHFinancialChart *chart = weakSelf;
            if (!chart || chart.historyRequest != request) return;
            chart.historyRequest = nil;
            if (!page || chart.hasPendingSamples) {
                [chart emitChartEvent:JHChartEventHistory phase:chart.hasPendingSamples ? UIGestureRecognizerStateCancelled : UIGestureRecognizerStateFailed
                    details:@{@"source":@"history", @"success":@NO}];
                return;
            }
            NSUInteger inserted = [chart prependSamples:page];
            // If the app already prepended the same page, the earliest date has advanced and another request is possible.
            NSDate *oldest = [chart sampleAtIndex:0].date;
            BOOL advanced = oldest && [oldest compare:date] == NSOrderedAscending;
            chart.hasMoreHistory = hasMore && page.count > 0 && (inserted > 0 || advanced);
            if (chart.observesChartEvents) [chart emitChartEvent:JHChartEventHistory
                details:@{@"source":@"history", @"success":@YES, @"count":@(inserted), @"hasMore":@(chart.hasMoreHistory)}];
        };
        if (NSThread.isMainThread) apply();
        else dispatch_async(dispatch_get_main_queue(), apply);
    }];
}

/// Keep the same sample index between the fingers before and after zooming.
- (void)handlePinch:(UIPinchGestureRecognizer *)recognizer {
    CGRect plot = [self plotRect];
    CGFloat width = [self dataWidthInPlot:plot];
    if (width <= 0 || !_visibleRange.length) return;
    double fraction = MIN(1, MAX(0, ([recognizer locationInView:self].x - plot.origin.x) / width));
    if (recognizer.state == UIGestureRecognizerStateBegan) {
        _gestureStartRange = _visibleRange;
        _pinchAnchor = _visibleRange.location + fraction * _visibleRange.length;
    } else if (recognizer.state == UIGestureRecognizerStateChanged && _gestureStartRange.length && recognizer.scale > 0) {
        double length = round(_gestureStartRange.length / recognizer.scale);
        NSUInteger count = (NSUInteger)MIN(_renderedSamples.count, MAX(1, length));
        [self moveViewportTo:_pinchAnchor - fraction * count length:count];
    }
}

/// Resume following at the latest edge and skip rescaling if the gesture stays on the same candle.
- (void)moveViewportTo:(double)proposed length:(NSUInteger)length {
    if (!_renderedSamples.count) return;
    length = MIN(_renderedSamples.count, MAX(1, length));
    NSUInteger limit = _renderedSamples.count - length;
    NSUInteger start = (NSUInteger)MIN(limit, MAX(0, round(proposed)));
    if (_visibleRange.location == start && _visibleRange.length == length) return;
    self.visibleRange = NSMakeRange(start == limit ? NSNotFound : start, length);
}

/// Use the same price projection for both candlestick and OHLC marks.
- (CGFloat)priceY:(double)price plot:(CGRect)plot {
    return JHFinancialY(_logarithmicPriceAxis ? log(price) : price, _axisMinimum, _axisMaximum, plot);
}

/// Project all four values once for both the compact and the full panel renderer.
- (JHFinancialBar)projectBar:(JHFinancialBar)bar price:(CGRect)price {
    return (JHFinancialBar){[self priceY:bar.open plot:price], [self priceY:bar.high plot:price],
                            [self priceY:bar.low plot:price], [self priceY:bar.close plot:price], bar.volume};
}

/// Give flat and very small candles the same visible body in every renderer.
static CGRect JHFinancialCandleBody(CGFloat x, CGFloat halfWidth, CGFloat open, CGFloat close) {
    CGFloat height = MAX(1.2, fabs(close - open));
    return CGRectMake(x - halfWidth, (open + close - height) / 2, 2 * halfWidth, height);
}

/// Group separated ticks or candles by color. Keep panels, clipping and dense bars on the canvas.
- (BOOL)displayPricePaths {
    if (!_visibleRange.length || _showsVolume || _showsLatestPrice ||
        _priceAverages.count || _indicators || _fixedPriceRange) return NO;
    CGRect plot = [self plotRect];
    CGFloat slot = [self dataWidthInPlot:plot] / _visibleRange.length;
    if (CGRectIsEmpty(plot) || slot < 3) return NO;
    [self updateVisibleScaleInPlot:plot];
    if (!isfinite(_automaticPriceMinimum)) return NO;
    self.chartOrigin = CGPointMake(plot.origin.x, CGRectGetMaxY(plot));
    CGRect price = [self panelsInPlot:plot].price;
    CGFloat half = MIN(10, slot * 0.33);
    UIBezierPath *paths[3] = {nil}, *bodies[3] = {nil};
    for (NSUInteger i = 0; i < _visibleRange.length; i++) {
        JHFinancialBar raw = JHFinancialBarInRange(_renderedSamples, NSMakeRange(_visibleRange.location + i, 1), NULL);
        if (!isfinite(raw.open)) continue;
        NSUInteger index = raw.close > raw.open ? 0 : (raw.close < raw.open ? 1 : 2);
        if (!paths[index]) paths[index] = [UIBezierPath bezierPath];
        UIBezierPath *path = paths[index];
        JHFinancialBar bar = [self projectBar:raw price:price];
        CGFloat x = plot.origin.x + (i + 0.5) * slot;
        [path moveToPoint:CGPointMake(x, bar.low)];
        [path addLineToPoint:CGPointMake(x, bar.high)];
        if (_style == JHFinancialChartStyleCandlestick) {
            if (!bodies[index]) bodies[index] = [UIBezierPath bezierPath];
            CGRect body = JHFinancialCandleBody(x, half, bar.open, bar.close);
            [bodies[index] appendPath:[UIBezierPath bezierPathWithRect:body]];
            continue;
        }
        [path moveToPoint:CGPointMake(x - half, bar.open)];
        [path addLineToPoint:CGPointMake(x, bar.open)];
        [path moveToPoint:CGPointMake(x, bar.close)];
        [path addLineToPoint:CGPointMake(x + half, bar.close)];
    }
    UIColor *colors[] = {_risingColor, _fallingColor, _flatColor};
    for (NSUInteger i = 0; i < 3; i++) {
        if (!paths[i]) continue;
        CAShapeLayer *layer = [CAShapeLayer layer];
        layer.path = paths[i].CGPath;
        layer.strokeColor = colors[i].CGColor;
        layer.lineWidth = JHFinancialWickWidth;
        layer.fillColor = nil;
        [_priceLayer addSublayer:layer];
        if (bodies[i]) {
            CAShapeLayer *body = [CAShapeLayer layer];
            body.path = bodies[i].CGPath;
            body.fillColor = colors[i].CGColor;
            [_priceLayer addSublayer:body];
        }
    }
    return YES;
}

/// Draw a candle or bucket with volume and price sharing the same horizontal center.
- (void)drawBar:(JHFinancialBar)bar atX:(CGFloat)x halfWidth:(CGFloat)halfWidth
             price:(CGRect)price volume:(CGRect)volume context:(CGContextRef)context {
    UIColor *color = bar.close > bar.open ? _risingColor : (bar.close < bar.open ? _fallingColor : _flatColor);
    JHFinancialBar projected = [self projectBar:bar price:price];
    CGFloat open = projected.open, close = projected.close, high = projected.high, low = projected.low;
    CGFloat top = CGRectGetMinY(price), bottom = CGRectGetMaxY(price);
    if (!_fixedPriceRange || (low >= top && high <= bottom)) {
        CGFloat wickTop = _fixedPriceRange ? MAX(high, top) : high;
        CGFloat wickBottom = _fixedPriceRange ? MIN(low, bottom) : low;
        if (_style == JHFinancialChartStyleOHLC) {
            CGContextSetStrokeColorWithColor(context, color.CGColor);
            CGContextSetLineWidth(context, JHFinancialWickWidth);
            JHFinancialStroke(context, x, wickBottom, x, wickTop);
            if (!_fixedPriceRange || (open >= top && open <= bottom)) JHFinancialStroke(context, x - halfWidth, open, x, open);
            if (!_fixedPriceRange || (close >= top && close <= bottom)) JHFinancialStroke(context, x, close, x + halfWidth, close);
            CGContextStrokePath(context);
        } else {
            // A vertical wick with flat ends is exactly a rectangle. Avoid stroking a separate path for each bucket.
            CGContextSetFillColorWithColor(context, color.CGColor);
            if (wickBottom > wickTop) {
                CGRect wick = CGRectMake(x - JHFinancialWickWidth / 2, wickTop, JHFinancialWickWidth, wickBottom - wickTop);
                CGContextFillRect(context, wick);
            }
            CGRect body = JHFinancialCandleBody(x, halfWidth, open, close);
            if (_fixedPriceRange) body = CGRectIntersection(price, body);
            if (!CGRectIsEmpty(body)) CGContextFillRect(context, body);
        }
    }
    if (!CGRectIsEmpty(volume) && _volumeMaximum > 0 && bar.volume > 0) {
        CGFloat height = bar.volume / _volumeMaximum * volume.size.height;
        CGContextSaveGState(context);
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextSetAlpha(context, 0.65);
        CGContextFillRect(context, CGRectMake(x - halfWidth, CGRectGetMaxY(volume) - height, 2 * halfWidth, height));
        CGContextRestoreGState(context);
    }
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw only the visible window and share each candle's horizontal slot across all panels.
- (void)drawChartContentInRect:(CGRect)rect {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || CGRectIsEmpty(plot)) return;
    [self updateVisibleScaleInPlot:plot];
    if (!isfinite(_automaticPriceMinimum)) return;
    JHFinancialPanels panels = [self panelsInPlot:plot];
    self.chartOrigin = CGPointMake(plot.origin.x, CGRectGetMaxY(plot));
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat slotWidth = [self dataWidthInPlot:plot] / _visibleRange.length;
    NSUInteger stride = [self strideForPlot:plot];
    // Aggregate more samples in very dense views to reduce backtracking while preserving each bucket's extrema and gaps.
    NSUInteger indicatorStride = stride;
    if (stride >= 4 && _indicators != JHFinancialIndicatorNone) {
        CGFloat groupWidth = slotWidth < 1.0 / 32.0 ? 12.0 : 3.6;
        indicatorStride = (NSUInteger)MIN(_visibleRange.length, ceil(groupWidth / slotWidth));
    }
    const JHFinancialBar *bars = [self denseBarsForStride:stride];
    NSUInteger bucketCount = JHFinancialBucketCount(_visibleRange, stride);
    for (NSUInteger i = 0; i < bucketCount; i++) {
        NSRange group = JHFinancialBucketRange(_visibleRange, stride, i);
        JHFinancialBar bar = bars ? bars[i] : JHFinancialBarInRange(_renderedSamples, group, NULL);
        if (!isfinite(bar.open)) continue;
        CGFloat x = plot.origin.x + (group.location - _visibleRange.location + group.length * 0.5) * slotWidth;
        [self drawBar:bar atX:x halfWidth:MIN(10, group.length * slotWidth * 0.33)
                price:panels.price volume:panels.volume context:context];
    }
    if (_fixedPriceRange) {
        CGContextSaveGState(context);
        CGContextClipToRect(context, panels.price);
    }
    [self drawOverlaysInPlot:panels.price slotWidth:slotWidth stride:indicatorStride context:context];
    [self drawAverages:_priceAverages inPlot:panels.price slotWidth:slotWidth stride:indicatorStride context:context];
    if (_fixedPriceRange) CGContextRestoreGState(context);
    if (!CGRectIsEmpty(panels.volume) && _volumeMaximum > 0) {
        [self drawAverages:_volumeAverages inPlot:panels.volume slotWidth:slotWidth stride:indicatorStride context:context];
    }
    for (NSUInteger i = 0; _indicatorValues && i < JHFinancialPanelCount; i++) {
        if (!CGRectIsEmpty(panels.studies[i])) {
            [self drawIndicatorPanel:&JHFinancialPanelDefinitions[i] inPlot:panels.studies[i]
                            slotWidth:slotWidth stride:indicatorStride context:context];
        }
    }
    if (_gesturesEnabled) [self drawPanelHandles:panels context:context];
    if (_showsAxes) [self drawAxesInPlot:plot price:panels.price volume:panels.volume slotWidth:slotWidth context:context];
    if (_showsLatestPrice && NSMaxRange(_visibleRange) == _renderedSamples.count) {
        [self drawLatestPriceInPlot:panels.price context:context];
    }
}

/// Draw the draggable height handle at the top right of each study panel.
- (void)drawPanelHandles:(JHFinancialPanels)panels context:(CGContextRef)context {
    CGContextSetStrokeColorWithColor(context, [self.xAndYLineColor colorWithAlphaComponent:0.40].CGColor);
    CGContextSetLineWidth(context, 1);
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) {
        CGRect panel = panels.studies[i];
        if (CGRectIsEmpty(panel) || panel.size.width < 32) continue;
        CGFloat right = CGRectGetMaxX(panel), y = CGRectGetMinY(panel);
        JHFinancialStroke(context, right - 26, y, right - 6, y);
    }
    CGContextStrokePath(context);
}

/// Use fixed colors for moving averages and indicators to avoid allocating colors every frame.
static UIColor *JHFinancialSeriesColor(NSUInteger index) {
    static NSArray<UIColor *> *colors;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        colors = @[
            [UIColor colorWithRed:0.68 green:0.39 blue:0.04 alpha:1],
            [UIColor colorWithRed:0.68 green:0.22 blue:0.52 alpha:1],
            [UIColor colorWithRed:0.34 green:0.35 blue:0.73 alpha:1],
            [UIColor colorWithRed:0.12 green:0.49 blue:0.55 alpha:1],
            [UIColor colorWithRed:0.51 green:0.27 blue:0.65 alpha:1],
            [UIColor colorWithRed:0.23 green:0.45 blue:0.73 alpha:1]
        ];
    });
    return colors[index % colors.count];
}

/// Use the respective price and volume axis domains for moving averages.
- (void)drawAverages:(NSArray<JHFinancialAverage *> *)averages inPlot:(CGRect)plot
           slotWidth:(CGFloat)slotWidth stride:(NSUInteger)stride context:(CGContextRef)context {
    for (NSUInteger index = 0; index < averages.count; index++) {
        JHFinancialAverage *average = averages[index];
        [self strokeIndicator:average.series color:JHFinancialSeriesColor(index) inPlot:plot slotWidth:slotWidth
                        stride:stride minimum:average.volume ? 0 : _axisMinimum
                       maximum:average.volume ? _volumeMaximum : _axisMaximum
                   logarithmic:!average.volume && _logarithmicPriceAxis context:context];
    }
}

/// Append extrema from a continuous range to the indicator path in timestamp order.
static void JHFinancialAppendIndicatorExtrema(CGContextRef context, JHFinancialExtrema extrema, BOOL connecting,
                                              NSUInteger start, CGRect plot, CGFloat slotWidth,
                                              double minimum, double maximum, BOOL logarithmic) {
    NSUInteger first = MIN(extrema.lowIndex, extrema.highIndex), last = MAX(extrema.lowIndex, extrema.highIndex);
    NSUInteger indices[] = {first, last};
    for (NSUInteger i = 0; i < (first == last ? 1u : 2u); i++) {
        NSUInteger index = indices[i];
        double value = index == extrema.lowIndex ? extrema.low : extrema.high;
        CGFloat x = plot.origin.x + (index - start + 0.5) * slotWidth;
        CGFloat y = JHFinancialY(logarithmic ? log(value) : value, minimum, maximum, plot);
        if (connecting) CGContextAddLineToPoint(context, x, y);
        else CGContextMoveToPoint(context, x, y);
        connecting = YES;
    }
}

/// Split only dense buckets containing gaps and reuse extrema summaries for uninterrupted buckets.
- (void)strokeIndicator:(JHFinancialIndicatorSeries *)series color:(UIColor *)color inPlot:(CGRect)plot
               slotWidth:(CGFloat)slotWidth stride:(NSUInteger)stride minimum:(double)minimum maximum:(double)maximum
             logarithmic:(BOOL)logarithmic context:(CGContextRef)context {
    if (!series) return;
    NSUInteger start = _visibleRange.location;
    CGContextSetLineWidth(context, 1.15);
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    BOOL connecting = NO;
    const JHFinancialExtrema *buckets = stride > 1 ? [series denseExtremaInRange:_visibleRange stride:stride] : NULL;
    const double *values = series.values.bytes;
    NSUInteger count = JHFinancialBucketCount(_visibleRange, stride);
    for (NSUInteger bucket = 0; bucket < count; bucket++) {
        NSRange group = JHFinancialBucketRange(_visibleRange, stride, bucket);
        NSUInteger i = group.location, length = group.length;
        JHFinancialExtrema extrema = buckets ? buckets[bucket] :
            (JHFinancialExtrema){values[i], values[i], i, i, isfinite(values[i])};
        if (!extrema.valueCount) {
            connecting = NO;
        } else if (extrema.valueCount == length) {
            JHFinancialAppendIndicatorExtrema(context, extrema, connecting, start, plot, slotWidth, minimum, maximum, logarithmic);
            connecting = YES;
        } else {
            NSUInteger cursor = i, limit = i + length;
            while (cursor < limit) {
                if (!isfinite(values[cursor])) {
                    connecting = NO;
                    cursor++;
                    continue;
                }
                NSUInteger runStart = cursor++;
                while (cursor < limit && isfinite(values[cursor])) cursor++;
                JHFinancialExtrema run = [series extremaInRange:NSMakeRange(runStart, cursor - runStart)];
                // Draw a short constant trend as a line segment.
                if (run.lowIndex == run.highIndex) run.highIndex = cursor - 1;
                JHFinancialAppendIndicatorExtrema(context, run, connecting, start, plot, slotWidth, minimum, maximum, logarithmic);
                connecting = YES;
            }
        }
    }
    CGContextStrokePath(context);
}

/// Fill the two band edges at shared X coordinates. Break at missing windows and keep width extrema after zooming out.
- (void)fillBollingerInPlot:(CGRect)plot slotWidth:(CGFloat)slotWidth stride:(NSUInteger)stride context:(CGContextRef)context {
    JHFinancialIndicatorSeries *upper = [_indicatorValues seriesForLine:JHFinancialLineBollingerUpper];
    JHFinancialIndicatorSeries *lower = [_indicatorValues seriesForLine:JHFinancialLineBollingerLower];
    typedef struct { CGPoint top, bottom; } Band;
    NSUInteger count = JHFinancialBucketCount(_visibleRange, stride);
    NSMutableData *buffer = [NSMutableData dataWithLength:count * sizeof(Band)];
    Band *bands = buffer.mutableBytes;
    const JHFinancialExtrema *tops = stride > 1 ? [upper denseExtremaInRange:_visibleRange stride:stride] : NULL;
    const JHFinancialExtrema *bottoms = stride > 1 ? [lower denseExtremaInRange:_visibleRange stride:stride] : NULL;
    const double *upperValues = upper.values.bytes, *lowerValues = lower.values.bytes;
    for (NSUInteger i = 0; i < count; i++) {
        NSRange group = JHFinancialBucketRange(_visibleRange, stride, i);
        NSUInteger index = group.location;
        double top = tops ? tops[i].high : upperValues[index];
        double bottom = bottoms ? bottoms[i].low : lowerValues[index];
        CGFloat x = plot.origin.x + (index - _visibleRange.location + group.length * 0.5) * slotWidth;
        bands[i].top = CGPointMake(x, isfinite(top) ? [self priceY:top plot:plot] : NAN);
        bands[i].bottom = CGPointMake(x, isfinite(bottom) ? [self priceY:bottom plot:plot] : NAN);
    }
    CGContextSetFillColorWithColor(context, [JHFinancialSeriesColor(5) colorWithAlphaComponent:0.12].CGColor);
    NSUInteger start = 0;
    while (start < count) {
        if (!isfinite(bands[start].top.y)) {
            start++;
            continue;
        }
        NSUInteger end = start + 1;
        CGContextMoveToPoint(context, bands[start].top.x, bands[start].top.y);
        for (; end < count && isfinite(bands[end].top.y); end++) {
            CGContextAddLineToPoint(context, bands[end].top.x, bands[end].top.y);
        }
        for (NSUInteger i = end; i > start; i--) {
            CGContextAddLineToPoint(context, bands[i - 1].bottom.x, bands[i - 1].bottom.y);
        }
        CGContextClosePath(context);
        start = end;
    }
    CGContextFillPath(context);
}

/// Stroke the upward and downward Supertrend segments separately, breaking and changing trend color at each reversal.
- (UIColor *)colorForOverlay:(const JHFinancialOverlay *)overlay {
    if (overlay->line == JHFinancialLineTrendUp) return _risingColor;
    if (overlay->line == JHFinancialLineTrendDown) return _fallingColor;
    return JHFinancialSeriesColor(overlay->color);
}

/// Share the price axis and candle slots across price overlays.
- (void)drawOverlaysInPlot:(CGRect)plot slotWidth:(CGFloat)slotWidth stride:(NSUInteger)stride context:(CGContextRef)context {
    if (!_indicatorValues || !(_indicators & JHFinancialOverlayFlags)) return;
    if (_indicators & JHFinancialIndicatorBollingerBands) [self fillBollingerInPlot:plot slotWidth:slotWidth stride:stride context:context];
    for (NSUInteger i = 0; i < JHFinancialOverlayCount; i++) {
        const JHFinancialOverlay *overlay = &JHFinancialOverlays[i];
        JHFinancialIndicatorSeries *series = [_indicatorValues seriesForLine:overlay->line];
        if (!series) continue;
        [self strokeIndicator:series color:[self colorForOverlay:overlay] inPlot:plot slotWidth:slotWidth stride:stride
                      minimum:_axisMinimum maximum:_axisMaximum logarithmic:_logarithmicPriceAxis context:context];
    }
}

/// Center MACD bars on zero and retain both positive and negative peaks in each bucket.
- (void)drawMACDHistogramInPlot:(CGRect)plot slotWidth:(CGFloat)slotWidth stride:(NSUInteger)stride
                     magnitude:(double)magnitude context:(CGContextRef)context {
    JHFinancialIndicatorSeries *series = [_indicatorValues seriesForLine:JHFinancialLineHistogram];
    NSUInteger start = _visibleRange.location;
    CGFloat zero = CGRectGetMidY(plot);
    CGMutablePathRef positive = CGPathCreateMutable(), negative = CGPathCreateMutable();
    const JHFinancialExtrema *buckets = stride > 1 ? [series denseExtremaInRange:_visibleRange stride:stride] : NULL;
    const double *values = series.values.bytes;
    NSUInteger count = JHFinancialBucketCount(_visibleRange, stride);
    for (NSUInteger bucket = 0; bucket < count; bucket++) {
        NSRange group = JHFinancialBucketRange(_visibleRange, stride, bucket);
        NSUInteger i = group.location;
        double high = buckets ? buckets[bucket].high : values[i], low = buckets ? buckets[bucket].low : values[i];
        CGFloat width = group.length * slotWidth, x = plot.origin.x + (i - start) * slotWidth + width * 0.15;
        CGFloat top = fmax(0, high / magnitude) * plot.size.height * 0.5;
        CGFloat bottom = fmax(0, -low / magnitude) * plot.size.height * 0.5;
        if (top > 0) CGPathAddRect(positive, NULL, CGRectMake(x, zero - top, width * 0.70, top));
        if (bottom > 0) CGPathAddRect(negative, NULL, CGRectMake(x, zero, width * 0.70, bottom));
    }
    CGContextSetFillColorWithColor(context, [_risingColor colorWithAlphaComponent:0.55].CGColor);
    CGContextAddPath(context, positive);
    CGContextFillPath(context);
    CGContextSetFillColorWithColor(context, [_fallingColor colorWithAlphaComponent:0.55].CGColor);
    CGContextAddPath(context, negative);
    CGContextFillPath(context);
    CGPathRelease(positive);
    CGPathRelease(negative);
}

/// Draw a reference line and its study-axis label.
- (void)drawIndicatorGuide:(double)value minimum:(double)minimum maximum:(double)maximum
                    inPlot:(CGRect)plot context:(CGContextRef)context {
    CGFloat y = CGRectGetMaxY(plot) - JHFinancialFraction(value, minimum, maximum) * plot.size.height;
    [self drawLineWithContext:context andStarPoint:CGPointMake(CGRectGetMinX(plot), y)
                  andEndPoint:CGPointMake(CGRectGetMaxX(plot), y) andIsDottedLine:YES andColor:self.xAndYLineColor];
    CGFloat labelHeight = ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight);
    if (y - CGRectGetMinY(plot) >= labelHeight / 2 && CGRectGetMaxY(plot) - y >= labelHeight / 2)
        [self drawAxisLabel:[NSString stringWithFormat:@"%.4g", value] x:CGRectGetMinX(plot) y:y context:context];
}

/// Give each indicator a separate value domain on the shared interactive timeline. Keep KDJ's J values outside 0 to 100.
- (void)drawIndicatorPanel:(const JHFinancialPanelDefinition *)definition inPlot:(CGRect)plot
                 slotWidth:(CGFloat)slotWidth stride:(NSUInteger)stride context:(CGContextRef)context {
    JHFinancialIndicators indicator = definition->indicator;
    BOOL percentAxis = indicator == JHFinancialIndicatorRSI || indicator == JHFinancialIndicatorDMI;
    BOOL kdj = indicator == JHFinancialIndicatorKDJ;
    double minimum = percentAxis || kdj ? 0 : INFINITY;
    double maximum = percentAxis || kdj ? 100 : -INFINITY;
    JHFinancialIndicatorSeries *series[3] = {nil};
    for (NSUInteger i = 0; i < definition->count; i++) {
        series[i] = [_indicatorValues seriesForLine:definition->lines[i]];
        if (!percentAxis) {
            JHFinancialExtrema extrema = [series[i] extremaInRange:_visibleRange];
            minimum = fmin(minimum, extrema.low);
            maximum = fmax(maximum, extrema.high);
        }
    }
    NSUInteger count = definition->count;
    if (indicator == JHFinancialIndicatorMACD) {
        double magnitude = fmax(fabs(minimum), fabs(maximum));
        if (!isfinite(magnitude) || magnitude == 0) magnitude = 1;
        minimum = -magnitude;
        maximum = magnitude;
        [self drawIndicatorGuide:0 minimum:minimum maximum:maximum inPlot:plot context:context];
        [self drawMACDHistogramInPlot:plot slotWidth:slotWidth stride:stride magnitude:magnitude context:context];
        count = 2;
    } else if (indicator == JHFinancialIndicatorRSI || kdj) {
        [self drawIndicatorGuide:kdj ? 20 : 30 minimum:minimum maximum:maximum inPlot:plot context:context];
        [self drawIndicatorGuide:kdj ? 80 : 70 minimum:minimum maximum:maximum inPlot:plot context:context];
    } else if (indicator == JHFinancialIndicatorDMI) {
        [self drawIndicatorGuide:25 minimum:minimum maximum:maximum inPlot:plot context:context];
    } else {
        if (!isfinite(maximum)) { minimum = 0; maximum = 1; }
        if (minimum == maximum) {
            double padding = fmax(1, fabs(maximum) * 0.05);
            maximum = fmin(DBL_MAX, maximum + padding);
            minimum = indicator == JHFinancialIndicatorATR ? fmax(0, minimum - padding) : fmax(-DBL_MAX, minimum - padding);
        }
        CGFloat labelHeight = ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight);
        if (plot.size.height >= 2 * labelHeight) {
            [self drawAxisLabel:[NSString stringWithFormat:@"%.4g", maximum] x:CGRectGetMinX(plot)
                              y:CGRectGetMinY(plot) + labelHeight / 2 context:context];
            [self drawAxisLabel:[NSString stringWithFormat:@"%.4g", minimum] x:CGRectGetMinX(plot)
                              y:CGRectGetMaxY(plot) - labelHeight / 2 context:context];
        }
    }
    for (NSUInteger i = 0; i < count; i++) {
        [self strokeIndicator:series[i] color:JHFinancialSeriesColor(indicator == JHFinancialIndicatorRSI ? 2 : i)
                       inPlot:plot slotWidth:slotWidth stride:stride minimum:minimum maximum:maximum logarithmic:NO context:context];
    }
}

/// Align the price badge with the latest close. Hide it when browsing an older window.
- (void)drawLatestPriceInPlot:(CGRect)plot context:(CGContextRef)context {
    JHFinancialSample *last = [self sampleAtIndex:_renderedSamples.count - 1];
    if (!last || last.close < _priceMinimum || last.close > _priceMaximum) return;
    UIColor *color = last.close > last.open ? _risingColor : (last.close < last.open ? _fallingColor : _flatColor);
    CGFloat y = [self priceY:last.close plot:plot];
    CGFloat x = CGRectGetMaxX(plot);
    [self drawLineWithContext:context andStarPoint:CGPointMake(plot.origin.x, y) andEndPoint:CGPointMake(x, y)
                 andIsDottedLine:YES andColor:color];
    CGFloat width = CGRectGetMaxX(self.bounds) - x;
    CGFloat fontSize = self.yDescTextFontSize;
    CGFloat height = ceil([UIFont systemFontOfSize:fontSize].lineHeight) + 4;
    CGRect badge = CGRectMake(x, y - height / 2, width, height);
    [self drawBadge:[self priceText:last.close significantDigits:8] rect:badge color:color context:context];
}

/// Draw a few evenly spaced date labels and each panel's own value axis.
- (void)drawAxesInPlot:(CGRect)plot price:(CGRect)price volume:(CGRect)volume slotWidth:(CGFloat)slotWidth
               context:(CGContextRef)context {
    UIColor *color = self.xAndYLineColor;
    [self drawLineWithContext:context andStarPoint:price.origin andEndPoint:self.chartOrigin andIsDottedLine:NO andColor:color];
    [self drawLineWithContext:context andStarPoint:self.chartOrigin andEndPoint:CGPointMake(CGRectGetMaxX(plot), self.chartOrigin.y)
             andIsDottedLine:NO andColor:color];
    NSUInteger steps = MAX(1, MIN(4, (NSUInteger)(price.size.height / ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight))));
    for (NSUInteger i = 0; i <= steps; i++) {
        double fraction = i / (double)steps;
        double axisValue = _axisMinimum * (1 - fraction) + _axisMaximum * fraction;
        double priceValue = _logarithmicPriceAxis ? exp(axisValue) : axisValue;
        NSString *label = [self priceText:priceValue significantDigits:5];
        if (_percentageBase) {
            double percent = (priceValue / fabs(_percentageBase) - copysign(1, _percentageBase)) * 100;
            label = isfinite(percent) ? [NSString stringWithFormat:@"%+.2f%%", percent] : label;
        }
        [self drawAxisLabel:label
                          x:plot.origin.x y:CGRectGetMaxY(price) - price.size.height * fraction context:context];
    }
    if (!CGRectIsEmpty(volume) && _volumeMaximum > 0) {
        [self drawAxisLabel:[NSString stringWithFormat:@"%.5g", _volumeMaximum]
                          x:volume.origin.x y:volume.origin.y context:context];
    }
    NSUInteger tickCount = MIN(_visibleRange.length, 10);
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:tickCount];
    NSMutableArray<NSNumber *> *offsets = [NSMutableArray arrayWithCapacity:tickCount];
    for (NSUInteger i = 0; i < tickCount; i++) {
        NSUInteger offset = tickCount > 1 ? (NSUInteger)round(i / (double)(tickCount - 1) * (_visibleRange.length - 1)) : 0;
        NSDate *date = [self sampleAtIndex:_visibleRange.location + offset].date;
        if (!date) continue;
        [labels addObject:[_dateFormatter stringFromDate:date]];
        [offsets addObject:@(offset)];
    }
    [self drawHorizontalTicks:labels origin:self.chartOrigin width:plot.size.width labelOffset:5
                     position:^CGFloat(NSUInteger index) { return plot.origin.x + (offsets[index].doubleValue + 0.5) * slotWidth; }
                      context:context];
}

/// Use price precision for the price axis, latest price, and OHLC. Keep the existing volume and indicator formats.
- (NSString *)priceText:(double)value significantDigits:(int)digits {
    if (_priceDecimalPlaces < 0) return [NSString stringWithFormat:@"%.*g", digits, value];
    return [NSString stringWithFormat:@"%.*f", (int)_priceDecimalPlaces, value];
}

/// Align value labels with their axis coordinates.
- (void)drawAxisLabel:(NSString *)text x:(CGFloat)x y:(CGFloat)y context:(CGContextRef)context {
    CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
    [self drawText:text andContext:context atPoint:CGPointMake(x - size.width - 4, y - size.height / 2)
         WithColor:self.xAndYLineColor andFontSize:self.yDescTextFontSize];
}

/// Use the same fill and font size for price and date badges.
- (void)drawBadge:(NSString *)text rect:(CGRect)rect color:(UIColor *)color context:(CGContextRef)context {
    if (rect.size.width <= 4 || CGRectIsEmpty(rect)) return;
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillRect(context, rect);
    [self drawText:text context:context atPoint:CGRectInset(rect, 2, 0) WithColor:UIColor.whiteColor
              font:[UIFont systemFontOfSize:self.yDescTextFontSize]];
}

/// Show moving averages for the selected period above each panel, or use the last visible candle when nothing is selected.
- (void)drawAverageLegend:(NSArray<JHFinancialAverage *> *)averages plot:(CGRect)plot
                    index:(NSUInteger)index context:(CGContextRef)context {
    CGFloat x = CGRectGetMinX(plot);
    CGFloat fontSize = self.xDescTextFontSize;
    CGFloat y = MAX(CGRectGetMinY(self.bounds),
                    CGRectGetMinY(plot) - ceil([UIFont systemFontOfSize:fontSize].lineHeight) - 1);
    for (NSUInteger i = 0; i < averages.count; i++) {
        JHFinancialAverage *average = averages[i];
        double value = ((const double *)average.values.bytes)[index];
        if (!isfinite(value)) continue;
        NSString *label = [NSString stringWithFormat:@"MA%lu %.5g", (unsigned long)average.period, value];
        CGFloat width = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:fontSize aimString:label].width;
        if (x + width > CGRectGetMaxX(plot)) break;
        [self drawText:label andContext:context atPoint:CGPointMake(x, y) WithColor:JHFinancialSeriesColor(i) andFontSize:fontSize];
        x += width + 8;
    }
}

/// Show study values above each panel, with placeholders for windows that are not yet complete.
- (void)drawIndicatorLegends:(JHFinancialPanels)panels index:(NSUInteger)index context:(CGContextRef)context {
    CGFloat fontSize = self.xDescTextFontSize, height = ceil([UIFont systemFontOfSize:fontSize].lineHeight);
    CGFloat previousBottom = CGRectIsEmpty(panels.volume) ? CGRectGetMaxY(panels.price) : CGRectGetMaxY(panels.volume);
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) {
        CGRect plot = panels.studies[i];
        if (CGRectIsEmpty(plot)) continue;
        CGFloat labelY = CGRectGetMinY(plot) - height - 1;
        BOOL fits = labelY + 0.001 >= previousBottom;
        previousBottom = CGRectGetMaxY(plot);
        if (!fits) continue;
        const JHFinancialPanelDefinition *definition = &JHFinancialPanelDefinitions[i];
        BOOL compactMACD = definition->indicator == JHFinancialIndicatorMACD && plot.size.width < 190;
        NSMutableString *legend = [NSMutableString string];
        for (NSUInteger j = 0; j < definition->count; j++) {
            double value = _indicatorValues ? [_indicatorValues valueForLine:definition->lines[j] atIndex:index] : NAN;
            NSString *number = isfinite(value) ? [NSString stringWithFormat:@"%.*g", compactMACD ? 3 : 4, value] : @"–";
            NSString *name = compactMACD && j > 0 ? (j == 1 ? @"S" : @"H") : definition->names[j];
            if (definition->indicator == JHFinancialIndicatorRSI) {
                NSUInteger period = _indicatorValues ? _indicatorValues.parameters.rsi : self.rsiPeriod;
                name = [NSString stringWithFormat:@"RSI%lu", (unsigned long)period];
            }
            [legend appendFormat:@"%@%@ %@", j ? @"  " : @"", name, number];
        }
        CGRect label = CGRectMake(plot.origin.x, labelY, plot.size.width, height);
        [self drawText:legend context:context atPoint:label WithColor:JHFinancialSeriesColor(definition->indicator == JHFinancialIndicatorRSI ? 2 : 0)
                  font:[UIFont systemFontOfSize:fontSize]];
    }
}

/// Reserve separate rows for overlay legends so they do not overlap candles or crosshair text.
- (void)drawOverlayLegendInPlot:(CGRect)plot index:(NSUInteger)index context:(CGContextRef)context {
    if (!_indicatorValues || !(_indicators & JHFinancialOverlayFlags)) return;
    CGFloat fontSize = self.xDescTextFontSize, height = ceil([UIFont systemFontOfSize:fontSize].lineHeight);
    NSUInteger rows = [self overlayLegendRows];
    CGFloat x = CGRectGetMinX(plot), y = CGRectGetMinY(plot) - rows * height - 2;
    NSUInteger row = 0;
    for (NSUInteger i = 0; i < JHFinancialOverlayCount; i++) {
        const JHFinancialOverlay *overlay = &JHFinancialOverlays[i];
        double value = [_indicatorValues valueForLine:overlay->line atIndex:index];
        if (!isfinite(value)) continue;
        NSString *name = overlay->name;
        if (overlay->line == JHFinancialLineEMA20 || overlay->line == JHFinancialLineEMA50 || overlay->line >= JHFinancialLineEMA3) {
            NSUInteger slot = overlay->line < JHFinancialLineEMA3 ? overlay->line - JHFinancialLineEMA20
                                                                  : overlay->line - JHFinancialLineEMA3 + 2;
            name = [NSString stringWithFormat:@"EMA%lu", (unsigned long)_indicatorValues.parameters.ema[slot]];
        }
        NSString *text = [NSString stringWithFormat:@"%@ %.5g", name, value];
        CGFloat width = ceil([self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:fontSize aimString:text].width);
        if (x + width > CGRectGetMaxX(plot)) {
            if (++row >= rows) break;
            x = CGRectGetMinX(plot);
            y += height;
        }
        if (x + width > CGRectGetMaxX(plot)) continue;
        [self drawText:text andContext:context atPoint:CGPointMake(x, y) WithColor:[self colorForOverlay:overlay]
           andFontSize:fontSize];
        x += width + 8;
    }
}

/// Draw live readouts in a separate transparent view so touch tracking does not rescan data or redraw the panels.
- (void)drawReadout {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || CGRectIsEmpty(plot)) return;
    JHFinancialPanels panels = [self panelsInPlot:plot];
    CGContextRef context = UIGraphicsGetCurrentContext();
    NSUInteger index = _selectedSampleIndex == NSNotFound ? NSMaxRange(_visibleRange) - 1 : _selectedSampleIndex;
    CGRect priceLegend = panels.price;
    priceLegend.origin.y -= [self overlayLegendRows] * ceil([UIFont systemFontOfSize:self.xDescTextFontSize].lineHeight);
    [self drawAverageLegend:_priceAverages plot:priceLegend index:index context:context];
    [self drawOverlayLegendInPlot:panels.price index:index context:context];
    CGFloat legendHeight = ceil([UIFont systemFontOfSize:self.xDescTextFontSize].lineHeight) + 1;
    if (!CGRectIsEmpty(panels.volume) &&
        CGRectGetMinY(panels.volume) - CGRectGetMaxY(panels.price) + 0.001 >= legendHeight) {
        [self drawAverageLegend:_volumeAverages plot:panels.volume index:index context:context];
    }
    [self drawIndicatorLegends:panels index:index context:context];
    if (_selectedSampleIndex != NSNotFound) {
        [self updateVisibleScaleInPlot:plot];
        [self drawCrosshairInPlot:plot price:panels.price slotWidth:[self dataWidthInPlot:plot] / _visibleRange.length context:context];
    }
}

/// Project annotations using the visible time window and price scale without affecting automatic price bounds.
- (void)drawAnnotations {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || CGRectIsEmpty(plot)) return;
    [self updateVisibleScaleInPlot:plot];
    if (!isfinite(_automaticPriceMinimum)) return;
    CGRect price = [self panelsInPlot:plot].price;
    if (CGRectIsEmpty(price)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextClipToRect(context, price);
    for (JHFinancialPriceLine *line in _priceLines) {
        if (line.price < _priceMinimum || line.price > _priceMaximum) continue;
        CGFloat y = [self priceY:line.price plot:price];
        [self drawLineWithContext:context andStarPoint:CGPointMake(CGRectGetMinX(price), y)
            andEndPoint:CGPointMake(CGRectGetMaxX(price), y) andIsDottedLine:YES andColor:line.color];
        NSString *value = [self priceText:line.price significantDigits:8];
        [self drawAnnotationLabel:line.title.length ? [NSString stringWithFormat:@"%@  %@", line.title, value] : value
                         atPoint:CGPointMake(CGRectGetMaxX(price), y) pricePlot:price color:line.color];
    }
    if (_markers.count) [self drawMarkersInPricePlot:price context:context];
    CGContextRestoreGState(context);
}

/// Visit only markers in the visible date range and draw at most one marker per style for each candle bucket.
- (void)drawMarkersInPricePlot:(CGRect)plot context:(CGContextRef)context {
    NSUInteger start = _visibleRange.location, end = NSMaxRange(_visibleRange);
    NSDate *first = nil, *last = nil;
    for (NSUInteger index = start; index < end && !first; index++) first = [self sampleAtIndex:index].date;
    for (NSUInteger index = end; index > start && !last; index--) last = [self sampleAtIndex:index - 1].date;
    if (!first || !last) return;
    CGFloat slotWidth = [self dataWidthInPlot:plot] / _visibleRange.length;
    NSUInteger stride = [self strideForPlot:plot];
    for (NSArray<JHFinancialMarker *> *markers in _markersByStyle) {
        NSUInteger item = JHFinancialMarkerBound(markers, 0, first);
        while (item < markers.count) {
            JHFinancialMarker *marker = markers[item++];
            if ([marker.candleDate compare:last] == NSOrderedDescending) break;
            if (marker.price < _priceMinimum || marker.price > _priceMaximum) continue;
            NSUInteger index = JHFinancialDateBound(_renderedSamples, marker.candleDate, NO);
            if (!NSLocationInRange(index, _visibleRange) ||
                ![[self sampleAtIndex:index].date isEqualToDate:marker.candleDate]) continue;
            CGFloat x = plot.origin.x + (index - start + 0.5) * slotWidth;
            CGFloat y = [self priceY:marker.price plot:plot];
            [self drawMarker:marker atPoint:CGPointMake(x, y) pricePlot:plot showsTitle:stride == 1 context:context];
            NSUInteger next = index + MIN(stride - index % stride, end - index);
            NSDate *nextDate = nil;
            for (; next < end && !nextDate; next++) nextDate = [self sampleAtIndex:next].date;
            if (!nextDate) break;
            item = JHFinancialMarkerBound(markers, item, nextDate);
        }
    }
}

/// Point buy and sell markers at the original price, and draw event markers as diamonds.
- (void)drawMarker:(JHFinancialMarker *)marker atPoint:(CGPoint)point pricePlot:(CGRect)plot
        showsTitle:(BOOL)showsTitle context:(CGContextRef)context {
    CGContextSetFillColorWithColor(context, marker.color.CGColor);
    if (marker.style == JHFinancialMarkerStyleEvent) {
        CGContextMoveToPoint(context, point.x, point.y - 5);
        CGContextAddLineToPoint(context, point.x + 5, point.y);
        CGContextAddLineToPoint(context, point.x, point.y + 5);
        CGContextAddLineToPoint(context, point.x - 5, point.y);
    } else {
        CGFloat base = point.y + (marker.style == JHFinancialMarkerStyleBuy ? 8 : -8);
        CGContextMoveToPoint(context, point.x, point.y);
        CGContextAddLineToPoint(context, point.x + 4, base);
        CGContextAddLineToPoint(context, point.x - 4, base);
    }
    CGContextClosePath(context);
    CGContextFillPath(context);
    if (showsTitle && marker.title.length) {
        CGFloat offset = marker.style == JHFinancialMarkerStyleBuy ? 12 : -12;
        [self drawAnnotationLabel:marker.title atPoint:CGPointMake(point.x - 6, point.y + offset)
                        pricePlot:plot color:marker.color];
    }
}

/// Keep annotation labels inside the price plot so they do not spill into study panels.
- (void)drawAnnotationLabel:(NSString *)text atPoint:(CGPoint)point pricePlot:(CGRect)plot color:(UIColor *)color {
    UIFont *font = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGFloat height = MIN(plot.size.height, ceil(font.lineHeight) + 3);
    CGFloat width = MIN(plot.size.width, ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width) + 6);
    CGFloat x = fmax(CGRectGetMinX(plot), fmin(point.x - width, CGRectGetMaxX(plot) - width));
    CGFloat y = fmax(CGRectGetMinY(plot), fmin(point.y - height / 2, CGRectGetMaxY(plot) - height));
    [self drawBadge:text rect:CGRectMake(x, y, width, height) color:color context:UIGraphicsGetCurrentContext()];
}

/// Draw the crosshair across all panels and mark the selected close with a horizontal line.
- (void)drawCrosshairInPlot:(CGRect)plot price:(CGRect)price slotWidth:(CGFloat)slotWidth context:(CGContextRef)context {
    JHFinancialSample *sample = [self sampleAtIndex:_selectedSampleIndex];
    if (!sample) return;
    CGFloat x = plot.origin.x + (_selectedSampleIndex - _visibleRange.location + 0.5) * slotWidth;
    CGFloat y = [self priceY:sample.close plot:price];
    UIColor *color = self.xAndYLineColor;
    [self drawLineWithContext:context andStarPoint:CGPointMake(x, plot.origin.y) andEndPoint:CGPointMake(x, CGRectGetMaxY(plot))
             andIsDottedLine:YES andColor:color];
    BOOL closeInRange = sample.close >= _priceMinimum && sample.close <= _priceMaximum;
    if (closeInRange) {
        [self drawLineWithContext:context andStarPoint:CGPointMake(plot.origin.x, y) andEndPoint:CGPointMake(CGRectGetMaxX(plot), y)
                 andIsDottedLine:YES andColor:color];
    }
    if (self.tooltipViewProvider) return;
    NSString *date = [_dateFormatter stringFromDate:sample.date];
    NSString *prices = [NSString stringWithFormat:@"O %@  H %@  L %@  C %@", [self priceText:sample.open significantDigits:5],
                       [self priceText:sample.high significantDigits:5], [self priceText:sample.low significantDigits:5],
                       [self priceText:sample.close significantDigits:5]];
    UIFont *font = [UIFont systemFontOfSize:self.xDescTextFontSize];
    CGRect text = CGRectMake(CGRectGetMinX(self.bounds) + 4, CGRectGetMinY(self.bounds) + 2,
                             MAX(0, CGRectGetWidth(self.bounds) - 8), ceil(font.lineHeight));
    if (!_showsCrosshairLabels) {
        NSString *detail = [NSString stringWithFormat:@"%@  %@  V %.5g", date, prices, sample.volume];
        [self drawText:detail context:context atPoint:text WithColor:color font:font];
        return;
    }
    [self drawText:prices context:context atPoint:text WithColor:color font:font];
    text.origin.y += text.size.height;
    double base = fabs(sample.open);
    double change = base > 0 ? 100 * (sample.close / base - sample.open / base) : NAN;
    double range = base > 0 ? 100 * (sample.high / base - sample.low / base) : NAN;
    NSString *changeText = isfinite(change) ? [NSString stringWithFormat:@"%+.2f%%", change] : @"–";
    NSString *rangeText = isfinite(range) ? [NSString stringWithFormat:@"%.2f%%", range] : @"–";
    NSString *stats = [NSString stringWithFormat:@"V %.5g  Δ %@  Range %@", sample.volume, changeText, rangeText];
    [self drawText:stats context:context atPoint:text WithColor:color font:font];

    CGFloat badgeHeight = ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight) + 3;
    CGFloat right = CGRectGetMaxX(plot);
    CGRect priceBadge = CGRectMake(right, y - badgeHeight / 2, CGRectGetMaxX(self.bounds) - right, badgeHeight);
    if (closeInRange) [self drawBadge:[self priceText:sample.close significantDigits:8] rect:priceBadge color:color context:context];
    CGFloat dateWidth = MIN(CGRectGetWidth(self.bounds), 6 + ceil([self sizeOfStringWithMaxSize:XORYLINEMAXSIZE
                                                            textFont:self.yDescTextFontSize aimString:date].width));
    CGFloat dateX = MAX(CGRectGetMinX(self.bounds), MIN(x - dateWidth / 2, CGRectGetMaxX(self.bounds) - dateWidth));
    CGFloat dateY = MIN(CGRectGetMaxY(plot) + 2, CGRectGetMaxY(self.bounds) - badgeHeight);
    [self drawBadge:date rect:CGRectMake(dateX, dateY, dateWidth, badgeHeight) color:color context:context];
}


/// Defer rebuilding the accessibility chart after data or viewport changes and update the selected candle's readout.
- (void)refreshFinancialAccessibility {
    [self invalidateChartAccessibility];
    [self updateSpokenCandle];
}

/// Report raw OHLC values to VoiceOver regardless of the price-axis mode.
- (void)updateSpokenCandle {
    JHFinancialSample *sample = [self sampleAtIndex:_selectedSampleIndex];
    if (!sample) {
        self.accessibilityValue = self.chartAccessibilitySummary;
        return;
    }
    self.accessibilityValue = [NSString localizedStringWithFormat:
        NSLocalizedString(@"%@, open %.8g, high %.8g, low %.8g, close %.8g", nil),
        [_dateFormatter stringFromDate:sample.date], sample.open, sample.high, sample.low, sample.close];
}

/// Browse candle by candle from the earliest visible record.
- (void)accessibilityIncrement { [self browseCandle:1]; }

/// Browse backward from the latest visible record.
- (void)accessibilityDecrement { [self browseCandle:-1]; }

/// Skip gaps in legacy data and retain the current reading at either edge of the window.
- (void)browseCandle:(NSInteger)direction {
    if (!_visibleRange.length) return;
    NSInteger first = _visibleRange.location, last = NSMaxRange(_visibleRange) - 1;
    NSInteger target = _selectedSampleIndex == NSNotFound ? (direction > 0 ? first : last)
        : (NSInteger)_selectedSampleIndex + direction;
    for (; target >= first && target <= last; target += direction) {
        if (![self sampleAtIndex:(NSUInteger)target]) continue;
        [self selectSampleAtIndex:(NSUInteger)target];
        return;
    }
}

/// Expose the visible close-price time series to the audio graph.
- (AXChartDescriptor *)makeChartAccessibilityDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0)) {
    if (!_visibleRange.length) return nil;
    NSUInteger offset = _visibleRange.location;
    NSMutableArray *dates = [NSMutableArray arrayWithCapacity:_visibleRange.length];
    NSMutableArray *closes = [NSMutableArray arrayWithCapacity:_visibleRange.length];
    for (NSUInteger i = offset; i < NSMaxRange(_visibleRange); i++) {
        JHFinancialSample *sample = [self sampleAtIndex:i];
        if (!sample) continue;
        [dates addObject:sample.date];
        [closes addObject:@(sample.close)];
    }
    return [self descriptorWithXValues:dates direction:AXChartContentDirectionLeftToRight
                           seriesCount:1 continuous:YES xLabels:^NSString *(NSUInteger index) {
        return [self.dateFormatter stringFromDate:dates[index]];
    } values:^double(NSUInteger series, NSUInteger index) {
        return [closes[index] doubleValue];
    }];
}

/// Bind trading data by opening date so prepending a page does not move the marker.
- (JHChartOverlay *)addOverlayView:(UIView *)view date:(NSDate *)date price:(double)price {
    JHChartOverlay *overlay = [self addOverlayView:view atIndex:NSNotFound];
    overlay.candleDate = date;
    overlay.price = price;
    return overlay;
}

/// Project only visible candles, using the same panel and axis as native markers.
- (CGRect)overlayPricePlot {
    CGRect plot = [self plotRect];
    if (!_showingSamples || !_visibleRange.length || CGRectIsEmpty(plot)) return CGRectZero;
    [self updateVisibleScaleInPlot:plot];
    return isfinite(_automaticPriceMinimum) ? [self panelsInPlot:plot].price : CGRectZero;
}

/// Resolve an exact candle, leaving the automatic price limits unchanged.
- (BOOL)resolveCandleDate:(NSDate *)date price:(double)value point:(CGPoint *)point {
    CGRect price = [self overlayPricePlot];
    if (CGRectIsEmpty(price) || !isfinite(value) || value < _priceMinimum || value > _priceMaximum) return NO;
    NSUInteger i = JHFinancialDateBound(_renderedSamples,date,NO);
    if (!NSLocationInRange(i,_visibleRange) || ![[self sampleAtIndex:i].date isEqualToDate:date]) return NO;
    CGFloat width = [self dataWidthInPlot:price] / _visibleRange.length;
    *point = CGPointMake(price.origin.x + (i-_visibleRange.location+0.5)*width,[self priceY:value plot:price]);
    return YES;
}

/// Index-based providers follow each visible closing price.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect price = [self overlayPricePlot];
    if (CGRectIsEmpty(price)) return;
    CGFloat width = [self dataWidthInPlot:price] / _visibleRange.length;
    [layout enumerateRange:_visibleRange usingBlock:^(NSUInteger i) {
        JHFinancialSample *sample = [self sampleAtIndex:i];
        if (!sample || sample.close < self->_priceMinimum || sample.close > self->_priceMaximum) return;
        CGFloat x = price.origin.x + (i-self->_visibleRange.location+0.5)*width;
        [layout addIndex:i point:CGPointMake(x,[self priceY:sample.close plot:price]) value:sample.close];
    }];
}
@end
