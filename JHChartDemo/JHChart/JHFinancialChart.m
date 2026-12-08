#import "JHFinancialChart.h"

@implementation JHFinancialSample

/// 保存不可变的行情采样，非法价格区间不进入图表。
- (instancetype)initWithDate:(NSDate *)date open:(double)open high:(double)high low:(double)low
                        close:(double)close volume:(double)volume {
    if (!date || !isfinite(open) || !isfinite(high) || !isfinite(low) || !isfinite(close) || !isfinite(volume) ||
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

typedef struct {
    double open, high, low, close, volume;
} JHFinancialBar;

/// 蜡烛窄到无法分辨时按显示宽度合并。保留首开末收、最高最低和单根成交量峰值。
static JHFinancialBar JHFinancialBarInRange(NSArray *samples, NSRange range) {
    JHFinancialBar bar = {NAN, -INFINITY, INFINITY, NAN, 0};
    for (NSUInteger i = range.location; i < NSMaxRange(range); i++) {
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

typedef struct {
    double sum;
    double correction;
    NSUInteger count;
} JHFinancialAverageWindow;

/// 先按周期缩放，再用补偿求和减少滚动加减产生的误差和溢出。
static void JHFinancialSum(JHFinancialAverageWindow *window, double value) {
    double sum = window->sum + value;
    if (fabs(window->sum) >= fabs(value)) {
        window->correction += (window->sum - sum) + value;
    } else {
        window->correction += (value - sum) + window->sum;
    }
    window->sum = sum;
}

/// 每条均线以连续 double 缓存数值，末根更新只写末尾。
@interface JHFinancialAverage : NSObject
@property (nonatomic) NSUInteger period;
@property (nonatomic) BOOL volume;
@property (nonatomic, strong) NSMutableData *values;
@property (nonatomic) JHFinancialAverageWindow tail;
- (void)rebuildPrefix:(NSUInteger)end samples:(NSArray *)samples;
- (void)updateTailWithSamples:(NSArray *)samples replacing:(nullable JHFinancialSample *)previous;
- (void)prependCount:(NSUInteger)count samples:(NSArray *)samples;
@end

@implementation JHFinancialAverage

/// 将移入、移出的样本计入同一个完整周期。
- (void)applySample:(JHFinancialSample *)sample adding:(BOOL)adding toWindow:(JHFinancialAverageWindow *)window {
    if (!sample) return;
    double value = (_volume ? sample.volume : sample.close) * (0.5 / _period);
    JHFinancialSum(window, adding ? value : -value);
    if (adding) window->count++; else window->count--;
}

/// 缺少完整周期时留空，已缩放的平均值还原后保持有限。
- (double)averageForWindow:(JHFinancialAverageWindow)window {
    if (window.count != _period) return NAN;
    return 2 * fmax(-DBL_MAX * 0.5, fmin(DBL_MAX * 0.5, window.sum + window.correction));
}

/// 初次计算全序列，或仅重算前插历史后受影响的前缀。
- (void)rebuildPrefix:(NSUInteger)end samples:(NSArray *)samples {
    _values.length = samples.count * sizeof(double);
    double *values = _values.mutableBytes;
    JHFinancialAverageWindow window = {0};
    for (NSUInteger i = 0; i < end; i++) {
        if (i >= _period) [self applySample:JHFinancialSampleAt(samples, i - _period) adding:NO toWindow:&window];
        [self applySample:JHFinancialSampleAt(samples, i) adding:YES toWindow:&window];
        values[i] = [self averageForWindow:window];
    }
    if (end == samples.count) _tail = window;
}

/// 同周期替换末根，或移走过期值后把新样本计入滚动窗口。
- (void)updateTailWithSamples:(NSArray *)samples replacing:(JHFinancialSample *)previous {
    NSUInteger index = samples.count - 1;
    JHFinancialSample *outgoing = previous ?: (index >= _period ? JHFinancialSampleAt(samples, index - _period) : nil);
    [self applySample:outgoing adding:NO toWindow:&_tail];
    [self applySample:JHFinancialSampleAt(samples, index) adding:YES toWindow:&_tail];
    if (!previous) _values.length += sizeof(double);
    ((double *)_values.mutableBytes)[index] = [self averageForWindow:_tail];
}

/// 既有完整窗口的值随索引平移，只补算新页及最早的 period - 1 个旧点。
- (void)prependCount:(NSUInteger)count samples:(NSArray *)samples {
    NSUInteger length = _values.length;
    _values.length = samples.count * sizeof(double);
    void *bytes = _values.mutableBytes;
    memmove((uint8_t *)bytes + count * sizeof(double), bytes, length);
    [self rebuildPrefix:count + MIN(samples.count - count, _period - 1) samples:samples];
}

@end

@interface JHFinancialChart () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) NSMutableArray<JHFinancialSample *> *renderedSamples;
@property (nonatomic, copy) NSArray<JHFinancialSample *> *pendingSamples;
@property (nonatomic) BOOL hasPendingSamples;
@property (nonatomic) BOOL showingSamples;
@property (nonatomic) BOOL needsScale;
@property (nonatomic, copy) NSArray<JHFinancialAverage *> *priceAverages;
@property (nonatomic, copy) NSArray<JHFinancialAverage *> *volumeAverages;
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
@property (nonatomic) double volumeMaximum;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@property (nonatomic, strong) UIPinchGestureRecognizer *pinch;
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@end

@implementation JHFinancialChart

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

/// 用固定的默认可见数量控制绘图负担，支持水平拖动、双指缩放与单击查值。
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
    _gesturesEnabled = YES;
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

/// 过滤无效周期，保持配置顺序并复用每条均线的滚动状态。
- (NSArray<JHFinancialAverage *> *)averagesForPeriods:(NSArray<NSNumber *> *)periods volume:(BOOL)volume {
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
        average.values = [NSMutableData data];
        [average rebuildPrefix:_renderedSamples.count samples:_renderedSamples];
        [averages addObject:average];
    }
    return averages;
}

/// 只在主图均线配置实际变化时重建对应缓存。
- (void)setPriceMovingAveragePeriods:(NSArray<NSNumber *> *)periods {
    if ([_priceMovingAveragePeriods isEqualToArray:periods]) return;
    _priceMovingAveragePeriods = [periods copy] ?: @[];
    _priceAverages = [self averagesForPeriods:_priceMovingAveragePeriods volume:NO];
    _needsScale = YES;
    [self setNeedsDisplay];
}

/// 成交量均线可独立于价格均线配置。
- (void)setVolumeMovingAveragePeriods:(NSArray<NSNumber *> *)periods {
    if ([_volumeMovingAveragePeriods isEqualToArray:periods]) return;
    _volumeMovingAveragePeriods = [periods copy] ?: @[];
    _volumeAverages = [self averagesForPeriods:_volumeMovingAveragePeriods volume:YES];
    _needsScale = YES;
    [self setNeedsDisplay];
}

/// 关闭内置手势时仍可通过 visibleRange 和 selectSampleAtIndex: 控制图表。
- (void)setGesturesEnabled:(BOOL)gesturesEnabled {
    _gesturesEnabled = gesturesEnabled;
    _pan.enabled = gesturesEnabled;
    _pinch.enabled = gesturesEnabled;
    _tap.enabled = gesturesEnabled;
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
        for (JHFinancialAverage *average in _priceAverages) [average rebuildPrefix:_renderedSamples.count samples:_renderedSamples];
        for (JHFinancialAverage *average in _volumeAverages) [average rebuildPrefix:_renderedSamples.count samples:_renderedSamples];
        NSDate *currentDate = [self sampleAtIndex:_selectedSampleIndex].date;
        if (!currentDate || ![currentDate isEqualToDate:selectionDate]) _selectedSampleIndex = NSNotFound;
    }
    _showingSamples = YES;
    [self setVisibleRange:_requestedRange];
}

/// 切换周期后重置选中、历史请求以及当前手势起点。
- (void)resetWithSamples:(NSArray<JHFinancialSample *> *)samples {
    self.samples = samples;
    _requestedRange = NSMakeRange(NSNotFound, 60);
    _gestureStartRange = NSMakeRange(0, 0);
    _panning = NO;
    _selectedSampleIndex = NSNotFound;
    _hasMoreHistory = YES;
    [self showAnimation];
}

/// 末根按时间就地更新；浏览历史时跳过无关的重绘。
- (BOOL)upsertSample:(JHFinancialSample *)sample {
    if (!sample || !_showingSamples || _hasPendingSamples) return NO;
    NSUInteger count = _renderedSamples.count;
    JHFinancialSample *last = count ? [self sampleAtIndex:count - 1] : nil;
    NSComparisonResult order = last ? [sample.date compare:last.date] : NSOrderedDescending;
    if (count && (!last || order == NSOrderedAscending)) return NO;
    if (!_renderedSamples) _renderedSamples = [NSMutableArray array];
    JHFinancialSample *previous = order == NSOrderedSame ? last : nil;
    if (previous) _renderedSamples[count - 1] = sample;
    else [_renderedSamples addObject:sample];
    for (JHFinancialAverage *average in _priceAverages) [average updateTailWithSamples:_renderedSamples replacing:previous];
    for (JHFinancialAverage *average in _volumeAverages) [average updateTailWithSamples:_renderedSamples replacing:previous];
    NSRange next = JHFinancialWindow(_requestedRange, _renderedSamples.count);
    if (!NSEqualRanges(next, _visibleRange) || NSMaxRange(next) == _renderedSamples.count) {
        [self setVisibleRange:_requestedRange];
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
    for (JHFinancialAverage *average in _priceAverages) [average prependCount:count samples:_renderedSamples];
    for (JHFinancialAverage *average in _volumeAverages) [average prependCount:count samples:_renderedSamples];
    if (_selectedSampleIndex != NSNotFound) _selectedSampleIndex += count;
    if (_panning) _panOrigin = _visibleRange.location + count + _panShift;
    _pinchAnchor += count;
    NSUInteger location = _requestedRange.location == NSNotFound ? NSNotFound : _visibleRange.location + count;
    [self setVisibleRange:NSMakeRange(location, _visibleRange.length)];
    return count;
}

/// 回到右端并保留放大或缩小后的窗口大小。
- (void)scrollToLatest {
    [self setVisibleRange:NSMakeRange(NSNotFound, _requestedRange.length)];
}

/// 先更新交互可见窗口，连续行情更新的轴域计算延迟到下一次绘制。
- (void)setVisibleRange:(NSRange)visibleRange {
    _requestedRange = visibleRange;
    _visibleRange = JHFinancialWindow(visibleRange, _showingSamples ? _renderedSamples.count : 0);
    if (!NSLocationInRange(_selectedSampleIndex, _visibleRange)) _selectedSampleIndex = NSNotFound;
    _needsScale = YES;
    [self setNeedsDisplay];
}

/// 仅扫描可见窗口，将有值的均线也计入轴域。
- (void)updateVisibleScale {
    if (!_needsScale) return;
    _needsScale = NO;
    double minimum = INFINITY, maximum = -INFINITY;
    _volumeMaximum = 0;
    for (NSUInteger i = _visibleRange.location; i < NSMaxRange(_visibleRange); i++) {
        JHFinancialSample *sample = [self sampleAtIndex:i];
        if (!sample) continue;
        minimum = fmin(minimum, sample.low);
        maximum = fmax(maximum, sample.high);
        _volumeMaximum = fmax(_volumeMaximum, sample.volume);
    }
    for (JHFinancialAverage *average in _priceAverages) {
        const double *values = average.values.bytes;
        for (NSUInteger i = _visibleRange.location; i < NSMaxRange(_visibleRange); i++) {
            minimum = fmin(minimum, values[i]);
            maximum = fmax(maximum, values[i]);
        }
    }
    for (JHFinancialAverage *average in _volumeAverages) {
        const double *values = average.values.bytes;
        for (NSUInteger i = _visibleRange.location; i < NSMaxRange(_visibleRange); i++) {
            _volumeMaximum = fmax(_volumeMaximum, values[i]);
        }
    }
    if (minimum == maximum) {
        double pad = fmax(0.01, fabs(minimum) * 0.025);
        maximum = fmin(DBL_MAX, maximum + pad);
        minimum = fmax(-DBL_MAX, minimum - pad);
    }
    _priceMinimum = minimum;
    _priceMaximum = maximum;
}

/// 清空画面与选中，保留输入和请求的窗口。
- (void)clear {
    _showingSamples = NO;
    _historyRequest = nil;
    _panning = NO;
    _visibleRange = NSMakeRange(0, 0);
    _selectedSampleIndex = NSNotFound;
    [self setNeedsDisplay];
}

/// 可见范围内的原始索引是十字光标唯一的数据来源。
- (void)selectSampleAtIndex:(NSUInteger)index {
    JHFinancialSample *sample = NSLocationInRange(index, _visibleRange) ? [self sampleAtIndex:index] : nil;
    NSUInteger selection = sample ? index : NSNotFound;
    if (selection == _selectedSampleIndex) return;
    _selectedSampleIndex = selection;
    [self setNeedsDisplay];
    if (sample && [_delegate respondsToSelector:@selector(financialChart:didSelectSample:index:)]) {
        [_delegate financialChart:self didSelectSample:sample index:selection];
    }
}

/// 价格和成交量共用同一个横轴矩形。
- (CGRect)plotRect {
    CGRect bounds = self.bounds;
    UIEdgeInsets insets = self.contentInsets;
    if (_showsLatestPrice) insets.right = MAX(insets.right, MIN(64, bounds.size.width * 0.25));
    return CGRectMake(bounds.origin.x + insets.left, bounds.origin.y + insets.top,
                      MAX(0, bounds.size.width - insets.left - insets.right),
                      MAX(0, bounds.size.height - insets.top - insets.bottom));
}

/// 通过横向位置定位实际采样，下方成交量也能选中同一根行情。
- (void)selectSampleAtPoint:(CGPoint)point {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || !CGRectContainsPoint(plot, point) || point.x >= CGRectGetMaxX(plot)) {
        [self selectSampleAtIndex:NSNotFound];
        return;
    }
    double relative = (point.x - plot.origin.x) / plot.size.width;
    NSUInteger offset = MIN(_visibleRange.length - 1, (NSUInteger)(relative * _visibleRange.length));
    [self selectSampleAtIndex:_visibleRange.location + offset];
}

/// 单击图面查询价格和成交量。
- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    [self selectSampleAtPoint:[recognizer locationInView:self]];
}

/// 垂直滑动保留给外层滚动容器。
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    CGPoint velocity = [_pan velocityInView:self];
    return _visibleRange.length > 0 && fabs(velocity.x) > fabs(velocity.y);
}

/// 从拖动开始时的窗口计算位移，每跨过一根即可回看相邻周期。
- (void)handlePan:(UIPanGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateBegan) {
        _gestureStartRange = _visibleRange;
        _panning = YES;
        _panOrigin = _visibleRange.location;
        _panShift = 0;
        _requestedHistoryThisPan = NO;
        return;
    }
    if (recognizer.state != UIGestureRecognizerStateChanged) {
        _panning = NO;
        return;
    }
    CGFloat width = [self plotRect].size.width;
    if (!_panning || width <= 0 || !_gestureStartRange.length) return;
    _panShift = [recognizer translationInView:self].x * _gestureStartRange.length / width;
    [self moveViewportTo:_panOrigin - _panShift length:_gestureStartRange.length];
    if (_panShift > 0 && _visibleRange.location == 0) [self requestOlderSamples];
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
            chart.hasMoreHistory = hasMore && inserted > 0;
        };
        if (NSThread.isMainThread) apply();
        else dispatch_async(dispatch_get_main_queue(), apply);
    }];
}

/// 捏合前后的指间位置使用同一索引，缩放保持当前焦点。
- (void)handlePinch:(UIPinchGestureRecognizer *)recognizer {
    CGRect plot = [self plotRect];
    if (plot.size.width <= 0 || !_visibleRange.length) return;
    double fraction = MIN(1, MAX(0, ([recognizer locationInView:self].x - plot.origin.x) / plot.size.width));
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
    return CGRectGetMaxY(plot) - JHFinancialFraction(price, _priceMinimum, _priceMaximum) * plot.size.height;
}

/// 绘制一根或一组蜡烛，成交量与价格共用横向中心。
- (void)drawBar:(JHFinancialBar)bar atX:(CGFloat)x halfWidth:(CGFloat)halfWidth
             price:(CGRect)price volume:(CGRect)volume context:(CGContextRef)context {
    UIColor *color = bar.close > bar.open ? _risingColor : (bar.close < bar.open ? _fallingColor : _flatColor);
    CGFloat open = [self priceY:bar.open plot:price], close = [self priceY:bar.close plot:price];
    CGFloat high = [self priceY:bar.high plot:price], low = [self priceY:bar.low plot:price];
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.1);
    JHFinancialStroke(context, x, low, x, high);
    if (_style == JHFinancialChartStyleOHLC) {
        JHFinancialStroke(context, x - halfWidth, open, x, open);
        JHFinancialStroke(context, x, close, x + halfWidth, close);
    }
    CGContextStrokePath(context);
    if (_style == JHFinancialChartStyleCandlestick) {
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGFloat height = MAX(1.2, fabs(close - open));
        CGContextFillRect(context, CGRectMake(x - halfWidth, (open + close - height) / 2, 2 * halfWidth, height));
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

/// 只绘制当前窗口。两个面板保持相同的交易周期位置和缩放比例。
- (void)drawRect:(CGRect)rect {
    CGRect plot = [self plotRect];
    if (!_visibleRange.length || CGRectIsEmpty(plot)) return;
    [self updateVisibleScale];
    if (!isfinite(_priceMinimum)) return;
    CGFloat volumeHeight = _showsVolume ? plot.size.height * 0.24 : 0;
    CGRect volume = CGRectMake(plot.origin.x, CGRectGetMaxY(plot) - volumeHeight, plot.size.width, volumeHeight);
    CGRect price = plot;
    if (_showsVolume) price.size.height = MAX(0, price.size.height - volumeHeight - 10);
    self.chartOrigin = CGPointMake(plot.origin.x, CGRectGetMaxY(plot));
    if (CGRectIsEmpty(price)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat slotWidth = plot.size.width / _visibleRange.length;
    NSUInteger stride = (NSUInteger)MIN(_visibleRange.length, MAX(1, ceil(1.2 / slotWidth)));
    for (NSUInteger i = 0; i < _visibleRange.length; i += stride) {
        NSUInteger count = MIN(stride, _visibleRange.length - i);
        JHFinancialBar bar = JHFinancialBarInRange(_renderedSamples, NSMakeRange(_visibleRange.location + i, count));
        if (!isfinite(bar.open)) continue;
        CGFloat x = plot.origin.x + (i + count * 0.5) * slotWidth;
        [self drawBar:bar atX:x halfWidth:MIN(10, count * slotWidth * 0.33) price:price volume:volume context:context];
    }
    [self drawAverages:_priceAverages inPlot:price slotWidth:slotWidth stride:stride context:context];
    if (!CGRectIsEmpty(volume) && _volumeMaximum > 0) {
        [self drawAverages:_volumeAverages inPlot:volume slotWidth:slotWidth stride:stride context:context];
    }
    [self drawAxesInPlot:plot price:price volume:volume slotWidth:slotWidth context:context];
    if (_selectedSampleIndex != NSNotFound) [self drawCrosshairInPlot:plot price:price slotWidth:slotWidth context:context];
    if (_showsLatestPrice && NSMaxRange(_visibleRange) == _renderedSamples.count) [self drawLatestPriceInPlot:price context:context];
}

/// 每条均线使用一次描边。密集时按原始时间顺序连接每组的最小和最大值。
- (void)drawAverages:(NSArray<JHFinancialAverage *> *)averages inPlot:(CGRect)plot
           slotWidth:(CGFloat)slotWidth stride:(NSUInteger)stride context:(CGContextRef)context {
    if (!averages.count) return;
    NSArray<UIColor *> *colors = @[
        [UIColor colorWithRed:0.68 green:0.39 blue:0.04 alpha:1],
        [UIColor colorWithRed:0.68 green:0.22 blue:0.52 alpha:1],
        [UIColor colorWithRed:0.34 green:0.35 blue:0.73 alpha:1]
    ];
    CGFloat labelX = CGRectGetMinX(plot);
    CGFloat fontSize = self.xDescTextFontSize;
    NSUInteger end = NSMaxRange(_visibleRange);
    NSUInteger legendIndex = _selectedSampleIndex == NSNotFound ? end - 1 : _selectedSampleIndex;
    CGContextSaveGState(context);
    CGContextSetLineWidth(context, 1.15);
    for (NSUInteger index = 0; index < averages.count; index++) {
        JHFinancialAverage *average = averages[index];
        UIColor *color = colors[index % colors.count];
        const double *values = average.values.bytes;
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        BOOL hasPrevious = NO;
        for (NSUInteger i = _visibleRange.location; i < end; i += stride) {
            NSUInteger minimum = NSNotFound, maximum = NSNotFound;
            NSUInteger bucketEnd = i + MIN(stride, end - i);
            for (NSUInteger j = i; j < bucketEnd; j++) {
                double value = values[j];
                if (!isfinite(value)) continue;
                if (minimum == NSNotFound || value < values[minimum]) minimum = j;
                if (maximum == NSNotFound || value > values[maximum]) maximum = j;
            }
            if (minimum == NSNotFound) {
                hasPrevious = NO;
                continue;
            }
            NSUInteger positions[] = {MIN(minimum, maximum), MAX(minimum, maximum)};
            NSUInteger points = minimum == maximum ? 1 : 2;
            for (NSUInteger p = 0; p < points; p++) {
                NSUInteger j = positions[p];
                double value = values[j];
                CGFloat x = plot.origin.x + (j - _visibleRange.location + 0.5) * slotWidth;
                CGFloat y = average.volume ? CGRectGetMaxY(plot) - (value / _volumeMaximum) * plot.size.height
                                           : [self priceY:value plot:plot];
                if (hasPrevious) CGContextAddLineToPoint(context, x, y);
                else CGContextMoveToPoint(context, x, y);
                hasPrevious = YES;
            }
        }
        CGContextStrokePath(context);
        if (!isfinite(values[legendIndex])) continue;
        NSString *label = [NSString stringWithFormat:@"MA%lu %.5g", (unsigned long)average.period, values[legendIndex]];
        CGFloat width = [self sizeOfStringWithMaxSize:plot.size textFont:fontSize aimString:label].width;
        if (labelX + width > CGRectGetMaxX(plot)) continue;
        [self drawText:label andContext:context atPoint:CGPointMake(labelX, MAX(0, CGRectGetMinY(plot) - fontSize - 2))
             WithColor:color andFontSize:fontSize];
        labelX += width + 8;
    }
    CGContextRestoreGState(context);
}

/// 报价标签与最新收盘共享价格轴位置，浏览早于最新的窗口时不占用图面。
- (void)drawLatestPriceInPlot:(CGRect)plot context:(CGContextRef)context {
    JHFinancialSample *last = [self sampleAtIndex:_renderedSamples.count - 1];
    if (!last) return;
    UIColor *color = last.close > last.open ? _risingColor : (last.close < last.open ? _fallingColor : _flatColor);
    CGFloat y = [self priceY:last.close plot:plot];
    CGFloat x = CGRectGetMaxX(plot);
    [self drawLineWithContext:context andStarPoint:CGPointMake(plot.origin.x, y) andEndPoint:CGPointMake(x, y)
                 andIsDottedLine:YES andColor:color];
    CGFloat width = CGRectGetMaxX(self.bounds) - x;
    CGFloat fontSize = self.yDescTextFontSize;
    CGFloat height = ceil([UIFont systemFontOfSize:fontSize].lineHeight) + 4;
    CGRect badge = CGRectMake(x, y - height / 2, width, height);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillRect(context, badge);
    [self drawText:[NSString stringWithFormat:@"%.8g", last.close] context:context atPoint:CGRectInset(badge, 2, 0)
         WithColor:UIColor.whiteColor font:[UIFont systemFontOfSize:fontSize]];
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
        double priceValue = _priceMinimum * (1 - fraction) + _priceMaximum * fraction;
        [self drawYLabel:priceValue x:plot.origin.x y:CGRectGetMaxY(price) - price.size.height * fraction context:context];
    }
    if (!CGRectIsEmpty(volume) && _volumeMaximum > 0) {
        [self drawYLabel:_volumeMaximum x:volume.origin.x y:volume.origin.y context:context];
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

/// 数值标签与对应的轴坐标保持一致。
- (void)drawYLabel:(double)value x:(CGFloat)x y:(CGFloat)y context:(CGContextRef)context {
    NSString *text = [NSString stringWithFormat:@"%.5g", value];
    CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
    [self drawText:text andContext:context atPoint:CGPointMake(x - size.width - 4, y - size.height / 2)
         WithColor:self.xAndYLineColor andFontSize:self.yDescTextFontSize];
}

/// 十字线贯穿两个面板，横线标明选中周期的收盘价。
- (void)drawCrosshairInPlot:(CGRect)plot price:(CGRect)price slotWidth:(CGFloat)slotWidth context:(CGContextRef)context {
    JHFinancialSample *sample = [self sampleAtIndex:_selectedSampleIndex];
    if (!sample) return;
    CGFloat x = plot.origin.x + (_selectedSampleIndex - _visibleRange.location + 0.5) * slotWidth;
    CGFloat y = [self priceY:sample.close plot:price];
    UIColor *color = self.xAndYLineColor;
    [self drawLineWithContext:context andStarPoint:CGPointMake(x, plot.origin.y) andEndPoint:CGPointMake(x, CGRectGetMaxY(plot))
             andIsDottedLine:YES andColor:color];
    [self drawLineWithContext:context andStarPoint:CGPointMake(plot.origin.x, y) andEndPoint:CGPointMake(CGRectGetMaxX(plot), y)
             andIsDottedLine:YES andColor:color];
    NSString *detail = [NSString stringWithFormat:@"%@  O %.5g  H %.5g  L %.5g  C %.5g  V %.5g",
                        [_dateFormatter stringFromDate:sample.date], sample.open, sample.high, sample.low, sample.close, sample.volume];
    CGRect label = CGRectMake(CGRectGetMinX(self.bounds) + 4, CGRectGetMinY(self.bounds) + 2,
                              MAX(0, CGRectGetWidth(self.bounds) - 8), MAX(0, self.contentInsets.top - 2));
    [self drawText:detail context:context atPoint:label WithColor:color font:[UIFont systemFontOfSize:self.xDescTextFontSize]];
}

@end
