#import "JHDumbbellChart.h"
#import "JHChartRenderingInternal.h"

@implementation JHDumbbellItem
/// Store both original endpoints without sorting them by value.
- (instancetype)initWithTitle:(NSString *)title firstValue:(double)first secondValue:(double)second {
    if ((self = [super init])) {
        _title = [title copy];
        _firstValue = first;
        _secondValue = second;
    }
    return self;
}
@end

@interface JHDumbbellChart ()
@property (nonatomic, copy) NSArray<JHDumbbellItem *> *displayItems;
@property (nonatomic, copy) NSArray<NSNumber *> *displayIndexes;
@property (nonatomic, strong) UITapGestureRecognizer *rowTap;
@property (nonatomic, strong) UILabel *readout;
@property (nonatomic) double minimum, maximum, unit;
@end

@implementation JHDumbbellChart

/// Cache finite values and source indexes independently of the current viewport size.
- (void)submitChartContent {
    self.contentMode = UIViewContentModeRedraw;
    if (!_rowTap) {
        _rowTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(selectRow:)];
        [self addGestureRecognizer:_rowTap];
    }
    NSMutableArray *rows = [NSMutableArray array], *indexes = [NSMutableArray array];
    double minimum = INFINITY, maximum = -INFINITY;
    [_items enumerateObjectsUsingBlock:^(JHDumbbellItem *item, NSUInteger index, BOOL *stop) {
        if (!isfinite(item.firstValue) || !isfinite(item.secondValue)) return;
        [rows addObject:item];
        [indexes addObject:@(index)];
    }];
    for (JHDumbbellItem *item in rows) {
        minimum = MIN(minimum, MIN(item.firstValue, item.secondValue));
        maximum = MAX(maximum, MAX(item.firstValue, item.secondValue));
    }
    _unit = rows.count ? MAX(fabs(minimum), fabs(maximum)) : 1;
    if (!_unit) _unit = 1;
    _minimum = minimum / _unit;
    _maximum = maximum / _unit;
    _displayItems = rows;
    _displayIndexes = indexes;
    _readout.hidden = YES;
    [self setNeedsDisplay];
    [self presentChartContent:_displayItems.count > 0];
}

/// Clear the data and the last selected difference readout.
- (void)clearChartContent {
    [super clearChartContent];
    _displayItems = nil;
    _displayIndexes = nil;
    _readout.hidden = YES;
    [self setNeedsDisplay];
}

/// Reserve the top for series names and the readout, and the bottom for the shared value axis.
- (CGRect)bodyRect {
    UIEdgeInsets insets = self.contentInsets;
    insets.top += 52;
    insets.bottom += 20;
    return JHChartInsetPlot(self.bounds, insets);
}

/// Each row's hit area includes its category label and both endpoints.
- (NSUInteger)displayRowAtPoint:(CGPoint)point {
    CGRect body = [self bodyRect];
    if (!_displayItems.count || CGRectIsEmpty(body) || !CGRectContainsPoint(body, point)) return NSNotFound;
    return MIN(_displayItems.count - 1, (NSUInteger)((point.y - body.origin.y) / body.size.height * _displayItems.count));
}

/// Return the original submitted row index.
- (NSUInteger)itemIndexAtPoint:(CGPoint)point {
    NSUInteger row = [self displayRowAtPoint:point];
    return row == NSNotFound ? NSNotFound : _displayIndexes[row].unsignedIntegerValue;
}

/// Position the selected readout in the same local coordinates as the legend and plot, preserving selection on rotation.
- (void)layoutSubviews {
    [super layoutSubviews];
    [self layoutReadout];
}

- (void)layoutReadout {
    CGRect body = [self bodyRect];
    if (!_readout) return;
    if (CGRectIsEmpty(body)) { _readout.hidden = YES; return; }
    _readout.frame = CGRectMake(body.origin.x, body.origin.y - 28, body.size.width, 21);
}

/// Show both original values and their signed difference on tap.
- (void)selectRow:(UITapGestureRecognizer *)tap {
    NSUInteger row = [self displayRowAtPoint:[tap locationInView:self]];
    if (row == NSNotFound) {
        BOOL visible = _readout && (!_readout.hidden || self.tooltipViewProvider != nil);
        _readout.hidden = YES;
        if (visible && self.observesChartEvents) [self emitChartEvent:JHChartEventDeselection details:@{@"source":@"item"}];
        return;
    }
    JHDumbbellItem *item = _displayItems[row];
    if (!_readout) {
        _readout = [[UILabel alloc] initWithFrame:CGRectZero];
        if (@available(iOS 8.2, *)) {
            _readout.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        } else {
            _readout.font = [UIFont boldSystemFontOfSize:11];
        }
        _readout.textColor = self.xAndYLineColor;
        _readout.adjustsFontSizeToFitWidth = YES;
        _readout.userInteractionEnabled = NO;
        [self addSubview:_readout];
    }
    [self layoutReadout];
    double change = item.secondValue - item.firstValue;
    _readout.text = isfinite(change) ?
        [NSString localizedStringWithFormat:@"%@   %.6g → %.6g   (%+.6g)", item.title, item.firstValue, item.secondValue, change] :
        [NSString localizedStringWithFormat:@"%@   %.6g → %.6g", item.title, item.firstValue, item.secondValue];
    _readout.hidden = self.tooltipViewProvider != nil;
    NSUInteger index = _displayIndexes[row].unsignedIntegerValue;
    if (_itemSelectionHandler) _itemSelectionHandler(self, index, item);
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection
        details:@{@"source":@"item", @"index":@(index), @"item":item}];
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Use a shared scale for all comparisons. Keep both colors visible when endpoints coincide.
- (void)drawChartContentInRect:(CGRect)rect {
    CGRect body = [self bodyRect];
    if (!_displayItems.count || CGRectIsEmpty(body)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat left = body.origin.x + body.size.width * 0.26, width = MAX(0, CGRectGetMaxX(body) - left - 7);
    CGFloat rowHeight = body.size.height / _displayItems.count;
    UIColor *first = _firstColor ?: UIColor.blueColor, *second = _secondColor ?: UIColor.orangeColor;
    UIFont *font = [UIFont systemFontOfSize:11];
    UIFont *rowFont = [UIFont systemFontOfSize:MIN(11, MAX(7, floor(rowHeight * 0.75)))];
    [self drawText:_firstTitle ?: NSLocalizedString(@"First", nil) context:context
           atPoint:CGRectMake(body.origin.x, body.origin.y - 46, body.size.width / 2, 16) WithColor:first font:font];
    [self drawText:_secondTitle ?: NSLocalizedString(@"Second", nil) context:context
           atPoint:CGRectMake(CGRectGetMidX(body), body.origin.y - 46, body.size.width / 2, 16) WithColor:second font:font];

    for (NSUInteger i = 0; i < _displayItems.count; i++) {
        JHDumbbellItem *item = _displayItems[i];
        CGFloat y = body.origin.y + (i + 0.5) * rowHeight;
        double span = _maximum - _minimum;
        CGFloat a = left + width * (span ? (item.firstValue / _unit - _minimum) / span : 0.5);
        CGFloat b = left + width * (span ? (item.secondValue / _unit - _minimum) / span : 0.5);
        CGFloat radius = MIN(5, rowHeight * 0.30);
        CGFloat labelHeight = ceil(rowFont.lineHeight);
        if (labelHeight <= rowHeight) {
            [self drawBoundedAxisLabel:item.title frame:CGRectMake(body.origin.x, y - labelHeight / 2,
                left - body.origin.x - 3, labelHeight) color:self.xAndYLineColor font:rowFont context:context];
        }
        [self drawLineWithContext:context andStarPoint:CGPointMake(a, y) andEndPoint:CGPointMake(b, y)
                 andIsDottedLine:NO andColor:UIColor.grayColor];
        CGContextSetFillColorWithColor(context, first.CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(a - radius, y - radius, 2 * radius, 2 * radius));
        if (a == b) radius *= 0.55;
        CGContextSetFillColorWithColor(context, second.CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(b - radius, y - radius, 2 * radius, 2 * radius));
    }
    NSUInteger ticks = _maximum == _minimum ? 0 : 4;
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:ticks + 1];
    for (NSUInteger i = 0; i <= ticks; i++) {
        CGFloat fraction = ticks ? i / (CGFloat)ticks : 0.5;
        double n = (_minimum * (1 - fraction) + _maximum * fraction) * _unit;
        [labels addObject:[NSString stringWithFormat:@"%.3g", n]];
    }
    [self drawHorizontalTicks:labels origin:CGPointMake(left, CGRectGetMaxY(body))
                        width:width labelOffset:4 position:^CGFloat(NSUInteger index) {
        return left + width * (ticks ? index / (CGFloat)ticks : 0.5);
    } context:context];
}

/// Attach to the second endpoint and preserve input order when invalid rows are skipped.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect body = [self bodyRect];
    if (!_displayItems.count || CGRectIsEmpty(body)) return;
    CGFloat left = body.origin.x + body.size.width*0.26;
    CGFloat width = MAX(0,CGRectGetMaxX(body)-left-7);
    double span = _maximum-_minimum;
    for (NSUInteger row = 0; row < _displayItems.count; row++) {
        double value = _displayItems[row].secondValue;
        CGFloat x = left + width*(span ? (value/_unit-_minimum)/span : 0.5);
        CGFloat y = body.origin.y+(row+0.5)*body.size.height/_displayItems.count;
        [layout addIndex:_displayIndexes[row].unsignedIntegerValue point:CGPointMake(x,y) value:value];
    }
}
@end
