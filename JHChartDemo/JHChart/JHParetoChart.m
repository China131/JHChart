#import "JHParetoChart.h"
#import "JHChartRenderingInternal.h"

@interface JHParetoChart ()
@property (nonatomic, strong) UITapGestureRecognizer *categoryTap;
@property (nonatomic, copy) NSArray<NSNumber *> *sortedCategoryIndexes;
@property (nonatomic, copy) NSArray<NSNumber *> *cumulativePercentages;
@property (nonatomic, copy) NSArray<NSNumber *> *submittedValues;
@property (nonatomic, copy) NSArray<NSString *> *submittedTitles;
@property (nonatomic) double maximum;
@end

@implementation JHParetoChart

/// 排序后用相对最大值累计，避免有效输入相加时溢出。
- (void)showAnimation {
    self.contentMode = UIViewContentModeRedraw;
    if (!_categoryTap) {
        _categoryTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(selectCategory:)];
        [self addGestureRecognizer:_categoryTap];
    }
    _submittedTitles = [_categoryTitles copy];
    _submittedValues = [_categoryValues copy];
    NSMutableArray<NSNumber *> *indexes = [NSMutableArray array];
    _maximum = 0;
    for (NSUInteger i = 0; i < MIN(_submittedTitles.count, _submittedValues.count); i++) {
        double value = _submittedValues[i].doubleValue;
        if (!isfinite(value) || value < 0) continue;
        _maximum = MAX(_maximum, value);
        [indexes addObject:@(i)];
    }
    NSArray<NSNumber *> *values = _submittedValues;
    [indexes sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        double first = values[a.unsignedIntegerValue].doubleValue, second = values[b.unsignedIntegerValue].doubleValue;
        NSComparisonResult byValue = first > second ? NSOrderedAscending : first < second ? NSOrderedDescending : NSOrderedSame;
        return byValue == NSOrderedSame ? [a compare:b] : byValue;
    }];
    _sortedCategoryIndexes = indexes;
    double total = 0, sum = 0;
    if (_maximum) for (NSNumber *index in indexes) total += values[index.unsignedIntegerValue].doubleValue / _maximum;
    NSMutableArray *percentages = [NSMutableArray arrayWithCapacity:indexes.count];
    for (NSNumber *index in indexes) {
        if (_maximum) sum += values[index.unsignedIntegerValue].doubleValue / _maximum;
        [percentages addObject:@(total ? 100 * (sum / total) : 0)];
    }
    _cumulativePercentages = percentages;
    [self setNeedsDisplay];
    [self presentChartContent:_sortedCategoryIndexes.count > 0];
}

/// 清空绘制快照与命中数据。
- (void)clear {
    [super clear];
    _sortedCategoryIndexes = @[];
    _cumulativePercentages = @[];
    _submittedValues = nil;
    _submittedTitles = nil;
    [self setNeedsDisplay];
}

/// 按两侧刻度所需空间计算绘图区。
- (CGRect)paretoPlot {
    UIEdgeInsets insets = self.contentInsets;
    insets.left = MAX(42, insets.left);
    insets.right = MAX(40, insets.right);
    insets.bottom = MAX(28, insets.bottom);
    return UIEdgeInsetsInsetRect(self.bounds, insets);
}

/// 由绘图区槽位还原业务分类索引。
- (NSUInteger)slotAtPoint:(CGPoint)point {
    CGRect plot = [self paretoPlot];
    if (!_sortedCategoryIndexes.count || CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return NSNotFound;
    return MIN(_sortedCategoryIndexes.count - 1, (NSUInteger)((point.x - plot.origin.x) / plot.size.width * _sortedCategoryIndexes.count));
}

/// 返回原始输入索引。
- (NSUInteger)categoryIndexAtPoint:(CGPoint)point {
    NSUInteger slot = [self slotAtPoint:point];
    return slot == NSNotFound ? NSNotFound : _sortedCategoryIndexes[slot].unsignedIntegerValue;
}

/// 点击同时交付柱值和累计占比。
- (void)selectCategory:(UITapGestureRecognizer *)tap {
    NSUInteger slot = [self slotAtPoint:[tap locationInView:self]];
    if (slot == NSNotFound || !_categorySelectionHandler) return;
    NSUInteger index = _sortedCategoryIndexes[slot].unsignedIntegerValue;
    _categorySelectionHandler(self, index, _submittedValues[index].doubleValue, _cumulativePercentages[slot].doubleValue);
}

/// 两轴共享网格，但累计线使用明确的百分比比例。
- (void)drawRect:(CGRect)rect {
    CGRect plot = [self paretoPlot];
    if (!_sortedCategoryIndexes.count || CGRectIsEmpty(plot)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIFont *font = [UIFont systemFontOfSize:10];
    UIColor *axis = self.xAndYLineColor;
    CGFloat bottom = CGRectGetMaxY(plot), right = CGRectGetMaxX(plot);
    for (NSUInteger tick = 0; tick <= 4; tick++) {
        CGFloat y = bottom - plot.size.height * tick / 4;
        [self drawLineWithContext:context andStarPoint:CGPointMake(plot.origin.x, y) andEndPoint:CGPointMake(right, y)
                 andIsDottedLine:NO andColor:[axis colorWithAlphaComponent:0.22]];
        [self drawText:[NSString stringWithFormat:@"%.3g", _maximum * (tick / 4.0)] context:context
               atPoint:CGRectMake(CGRectGetMinX(self.bounds), y - 6, plot.origin.x - CGRectGetMinX(self.bounds) - 4, 14) WithColor:axis font:font];
        [self drawText:[NSString stringWithFormat:@"%lu%%", (unsigned long)tick * 25] context:context
               atPoint:CGRectMake(right + 4, y - 6, CGRectGetMaxX(self.bounds) - right - 4, 14) WithColor:axis font:font];
    }
    UIColor *bar = _barColor ?: UIColor.blueColor, *cumulative = _cumulativeColor ?: UIColor.orangeColor;
    CGFloat width = plot.size.width / _sortedCategoryIndexes.count;
    NSUInteger stride = MAX(1, (NSUInteger)ceil(38 / width));
    UIBezierPath *line = [UIBezierPath bezierPath];
    for (NSUInteger slot = 0; slot < _sortedCategoryIndexes.count; slot++) {
        NSUInteger index = _sortedCategoryIndexes[slot].unsignedIntegerValue;
        CGFloat x = plot.origin.x + (slot + 0.5) * width;
        CGFloat height = _maximum ? plot.size.height * (_submittedValues[index].doubleValue / _maximum) : 0;
        CGContextSetFillColorWithColor(context, bar.CGColor);
        CGContextFillRect(context, CGRectMake(x - width * 0.34, bottom - height, width * 0.68, height));
        CGPoint point = CGPointMake(x, bottom - plot.size.height * _cumulativePercentages[slot].doubleValue / 100);
        if (slot == 0) [line moveToPoint:point];
        else [line addLineToPoint:point];
        if (width >= 7) {
            CGContextSetFillColorWithColor(context, cumulative.CGColor);
            CGContextFillEllipseInRect(context, CGRectMake(x - 2.5, point.y - 2.5, 5, 5));
        }
        if (slot % stride == 0) {
            CGFloat labelWidth = MIN(width * stride, right - (x - width / 2));
            [self drawText:_submittedTitles[index] context:context atPoint:CGRectMake(x - width / 2, bottom + 6, labelWidth, 15)
                 WithColor:axis font:font];
        }
    }
    CGContextSetStrokeColorWithColor(context, cumulative.CGColor);
    CGContextSetLineWidth(context, 2);
    CGContextAddPath(context, line.CGPath);
    CGContextStrokePath(context);
}
@end
