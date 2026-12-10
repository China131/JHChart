#import "JHBulletChart.h"
#import "JHChartRenderingInternal.h"

@implementation JHBulletItem

/// 保存一行的实际值、目标和分段阈值。
- (instancetype)initWithTitle:(NSString *)title value:(double)value target:(double)target
                  rangeLimits:(NSArray<NSNumber *> *)rangeLimits {
    if (!(self = [super init])) return nil;
    _title = [title copy];
    _value = value;
    _target = target;
    _rangeLimits = [rangeLimits copy];
    return self;
}
@end

@interface JHBulletChart ()
@property (nonatomic, copy) NSArray<JHBulletItem *> *displayItems;
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *displayBands;
@property (nonatomic) double minimum;
@property (nonatomic) double maximum;
@property (nonatomic) double scaleUnit;
@end

@implementation JHBulletChart

/// 预先清理阈值并计算所有行共享的数值范围。
- (void)showAnimation {
    self.contentMode = UIViewContentModeRedraw;
    _displayItems = [_items copy];
    NSMutableArray *bands = [NSMutableArray arrayWithCapacity:_displayItems.count];
    double minimum = 0, maximum = 0;
    for (JHBulletItem *item in _displayItems) {
        if (isfinite(item.value)) { minimum = MIN(minimum, item.value); maximum = MAX(maximum, item.value); }
        if (isfinite(item.target)) { minimum = MIN(minimum, item.target); maximum = MAX(maximum, item.target); }
        NSMutableArray *accepted = [NSMutableArray array];
        double previous = -INFINITY;
        for (NSNumber *limit in item.rangeLimits) {
            double value = limit.doubleValue;
            if (!isfinite(value) || value <= previous) continue;
            [accepted addObject:limit];
            previous = value;
            minimum = MIN(minimum, value);
            maximum = MAX(maximum, value);
        }
        [bands addObject:accepted];
    }
    _scaleUnit = MAX(fabs(minimum), fabs(maximum));
    if (_scaleUnit == 0) _scaleUnit = 1;
    _minimum = minimum / _scaleUnit;
    _maximum = minimum < maximum ? maximum / _scaleUnit : 1;
    _displayBands = bands;
    [self setNeedsDisplay];
    [self presentChartContent:_displayItems.count > 0];
}

/// 清除绘制快照和命中区域。
- (void)clear {
    [super clear];
    _displayItems = nil;
    _displayBands = nil;
    [self setNeedsDisplay];
}

/// 按当前绘图区的行高命中原始条目。
- (NSUInteger)itemIndexAtPoint:(CGPoint)point {
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    if (!_displayItems.count || CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return NSNotFound;
    CGFloat height = plot.size.height - (plot.size.height >= 55 ? 16 : 0);
    CGFloat y = point.y - CGRectGetMinY(plot);
    if (y >= height) return NSNotFound;
    return MIN(_displayItems.count - 1, (NSUInteger)(y / height * _displayItems.count));
}

/// 绘制共享零点、定性区间、实际值和目标线。
- (void)drawRect:(CGRect)rect {
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    if (!_displayItems.count || CGRectIsEmpty(plot)) return;
    CGFloat titleWidth = floor(plot.size.width * 0.25);
    CGFloat left = CGRectGetMinX(plot) + titleWidth, width = plot.size.width - titleWidth;
    CGFloat axisHeight = plot.size.height >= 55 ? 16 : 0;
    CGFloat rowHeight = (plot.size.height - axisHeight) / _displayItems.count;
    if (rowHeight <= 0) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    NSUInteger first = (NSUInteger)MAX(0, floor((CGRectGetMinY(rect) - CGRectGetMinY(plot)) / rowHeight));
    NSUInteger end = (NSUInteger)MAX(0, ceil((CGRectGetMaxY(rect) - CGRectGetMinY(plot)) / rowHeight));
    CGFloat factor = width / (_maximum - _minimum);
    CGFloat zero = left - _minimum * factor;
    NSArray<UIColor *> *colors = _bandColors.count ? _bandColors : @[
        [UIColor colorWithWhite:0.74 alpha:1], [UIColor colorWithWhite:0.84 alpha:1], [UIColor colorWithWhite:0.92 alpha:1]];
    UIFont *font = [UIFont systemFontOfSize:MIN(13, MAX(1, rowHeight * 0.47))];
    for (NSUInteger i = first; i < MIN(end, _displayItems.count); i++) {
        JHBulletItem *item = _displayItems[i];
        CGFloat y = CGRectGetMinY(plot) + (i + 0.5) * rowHeight;
        CGFloat previous = left;
        NSUInteger band = 0;
        for (NSNumber *number in _displayBands[i]) {
            CGFloat next = zero + number.doubleValue / _scaleUnit * factor;
            CGContextSetFillColorWithColor(context, colors[MIN(band++, colors.count - 1)].CGColor);
            CGContextFillRect(context, CGRectMake(previous, y - rowHeight * 0.28, next - previous, rowHeight * 0.56));
            previous = next;
        }
        if (isfinite(item.value)) {
            CGFloat x = zero + item.value / _scaleUnit * factor;
            CGContextSetFillColorWithColor(context, (_valueColor ?: UIColor.blueColor).CGColor);
            CGContextFillRect(context, CGRectMake(MIN(zero, x), y - rowHeight * 0.12, fabs(x - zero), rowHeight * 0.24));
        }
        if (isfinite(item.target)) {
            CGFloat x = zero + item.target / _scaleUnit * factor;
            CGContextSetFillColorWithColor(context, (_targetColor ?: UIColor.blackColor).CGColor);
            CGContextFillRect(context, CGRectMake(x - 1, y - rowHeight * 0.34, 2, rowHeight * 0.68));
        }
        [self drawText:item.title context:context atPoint:CGRectMake(CGRectGetMinX(plot), y - font.lineHeight / 2,
            MAX(0, titleWidth - 4), font.lineHeight) WithColor:UIColor.darkGrayColor font:font];
    }
    if (axisHeight > 0) {
        UIFont *caption = [UIFont systemFontOfSize:9];
        CGFloat y = CGRectGetMaxY(plot) - axisHeight + 2;
        for (NSUInteger tick = 0; tick <= 4; tick++) {
            CGFloat fraction = tick / 4.0;
            double value = (_minimum + (_maximum - _minimum) * fraction) * _scaleUnit;
            if (!isfinite(value)) continue;
            NSString *label = [NSString stringWithFormat:@"%.4g", value];
            CGFloat textWidth = ceil([label sizeWithAttributes:@{NSFontAttributeName:caption}].width);
            CGFloat x = MIN(CGRectGetMaxX(plot) - textWidth, left + width * fraction - textWidth / 2);
            [self drawText:label context:context atPoint:CGRectMake(x, y, textWidth, caption.lineHeight)
                 WithColor:UIColor.darkGrayColor font:caption];
        }
    }
}
/// 返回绘制时提交的实际值和目标，缺测项不作为零读出。
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    NSUInteger index = [self itemIndexAtPoint:point];
    if (index == NSNotFound) return nil;
    JHBulletItem *item = _displayItems[index];
    NSMutableDictionary *readings = [NSMutableDictionary dictionary];
    if (isfinite(item.value)) readings[@"Value"] = @(item.value);
    if (isfinite(item.target)) readings[@"Target"] = @(item.target);
    return readings.count ? [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound
        title:item.title readings:readings] : nil;
}

@end
