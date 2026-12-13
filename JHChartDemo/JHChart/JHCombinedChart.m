#import "JHCombinedChart.h"
#import "JHFinancialChart.h"
#import "JHPlotInternal.h"

@interface JHCombinedSeries ()
@property (nonatomic, copy) NSArray<NSArray *> *entries;
@property (nonatomic, copy) NSArray<NSString *> *fields;
@property (nonatomic) double minimum;
@property (nonatomic) double maximum;
@property (nonatomic) double largestArea;
@end

@implementation JHCombinedSeries

/// Freeze numerical data at the series boundary. Keep invalid and absent values as empty export cells.
+ (instancetype)seriesWithType:(JHCombinedSeriesType)type title:(NSString *)title values:(NSArray *)values {
    return [[self alloc] initWithType:type title:title values:values];
}

/// Capture each domain once. Filtering and resizing only need to combine the remaining series' bounds.
- (instancetype)initWithType:(JHCombinedSeriesType)type title:(NSString *)title values:(NSArray *)values {
    if ((self = [super init])) {
        _title = [title copy];
        _type = type;
        _fields = @[@"Value"];
        if (type == JHCombinedSeriesTypeBubble) _fields = @[@"Value", @"Size"];
        if (type == JHCombinedSeriesTypeCandle) _fields = @[@"Open", @"High", @"Low", @"Close"];
        _minimum = INFINITY;
        _maximum = -INFINITY;
        NSMutableArray *entries = [NSMutableArray arrayWithCapacity:values.count];
        for (id value in values) [entries addObject:[self entryForValue:value]];
        _entries = entries.copy;
    }
    return self;
}

/// Return an empty array for a gap. The empty entry still occupies its original category.
- (NSArray *)entryForValue:(id)value {
    if (_type == JHCombinedSeriesTypeCandle) {
        if (![value isKindOfClass:JHFinancialSample.class]) return @[];
        JHFinancialSample *sample = value;
        _minimum = MIN(_minimum, sample.low);
        _maximum = MAX(_maximum, sample.high);
        return @[@(sample.open), @(sample.high), @(sample.low), @(sample.close)];
    }
    NSNumber *area = nil;
    if (_type == JHCombinedSeriesTypeBubble) {
        if (![value isKindOfClass:NSArray.class] || [value count] < 2) return @[];
        area = value[1];
        if (![area isKindOfClass:NSNumber.class] || !isfinite(area.doubleValue) || area.doubleValue <= 0) return @[];
        value = value[0];
    }
    if (![value isKindOfClass:NSNumber.class] || !isfinite([value doubleValue])) return @[];
    double number = [value doubleValue];
    _minimum = MIN(_minimum, number);
    _maximum = MAX(_maximum, number);
    if (_type == JHCombinedSeriesTypeBar) {
        _minimum = MIN(_minimum, 0);
        _maximum = MAX(_maximum, 0);
    }
    if (area) {
        _largestArea = MAX(_largestArea, area.doubleValue);
        return @[value,area];
    }
    return @[value];
}
@end

/// Materialize readout strings and dictionaries only when a caller reads a mark.
@interface JHCombinedSelection : JHChartDataSelection
@property (nonatomic, strong) NSString *seriesTitle;
@property (nonatomic, strong) NSArray *fields;
@property (nonatomic, strong) NSArray *entry;
@end

@implementation JHCombinedSelection
/// The category and submitted title remain valid after the chart is cleared.
- (NSString *)title {
    return [NSString stringWithFormat:@"%@ · %@", super.title, _seriesTitle];
}

/// Keep the original sample order, including gaps.
- (NSDictionary *)readings {
    return [NSDictionary dictionaryWithObjects:_entry forKeys:_fields];
}
@end

/// Normalizing first also supports opposite finite extremes without overflowing high minus low.
typedef struct {
    CGRect plot;
    double unit, lower, upper;
    CGFloat step;
} JHCombinedScale;

/// Map a value to the common axis. Center a constant series on its only tick.
static CGFloat JHCombinedY(JHCombinedScale scale, double value) {
    double t = scale.lower == scale.upper ? 0.5 : (value / scale.unit - scale.lower) / (scale.upper - scale.lower);
    return CGRectGetMaxY(scale.plot) - t * scale.plot.size.height;
}

@interface JHCombinedChart () <JHChartSeriesVisibility>
@property (nonatomic, strong) JHChartSeriesLegend *legendScroll;
@property (nonatomic, copy) NSArray<JHCombinedSeries *> *submittedSeries;
@property (nonatomic) BOOL submittedAxes;
@property (nonatomic, strong) UIColor *submittedFallingColor;
@end

@implementation JHCombinedChart

/// Preserve canvas drawing for client subclasses that add decorations.
+ (Class)layerClass { return JHCanvasLayerClass(self, JHCombinedChart.class); }

/// Enable axes for programmatic charts.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) _showsAxes = YES;
    return self;
}

/// Use identical defaults in Interface Builder.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) _showsAxes = YES;
    return self;
}

/// Build the legend only for callers who request it.
- (UIScrollView *)seriesLegendView {
    if (!_legendScroll) {
        _legendScroll = [[JHChartSeriesLegend alloc] initWithChart:self];
        [self updateSeriesLegend];
    }
    return _legendScroll;
}

/// A pending replacement series or palette must not affect the visible legend.
- (void)updateSeriesLegend {
    if (!_legendScroll) return;
    NSMutableArray *items = [NSMutableArray arrayWithCapacity:_submittedSeries.count];
    for (NSUInteger i = 0; i < _submittedSeries.count; i++)
        [items addObject:@[_submittedSeries[i].title, [self colorAt:i]]];
    [_legendScroll updateItems:items];
}

/// Refresh legend colors once the submitted palette is available.
- (void)submitChartContent {
    [super submitChartContent];
    [self updateSeriesLegend];
}

/// Export one row per category, including hidden series and each candle's four independent fields.
- (NSArray *)snapshotRows {
    _submittedSeries = [_series copy];
    _submittedAxes = _showsAxes;
    _submittedFallingColor = _fallingColor ?: UIColor.redColor;
    NSMutableArray *header = [NSMutableArray arrayWithObject:@"Category"];
    NSUInteger count = 0;
    for (JHCombinedSeries *series in _submittedSeries) {
        count = MAX(count, series.entries.count);
        for (NSString *field in series.fields) {
            [header addObject:series.fields.count == 1 ? series.title :
                [NSString stringWithFormat:@"%@ %@", series.title, field]];
        }
    }
    NSMutableArray *rows = [NSMutableArray arrayWithObject:header.copy];
    for (NSUInteger i = 0; i < count; i++) {
        NSString *label = i < _categoryLabels.count ? [_categoryLabels[i] copy] : @(i + 1).stringValue;
        NSMutableArray *row = [NSMutableArray arrayWithObject:label];
        for (JHCombinedSeries *series in _submittedSeries) {
            NSArray *entry = i < series.entries.count ? series.entries[i] : nil;
            if (entry.count) [row addObjectsFromArray:entry];
            else for (NSUInteger j = 0; j < series.fields.count; j++) [row addObject:NSNull.null];
        }
        [rows addObject:row.copy];
    }
    return rows;
}

/// Release all projection inputs while retaining the caller's configuration.
- (void)clearChartContent {
    _submittedSeries = nil;
    _submittedFallingColor = nil;
    [super clearChartContent];
    [self updateSeriesLegend];
}

/// Keep the projection synchronized with a legend, including after assigning new unsubmitted series.
- (void)setHiddenSeriesIndexes:(NSIndexSet *)hiddenSeriesIndexes {
    if (_hiddenSeriesIndexes == hiddenSeriesIndexes || [_hiddenSeriesIndexes isEqual:hiddenSeriesIndexes]) return;
    _hiddenSeriesIndexes = [hiddenSeriesIndexes copy];
    if (!_submittedSeries.count) return;
    [self invalidatePlot];
    [self updateSeriesLegend];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventFilter
        details:@{@"source":@"series", @"hidden":@(_hiddenSeriesIndexes.count)}];
}

/// Derive one common scale and reserve a separate slot per visible bar series.
- (void)buildPlot:(CGRect)area {
    double low = INFINITY, high = -INFINITY;
    NSUInteger bars = 0;
    for (NSUInteger i = 0; i < _submittedSeries.count; i++) {
        if ([_hiddenSeriesIndexes containsIndex:i]) continue;
        JHCombinedSeries *series = _submittedSeries[i];
        low = MIN(low, series.minimum);
        high = MAX(high, series.maximum);
        if (series.type == JHCombinedSeriesTypeBar) bars++;
    }
    if (low > high) return;
    BOOL axes = _submittedAxes && area.size.width >= 100 && area.size.height >= 60;
    CGRect plot = JHChartInsetPlot(area, axes ? UIEdgeInsetsMake(12,42,22,10) : UIEdgeInsetsZero);
    CGFloat padding = MIN(8, MIN(plot.size.width, plot.size.height) * 0.1);
    plot = CGRectInset(plot, padding, padding);
    double unit = MAX(fabs(low),fabs(high));
    if (!unit) unit = 1;
    JHCombinedScale scale = {plot,unit,low / unit,high / unit,plot.size.width / (self.submittedRows.count - 1)};
    if (axes) [self drawAxes:scale minimum:low maximum:high];
    CGFloat width = scale.step * 0.72 / MAX(1u,bars);
    NSUInteger slot = 0;
    for (NSUInteger i = 0; i < _submittedSeries.count; i++) {
        if ([_hiddenSeriesIndexes containsIndex:i]) continue;
        BOOL bar = _submittedSeries[i].type == JHCombinedSeriesTypeBar;
        CGFloat shift = bar ? ((CGFloat)slot++ + 0.5 - bars * 0.5) * width : 0;
        [self plotSeriesAt:i scale:scale shift:shift barWidth:width];
    }
    if (!axes) [self cachePlotShapes];
}

/// Label a bounded number of categories and draw grid rules through the same Y transform as every mark.
- (void)drawAxes:(JHCombinedScale)scale minimum:(double)low maximum:(double)high {
    CGRect plot = scale.plot;
    NSUInteger intervals = low == high ? 0 : 4;
    for (NSUInteger i = 0; i <= intervals; i++) {
        double t = intervals ? (double)i / intervals : 0;
        double value = low * (1 - t) + high * t;
        CGFloat y = JHCombinedY(scale,value);
        [self stroke:JHPlotLine(CGPointMake(CGRectGetMinX(plot),y), CGPointMake(CGRectGetMaxX(plot),y))
                color:[UIColor colorWithWhite:0.87 alpha:1] width:0.6 selection:nil];
        [self caption:[NSString stringWithFormat:@"%.4g",value] center:CGPointMake(CGRectGetMinX(plot)-24,y)
                width:44 size:10 color:nil];
    }
    NSUInteger stride = MAX(1u,(NSUInteger)ceil(38 / scale.step));
    for (NSUInteger i = 0; i < self.submittedRows.count - 1; i += stride) {
        CGFloat x = CGRectGetMinX(plot) + (i + 0.5) * scale.step;
        [self caption:self.submittedRows[i+1][0] center:CGPointMake(x,CGRectGetMaxY(plot)+16)
                width:MIN(80,scale.step*stride-2) size:10 color:nil];
    }
}

/// Paint a series and associate its selectable marks with the original category and series indexes.
- (void)plotSeriesAt:(NSUInteger)index scale:(JHCombinedScale)scale shift:(CGFloat)shift barWidth:(CGFloat)width {
    JHCombinedSeries *series = _submittedSeries[index];
    UIColor *ink = [self colorAt:index];
    UIBezierPath *line = series.type == JHCombinedSeriesTypeLine ? [UIBezierPath bezierPath] : nil;
    BOOL continuous = NO;
    for (NSUInteger i = 0; i < series.entries.count; i++) {
        NSArray *entry = series.entries[i];
        if (!entry.count) { continuous = NO; continue; }
        CGFloat x = CGRectGetMinX(scale.plot) + (i + 0.5) * scale.step + shift;
        CGFloat y = JHCombinedY(scale,[entry[0] doubleValue]);
        CGPoint point = CGPointMake(x,y);
        JHCombinedSelection *hit = [[JHCombinedSelection alloc] initWithIndex:i secondaryIndex:index
                                                                       title:self.submittedRows[i+1][0] readings:@{}];
        hit.seriesTitle = series.title;
        hit.fields = series.fields;
        hit.entry = entry;
        switch (series.type) {
            case JHCombinedSeriesTypeBar: {
                CGFloat zero = JHCombinedY(scale,0);
                CGRect rect = CGRectMake(x-width/2, MIN(y,zero),width,fabs(y-zero));
                [self fill:[UIBezierPath bezierPathWithRect:rect] color:ink selection:hit];
                [self anchorLastMarkAt:point];
                break;
            }
            case JHCombinedSeriesTypeLine:
                if (continuous) [line addLineToPoint:point];
                else [line moveToPoint:point];
                continuous = YES;
                [self fill:JHPlotCircle(point,2.3) color:ink selection:nil];
                [self hitPath:JHPlotCircle(point,6) selection:hit];
                break;
            case JHCombinedSeriesTypeScatter:
                [self fill:JHPlotCircle(point,4) color:ink selection:hit];
                break;
            case JHCombinedSeriesTypeBubble: {
                CGFloat radius = 8 * sqrt([entry[1] doubleValue] / series.largestArea);
                [self fill:JHPlotCircle(point,radius) color:ink selection:hit];
                break;
            }
            case JHCombinedSeriesTypeCandle: {
                CGFloat top = JHCombinedY(scale,[entry[1] doubleValue]);
                CGFloat bottom = JHCombinedY(scale,[entry[2] doubleValue]);
                CGFloat close = JHCombinedY(scale,[entry[3] doubleValue]);
                CGFloat body = scale.step * 0.62;
                UIColor *color = close > y ? _submittedFallingColor : ink;
                [self stroke:JHPlotLine(CGPointMake(x,top),CGPointMake(x,bottom)) color:color width:1 selection:nil];
                CGRect rect = CGRectMake(x-body/2,MIN(y,close),body,MAX(1,fabs(close-y)));
                [self fill:[UIBezierPath bezierPathWithRect:rect] color:color selection:nil];
                rect = CGRectMake(x-body/2,top,body,MAX(1,bottom-top));
                [self hitPath:[UIBezierPath bezierPathWithRect:rect] selection:hit];
                [self anchorLastMarkAt:CGPointMake(x,close)];
                break;
            }
        }
    }
    if (line) [self stroke:line color:ink width:1.8 selection:nil];
}
@end
