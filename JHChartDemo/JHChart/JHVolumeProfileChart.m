#import "JHVolumeProfileChart.h"
#import "JHChartRenderingInternal.h"
#import <float.h>

enum { JHMaximumPriceBins = 512 };

/// 查找价格所在的左闭右开区间，最后一档包含上端点。
static NSUInteger JHPriceBin(const double *edges, NSUInteger count, double price) {
    NSUInteger first = 0, last = count;
    while (last - first > 1) {
        NSUInteger middle = first + (last - first) / 2;
        if (price < edges[middle]) last = middle;
        else first = middle;
    }
    return first;
}

@implementation JHPriceVolumeSample

/// 记录按价位聚合的成交量。
- (instancetype)initWithPrice:(double)price volume:(double)volume {
    if (!(self = [super init])) return nil;
    _price = price;
    _volume = volume;
    return self;
}
@end

@interface JHVolumeProfileChart ()
@property (nonatomic, copy) NSArray<NSNumber *> *binEdges;
@property (nonatomic, copy) NSArray<NSNumber *> *binVolumes;
@property (nonatomic) NSUInteger pointOfControlIndex;
@property (nonatomic) NSRange valueArea;
@property (nonatomic, strong) NSData *normalizedVolumes;
@property (nonatomic) double peakVolume;
@end

@implementation JHVolumeProfileChart

/// 为代码和归档入口设置同一组默认值。
- (void)configureProfile {
    _binCount = 24;
    _valueAreaFraction = 0.70;
    _pointOfControlIndex = NSNotFound;
    self.contentMode = UIViewContentModeRedraw;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureProfile];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureProfile];
    return self;
}

/// 一次扫数据求范围，一次分箱，之后只遍历固定大小的价格网格。
- (void)showAnimation {
    double low = INFINITY, high = -INFINITY, unit = 0;
    BOOL explicit = _minimumPrice || _maximumPrice;
    double requestedLow = _minimumPrice.doubleValue, requestedHigh = _maximumPrice.doubleValue;
    if (explicit && (!_minimumPrice || !_maximumPrice || !isfinite(requestedLow) ||
                     !isfinite(requestedHigh) || requestedLow >= requestedHigh)) {
        [self clear];
        return;
    }
    for (JHPriceVolumeSample *sample in _samples) {
        double price = sample.price, volume = sample.volume;
        if (!isfinite(price) || !isfinite(volume) || volume <= 0) continue;
        if (explicit && (price < requestedLow || price > requestedHigh)) continue;
        low = MIN(low, price);
        high = MAX(high, price);
        unit = MAX(unit, volume);
    }
    if (explicit) {
        low = requestedLow;
        high = requestedHigh;
    }
    if (!isfinite(low) || !isfinite(high) || unit == 0) {
        [self clear];
        return;
    }
    // 二进制幂只移动指数，等量成交不会因为逐笔除以任意最大值而打破平局。
    unit = scalbn(1.0, ilogb(unit));
    NSUInteger count = low == high ? 1 : MAX((NSUInteger)1, MIN(_binCount, (NSUInteger)JHMaximumPriceBins));
    double boundaries[JHMaximumPriceBins + 1], rawVolumes[JHMaximumPriceBins] = {0};
    boundaries[0] = low;
    double span = high - low;
    for (NSUInteger i = 1; i < count; i++) {
        double t = i / (double)count;
        boundaries[i] = isfinite(span) ? fma(span, t, low) : low * (1 - t) + high * t;
    }
    boundaries[count] = high;
    NSMutableData *data = [NSMutableData dataWithLength:count * sizeof(double)];
    double *bins = data.mutableBytes;
    for (JHPriceVolumeSample *sample in _samples) {
        double price = sample.price, volume = sample.volume;
        if (!isfinite(price) || !isfinite(volume) || volume <= 0 || price < low || price > high) continue;
        NSUInteger index = JHPriceBin(boundaries, count, price);
        rawVolumes[index] = MIN(DBL_MAX, rawVolumes[index] + volume);
        bins[index] += volume / unit;
    }
    NSMutableArray *edges = [NSMutableArray arrayWithObject:@(low)];
    NSMutableArray *volumes = [NSMutableArray arrayWithCapacity:count];
    double total = 0, peak = 0;
    NSUInteger control = NSNotFound;
    for (NSUInteger i = 0; i < count; i++) {
        [edges addObject:@(boundaries[i + 1])];
        [volumes addObject:@(rawVolumes[i])];
        total += bins[i];
        if (bins[i] > peak) { peak = bins[i]; control = i; }
    }
    NSUInteger first = control, last = control;
    if (_valueAreaFraction >= 1 && isfinite(_valueAreaFraction)) {
        first = 0;
        last = count - 1;
        while (rawVolumes[first] == 0) first++;
        while (rawVolumes[last] == 0) last--;
    } else if (control != NSNotFound) {
        double remaining = total * MAX(0, MIN(1, isfinite(_valueAreaFraction) ? _valueAreaFraction : 0.70)) - peak;
        while (remaining > 0 && (first || last + 1 < count)) {
            if (last + 1 == count || (first && bins[first - 1] >= bins[last + 1])) remaining -= bins[--first];
            else remaining -= bins[++last];
        }
    }
    _pointOfControlIndex = control;
    _valueArea = control == NSNotFound ? NSMakeRange(0, 0) : NSMakeRange(first, last - first + 1);
    _peakVolume = peak;
    _normalizedVolumes = data;
    _binEdges = edges;
    _binVolumes = volumes;
    [self setNeedsDisplay];
    [self presentChartContent:_binVolumes.count > 0];
}

/// 清除图表数据和派生指标。
- (void)clear {
    [super clear];
    _binEdges = nil;
    _binVolumes = nil;
    _normalizedVolumes = nil;
    _pointOfControlIndex = NSNotFound;
    _valueArea = NSMakeRange(0, 0);
    [self setNeedsDisplay];
}

/// 纵轴从低价到底部，高价在顶部。
- (NSUInteger)binIndexAtPoint:(CGPoint)point {
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    if (!_binVolumes.count || CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return NSNotFound;
    CGFloat fraction = (CGRectGetMaxY(plot) - point.y) / plot.size.height;
    return MIN(_binVolumes.count - 1, (NSUInteger)(fraction * _binVolumes.count));
}

/// 画成交量横条、价值区和最长的控制点，按像素间距稀疏显示价格刻度。
- (void)drawRect:(CGRect)rect {
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    if (!_normalizedVolumes.length || CGRectIsEmpty(plot) || _peakVolume <= 0) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    const double *bins = _normalizedVolumes.bytes;
    CGFloat labelWidth = MIN(70, plot.size.width * 0.28);
    CGFloat height = plot.size.height / _binVolumes.count;
    CGFloat width = plot.size.width - labelWidth;
    UIFont *font = [UIFont systemFontOfSize:10];
    NSUInteger stride = MAX((NSUInteger)1, (NSUInteger)ceil(16 / height));
    for (NSUInteger i = 0; i < _binVolumes.count; i++) {
        UIColor *color = i == _pointOfControlIndex ? (_pointOfControlColor ?: UIColor.blueColor) :
            NSLocationInRange(i, _valueArea) ? (_valueAreaColor ?: UIColor.cyanColor) :
            (_outsideValueAreaColor ?: UIColor.lightGrayColor);
        CGFloat y = CGRectGetMaxY(plot) - (i + 1) * height;
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextFillRect(context, CGRectMake(CGRectGetMinX(plot) + labelWidth, y,
            width * (bins[i] / _peakVolume), MAX(0, height - MIN(height * 0.12, 1))));
        if (i % stride == 0) {
            NSString *price = [_priceFormatter stringFromNumber:_binEdges[i]] ?:
                [NSString stringWithFormat:@"%.6g", _binEdges[i].doubleValue];
            [self drawText:price context:context atPoint:CGRectMake(CGRectGetMinX(plot),
                y + MAX(0, (height - font.lineHeight) / 2), labelWidth, font.lineHeight) WithColor:UIColor.darkGrayColor font:font];
        }
    }
}
/// 复用实际分箱区间，提供成交量和价格端点。
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    NSUInteger index = [self binIndexAtPoint:point];
    if (index == NSNotFound) return nil;
    return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound
        title:NSLocalizedString(@"Price level", nil)
        readings:@{@"Lower price":_binEdges[index], @"Upper price":_binEdges[index + 1], @"Volume":_binVolumes[index]}];
}

@end
