#import "JHFinancialChart.h"
#import "JHChartRenderingInternal.h"
#import "JHChartAccessibilityInternal.h"
#import "JHFinancialIndicatorsInternal.h"

// 小批量同步更新，长历史的递推计算与行情摘要交给后台。
static const NSUInteger JHFinancialBackgroundThreshold = 4096;
static const NSUInteger JHFinancialBarSummarySize = 16;

@implementation JHFinancialSample

/// 保存不可变的行情采样，非法价格区间不进入图表。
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

/// 将原始价格和样式保存为不可变标注。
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

/// 只接受有效开盘时间、价格和可绘制的标记类型。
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

/// 将需要显示的窗口约束在有效采样范围内。
static NSRange JHFinancialWindow(NSRange requested, NSUInteger count) {
    NSUInteger length = requested.length ? MIN(count, requested.length) : count;
    NSUInteger limit = count - length;
    NSUInteger start = requested.location == NSNotFound ? limit : MIN(limit, requested.location);
    return NSMakeRange(start, length);
}

/// 把数值按完整的价格域映射，跨度超出 double 范围时先缩放。
static double JHFinancialFraction(double value, double lower, double upper) {
    double span = upper - lower;
    return isfinite(span) ? (value - lower) / span : (value / 2 - lower / 2) / (upper / 2 - lower / 2);
}

/// 轴外的点交给绘图区裁剪，先限制投影坐标，避免手动轴域产生极大的路径。
static CGFloat JHFinancialY(double value, double lower, double upper, CGRect plot) {
    double fraction = fmin(8, fmax(-7, JHFinancialFraction(value, lower, upper)));
    return CGRectGetMaxY(plot) - fraction * plot.size.height;
}

/// 为同一颜色的一根价格标记绘制互相独立的线段。
static void JHFinancialStroke(CGContextRef context, CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2) {
    CGContextMoveToPoint(context, x1, y1);
    CGContextAddLineToPoint(context, x2, y2);
}

/// 保留旧数据源中可跳过空位的行为，实时接口只接受有效样本。
static JHFinancialSample *JHFinancialSampleAt(NSArray *samples, NSUInteger index) {
    if (index >= samples.count) return nil;
    id sample = samples[index];
    return [sample isKindOfClass:JHFinancialSample.class] ? sample : nil;
}

/// 查找日期下界或上界，兼容旧数据源中的空位。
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

/// 对按类型排序的标记二分定位，跳过画面外或同一个密集分组的标记。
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

/// 先按开盘时间排序，同一时刻沿用提交顺序。
static int JHFinancialCompareMarkers(const void *left, const void *right) {
    const JHFinancialMarkerOrder *a = left, *b = right;
    if (a->time != b->time) return a->time < b->time ? -1 : 1;
    return (a->index > b->index) - (a->index < b->index);
}

/// 乱序输入只提取一次时间，排序过程不再向对象查询日期。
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

/// 批量比较标记引用，识别内容未变的可变输入，同时保留快照隔离。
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

/// 合并有序摘要，保留最早的开盘和最后的收盘。
static inline void JHFinancialMergeBar(JHFinancialBar *bar, JHFinancialBar later) {
    if (!isfinite(later.open)) return;
    if (!isfinite(bar->open)) bar->open = later.open;
    bar->high = fmax(bar->high, later.high);
    bar->low = fmin(bar->low, later.low);
    bar->close = later.close;
    bar->volume = fmax(bar->volume, later.volume);
}

/// 蜡烛窄到无法分辨时按显示宽度合并。保留首开末收、最高最低和单根成交量峰值。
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

/// 全量构建摘要，或者只更新发生替换和追加的末端分块。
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

/// 先按周期缩放，再用补偿求和减少滚动加减产生的误差和溢出。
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

/// 缺少完整周期时留空，已缩放的平均值还原后保持有限。
static inline double JHFinancialAverageValue(JHFinancialAverageWindow window, NSUInteger period) {
    if (window.count != period) return NAN;
    return 2 * fmax(-DBL_MAX * 0.5, fmin(DBL_MAX * 0.5, window.sum + window.correction));
}

/// 每条均线以连续 double 缓存数值，末根更新只写末尾。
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

/// 保留数据访问供读数和滚动窗口复用。
- (NSMutableData *)values {
    return _series.values;
}

/// 初次计算全序列，或仅重算前插历史后受影响的前缀。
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

/// 同周期替换末根，或移走过期值后把新样本计入滚动窗口。
- (void)updateAtIndex:(NSUInteger)index samples:(NSArray *)samples replacing:(JHFinancialSample *)previous {
    JHFinancialSample *outgoing = previous ?: (index >= _period ? JHFinancialSampleAt(samples, index - _period) : nil);
    JHFinancialSample *incoming = JHFinancialSampleAt(samples, index);
    double scale = 0.5 / _period;
    if (outgoing) JHFinancialAdjustAverage(&_tail, _volume ? outgoing.volume : outgoing.close, scale, NO);
    if (incoming) JHFinancialAdjustAverage(&_tail, _volume ? incoming.volume : incoming.close, scale, YES);
    [_series updateTail:JHFinancialAverageValue(_tail, _period) replacing:previous != nil];
}

/// 既有完整窗口的值随索引平移，只补算新页及最早的 period - 1 个旧点。
- (void)prependCount:(NSUInteger)added inputs:(const JHFinancialAverageInput *)inputs count:(NSUInteger)count {
    NSUInteger length = _series.values.length;
    _series.values.length = count * sizeof(double);
    void *bytes = _series.values.mutableBytes;
    memmove((uint8_t *)bytes + added * sizeof(double), bytes, length);
    [self rebuildPrefix:added + MIN(count - added, _period - 1) inputs:inputs count:count];
}

@end

/// 保留有效周期的顺序，同一周期只创建一条均线。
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

/// 对象行情只读取一遍，价格和成交量均线共用连续输入。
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

/// 副图设置仅接受一个独立的副图指标。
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
- (void)drawReadout;
- (void)drawAnnotations;
@end

@implementation JHFinancialAnnotationView
/// 标注可独立刷新，十字线和提示文字位于标注之上。
- (void)drawRect:(CGRect)rect {
    [self.chart drawAnnotations];
}
@end

@implementation JHFinancialReadoutView
/// 以独立图层更新十字线和图例，移动手指时无需重画蜡烛和指标曲线。
- (void)drawRect:(CGRect)rect {
    [self.chart drawReadout];
}
@end

@implementation JHFinancialChart {
    CGFloat _indicatorPanelHeights[JHFinancialPanelCount];
}

@synthesize visibleRange = _visibleRange;

/// 初始化程序创建的行情图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureFinancialChart];
    return self;
}

/// 归档后的行情图具有相同的窗口、配色和手势。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureFinancialChart];
    return self;
}

/// 配置默认窗口、导航手势和独立的读数层。
- (void)configureFinancialChart {
    self.contentInsets = UIEdgeInsetsMake(24, 46, 22, 12);
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    _requestedRange = NSMakeRange(NSNotFound, 60);
    _selectedSampleIndex = NSNotFound;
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
    _readout.contentMode = UIViewContentModeRedraw;
    [self addSubview:_readout];
}

/// 保留提交前的原始属性行为，并按需生成已经增量更新的数据快照。
- (NSArray<JHFinancialSample *> *)samples {
    return _hasPendingSamples ? _pendingSamples : [_renderedSamples copy];
}

/// 新数据在 showAnimation 时一次提交，避免此时改变屏幕中的视口。
- (void)setSamples:(NSArray<JHFinancialSample *> *)samples {
    _pendingSamples = [samples copy];
    _hasPendingSamples = YES;
}

/// 显示设置改变后重新排布价格轴。
- (void)setShowsLatestPrice:(BOOL)showsLatestPrice {
    _showsLatestPrice = showsLatestPrice;
    [self setNeedsDisplay];
}

/// 开关成交量时重新分配各面板的空间。
- (void)setShowsVolume:(BOOL)showsVolume {
    _showsVolume = showsVolume;
    [self setNeedsDisplay];
}

/// 轴标签与读数层共享同一布局。
- (void)setShowsCrosshairLabels:(BOOL)showsCrosshairLabels {
    _showsCrosshairLabels = showsCrosshairLabels;
    [self setNeedsDisplay];
}

/// 设置价格精度，-1 继续使用已有的有效数字格式。
- (void)setPriceDecimalPlaces:(NSInteger)priceDecimalPlaces {
    _priceDecimalPlaces = MAX(-1, MIN(18, priceDecimalPlaces));
    [self setNeedsDisplay];
}

/// 修改价格轴模式只更新投影，继续复用蜡烛和指标的缓存。
- (void)setPriceScaleMode:(JHFinancialPriceScaleMode)mode {
    if (mode < JHFinancialPriceScaleModeLinear || mode > JHFinancialPriceScaleModePercentage) return;
    if (_priceScaleMode == mode) return;
    _priceScaleMode = mode;
    [self updatePriceProjection];
    [self updatePercentageBase];
    [self setNeedsDisplay];
}

/// 改变可用于数据的宽度，保留窗口的原始索引和跟随状态。
- (void)setRightMargin:(CGFloat)rightMargin {
    CGFloat margin = isfinite(rightMargin) ? MAX(0, rightMargin) : 0;
    if (_rightMargin == margin) return;
    _rightMargin = margin;
    [self setNeedsDisplay];
}

/// 手动范围按原始价格保存，切换价格轴模式时沿用。
- (BOOL)setPriceRangeFrom:(double)minimum to:(double)maximum {
    if (!isfinite(minimum) || !isfinite(maximum) || minimum >= maximum) return NO;
    if (_fixedPriceRange && minimum == _fixedPriceMinimum && maximum == _fixedPriceMaximum) return YES;
    _fixedPriceRange = YES;
    _fixedPriceMinimum = minimum;
    _fixedPriceMaximum = maximum;
    [self updatePriceProjection];
    [self setNeedsDisplay];
    return YES;
}

/// 恢复已有的自动价格范围，不改变水平视口。
- (void)resetPriceRange {
    if (!_fixedPriceRange) return;
    _fixedPriceRange = NO;
    [self updatePriceProjection];
    [self setNeedsDisplay];
}

/// 由自动或手动范围生成可复用的投影。非正行情保持可见。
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

/// 小批量同步计算，大批量先显示蜡烛并在后台重建指标。
- (void)rebuildIndicators {
    _indicatorRebuildRequest = nil;
    _indicatorValues = nil;
    _pendingIndicatorChanges = 0;
    [self rebuildIndicatorParameters:_indicators];
}

/// 原行情未变化时只为受参数影响的指标生成新序列。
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

/// 一个后台任务共用行情快照，重建当前缺少的均线、指标和蜡烛摘要。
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
        // 三组作业只共享只读的行情，完成后一起交回主线程处理续写。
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

/// 接续计算期间的末根修订和追加，再发布均线和对应的蜡烛摘要。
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

/// 发布前补上后台计算期间的末根修订和新蜡烛，保留递推状态的连续性。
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

/// 当前请求的 MACD 周期，后台计算完成后更新对应的输出。
- (NSUInteger)macdFastPeriod { return _indicatorParameters.macdFast; }
- (NSUInteger)macdSlowPeriod { return _indicatorParameters.macdSlow; }
- (NSUInteger)macdSignalPeriod { return _indicatorParameters.macdSignal; }

/// 同时提交三个周期，保证不会出现只更新一半的 MACD 参数。
- (BOOL)setMACDFastPeriod:(NSUInteger)fast slowPeriod:(NSUInteger)slow signalPeriod:(NSUInteger)signal {
    if (!fast || fast >= slow || !signal) return NO;
    if (fast == self.macdFastPeriod && slow == self.macdSlowPeriod && signal == self.macdSignalPeriod) return YES;
    _indicatorParameters.macdFast = fast;
    _indicatorParameters.macdSlow = slow;
    _indicatorParameters.macdSignal = signal;
    [self rebuildIndicatorParameters:JHFinancialIndicatorMACD];
    return YES;
}

/// RSI 周期只影响自身的 Wilder 平滑。
- (NSUInteger)rsiPeriod { return _indicatorParameters.rsi; }

- (void)setRsiPeriod:(NSUInteger)period {
    if (!period || period == _indicatorParameters.rsi) return;
    _indicatorParameters.rsi = period;
    [self rebuildIndicatorParameters:JHFinancialIndicatorRSI];
}

/// 保持有效周期的输入顺序，一次生成所有配置的 EMA 叠加线。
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

/// 当前请求的布林带窗口和标准差倍数。
- (NSUInteger)bollingerPeriod { return _indicatorParameters.bollinger; }
- (double)bollingerDeviationMultiplier { return _indicatorParameters.bollingerMultiplier; }

/// 修改布林带的窗口和带宽，其他主图叠加线继续复用。
- (BOOL)setBollingerPeriod:(NSUInteger)period deviationMultiplier:(double)multiplier {
    if (period < 2 || period > JHFinancialBollingerLimit || !isfinite(multiplier) || multiplier <= 0) return NO;
    if (period == self.bollingerPeriod && multiplier == self.bollingerDeviationMultiplier) return YES;
    _indicatorParameters.bollinger = period;
    _indicatorParameters.bollingerMultiplier = multiplier;
    [self rebuildIndicatorParameters:JHFinancialIndicatorBollingerBands];
    return YES;
}

/// 开关指标只在设置改变时重建。
- (void)setIndicators:(JHFinancialIndicators)indicators {
    indicators &= JHFinancialOverlayFlags | JHFinancialIndicatorMACD | JHFinancialIndicatorRSI |
                  JHFinancialIndicatorKDJ | JHFinancialIndicatorATR | JHFinancialIndicatorOBV | JHFinancialIndicatorDMI;
    if (_indicators == indicators) return;
    _indicators = indicators;
    [self rebuildIndicators];
}

/// 改变 VWAP 日界时重新计算已加载的日内序列。
- (void)setVwapTimeZone:(NSTimeZone *)vwapTimeZone {
    NSTimeZone *timeZone = vwapTimeZone ?: [NSTimeZone timeZoneForSecondsFromGMT:0];
    if ([_vwapTimeZone isEqual:timeZone]) return;
    _vwapTimeZone = [timeZone copy];
    if (_indicators & JHFinancialIndicatorVWAP) [self rebuildIndicators];
}

/// 主图重绘时同步更新图例，单纯移动十字线时只标记读数层。
- (void)setNeedsDisplay {
    [super setNeedsDisplay];
    [_annotationView setNeedsDisplay];
    [_readout setNeedsDisplay];
}

/// 读数层使用与主图一致的坐标系，包括旋转和自定义 bounds 原点。
- (void)layoutSubviews {
    [super layoutSubviews];
    _readout.bounds = self.bounds;
    _readout.frame = self.bounds;
    _annotationView.bounds = self.bounds;
    _annotationView.frame = self.bounds;
}

/// 提交水平线，只刷新标注画布。
- (void)setPriceLines:(NSArray<JHFinancialPriceLine *> *)priceLines {
    NSMutableArray *lines = [NSMutableArray array];
    for (id line in priceLines) {
        if ([line isKindOfClass:JHFinancialPriceLine.class]) [lines addObject:line];
    }
    _priceLines = [lines copy];
    [self refreshAnnotationView];
}

/// 一次按类型和时间索引标记，平移时只查询可见日期。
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

/// 无标注时释放独立画布，设置标注后保留原有十字线的触摸语义。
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

/// 只在主图均线配置实际变化时重建对应缓存。
- (void)setPriceMovingAveragePeriods:(NSArray<NSNumber *> *)periods {
    if ([_priceMovingAveragePeriods isEqualToArray:periods]) return;
    _priceMovingAveragePeriods = [periods copy] ?: @[];
    [self rebuildMovingAveragesForVolume:NO];
}

/// 成交量均线可独立于价格均线配置。
- (void)setVolumeMovingAveragePeriods:(NSArray<NSNumber *> *)periods {
    if ([_volumeMovingAveragePeriods isEqualToArray:periods]) return;
    _volumeMovingAveragePeriods = [periods copy] ?: @[];
    [self rebuildMovingAveragesForVolume:YES];
}

/// 长历史的周期切换与其他计算共用任务，未修改的均线保留。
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

/// 全量切换或前插历史时更新行情派生数据。短历史保留均线前缀的增量更新。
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
        // 把旧序列交给后台一次性续算，主线程在发布前不再读取或修改它们。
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

/// 关闭内置手势时仍可通过 visibleRange 和 selectSampleAtIndex: 控制图表。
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

/// 读取有效的快照成员，索引在刷新与点击之间保持不变。
- (JHFinancialSample *)sampleAtIndex:(NSUInteger)index {
    return JHFinancialSampleAt(_renderedSamples, index);
}

/// 最新窗口会跟随新增数据，历史窗口保持位置。
- (void)showAnimation {
    if (_hasPendingSamples) {
        NSDate *selectionDate = [self sampleAtIndex:_selectedSampleIndex].date;
        _renderedSamples = [_pendingSamples mutableCopy];
        _pendingSamples = nil;
        _hasPendingSamples = NO;
        _historyRequest = nil;
        [self rebuildDatasetsAfterPrepending:0];
        NSDate *currentDate = [self sampleAtIndex:_selectedSampleIndex].date;
        if (!currentDate || ![currentDate isEqualToDate:selectionDate]) _selectedSampleIndex = NSNotFound;
    }
    _showingSamples = YES;
    [self setVisibleRange:_requestedRange];
    [self presentChartContent:_visibleRange.length > 0];
}

/// 切换周期后重置选中、历史请求以及当前手势起点。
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

/// 末根按时间就地更新；浏览历史时跳过无关的重绘。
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
    // 尚未取得快照的前插任务须重算整条均线，才能包含这次末根变动。
    _prependedAverageCount = 0;
    NSUInteger tail = _renderedSamples.count - 1;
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

/// 前插升序页面，校验完成后才变更数据与所有索引。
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
    return count;
}

/// 回到右端并保留放大或缩小后的窗口大小。
- (void)scrollToLatest {
    [self setVisibleRange:NSMakeRange(NSNotFound, _requestedRange.length)];
}

/// 在已提交的行情中按日期定位，保留当前缩放并选中找到的原始样本。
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

/// 时间范围只含已加载的 K 线，并且包含正好位于两个日期端点的样本。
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

/// 先更新交互可见窗口，连续行情更新的轴域计算延迟到下一次绘制。
- (void)setVisibleRange:(NSRange)visibleRange {
    _requestedRange = visibleRange;
    [self applyVisibleRange:JHFinancialWindow(visibleRange, _showingSamples ? _renderedSamples.count : 0)];
}

/// 提交已经裁剪过的窗口，不改变跟随、全量或缩放设置。
- (void)applyVisibleRange:(NSRange)range {
    _visibleRange = range;
    if (!NSLocationInRange(_selectedSampleIndex, _visibleRange)) _selectedSampleIndex = NSNotFound;
    [self refreshFinancialAccessibility];
    _needsScale = YES;
    [self setNeedsDisplay];
}

/// 蜡烛窄于可辨认宽度时才合并绘制。
- (NSUInteger)strideForPlot:(CGRect)plot {
    CGFloat slotWidth = [self dataWidthInPlot:plot] / _visibleRange.length;
    return (NSUInteger)MIN(_visibleRange.length, MAX(1, ceil(1.2 / slotWidth)));
}

/// 蜡烛按完整数据源的索引分组，平移时保留仍在视口内的聚合。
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

/// 扫描可见窗口的蜡烛与均线。密集视图直接读取聚合后的高低点与峰值。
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

/// 百分比标签共享窗口首个有效收盘价。线性及对数模式无需查找。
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

/// 清空画面与选中，保留输入和请求的窗口。
- (void)clear {
    [super clear];
    _showingSamples = NO;
    _historyRequest = nil;
    _panning = NO;
    _adjustingPriceAxis = NO;
    _resizingIndicatorPanel = JHFinancialIndicatorNone;
    _visibleRange = NSMakeRange(0, 0);
    _selectedSampleIndex = NSNotFound;
    [self refreshFinancialAccessibility];
    [self setNeedsDisplay];
}

/// 可见范围内的原始索引是十字光标唯一的数据来源。
- (void)selectSampleAtIndex:(NSUInteger)index {
    JHFinancialSample *sample = NSLocationInRange(index, _visibleRange) ? [self sampleAtIndex:index] : nil;
    NSUInteger selection = sample ? index : NSNotFound;
    if (selection == _selectedSampleIndex) return;
    _selectedSampleIndex = selection;
    [self updateSpokenCandle];
    [_readout setNeedsDisplay];
    if (sample && [_delegate respondsToSelector:@selector(financialChart:didSelectSample:index:)]) {
        [_delegate financialChart:self didSelectSample:sample index:selection];
    }
}

/// 价格与所有副图共用横轴，开启完整读数时为两行文字和轴标签留空间。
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

/// 留白与数据共用画布，所有面板和触摸计算使用同一数据宽度。
- (CGFloat)dataWidthInPlot:(CGRect)plot {
    return plot.size.width - MIN(_rightMargin, plot.size.width * 0.5);
}

/// 窄屏同时开启多个主图指标时，为图例多留一行。
- (NSUInteger)overlayLegendRows {
    if (!(_indicators & JHFinancialOverlayFlags)) return 0;
    NSUInteger rows = self.bounds.size.width < 320 && (_indicators & JHFinancialIndicatorEMA) &&
                     (_indicators & JHFinancialIndicatorBollingerBands) ? 3 : 2;
    NSUInteger emaCount = _indicatorValues ? _indicatorValues.parameters.emaCount : _indicatorParameters.emaCount;
    if (_indicators & JHFinancialIndicatorEMA && emaCount > 2) rows += (emaCount - 1) / 2;
    return rows;
}

/// 保持默认布局，手动高度与成交量共用最多六成绘图高度。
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

/// 保存副图偏好高度。折叠仅影响布局，指标继续随行情维护。
- (BOOL)setPanelHeight:(CGFloat)height forIndicator:(JHFinancialIndicators)indicator {
    NSUInteger index = JHFinancialPanelIndex(indicator);
    if (index == NSNotFound || !isfinite(height) || height < 0) return NO;
    if (_indicatorPanelHeights[index] == height) return YES;
    _indicatorPanelHeights[index] = height;
    [self setNeedsDisplay];
    return YES;
}

/// 以原来的分配策略恢复所有副图。
- (void)resetIndicatorPanelHeights {
    _resizingIndicatorPanel = JHFinancialIndicatorNone;
    for (NSUInteger i = 0; i < JHFinancialPanelCount; i++) _indicatorPanelHeights[i] = -1;
    [self setNeedsDisplay];
}

/// 在同一横轴上定位原始样本。按住后滑出图边时继续选中最近的边缘 K 线。
- (void)selectSampleAtX:(CGFloat)x plot:(CGRect)plot {
    if (!_visibleRange.length || CGRectIsEmpty(plot)) return;
    double relative = fmax(0, fmin(1, (x - plot.origin.x) / [self dataWidthInPlot:plot]));
    NSUInteger offset = MIN(_visibleRange.length - 1, (NSUInteger)(relative * _visibleRange.length));
    [self selectSampleAtIndex:_visibleRange.location + offset];
}

/// 点击图外清除读数，点击任意副图定位同一根 K 线。
- (void)selectSampleAtPoint:(CGPoint)point {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || !CGRectContainsPoint(plot, point) ||
        point.x >= plot.origin.x + [self dataWidthInPlot:plot]) {
        [self selectSampleAtIndex:NSNotFound];
        return;
    }
    [self selectSampleAtX:point.x plot:plot];
}

/// 单击图面查询价格和成交量。
- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    [self selectSampleAtPoint:[recognizer locationInView:self]];
}

/// 长按后跟随手指横向选取，抬手后保留最后的读数。
- (void)handleLongPress:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateBegan || recognizer.state == UIGestureRecognizerStateChanged) {
        [self selectSampleAtX:[recognizer locationInView:self].x plot:[self plotRect]];
    }
}

/// 只有主图左侧的价格刻度区域接管垂直拖动和双击。
- (BOOL)isPriceAxisPoint:(CGPoint)point {
    if (!_visibleRange.length || !CGRectContainsPoint(self.bounds, point)) return NO;
    CGRect price = [self panelsInPlot:[self plotRect]].price;
    return point.x < CGRectGetMinX(price) && point.y >= CGRectGetMinY(price) && point.y < CGRectGetMaxY(price);
}

/// 命中副图上方右侧的分隔线，其他区域仍保留普通平移与读数。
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

/// 在普通图面保留单击读数的响应速度。
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    if (recognizer == _pan) _panTouchStart = [touch locationInView:self];
    if (recognizer != _resetAxisTap) return YES;
    CGPoint point = [touch locationInView:self];
    return [self isPriceAxisPoint:point] || [self panelHandleAtPoint:point] != NSNotFound;
}

/// 使用手指落下的位置命中窄手柄，避免超过识别阈值后已离开手柄区域。
- (CGPoint)startPointForPan:(UIPanGestureRecognizer *)recognizer {
    if (recognizer == _pan) return _panTouchStart;
    CGPoint location = [recognizer locationInView:self], translation = [recognizer translationInView:self];
    return CGPointMake(location.x - translation.x, location.y - translation.y);
}

/// 双击主图价格刻度恢复自动缩放。
- (void)handleResetAxisTap:(UITapGestureRecognizer *)recognizer {
    NSUInteger panel = [self panelHandleAtPoint:[recognizer locationInView:self]];
    if (panel == NSNotFound) [self resetPriceRange];
    else [self setPanelHeight:0 forIndicator:JHFinancialPanelDefinitions[panel].indicator];
}

/// 图内横向拖动平移，价格轴内垂直拖动缩放。其余垂直滑动由外层容器处理。
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    if (recognizer == _longPress) {
        return _visibleRange.length > 0 && CGRectContainsPoint([self plotRect], [recognizer locationInView:self]);
    }
    if (recognizer != _pan) return [super gestureRecognizerShouldBegin:recognizer];
    CGPoint velocity = [_pan velocityInView:self];
    if (fabs(velocity.y) > fabs(velocity.x)) {
        CGPoint point = [self startPointForPan:_pan];
        return [self isPriceAxisPoint:point] || [self panelHandleAtPoint:point] != NSNotFound;
    }
    return _visibleRange.length > 0 && fabs(velocity.x) > fabs(velocity.y);
}

/// 在价格轴上保存缩放锚点，连续拖动只更新价格投影。
- (void)beginPriceAxisAdjustmentInPricePlot:(CGRect)price atPoint:(CGPoint)point {
    [self updateVisibleScaleInPlot:[self plotRect]];
    if (!isfinite(_axisMinimum) || !isfinite(_axisMaximum) || CGRectIsEmpty(price)) return;
    _adjustingPriceAxis = YES;
    _gestureAxisMinimum = _axisMinimum;
    _gestureAxisMaximum = _axisMaximum;
    _gestureAxisIsLogarithmic = _logarithmicPriceAxis;
    _gestureAxisAnchor = fmin(1, fmax(0, (CGRectGetMaxY(price) - point.y) / price.size.height));
}

/// 将累计拖动距离换成锚点两侧的轴域，不逐次积累浮点误差。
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

/// 从拖动开始时的窗口计算位移，每跨过一根即可回看相邻周期。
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

/// 拖动前读取副图真实高度，包含窄屏下对偏好高度的压缩。
- (void)setGesturePanelHeightFromIndex:(NSUInteger)index {
    JHFinancialPanels panels = [self panelsInPlot:[self plotRect]];
    _gesturePanelHeight = panels.studies[index].size.height;
}

/// 每次拖动至历史边界只请求一次，丢弃数据源切换后的回包。
- (void)requestOlderSamples {
    id<JHFinancialChartDelegate> delegate = _delegate;
    NSDate *date = [self sampleAtIndex:0].date;
    if (_requestedHistoryThisPan || _historyRequest || !_hasMoreHistory || !date ||
        ![delegate respondsToSelector:@selector(financialChart:loadHistoryBeforeDate:completion:)]) return;
    _requestedHistoryThisPan = YES;
    NSObject *request = [NSObject new];
    _historyRequest = request;
    __weak JHFinancialChart *weakSelf = self;
    [delegate financialChart:self loadHistoryBeforeDate:date completion:^(NSArray<JHFinancialSample *> *samples, BOOL hasMore) {
        NSArray<JHFinancialSample *> *page = [samples copy];
        dispatch_block_t apply = ^{
            JHFinancialChart *chart = weakSelf;
            if (!chart || chart.historyRequest != request) return;
            chart.historyRequest = nil;
            if (!page || chart.hasPendingSamples) return;
            NSUInteger inserted = [chart prependSamples:page];
            // 应用可能已前插同一页。此时最早日期已经推进，可以继续请求。
            NSDate *oldest = [chart sampleAtIndex:0].date;
            BOOL advanced = oldest && [oldest compare:date] == NSOrderedAscending;
            chart.hasMoreHistory = hasMore && page.count > 0 && (inserted > 0 || advanced);
        };
        if (NSThread.isMainThread) apply();
        else dispatch_async(dispatch_get_main_queue(), apply);
    }];
}

/// 捏合前后的指间位置使用同一索引，缩放保持当前焦点。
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

/// 手势滑到最新端时自动切回跟随状态，未移动到另一根时跳过重复定标。
- (void)moveViewportTo:(double)proposed length:(NSUInteger)length {
    if (!_renderedSamples.count) return;
    length = MIN(_renderedSamples.count, MAX(1, length));
    NSUInteger limit = _renderedSamples.count - length;
    NSUInteger start = (NSUInteger)MIN(limit, MAX(0, round(proposed)));
    if (_visibleRange.location == start && _visibleRange.length == length) return;
    self.visibleRange = NSMakeRange(start == limit ? NSNotFound : start, length);
}

/// 无论是蜡烛还是 OHLC 标记，价格均以同一函数投影。
- (CGFloat)priceY:(double)price plot:(CGRect)plot {
    return JHFinancialY(_logarithmicPriceAxis ? log(price) : price, _axisMinimum, _axisMaximum, plot);
}

/// 绘制一根或一组蜡烛，成交量与价格共用横向中心。
- (void)drawBar:(JHFinancialBar)bar atX:(CGFloat)x halfWidth:(CGFloat)halfWidth
             price:(CGRect)price volume:(CGRect)volume context:(CGContextRef)context {
    UIColor *color = bar.close > bar.open ? _risingColor : (bar.close < bar.open ? _fallingColor : _flatColor);
    CGFloat open = [self priceY:bar.open plot:price], close = [self priceY:bar.close plot:price];
    CGFloat high = [self priceY:bar.high plot:price], low = [self priceY:bar.low plot:price];
    CGFloat top = CGRectGetMinY(price), bottom = CGRectGetMaxY(price);
    if (!_fixedPriceRange || (low >= top && high <= bottom)) {
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, 1.1);
        JHFinancialStroke(context, x, _fixedPriceRange ? MIN(low, bottom) : low,
                          x, _fixedPriceRange ? MAX(high, top) : high);
        if (_style == JHFinancialChartStyleOHLC) {
            if (!_fixedPriceRange || (open >= top && open <= bottom)) JHFinancialStroke(context, x - halfWidth, open, x, open);
            if (!_fixedPriceRange || (close >= top && close <= bottom)) JHFinancialStroke(context, x, close, x + halfWidth, close);
        }
        CGContextStrokePath(context);
        if (_style == JHFinancialChartStyleCandlestick) {
            CGContextSetFillColorWithColor(context, color.CGColor);
            CGFloat height = MAX(1.2, fabs(close - open));
            CGRect body = CGRectMake(x - halfWidth, (open + close - height) / 2, 2 * halfWidth, height);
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

/// 主图和副图只绘制当前窗口，公用每根蜡烛的横向槽位。
- (void)drawRect:(CGRect)rect {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || CGRectIsEmpty(plot)) return;
    [self updateVisibleScaleInPlot:plot];
    if (!isfinite(_automaticPriceMinimum)) return;
    JHFinancialPanels panels = [self panelsInPlot:plot];
    self.chartOrigin = CGPointMake(plot.origin.x, CGRectGetMaxY(plot));
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat slotWidth = [self dataWidthInPlot:plot] / _visibleRange.length;
    NSUInteger stride = [self strideForPlot:plot];
    // 极密集视口合并更多样本，减少昂贵的折返描边，仍保留每格极值和断点。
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
    [self drawAxesInPlot:plot price:panels.price volume:panels.volume slotWidth:slotWidth context:context];
    if (_showsLatestPrice && NSMaxRange(_visibleRange) == _renderedSamples.count) {
        [self drawLatestPriceInPlot:panels.price context:context];
    }
}

/// 在副图右上角绘制可拖动调高的短线。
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

/// 各条均线与指标使用固定颜色，避免在每帧分配配色对象。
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

/// 价格与成交量均线沿用各自的轴域。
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

/// 按原始时间顺序将一个连续区间的极值加入指标线。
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

/// 仅拆开包含断点的密集分组，有效值连续的分组继续复用极值摘要。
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
                // 同一数值的短趋势也要有长度，不能只留下一个路径起点。
                if (run.lowIndex == run.highIndex) run.highIndex = cursor - 1;
                JHFinancialAppendIndicatorExtrema(context, run, connecting, start, plot, slotWidth, minimum, maximum, logarithmic);
                connecting = YES;
            }
        }
    }
    CGContextStrokePath(context);
}

/// 上下轨用共享横坐标填充；缺失窗口处分段，缩小后仍保留带宽的极值。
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

/// Supertrend 的上下趋势分开描边，切换时断线并使用涨跌色。
- (UIColor *)colorForOverlay:(const JHFinancialOverlay *)overlay {
    if (overlay->line == JHFinancialLineTrendUp) return _risingColor;
    if (overlay->line == JHFinancialLineTrendDown) return _fallingColor;
    return JHFinancialSeriesColor(overlay->color);
}

/// 主图指标共用价格轴和每根蜡烛的横向槽位。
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

/// MACD 柱以零为中心。每组摘要同时保留正、负峰值。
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

/// 画一条参考线和对应的副图轴标签。
- (void)drawIndicatorGuide:(double)value minimum:(double)minimum maximum:(double)maximum
                    inPlot:(CGRect)plot context:(CGContextRef)context {
    CGFloat y = CGRectGetMaxY(plot) - JHFinancialFraction(value, minimum, maximum) * plot.size.height;
    [self drawLineWithContext:context andStarPoint:CGPointMake(CGRectGetMinX(plot), y)
                  andEndPoint:CGPointMake(CGRectGetMaxX(plot), y) andIsDottedLine:YES andColor:self.xAndYLineColor];
    CGFloat labelHeight = ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight);
    if (y - CGRectGetMinY(plot) >= labelHeight / 2 && CGRectGetMaxY(plot) - y >= labelHeight / 2)
        [self drawAxisLabel:[NSString stringWithFormat:@"%.4g", value] x:CGRectGetMinX(plot) y:y context:context];
}

/// 不同指标用各自的轴域，共享交互时间轴。KDJ 保留越过 0/100 的 J 值。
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

/// 报价标签与最新收盘共享价格轴位置，浏览早于最新的窗口时不占用图面。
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

/// 从可见日期中取少量均匀标签，并显示两个面板各自的数值轴。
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

/// 价格精度只作用于价格轴、最新价和 OHLC，成交量及指标保持各自格式。
- (NSString *)priceText:(double)value significantDigits:(int)digits {
    if (_priceDecimalPlaces < 0) return [NSString stringWithFormat:@"%.*g", digits, value];
    return [NSString stringWithFormat:@"%.*f", (int)_priceDecimalPlaces, value];
}

/// 数值标签与对应的轴坐标保持一致。
- (void)drawAxisLabel:(NSString *)text x:(CGFloat)x y:(CGFloat)y context:(CGContextRef)context {
    CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
    [self drawText:text andContext:context atPoint:CGPointMake(x - size.width - 4, y - size.height / 2)
         WithColor:self.xAndYLineColor andFontSize:self.yDescTextFontSize];
}

/// 价格与日期标签共享相同的填充和字号。
- (void)drawBadge:(NSString *)text rect:(CGRect)rect color:(UIColor *)color context:(CGContextRef)context {
    if (rect.size.width <= 4 || CGRectIsEmpty(rect)) return;
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillRect(context, rect);
    [self drawText:text context:context atPoint:CGRectInset(rect, 2, 0) WithColor:UIColor.whiteColor
              font:[UIFont systemFontOfSize:self.yDescTextFontSize]];
}

/// 在各副图上方绘制选中周期的均线数值，未选中时显示窗口末根。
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

/// 指标副图在对应面板上方显示数值，包括尚未形成完整窗口时的占位。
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

/// 价格叠加指标使用额外图例行，不挤占蜡烛或十字线的文字区域。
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

/// 动态读数使用独立的透明视图，跟手时不扫描可见数据或重画各面板。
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

/// 共享可见时间窗口和价格投影，标注不影响自动价格域。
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

/// 只访问当前日期范围内的标记，并且每种样式、每个可见蜡烛分组最多画一个。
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

/// 买卖标记以尖端指向原始价格，事件标记使用菱形。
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

/// 标签使用图内边界，避免窄屏或手动轴域时占用副图。
- (void)drawAnnotationLabel:(NSString *)text atPoint:(CGPoint)point pricePlot:(CGRect)plot color:(UIColor *)color {
    UIFont *font = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGFloat height = MIN(plot.size.height, ceil(font.lineHeight) + 3);
    CGFloat width = MIN(plot.size.width, ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width) + 6);
    CGFloat x = fmax(CGRectGetMinX(plot), fmin(point.x - width, CGRectGetMaxX(plot) - width));
    CGFloat y = fmax(CGRectGetMinY(plot), fmin(point.y - height / 2, CGRectGetMaxY(plot) - height));
    [self drawBadge:text rect:CGRectMake(x, y, width, height) color:color context:UIGraphicsGetCurrentContext()];
}

/// 十字线贯穿所有面板，横线标明选中周期的收盘价。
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


/// 数据或视口改变后，延迟重建无障碍图表并同步已选蜡烛的读数。
- (void)refreshFinancialAccessibility {
    [self invalidateChartAccessibility];
    [self updateSpokenCandle];
}

/// VoiceOver 提示保留原始开高低收，独立于价格轴显示模式。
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

/// 从较早的可见记录起逐根浏览。
- (void)accessibilityIncrement { [self browseCandle:1]; }

/// 从最新的可见记录起反向浏览。
- (void)accessibilityDecrement { [self browseCandle:-1]; }

/// 调用与触摸相同的选中入口。
- (void)browseCandle:(NSInteger)direction {
    if (!_visibleRange.length) return;
    NSInteger first = _visibleRange.location, last = NSMaxRange(_visibleRange) - 1;
    NSInteger target = _selectedSampleIndex == NSNotFound ? (direction > 0 ? first : last)
        : MAX(first, MIN(last, (NSInteger)_selectedSampleIndex + direction));
    [self selectSampleAtIndex:(NSUInteger)target];
}

/// 为音频图表提供可见范围的收盘价时间序列。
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

@end
