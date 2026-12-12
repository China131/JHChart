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

/// Sort and accumulate relative to the maximum to prevent overflow when summing valid inputs.
- (void)submitChartContent {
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

/// Clear the rendered snapshot and hit-test data.
- (void)clearChartContent {
    [super clearChartContent];
    _sortedCategoryIndexes = @[];
    _cumulativePercentages = @[];
    _submittedValues = nil;
    _submittedTitles = nil;
    [self setNeedsDisplay];
}

/// Compute the plot area from the space required by both value axes.
- (CGRect)paretoPlot {
    UIEdgeInsets insets = self.contentInsets;
    insets.left = MAX(42, insets.left);
    insets.right = MAX(40, insets.right);
    insets.bottom = MAX(28, insets.bottom);
    return JHChartInsetPlot(self.bounds, insets);
}

/// Map a plot slot to the original category index.
- (NSUInteger)slotAtPoint:(CGPoint)point {
    CGRect plot = [self paretoPlot];
    if (!_sortedCategoryIndexes.count || CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return NSNotFound;
    return MIN(_sortedCategoryIndexes.count - 1, (NSUInteger)((point.x - plot.origin.x) / plot.size.width * _sortedCategoryIndexes.count));
}

/// Return the original input index.
- (NSUInteger)categoryIndexAtPoint:(CGPoint)point {
    NSUInteger slot = [self slotAtPoint:point];
    return slot == NSNotFound ? NSNotFound : _sortedCategoryIndexes[slot].unsignedIntegerValue;
}

/// Report the bar value and cumulative share together on tap.
- (void)selectCategory:(UITapGestureRecognizer *)tap {
    NSUInteger slot = [self slotAtPoint:[tap locationInView:self]];
    if (slot == NSNotFound) return;
    NSUInteger index = _sortedCategoryIndexes[slot].unsignedIntegerValue;
    double value = _submittedValues[index].doubleValue, percent = _cumulativePercentages[slot].doubleValue;
    if (_categorySelectionHandler) _categorySelectionHandler(self, index, value, percent);
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection
        details:@{@"source":@"category", @"index":@(index), @"value":@(value), @"percent":@(percent)}];
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Share grid lines between the axes and plot the cumulative line on a percentage scale.
- (void)drawChartContentInRect:(CGRect)rect {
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

/// Keep input identity when sorting categories by descending frequency.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = [self paretoPlot];
    if (!_sortedCategoryIndexes.count || CGRectIsEmpty(plot)) return;
    CGFloat step = plot.size.width/_sortedCategoryIndexes.count;
    for (NSUInteger slot = 0; slot < _sortedCategoryIndexes.count; slot++) {
        NSUInteger i = _sortedCategoryIndexes[slot].unsignedIntegerValue;
        double value = _submittedValues[i].doubleValue;
        CGFloat y = CGRectGetMaxY(plot) - (_maximum ? value/_maximum*plot.size.height : 0);
        [layout addIndex:i point:CGPointMake(plot.origin.x+(slot+0.5)*step,y) value:value];
    }
}
@end
