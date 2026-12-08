#import "JHFinancialIndicatorsInternal.h"

static const NSUInteger JHFinancialSummarySize = 64;

/// 平移时只保留两个窗口共有的完整分组，边缘和已更新的数据重新聚合。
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

static const JHFinancialIndicators JHFinancialLineFlags[JHFinancialLineCount] = {
    JHFinancialIndicatorMACD, JHFinancialIndicatorMACD, JHFinancialIndicatorMACD, JHFinancialIndicatorRSI,
    JHFinancialIndicatorEMA, JHFinancialIndicatorEMA,
    JHFinancialIndicatorBollingerBands, JHFinancialIndicatorBollingerBands, JHFinancialIndicatorBollingerBands,
    JHFinancialIndicatorKDJ, JHFinancialIndicatorKDJ, JHFinancialIndicatorKDJ, JHFinancialIndicatorVWAP,
    JHFinancialIndicatorATR, JHFinancialIndicatorOBV, JHFinancialIndicatorDMI, JHFinancialIndicatorDMI,
    JHFinancialIndicatorDMI, JHFinancialIndicatorSupertrend, JHFinancialIndicatorSupertrend
};

/// 空区间用无穷上下界表示，以便直接合并有效区间。
static JHFinancialExtrema JHFinancialEmptyExtrema(void) {
    return (JHFinancialExtrema){INFINITY, -INFINITY, NSNotFound, NSNotFound, 0};
}

/// 记录区间极值及原始时间索引，缩小后仍能按先后顺序绘图。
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

/// 同时保存指标值和每 64 根的区间极值。
- (instancetype)init {
    if ((self = [super init])) {
        _values = [NSMutableData data];
        _summaries = [NSMutableData data];
        _dirtyFrom = NSNotFound;
    }
    return self;
}

/// 重建指定块的摘要。末根改价只需要扫描最后一块。
- (void)rebuildSummary:(NSUInteger)block count:(NSUInteger)count {
    const double *values = _values.bytes;
    NSUInteger start = block * JHFinancialSummarySize;
    JHFinancialExtrema extrema = JHFinancialEmptyExtrema();
    for (NSUInteger i = start; i < MIN(count, start + JHFinancialSummarySize); i++) {
        JHFinancialRecordExtrema(&extrema, values[i], i);
    }
    ((JHFinancialExtrema *)_summaries.mutableBytes)[block] = extrema;
}

/// 一次计算全部摘要，用于切换周期和前插历史。
- (void)rebuildSummaries {
    _denseExtrema = nil;
    _dirtyFrom = NSNotFound;
    NSUInteger count = _values.length / sizeof(double);
    NSUInteger blocks = (count + JHFinancialSummarySize - 1) / JHFinancialSummarySize;
    _summaries.length = blocks * sizeof(JHFinancialExtrema);
    for (NSUInteger i = 0; i < blocks; i++) [self rebuildSummary:i count:count];
}

/// 在原位置替换末根，或追加一根并推进其所在块。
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

/// 扫描两端零碎样本，中间直接读取整块摘要。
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

/// 缓存固定索引分组，拖动或末根更新后补算变化的分组。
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
typedef struct {
    JHFinancialSmoother fast, slow, signal, gain, loss, ema20, ema50;
    JHFinancialSmoother atr, directionalRange, plus, minus, adx, trendATR;
    double closes[20], highs[9], lows[9];
    NSUInteger closeIndex, closeCount, stochIndex, stochCount;
    double k, d, previousClose, previousHigh, previousLow;
    BOOL hasPrevious;
    double dayStart, dayEnd, vwap, vwapVolumeScale, vwapVolume;
    double obvScale, obv;
    double trendUpper, trendLower;
    BOOL hasTrend, trendUp;
} JHFinancialIndicatorState;

/// 用首个完整窗口的简单平均值作为 EMA 或 Wilder 递推的种子。
static double JHFinancialSmooth(JHFinancialSmoother *state, double value, NSUInteger period, double weight) {
    if (state->count < period) weight = 1.0 / ++state->count;
    state->value = state->value * (1 - weight) + value * weight;
    return state->count >= period ? state->value : NAN;
}

/// 价格计算先缩为四分之一，恢复原单位时保留缺失值并约束可表示范围。
static double JHFinancialRestorePrice(double value) {
    if (!isfinite(value)) return NAN;
    return 4 * fmax(-DBL_MAX / 4, fmin(DBL_MAX / 4, value));
}

/// 布林带复用长度为 20 的环形窗口。先归一化，再求总体标准差，避免平方溢出。
static void JHFinancialBollinger(JHFinancialIndicatorState *state, double close, double *out) {
    state->closes[state->closeIndex] = close;
    state->closeIndex = (state->closeIndex + 1) % 20;
    if (state->closeCount < 20) state->closeCount++;
    if (state->closeCount < 20) return;
    double scale = 0;
    for (NSUInteger i = 0; i < 20; i++) scale = fmax(scale, fabs(state->closes[i]));
    double mean = 0, variance = 0;
    if (scale > 0) {
        for (NSUInteger i = 0; i < 20; i++) mean += (state->closes[i] / scale) / 20;
        for (NSUInteger i = 0; i < 20; i++) {
            double delta = state->closes[i] / scale - mean;
            variance += delta * delta / 20;
        }
    }
    double radius = 2 * sqrt(variance);
    out[JHFinancialLineBollingerMiddle] = JHFinancialRestorePrice(mean * scale);
    out[JHFinancialLineBollingerUpper] = JHFinancialRestorePrice((mean + radius) * scale);
    out[JHFinancialLineBollingerLower] = JHFinancialRestorePrice((mean - radius) * scale);
}

/// KDJ 使用最近九根的高低区间，K、D 由 50 开始，J 保留原始范围。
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

/// 将累计成交量换算成相对于已知最大单根成交量的权重。
static double JHFinancialVolumeWeight(double volume, double *scale, double *total) {
    if (volume > *scale) {
        *total *= *scale / volume;
        *scale = volume;
    }
    return *scale > 0 ? volume / *scale : 0;
}

/// UTC 可直接取整，其余时区只在跨日时查询日历日边界，包括夏令时变更。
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

/// DMI 的首个方向移动需要上一根，ADX 再对 14 个 DX 做 Wilder 平滑。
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

/// 使用 ATR(10) 的三倍范围。首段使用上轨，突破时切换方向。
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

/// 单根推进所有已开启的指标，共用原始价格和真实波幅。
static void JHFinancialAdvance(JHFinancialIndicatorState *state, JHFinancialSample *sample,
                               JHFinancialIndicators enabled, NSCalendar *calendar, double *out) {
    for (NSUInteger i = 0; i < JHFinancialLineCount; i++) out[i] = NAN;
    if (!sample) {
        *state = (JHFinancialIndicatorState){0};
        return;
    }
    double high = sample.high * 0.25, low = sample.low * 0.25, close = sample.close * 0.25;
    if (enabled & JHFinancialIndicatorMACD) {
        double fast = JHFinancialSmooth(&state->fast, close, 12, 2.0 / 13);
        double slow = JHFinancialSmooth(&state->slow, close, 26, 2.0 / 27);
        if (isfinite(slow)) {
            double difference = fast - slow;
            double signal = JHFinancialSmooth(&state->signal, difference, 9, 2.0 / 10);
            out[JHFinancialLineMACD] = JHFinancialRestorePrice(difference);
            out[JHFinancialLineSignal] = JHFinancialRestorePrice(signal);
            out[JHFinancialLineHistogram] = JHFinancialRestorePrice(difference - signal);
        }
    }
    if ((enabled & JHFinancialIndicatorRSI) && state->hasPrevious) {
        double delta = close - state->previousClose;
        double gain = JHFinancialSmooth(&state->gain, fmax(0, delta), 14, 1.0 / 14);
        double loss = JHFinancialSmooth(&state->loss, fmax(0, -delta), 14, 1.0 / 14);
        if (isfinite(gain)) out[JHFinancialLineRSI] = gain + loss > 0 ? 100 * (gain / (gain + loss)) : 50;
    }
    if (enabled & JHFinancialIndicatorEMA) {
        out[JHFinancialLineEMA20] = JHFinancialRestorePrice(JHFinancialSmooth(&state->ema20, close, 20, 2.0 / 21));
        out[JHFinancialLineEMA50] = JHFinancialRestorePrice(JHFinancialSmooth(&state->ema50, close, 50, 2.0 / 51));
    }
    if (enabled & JHFinancialIndicatorBollingerBands) JHFinancialBollinger(state, close, out);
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

/// 只分配开启的序列。UTC 会走直接计算日界的路径。
- (instancetype)initWithIndicators:(JHFinancialIndicators)indicators timeZone:(NSTimeZone *)timeZone {
    if ((self = [super init])) {
        _enabled = indicators;
        if ((indicators & JHFinancialIndicatorVWAP) && ![timeZone isEqualToTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]]) {
            _calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
            _calendar.timeZone = timeZone;
        }
        for (JHFinancialLine line = 0; line < JHFinancialLineCount; line++) {
            if (JHFinancialLineFlags[line] & indicators) {
                _series[line] = [JHFinancialIndicatorSeries new];
                _active[_activeCount++] = line;
            }
        }
    }
    return self;
}

/// 返回指定指标的连续缓存，关闭时为 nil。
- (JHFinancialIndicatorSeries *)seriesForLine:(JHFinancialLine)line {
    return _series[line];
}

/// 仅读取选中索引，不遍历历史。
- (double)valueForLine:(JHFinancialLine)line atIndex:(NSUInteger)index {
    NSData *data = _series[line].values;
    if (index >= data.length / sizeof(double)) return NAN;
    return ((const double *)data.bytes)[index];
}

/// 每根只读取一次 OHLCV，依次重建递推状态、可视数值与块摘要。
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
        JHFinancialAdvance(&_afterLast, sample, _enabled, _calendar, outputs);
        for (NSUInteger i = 0; i < _activeCount; i++) {
            JHFinancialLine line = _active[i];
            columns[line][index] = outputs[line];
        }
    }
    for (NSUInteger i = 0; i < _activeCount; i++) [_series[_active[i]] rebuildSummaries];
}

/// 替换末根时恢复其前一状态，避免重复计入高低点、成交量及递推值。
- (void)updateTail:(JHFinancialSample *)sample replacing:(BOOL)replacing {
    if (replacing) _afterLast = _beforeLast;
    else _beforeLast = _afterLast;
    double outputs[JHFinancialLineCount];
    JHFinancialAdvance(&_afterLast, sample, _enabled, _calendar, outputs);
    for (NSUInteger i = 0; i < _activeCount; i++) {
        JHFinancialLine line = _active[i];
        [_series[line] updateTail:outputs[line] replacing:replacing];
    }
}

@end
