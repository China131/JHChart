#import "JHFinancialIndicatorsInternal.h"

static const NSUInteger JHFinancialSummarySize = 64;

/// Reuse complete buckets shared by both viewports during panning, and aggregate changed or edge buckets again.
NSRange JHFinancialReuseBuckets(NSMutableData *data, NSUInteger itemSize, NSRange previous,
                                NSRange current, NSUInteger stride, NSUInteger dirtyFrom) {
    NSUInteger count = JHFinancialBucketCount(current, stride);
    NSUInteger newLength = count * itemSize;
    if (NSEqualRanges(previous, current)) {
        NSUInteger reusable = dirtyFrom >= NSMaxRange(current) ? count :
            MAX(current.location, dirtyFrom) / stride - current.location / stride;
        return NSMakeRange(0, reusable);
    }

    NSRange reusable = NSMakeRange(0, 0);
    if (previous.length) {
        NSUInteger oldStart = previous.location / stride;
        NSUInteger newStart = current.location / stride;
        NSUInteger first = MAX(oldStart + (previous.location % stride != 0),
                               newStart + (current.location % stride != 0));
        NSUInteger end = MIN(NSMaxRange(previous), NSMaxRange(current)) / stride;
        if (dirtyFrom != NSNotFound) end = MIN(end, dirtyFrom / stride);
        if (first < end) {
            if (newLength > data.length) data.length = newLength;
            uint8_t *bytes = data.mutableBytes;
            memmove(bytes + (first - newStart) * itemSize, bytes + (first - oldStart) * itemSize,
                    (end - first) * itemSize);
            reusable = NSMakeRange(first - newStart, end - first);
        }
    }
    if (data.length != newLength) data.length = newLength;
    return reusable;
}

const JHFinancialIndicatorParameters JHFinancialDefaultIndicatorParameters = {
    .macdFast = 12, .macdSlow = 26, .macdSignal = 9, .rsi = 14,
    .emaCount = 2, .ema = {20, 50}, .bollinger = 20, .bollingerMultiplier = 2
};

static const JHFinancialIndicators JHFinancialLineFlags[JHFinancialLineCount] = {
    JHFinancialIndicatorMACD, JHFinancialIndicatorMACD, JHFinancialIndicatorMACD, JHFinancialIndicatorRSI,
    JHFinancialIndicatorEMA, JHFinancialIndicatorEMA,
    JHFinancialIndicatorBollingerBands, JHFinancialIndicatorBollingerBands, JHFinancialIndicatorBollingerBands,
    JHFinancialIndicatorKDJ, JHFinancialIndicatorKDJ, JHFinancialIndicatorKDJ, JHFinancialIndicatorVWAP,
    JHFinancialIndicatorATR, JHFinancialIndicatorOBV, JHFinancialIndicatorDMI, JHFinancialIndicatorDMI,
    JHFinancialIndicatorDMI, JHFinancialIndicatorSupertrend, JHFinancialIndicatorSupertrend,
    JHFinancialIndicatorEMA, JHFinancialIndicatorEMA, JHFinancialIndicatorEMA, JHFinancialIndicatorEMA
};

/// Represent an empty range with infinite bounds so valid ranges can be merged directly.
static JHFinancialExtrema JHFinancialEmptyExtrema(void) {
    return (JHFinancialExtrema){INFINITY, -INFINITY, NSNotFound, NSNotFound, 0};
}

/// Keep extrema with their original time indexes so zoomed-out paths preserve order.
static inline void JHFinancialRecordExtrema(JHFinancialExtrema *range, double value, NSUInteger index) {
    if (!isfinite(value)) return;
    range->valueCount++;
    if (value < range->low) {
        range->low = value;
        range->lowIndex = index;
    }
    if (value > range->high) {
        range->high = value;
        range->highIndex = index;
    }
}

@interface JHFinancialIndicatorSeries ()
@property (nonatomic, strong) NSMutableData *summaries;
@property (nonatomic, strong) NSMutableData *denseExtrema;
@property (nonatomic) NSRange denseRange;
@property (nonatomic) NSUInteger stride;
@property (nonatomic) NSUInteger dirtyFrom;
@end

@implementation JHFinancialIndicatorSeries

/// Store indicator values and extrema for each block of 64 candles.
- (instancetype)init {
    if ((self = [super init])) {
        _values = [NSMutableData data];
        _summaries = [NSMutableData data];
        _dirtyFrom = NSNotFound;
    }
    return self;
}

/// Rebuild one block's summary. Updating the last quote scans only the final block.
- (void)rebuildSummary:(NSUInteger)block count:(NSUInteger)count {
    const double *values = _values.bytes;
    NSUInteger start = block * JHFinancialSummarySize;
    JHFinancialExtrema extrema = JHFinancialEmptyExtrema();
    for (NSUInteger i = start; i < MIN(count, start + JHFinancialSummarySize); i++) {
        JHFinancialRecordExtrema(&extrema, values[i], i);
    }
    ((JHFinancialExtrema *)_summaries.mutableBytes)[block] = extrema;
}

/// Compute all summaries when switching periods or prepending history.
- (void)rebuildSummaries {
    _denseExtrema = nil;
    _dirtyFrom = NSNotFound;
    NSUInteger count = _values.length / sizeof(double);
    NSUInteger blocks = (count + JHFinancialSummarySize - 1) / JHFinancialSummarySize;
    _summaries.length = blocks * sizeof(JHFinancialExtrema);
    for (NSUInteger i = 0; i < blocks; i++) [self rebuildSummary:i count:count];
}

/// Replace the last value in place or append it and update its block.
- (void)updateTail:(double)value replacing:(BOOL)replacing {
    if (!replacing) _values.length += sizeof(double);
    NSUInteger count = _values.length / sizeof(double);
    NSUInteger block = (count - 1) / JHFinancialSummarySize;
    ((double *)_values.mutableBytes)[count - 1] = value;
    _dirtyFrom = MIN(_dirtyFrom, count - 1);
    NSUInteger length = (block + 1) * sizeof(JHFinancialExtrema);
    if (_summaries.length != length) _summaries.length = length;
    [self rebuildSummary:block count:count];
}

/// Scan partial blocks at the ends and read complete block summaries in between.
- (JHFinancialExtrema)extremaInRange:(NSRange)range {
    const double *values = _values.bytes;
    const JHFinancialExtrema *blocks = _summaries.bytes;
    JHFinancialExtrema extrema = JHFinancialEmptyExtrema();
    NSUInteger end = NSMaxRange(range), i = range.location;
    for (; i < end && i % JHFinancialSummarySize; i++) JHFinancialRecordExtrema(&extrema, values[i], i);
    for (; end - i >= JHFinancialSummarySize; i += JHFinancialSummarySize) {
        JHFinancialExtrema block = blocks[i / JHFinancialSummarySize];
        extrema.valueCount += block.valueCount;
        if (block.low < extrema.low) { extrema.low = block.low; extrema.lowIndex = block.lowIndex; }
        if (block.high > extrema.high) { extrema.high = block.high; extrema.highIndex = block.highIndex; }
    }
    for (; i < end; i++) JHFinancialRecordExtrema(&extrema, values[i], i);
    return extrema;
}

/// Cache buckets at fixed indexes and recalculate changed buckets after panning or a final-candle update.
- (const JHFinancialExtrema *)denseExtremaInRange:(NSRange)range stride:(NSUInteger)stride {
    NSRange previous = _denseExtrema && _stride == stride ? _denseRange : NSMakeRange(0, 0);
    if (!_denseExtrema) _denseExtrema = [NSMutableData data];
    NSRange reusable = JHFinancialReuseBuckets(_denseExtrema, sizeof(JHFinancialExtrema), previous, range, stride, _dirtyFrom);
    _denseRange = range;
    _stride = stride;
    _dirtyFrom = NSNotFound;
    NSUInteger count = JHFinancialBucketCount(range, stride);
    JHFinancialExtrema *buckets = _denseExtrema.mutableBytes;
    for (NSUInteger i = 0; i < count; i++) {
        if (i == reusable.location) i = NSMaxRange(reusable);
        if (i == count) break;
        buckets[i] = [self extremaInRange:JHFinancialBucketRange(range, stride, i)];
    }
    return buckets;
}

@end

typedef struct { double value; NSUInteger count; } JHFinancialSmoother;
typedef struct { JHFinancialSmoother fast, slow, signal; } JHFinancialMACDState;
typedef struct { JHFinancialSmoother gain, loss; } JHFinancialRSIState;
typedef struct { JHFinancialSmoother lines[JHFinancialEMALimit]; } JHFinancialEMAState;
typedef struct {
    double closes[JHFinancialBollingerLimit];
    double scale, mean, squaredDeviation;
    NSUInteger index, count, steps;
} JHFinancialBollingerState;

typedef struct {
    JHFinancialMACDState macd;
    JHFinancialRSIState rsi;
    JHFinancialEMAState ema;
    JHFinancialBollingerState bollinger;
    JHFinancialSmoother atr, directionalRange, plus, minus, adx, trendATR;
    double highs[9], lows[9];
    NSUInteger stochIndex, stochCount;
    double k, d, previousClose, previousHigh, previousLow;
    BOOL hasPrevious;
    double dayStart, dayEnd, vwap, vwapVolumeScale, vwapVolume;
    double obvScale, obv;
    double trendUpper, trendLower;
    BOOL hasTrend, trendUp;
} JHFinancialIndicatorState;

/// Seed EMA or Wilder smoothing with the first full window's simple average.
static double JHFinancialSmooth(JHFinancialSmoother *state, double value, NSUInteger period, double weight) {
    if (state->count < period) weight = 1.0 / ++state->count;
    state->value = state->value * (1 - weight) + value * weight;
    return state->count >= period ? state->value : NAN;
}

/// Scale prices by one quarter during computation, then restore the original units while preserving missing values and representable bounds.
static double JHFinancialRestorePrice(double value) {
    if (!isfinite(value)) return NAN;
    return 4 * fmax(-DBL_MAX / 4, fmin(DBL_MAX / 4, value));
}

/// Update normalized mean and squared deviations so squaring raw prices does not overflow.
static void JHFinancialAddDeviation(JHFinancialBollingerState *window, double value, NSUInteger count) {
    double delta = value - window->mean;
    window->mean += delta / count;
    window->squaredDeviation += delta * (value - window->mean);
}

/// Recompute the dynamic scale periodically to correct rounding drift from rolling additions and removals.
static void JHFinancialRebaseBollinger(JHFinancialBollingerState *window) {
    double maximum = 0;
    for (NSUInteger i = 0; i < window->count; i++) maximum = fmax(maximum, fabs(window->closes[i]));
    int exponent = 0;
    frexp(maximum, &exponent);
    window->scale = maximum > 0 ? ldexp(1, exponent) : 0;
    window->mean = window->squaredDeviation = 0;
    if (window->scale) {
        for (NSUInteger i = 0; i < window->count; i++) {
            JHFinancialAddDeviation(window, window->closes[i] / window->scale, i + 1);
        }
    }
    window->steps = 0;
}

/// Use a rolling mean and population deviation for Bollinger Bands, dropping and adding one candle per normal update.
static void JHFinancialBollinger(JHFinancialBollingerState *window, double close, NSUInteger period,
                                 double multiplier, double *out) {
    BOOL full = window->count == period;
    double removed = window->closes[window->index];
    window->closes[window->index] = close;
    window->index = (window->index + 1) % period;
    if (!full) window->count++;
    if (!window->scale && !close) {
        // Skip scans for an all-zero window and establish a scale when a nonzero value arrives.
        if (window->count == period) {
            out[JHFinancialLineBollingerMiddle] = out[JHFinancialLineBollingerUpper] = out[JHFinancialLineBollingerLower] = 0;
        }
        return;
    }
    if (!window->scale || fabs(close) > window->scale || ++window->steps == 256) {
        JHFinancialRebaseBollinger(window);
    } else if (full) {
        double old = removed / window->scale;
        double delta = old - window->mean;
        window->mean -= delta / (period - 1);
        double remaining = window->squaredDeviation - delta * (old - window->mean);
        if ((window->squaredDeviation > 0 && remaining < window->squaredDeviation * 1e-10) ||
            (fabs(removed) >= window->scale / 2 && fabs(close) < window->scale / 4)) {
            JHFinancialRebaseBollinger(window);
        } else {
            window->squaredDeviation = remaining;
            JHFinancialAddDeviation(window, close / window->scale, period);
        }
    } else {
        JHFinancialAddDeviation(window, close / window->scale, window->count);
    }
    if (window->count < period) return;
    double sigma = sqrt(fmax(0, window->squaredDeviation / period));
    double radius = fmin(DBL_MAX / 2, multiplier * (sigma * window->scale));
    double mean = window->mean * window->scale;
    out[JHFinancialLineBollingerMiddle] = JHFinancialRestorePrice(mean);
    out[JHFinancialLineBollingerUpper] = JHFinancialRestorePrice(mean + radius);
    out[JHFinancialLineBollingerLower] = JHFinancialRestorePrice(mean - radius);
}

/// Use the last nine candles' high-low range for KDJ. Seed K and D at 50 and keep J unclamped.
static void JHFinancialKDJ(JHFinancialIndicatorState *state, double high, double low, double close, double *out) {
    state->highs[state->stochIndex] = high;
    state->lows[state->stochIndex] = low;
    state->stochIndex = (state->stochIndex + 1) % 9;
    if (state->stochCount < 9 && ++state->stochCount == 9) state->k = state->d = 50;
    if (state->stochCount < 9) return;
    for (NSUInteger i = 0; i < 9; i++) {
        high = fmax(high, state->highs[i]);
        low = fmin(low, state->lows[i]);
    }
    double rsv = high > low ? 100 * ((close - low) / (high - low)) : 50;
    state->k = (2 * state->k + rsv) / 3;
    state->d = (2 * state->d + state->k) / 3;
    out[JHFinancialLineK] = state->k;
    out[JHFinancialLineD] = state->d;
    out[JHFinancialLineJ] = 3 * state->k - 2 * state->d;
}

/// Express cumulative volume as a weight relative to the largest known individual volume.
static double JHFinancialVolumeWeight(double volume, double *scale, double *total) {
    if (volume > *scale) {
        *total *= *scale / volume;
        *scale = volume;
    }
    return *scale > 0 ? volume / *scale : 0;
}

/// Compute UTC day boundaries directly. For other time zones, consult the calendar only on day changes, including daylight saving transitions.
static double JHFinancialVWAP(JHFinancialIndicatorState *state, NSDate *date, NSCalendar *calendar,
                              double price, double volume) {
    NSTimeInterval time = date.timeIntervalSinceReferenceDate;
    if (!isfinite(time)) return NAN;
    if (!(time >= state->dayStart && time < state->dayEnd)) {
        if (calendar) {
            NSDate *start = nil;
            NSTimeInterval interval = 0;
            if (![calendar rangeOfUnit:NSCalendarUnitDay startDate:&start interval:&interval forDate:date]) return NAN;
            state->dayStart = start.timeIntervalSinceReferenceDate;
            state->dayEnd = state->dayStart + interval;
        } else {
            state->dayStart = floor(time / 86400) * 86400;
            state->dayEnd = state->dayStart + 86400;
        }
        state->vwapVolume = state->vwapVolumeScale = state->vwap = 0;
    }
    double weight = JHFinancialVolumeWeight(volume, &state->vwapVolumeScale, &state->vwapVolume);
    state->vwapVolume += weight;
    if (state->vwapVolume <= 0) return NAN;
    double fraction = weight / state->vwapVolume;
    state->vwap = (1 - fraction) * state->vwap + fraction * price;
    return JHFinancialRestorePrice(state->vwap);
}

/// DMI needs a previous candle for its first directional movement. ADX applies Wilder smoothing to 14 DX values.
static void JHFinancialDMI(JHFinancialIndicatorState *state, double high, double low, double range, double *out) {
    double up = high - state->previousHigh, down = state->previousLow - low;
    double plus = JHFinancialSmooth(&state->plus, up > down && up > 0 ? up : 0, 14, 1.0 / 14);
    double minus = JHFinancialSmooth(&state->minus, down > up && down > 0 ? down : 0, 14, 1.0 / 14);
    double tr = JHFinancialSmooth(&state->directionalRange, range, 14, 1.0 / 14);
    if (!isfinite(tr)) return;
    double plusDI = tr > 0 ? 100 * (plus / tr) : 0;
    double minusDI = tr > 0 ? 100 * (minus / tr) : 0;
    double total = plusDI + minusDI;
    double dx = total > 0 ? 100 * (fabs(plusDI - minusDI) / total) : 0;
    out[JHFinancialLinePlusDI] = plusDI;
    out[JHFinancialLineMinusDI] = minusDI;
    out[JHFinancialLineADX] = JHFinancialSmooth(&state->adx, dx, 14, 1.0 / 14);
}

/// Use three times ATR(10). Begin with the upper band and reverse direction on a breach.
static void JHFinancialSupertrend(JHFinancialIndicatorState *state, double high, double low, double close,
                                  double range, double *out) {
    double atr = JHFinancialSmooth(&state->trendATR, range, 10, 0.1);
    if (!isfinite(atr)) return;
    double middle = (high + low) * 0.5;
    double distance = 3 * fmin(atr, DBL_MAX / 6);
    double upper = middle + distance, lower = middle - distance;
    if (state->hasTrend) {
        if (upper >= state->trendUpper && state->previousClose <= state->trendUpper) upper = state->trendUpper;
        if (lower <= state->trendLower && state->previousClose >= state->trendLower) lower = state->trendLower;
        state->trendUp = state->trendUp ? close >= lower : close > upper;
    }
    state->hasTrend = YES;
    state->trendUpper = upper;
    state->trendLower = lower;
    out[state->trendUp ? JHFinancialLineTrendUp : JHFinancialLineTrendDown] =
        JHFinancialRestorePrice(state->trendUp ? lower : upper);
}

/// Advance all enabled indicators by one candle using shared raw prices and true range.
static void JHFinancialAdvance(JHFinancialIndicatorState *state, JHFinancialSample *sample,
                               JHFinancialIndicators enabled, const JHFinancialIndicatorParameters *parameters,
                               NSCalendar *calendar, double *out) {
    for (NSUInteger i = 0; i < JHFinancialLineCount; i++) out[i] = NAN;
    if (!sample) {
        *state = (JHFinancialIndicatorState){0};
        return;
    }
    double high = sample.high * 0.25, low = sample.low * 0.25, close = sample.close * 0.25;
    if (enabled & JHFinancialIndicatorMACD) {
        double fast = JHFinancialSmooth(&state->macd.fast, close, parameters->macdFast, 2.0 / (parameters->macdFast + 1.0));
        double slow = JHFinancialSmooth(&state->macd.slow, close, parameters->macdSlow, 2.0 / (parameters->macdSlow + 1.0));
        if (isfinite(slow)) {
            double difference = fast - slow;
            double signal = JHFinancialSmooth(&state->macd.signal, difference, parameters->macdSignal, 2.0 / (parameters->macdSignal + 1.0));
            out[JHFinancialLineMACD] = JHFinancialRestorePrice(difference);
            out[JHFinancialLineSignal] = JHFinancialRestorePrice(signal);
            out[JHFinancialLineHistogram] = JHFinancialRestorePrice(difference - signal);
        }
    }
    if ((enabled & JHFinancialIndicatorRSI) && state->hasPrevious) {
        double delta = close - state->previousClose;
        double gain = JHFinancialSmooth(&state->rsi.gain, fmax(0, delta), parameters->rsi, 1.0 / parameters->rsi);
        double loss = JHFinancialSmooth(&state->rsi.loss, fmax(0, -delta), parameters->rsi, 1.0 / parameters->rsi);
        if (isfinite(gain)) out[JHFinancialLineRSI] = gain + loss > 0 ? 100 * (gain / (gain + loss)) : 50;
    }
    if (enabled & JHFinancialIndicatorEMA) {
        for (NSUInteger i = 0; i < parameters->emaCount; i++) {
            NSUInteger period = parameters->ema[i];
            out[JHFinancialEMALine(i)] = JHFinancialRestorePrice(JHFinancialSmooth(&state->ema.lines[i], close, period, 2.0 / (period + 1.0)));
        }
    }
    if (enabled & JHFinancialIndicatorBollingerBands) {
        JHFinancialBollinger(&state->bollinger, close, parameters->bollinger, parameters->bollingerMultiplier, out);
    }
    if (enabled & JHFinancialIndicatorKDJ) JHFinancialKDJ(state, high, low, close, out);
    if (enabled & JHFinancialIndicatorVWAP) {
        out[JHFinancialLineVWAP] = JHFinancialVWAP(state, sample.date, calendar, (high + low + close) / 3, sample.volume);
    }
    if (enabled & JHFinancialIndicatorOBV) {
        if (state->hasPrevious && close != state->previousClose) {
            double weight = JHFinancialVolumeWeight(sample.volume, &state->obvScale, &state->obv);
            state->obv += close > state->previousClose ? weight : -weight;
        }
        out[JHFinancialLineOBV] = fmax(-DBL_MAX, fmin(DBL_MAX, state->obv * state->obvScale));
    }
    if (enabled & (JHFinancialIndicatorATR | JHFinancialIndicatorDMI | JHFinancialIndicatorSupertrend)) {
        double range = high - low;
        if (state->hasPrevious) range = fmax(range, fmax(fabs(high - state->previousClose), fabs(low - state->previousClose)));
        if (enabled & JHFinancialIndicatorATR) {
            out[JHFinancialLineATR] = JHFinancialRestorePrice(JHFinancialSmooth(&state->atr, range, 14, 1.0 / 14));
        }
        if ((enabled & JHFinancialIndicatorDMI) && state->hasPrevious) JHFinancialDMI(state, high, low, range, out);
        if (enabled & JHFinancialIndicatorSupertrend) JHFinancialSupertrend(state, high, low, close, range, out);
    }
    state->previousClose = close;
    state->previousHigh = high;
    state->previousLow = low;
    state->hasPrevious = YES;
}

@implementation JHFinancialIndicatorValues {
    JHFinancialIndicators _enabled;
    NSCalendar *_calendar;
    JHFinancialIndicatorSeries *_series[JHFinancialLineCount];
    JHFinancialLine _active[JHFinancialLineCount];
    NSUInteger _activeCount;
    JHFinancialIndicatorState _beforeLast;
    JHFinancialIndicatorState _afterLast;
}

/// Build the indicator snapshot with the legacy defaults.
- (instancetype)initWithIndicators:(JHFinancialIndicators)indicators timeZone:(NSTimeZone *)timeZone {
    return [self initWithIndicators:indicators timeZone:timeZone parameters:JHFinancialDefaultIndicatorParameters];
}

/// Allocate only enabled output series and calculate UTC day boundaries directly.
- (instancetype)initWithIndicators:(JHFinancialIndicators)indicators timeZone:(NSTimeZone *)timeZone
                        parameters:(JHFinancialIndicatorParameters)parameters {
    if ((self = [super init])) {
        _enabled = indicators;
        _parameters = parameters;
        if ((indicators & JHFinancialIndicatorVWAP) && ![timeZone isEqualToTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]]) {
            _calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
            _calendar.timeZone = timeZone;
        }
        for (JHFinancialLine line = 0; line < JHFinancialLineCount; line++) {
            if ((JHFinancialLineFlags[line] & indicators) && JHFinancialLineFlags[line] != JHFinancialIndicatorEMA) {
                _series[line] = [JHFinancialIndicatorSeries new];
            }
        }
        if (indicators & JHFinancialIndicatorEMA) {
            for (NSUInteger i = 0; i < parameters.emaCount; i++) _series[JHFinancialEMALine(i)] = [JHFinancialIndicatorSeries new];
        }
        [self updateActiveLines];
    }
    return self;
}

/// Track consecutive active series indexes and update only allocated buffers.
- (void)updateActiveLines {
    _activeCount = 0;
    for (JHFinancialLine line = 0; line < JHFinancialLineCount; line++) {
        if (_series[line]) _active[_activeCount++] = line;
    }
}

/// Replace changed outputs and their states before and after the last candle while reusing price and unaffected indicator caches.
- (void)applyRebuiltParametersFrom:(JHFinancialIndicatorValues *)values {
    JHFinancialIndicators flags = values->_enabled;
    if (flags & JHFinancialIndicatorMACD) {
        _beforeLast.macd = values->_beforeLast.macd;
        _afterLast.macd = values->_afterLast.macd;
    }
    if (flags & JHFinancialIndicatorRSI) {
        _beforeLast.rsi = values->_beforeLast.rsi;
        _afterLast.rsi = values->_afterLast.rsi;
    }
    if (flags & JHFinancialIndicatorEMA) {
        _beforeLast.ema = values->_beforeLast.ema;
        _afterLast.ema = values->_afterLast.ema;
    }
    if (flags & JHFinancialIndicatorBollingerBands) {
        _beforeLast.bollinger = values->_beforeLast.bollinger;
        _afterLast.bollinger = values->_afterLast.bollinger;
    }
    _parameters = values.parameters;
    for (JHFinancialLine line = 0; line < JHFinancialLineCount; line++) {
        if (JHFinancialLineFlags[line] & flags) _series[line] = values->_series[line];
    }
    [self updateActiveLines];
}

/// Return the contiguous buffer for an indicator, or nil when disabled.
- (JHFinancialIndicatorSeries *)seriesForLine:(JHFinancialLine)line {
    return _series[line];
}

/// Read the selected index without scanning history.
- (double)valueForLine:(JHFinancialLine)line atIndex:(NSUInteger)index {
    NSData *data = _series[line].values;
    if (index >= data.length / sizeof(double)) return NAN;
    return ((const double *)data.bytes)[index];
}

/// Read OHLCV once per candle while rebuilding recursive state, visible values, and block summaries.
- (void)rebuildWithSamples:(NSArray *)samples {
    NSUInteger count = samples.count;
    _beforeLast = _afterLast = (JHFinancialIndicatorState){0};
    double *columns[JHFinancialLineCount];
    for (NSUInteger i = 0; i < _activeCount; i++) {
        JHFinancialLine line = _active[i];
        NSMutableData *values = _series[line].values;
        values.length = count * sizeof(double);
        columns[line] = values.mutableBytes;
    }
    for (NSUInteger index = 0; index < count; index++) {
        if (index == count - 1) _beforeLast = _afterLast;
        id item = samples[index];
        JHFinancialSample *sample = [item isKindOfClass:JHFinancialSample.class] ? item : nil;
        double outputs[JHFinancialLineCount];
        JHFinancialAdvance(&_afterLast, sample, _enabled, &_parameters, _calendar, outputs);
        for (NSUInteger i = 0; i < _activeCount; i++) {
            JHFinancialLine line = _active[i];
            columns[line][index] = outputs[line];
        }
    }
    for (NSUInteger i = 0; i < _activeCount; i++) [_series[_active[i]] rebuildSummaries];
}

/// Restore the previous state before replacing the last candle so extrema, volume, and recursive values are counted once.
- (void)updateTail:(JHFinancialSample *)sample replacing:(BOOL)replacing {
    if (replacing) _afterLast = _beforeLast;
    else _beforeLast = _afterLast;
    double outputs[JHFinancialLineCount];
    JHFinancialAdvance(&_afterLast, sample, _enabled, &_parameters, _calendar, outputs);
    for (NSUInteger i = 0; i < _activeCount; i++) {
        JHFinancialLine line = _active[i];
        [_series[line] updateTail:outputs[line] replacing:replacing];
    }
}

@end
