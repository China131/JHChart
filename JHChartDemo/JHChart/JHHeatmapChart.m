#import "JHHeatmapChart.h"
#import "JHStatisticsInternal.h"
#import "JHChartRenderingInternal.h"

typedef struct { CGFloat components[4]; } JHHeatmapColor;

enum { JHHeatmapColorSteps = 1024, JHHeatmapMissingBucket = JHHeatmapColorSteps + 1 };

/// Convert UIKit colors to the RGB components shared by the gradient.
static JHHeatmapColor JHHeatmapColorComponents(UIColor *color, JHHeatmapColor fallback) {
    JHHeatmapColor result;
    CGFloat *c = result.components;
    return [color getRed:&c[0] green:&c[1] blue:&c[2] alpha:&c[3]] ? result : fallback;
}

/// Use the same component interpolation for the legend and heatmap.
static JHHeatmapColor JHHeatmapInterpolate(JHHeatmapColor lower, JHHeatmapColor upper, double fraction) {
    JHHeatmapColor result = {0};
    for (NSUInteger i = 0; i < 4; i++) {
        result.components[i] = lower.components[i] + (upper.components[i] - lower.components[i]) * fraction;
    }
    return result;
}

/// Extract finite values accepted by matrix and calendar layouts.
static double JHHeatmapValue(id value) {
    double number = [value isKindOfClass:NSNumber.class] ? [value doubleValue] : NAN;
    return isfinite(number) ? number : NAN;
}

/// Clamp the color fraction even when the signed domain span exceeds the floating-point limit.
static double JHHeatmapColorFraction(double value, double lower, double upper) {
    if (value < lower) return 0;
    if (value > upper) return 1;
    if (lower == upper) return 0.5;
    double width = upper - lower;
    return isfinite(width) ? (value - lower) / width : (value / 2 - lower / 2) / (upper / 2 - lower / 2);
}

/// Calculate cell edges and gutters from row and column indexes.
static CGRect JHHeatmapCell(CGRect plot, CGFloat width, CGFloat height, CGFloat gutter, NSUInteger row, NSUInteger column) {
    return CGRectMake(plot.origin.x + width * column, plot.origin.y + height * row, width - gutter, height - gutter);
}

/// Extract only the civil date, without the local clock time or time zone offset.
static NSDateComponents *JHHeatmapDayComponents(NSCalendar *calendar, NSDate *date) {
    return [calendar components:NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                        fromDate:date];
}

/// Lay out consecutive calendar cells in UTC and skip nonexistent local dates when converting back.
static NSDate *JHHeatmapLocalDay(NSCalendar *calendar, NSCalendar *civilCalendar, NSDate *civilDay) {
    if (!civilDay) return nil;
    NSDate *date = [calendar dateFromComponents:JHHeatmapDayComponents(civilCalendar, civilDay)];
    if (!date) return nil;
    NSDate *roundTrip = [civilCalendar dateFromComponents:JHHeatmapDayComponents(calendar, date)];
    return [civilDay isEqualToDate:roundTrip] ? [calendar startOfDayForDate:date] : nil;
}

@interface JHHeatmapChart ()
@property (nonatomic, copy) NSCalendar *placementCalendar;
@property (nonatomic, copy) NSCalendar *civilCalendar;
@property (nonatomic, strong) NSDate *firstWeek;
@property (nonatomic) NSRange calendarDays;
@property (nonatomic) BOOL usesCalendarXLabels;
@property (nonatomic) BOOL usesCalendarYLabels;
@property (nonatomic, copy) NSArray<NSData *> *renderedRows;
@property (nonatomic, copy) NSCalendar *renderedPlacementCalendar;
@property (nonatomic, strong) NSDateFormatter *readoutDateFormatter;
@property (nonatomic, copy) NSCalendar *renderedCivilCalendar;
@property (nonatomic, strong) NSDate *renderedFirstWeek;
@property (nonatomic) NSRange renderedCalendarDays;
@property (nonatomic) BOOL hasMissingTails;
@property (nonatomic, copy) NSArray<NSString *> *renderedXLabels;
@property (nonatomic, copy) NSArray<NSString *> *renderedYLabels;
@property (nonatomic) NSUInteger rowCount;
@property (nonatomic) NSUInteger columnCount;
@property (nonatomic) NSUInteger renderedCellCount;
@property (nonatomic) double colorMinimum;
@property (nonatomic) double colorMaximum;
@end

@implementation JHHeatmapChart

/// Initialize a programmatically created heatmap.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureHeatmap];
    return self;
}

/// Restore the same palette and insets when decoding.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureHeatmap];
    return self;
}

/// Configure the continuous color scale and a neutral missing-value color.
- (void)configureHeatmap {
    self.contentInsets = UIEdgeInsetsMake(10, 42, 24, 12);
    self.contentMode = UIViewContentModeRedraw;
    self.backgroundColor = UIColor.whiteColor;
    _minimumColor = [UIColor colorWithRed:0.87 green:0.94 blue:0.98 alpha:1];
    _maximumColor = [UIColor colorWithRed:0.07 green:0.32 blue:0.62 alpha:1];
    _missingColor = [UIColor colorWithWhite:0.94 alpha:1];
    _showsColorScale = YES;
}

/// Clear generated calendar labels on returning to matrix mode and preserve caller-supplied labels.
- (void)setValues:(NSArray<NSArray *> *)values {
    _values = [values copy];
    if (_usesCalendarXLabels) self.xLabels = nil;
    if (_usesCalendarYLabels) self.yLabels = nil;
    _placementCalendar = nil;
    _civilCalendar = nil;
    _firstWeek = nil;
    _calendarDays = NSMakeRange(0, 0);
}

/// Mirror the upper triangle and skip incomplete pairs without shifting observation indexes.
- (void)setCorrelationSeries:(NSArray<NSArray *> *)series labels:(NSArray<NSString *> *)labels {
    NSMutableArray<NSArray *> *matrix = [NSMutableArray array];
    for (NSUInteger i = 0; i < series.count; i++) {
        NSArray *a = [series[i] isKindOfClass:NSArray.class] ? series[i] : @[];
        NSMutableArray *row = [NSMutableArray arrayWithCapacity:series.count];
        for (NSUInteger j = 0; j < i; j++) [row addObject:matrix[j][i]];
        for (NSUInteger j = i; j < series.count; j++) {
            NSArray *b = [series[j] isKindOfClass:NSArray.class] ? series[j] : @[];
            JHLinearFit fit = JHFitPairs(MIN(a.count,b.count), ^BOOL(NSUInteger k, double *x, double *y) {
                if (![a[k] isKindOfClass:NSNumber.class] || ![b[k] isKindOfClass:NSNumber.class]) return NO;
                *x = [a[k] doubleValue];
                *y = [b[k] doubleValue];
                return YES;
            });
            [row addObject:isfinite(fit.correlation) ? @(fit.correlation) : NSNull.null];
        }
        [matrix addObject:[row copy]];
    }
    self.values = matrix;
    self.xLabels = labels;
    self.yLabels = labels;
    self.colorDomain = @[@(-1), @1];
}

/// Explicit column labels also apply in matrix mode.
- (void)setXLabels:(NSArray<NSString *> *)xLabels {
    _xLabels = [xLabels copy];
    _usesCalendarXLabels = NO;
}

/// Explicit row labels also apply in matrix mode.
- (void)setYLabels:(NSArray<NSString *> *)yLabels {
    _yLabels = [yLabels copy];
    _usesCalendarYLabels = NO;
}

/// Use civil dates for week columns so daylight saving and the international date line do not shift a date's weekday cell.
- (void)setCalendarValues:(NSDictionary<NSDate *, NSNumber *> *)values
                 fromDate:(NSDate *)startDate
              throughDate:(NSDate *)endDate
                 calendar:(NSCalendar *)calendar {
    self.values = nil;
    self.xLabels = nil;
    self.yLabels = nil;
    if (!startDate || !endDate || !isfinite(startDate.timeIntervalSinceReferenceDate) ||
        !isfinite(endDate.timeIntervalSinceReferenceDate)) return;
    NSDate *start = [calendar startOfDayForDate:startDate], *end = [calendar startOfDayForDate:endDate];
    if ([start compare:end] == NSOrderedDescending) {
#if DEBUG
        NSLog(@"JHHeatmapChart: calendar start date follows end date");
#endif
        return;
    }
    NSCalendar *civilCalendar = [calendar copy];
    civilCalendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    NSDate *civilStart = [civilCalendar dateFromComponents:JHHeatmapDayComponents(calendar, start)];
    NSDate *civilEnd = [civilCalendar dateFromComponents:JHHeatmapDayComponents(calendar, end)];
    if (!civilStart || !civilEnd) return;
    NSUInteger weekday = [civilCalendar component:NSCalendarUnitWeekday fromDate:civilStart];
    NSUInteger offset = (weekday + 7 - calendar.firstWeekday) % 7;
    NSDate *firstWeek = [civilCalendar dateByAddingUnit:NSCalendarUnitDay value:-(NSInteger)offset toDate:civilStart options:0];
    if (!firstWeek) return;
    NSInteger days = [civilCalendar components:NSCalendarUnitDay fromDate:firstWeek toDate:civilEnd options:0].day;
    if (days < (NSInteger)offset || days == NSDateComponentUndefined) return;
    NSUInteger weeks = days / 7 + 1;
    NSMutableArray<NSMutableArray *> *grid = [NSMutableArray arrayWithCapacity:7];
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:weeks];
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = calendar.locale ?: NSLocale.currentLocale;
    formatter.calendar = calendar;
    formatter.timeZone = calendar.timeZone;
    for (NSUInteger row = 0; row < 7; row++) {
        [grid addObject:[NSMutableArray arrayWithCapacity:weeks]];
        for (NSUInteger column = 0; column < weeks; column++) [grid[row] addObject:NSNull.null];
    }
    for (NSUInteger column = 0; column < weeks; column++) [labels addObject:@""];

    // Add each timestamp's local offset to compare it directly with UTC civil week boundaries.
    NSTimeZone *timeZone = calendar.timeZone;
    NSTimeInterval civilOrigin = firstWeek.timeIntervalSinceReferenceDate;
    NSMutableDictionary<NSNumber *, NSDate *> *latest = [NSMutableDictionary dictionary];
    for (NSDate *date in values) {
        NSTimeInterval instant = date.timeIntervalSinceReferenceDate;
        NSNumber *value = values[date];
        if (!isfinite(instant) || !isfinite(JHHeatmapValue(value))) continue;
        double day = floor((instant - civilOrigin + [timeZone secondsFromGMTForDate:date]) / (24 * 60 * 60));
        if (day < offset || day > days) continue;
        NSUInteger index = (NSUInteger)day;
        NSNumber *key = @(index);
        NSDate *previous = latest[key];
        if (previous && [previous compare:date] != NSOrderedAscending) continue;
        latest[key] = date;
        grid[index % 7][index / 7] = value;
    }
    // Convert only populated dates and month boundaries for sparse calendars, avoiding daily round trips between time zones.
    formatter.dateFormat = @"MMM";
    NSDate *civilDay = civilStart;
    while ([civilDay compare:civilEnd] != NSOrderedDescending) {
        NSDate *day = JHHeatmapLocalDay(calendar, civilCalendar, civilDay);
        if (day) {
            NSInteger index = [civilCalendar components:NSCalendarUnitDay fromDate:firstWeek toDate:civilDay options:0].day;
            labels[index / 7] = [formatter stringFromDate:day];
        }
        NSDate *monthStart = nil;
        NSTimeInterval interval = 0;
        if (![civilCalendar rangeOfUnit:NSCalendarUnitMonth startDate:&monthStart interval:&interval forDate:civilDay]) break;
        NSDate *next = [monthStart dateByAddingTimeInterval:interval];
        if ([next compare:civilDay] != NSOrderedDescending) break;
        civilDay = next;
    }
    NSMutableArray *weekdays = [NSMutableArray arrayWithCapacity:7];
    NSArray *symbols = formatter.veryShortWeekdaySymbols;
    for (NSUInteger i = 0; i < 7; i++) [weekdays addObject:symbols[(calendar.firstWeekday - 1 + i) % 7]];
    self.values = grid;
    self.xLabels = labels;
    self.yLabels = weekdays;
    _usesCalendarXLabels = YES;
    _usesCalendarYLabels = YES;
    _placementCalendar = [calendar copy];
    _civilCalendar = civilCalendar;
    _firstWeek = firstWeek;
    _calendarDays = NSMakeRange(offset, (NSUInteger)days - offset + 1);
}

/// Map cells back to dates, skipping leading and trailing blanks and dates that do not exist in the original time zone.
- (NSDate *)dateForRow:(NSUInteger)row column:(NSUInteger)column {
    if (row >= 7 || !_placementCalendar || column >= NSMaxRange(_calendarDays) / 7 + 1) return nil;
    NSUInteger index = column * 7 + row;
    if (!NSLocationInRange(index, _calendarDays)) return nil;
    NSDate *civilDay = [_civilCalendar dateByAddingUnit:NSCalendarUnitDay value:(NSInteger)index toDate:_firstWeek options:0];
    return JHHeatmapLocalDay(_placementCalendar, _civilCalendar, civilDay);
}

/// Cache only the submitted cells per row. Labels or longer rows can extend the grid without allocating padding values.
- (void)submitChartContent {
    _rowCount = MAX(_values.count, _yLabels.count);
    _columnCount = _xLabels.count;
    for (NSArray *row in _values) _columnCount = MAX(_columnCount, row.count);
    if (!_rowCount || !_columnCount) {
        [self clearChartContent];
        return;
    }
    NSMutableArray<NSData *> *rows = [NSMutableArray arrayWithCapacity:_values.count];
    _hasMissingTails = _values.count < _rowCount;
    _renderedCellCount = 0;
    double lower = INFINITY, upper = -INFINITY;
    for (NSArray *values in _values) {
        NSUInteger count = values.count;
        _renderedCellCount += count;
        _hasMissingTails |= count < _columnCount;
        NSMutableData *data = [NSMutableData dataWithLength:count * sizeof(double)];
        double *row = data.mutableBytes;
        for (NSUInteger column = 0; column < count; column++) {
            double value = JHHeatmapValue(values[column]);
            row[column] = value;
            if (isfinite(value)) {
                lower = fmin(lower, value);
                upper = fmax(upper, value);
            }
        }
        [rows addObject:data];
    }
    _colorMinimum = isfinite(lower) ? lower : 0;
    _colorMaximum = isfinite(upper) ? upper : 1;
    if (_colorDomain.count == 2) {
        double start = JHHeatmapValue(_colorDomain[0]), end = JHHeatmapValue(_colorDomain[1]);
        if (isfinite(start) && isfinite(end) && start <= end) {
            _colorMinimum = start;
            _colorMaximum = end;
        }
    }
    _renderedRows = rows;
    _renderedXLabels = [_xLabels copy];
    _renderedYLabels = [_yLabels copy];
    _readoutDateFormatter = nil;
    _renderedPlacementCalendar = _placementCalendar;
    _renderedCivilCalendar = _civilCalendar;
    _renderedFirstWeek = _firstWeek;
    _renderedCalendarDays = _calendarDays;
    [self setNeedsDisplay];
    [self presentChartContent:_rowCount > 0 && _columnCount > 0];
}

/// Remove the submitted grid and color scale.
- (void)clearChartContent {
    [super clearChartContent];
    _renderedRows = nil;
    _readoutDateFormatter = nil;
    _renderedPlacementCalendar = nil;
    _renderedCivilCalendar = nil;
    _renderedFirstWeek = nil;
    _hasMissingTails = NO;
    _renderedXLabels = nil;
    _renderedYLabels = nil;
    _rowCount = _columnCount = 0;
    _renderedCellCount = 0;
    [self setNeedsDisplay];
}

/// Keep calendar cells nearly square and fill the available grid area in matrix mode.
- (CGRect)gridRect {
    CGRect bounds = self.bounds;
    UIEdgeInsets insets = self.contentInsets;
    CGFloat width = MAX(0, bounds.size.width - insets.left - insets.right);
    CGFloat fontHeight = ceil([UIFont systemFontOfSize:self.xDescTextFontSize].lineHeight);
    CGFloat reserved = _showsColorScale ? MAX(insets.bottom + 24, [self scaleOffsetForFontHeight:fontHeight] + 8 + fontHeight)
        : insets.bottom;
    CGFloat height = MAX(0, bounds.size.height - insets.top - reserved);
    if (_renderedPlacementCalendar) {
        CGFloat side = MIN(width / _columnCount, height / _rowCount);
        width = side * _columnCount;
        height = side * _rowCount;
    }
    return CGRectMake(bounds.origin.x + insets.left, bounds.origin.y + insets.top, width, height);
}

/// Keep large column labels from overlapping the color scale.
- (CGFloat)scaleOffsetForFontHeight:(CGFloat)height {
    return MAX(19, height + 6);
}

/// Clip by column to preserve gutters and fill implicit missing cells at the end of each row together.
- (void)drawMissingTailsInPlot:(CGRect)plot cellWidth:(CGFloat)cellWidth cellHeight:(CGFloat)cellHeight
                       gutter:(CGFloat)gutter context:(CGContextRef)context {
    CGContextSaveGState(context);
    CGContextBeginPath(context);
    for (NSUInteger column = 0; column < _columnCount; column++) {
        CGContextAddRect(context, CGRectMake(plot.origin.x + cellWidth * column, plot.origin.y,
                                              cellWidth - gutter, plot.size.height));
    }
    CGContextClip(context);
    CGContextSetFillColorWithColor(context, _missingColor.CGColor);
    for (NSUInteger row = 0; row < _rowCount; row++) {
        NSUInteger count = row < _renderedRows.count ? _renderedRows[row].length / sizeof(double) : 0;
        if (count == _columnCount) continue;
        // Start at the preceding cell's right edge to avoid double antialiasing the first missing cell.
        CGFloat x = plot.origin.x + cellWidth * count - gutter;
        CGContextFillRect(context, CGRectMake(x, plot.origin.y + cellHeight * row,
                                              CGRectGetMaxX(plot) - x, cellHeight - gutter));
    }
    CGContextRestoreGState(context);
}

/// Batch dense cells by color. Limit temporary rectangle arrays by processing blocks and preserve the fill alpha.
- (void)drawDenseCellsInPlot:(CGRect)plot width:(CGFloat)width height:(CGFloat)height gutter:(CGFloat)gutter
                       from:(JHHeatmapColor)lower to:(JHHeatmapColor)upper context:(CGContextRef)context {
    for (NSUInteger first = 0; first < _renderedRows.count; first += 16) {
        NSUInteger end = MIN(first + 16, _renderedRows.count);
        NSUInteger count = 0;
        for (NSUInteger row = first; row < end; row++) count += _renderedRows[row].length / sizeof(double);
        if (!count) continue;
        NSMutableData *bucketData = [NSMutableData dataWithLength:count * sizeof(uint16_t)];
        uint16_t *buckets = bucketData.mutableBytes;
        NSUInteger sizes[JHHeatmapMissingBucket + 1] = {0};
        NSUInteger index = 0;
        for (NSUInteger row = first; row < end; row++) {
            NSData *data = _renderedRows[row];
            const double *values = data.bytes;
            for (NSUInteger column = 0; column < data.length / sizeof(double); column++) {
                double value = values[column];
                NSUInteger bucket = isfinite(value) ?
                    (NSUInteger)round(JHHeatmapColorFraction(value, _colorMinimum, _colorMaximum) * JHHeatmapColorSteps) :
                    JHHeatmapMissingBucket;
                buckets[index++] = (uint16_t)bucket;
                sizes[bucket]++;
            }
        }

        NSUInteger ends[JHHeatmapMissingBucket + 1];
        NSUInteger offset = 0;
        for (NSUInteger bucket = 0; bucket <= JHHeatmapMissingBucket; bucket++) {
            ends[bucket] = offset;
            offset += sizes[bucket];
        }
        NSMutableData *geometry = [NSMutableData dataWithLength:count * sizeof(CGRect)];
        CGRect *rects = geometry.mutableBytes;
        index = 0;
        for (NSUInteger row = first; row < end; row++) {
            NSUInteger columns = _renderedRows[row].length / sizeof(double);
            for (NSUInteger column = 0; column < columns; column++) {
                rects[ends[buckets[index++]]++] = JHHeatmapCell(plot, width, height, gutter, row, column);
            }
        }
        for (NSUInteger bucket = 0; bucket <= JHHeatmapMissingBucket; bucket++) {
            if (!sizes[bucket]) continue;
            if (bucket == JHHeatmapMissingBucket) {
                CGContextSetFillColorWithColor(context, _missingColor.CGColor);
            } else {
                JHHeatmapColor color = JHHeatmapInterpolate(lower, upper, bucket / (double)JHHeatmapColorSteps);
                CGContextSetRGBFillColor(context, color.components[0], color.components[1], color.components[2], color.components[3]);
            }
            CGContextFillRects(context, rects + ends[bucket] - sizes[bucket], sizes[bucket]);
        }
    }
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw the grid using the color scale and calculate shared row edges consistently to avoid accumulating rounding error.
- (void)drawChartContentInRect:(CGRect)rect {
    if (!_renderedRows) return;
    CGRect plot = [self gridRect];
    if (CGRectIsEmpty(plot)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    JHHeatmapColor lower = JHHeatmapColorComponents(_minimumColor, (JHHeatmapColor){{0.87, 0.94, 0.98, 1}});
    JHHeatmapColor upper = JHHeatmapColorComponents(_maximumColor, (JHHeatmapColor){{0.07, 0.32, 0.62, 1}});
    CGFloat cellWidth = plot.size.width / _columnCount, cellHeight = plot.size.height / _rowCount;
    CGFloat gutter = MIN(1, MIN(cellWidth, cellHeight) / 4);
    if (_hasMissingTails) {
        [self drawMissingTailsInPlot:plot cellWidth:cellWidth cellHeight:cellHeight gutter:gutter context:context];
    }
    // Reorder fills only when neighboring cells are at least one device pixel apart so edge blending stays equivalent.
    CGAffineTransform device = CGContextGetCTM(context);
    BOOL separatePixels = device.b == 0 && device.c == 0 && gutter * MIN(fabs(device.a), fabs(device.d)) >= 1;
    if (_renderedCellCount >= 2048 && separatePixels) {
        [self drawDenseCellsInPlot:plot width:cellWidth height:cellHeight gutter:gutter from:lower to:upper context:context];
    } else {
        [self drawCellsInPlot:plot width:cellWidth height:cellHeight gutter:gutter from:lower to:upper context:context];
    }
    [self drawLabelsInPlot:plot cellWidth:cellWidth cellHeight:cellHeight context:context];
    if (_showsColorScale) [self drawScaleBelowPlot:plot from:lower to:upper context:context];
}

/// Draw each cell directly in regular grids.
- (void)drawCellsInPlot:(CGRect)plot width:(CGFloat)width height:(CGFloat)height gutter:(CGFloat)gutter
                  from:(JHHeatmapColor)lower to:(JHHeatmapColor)upper context:(CGContextRef)context {
    for (NSUInteger row = 0; row < _renderedRows.count; row++) {
        NSData *data = _renderedRows[row];
        const double *values = data.bytes;
        for (NSUInteger column = 0; column < data.length / sizeof(double); column++) {
            double value = values[column];
            if (isfinite(value)) {
                double fraction = JHHeatmapColorFraction(value, _colorMinimum, _colorMaximum);
                JHHeatmapColor color = JHHeatmapInterpolate(lower, upper, fraction);
                CGContextSetRGBFillColor(context, color.components[0], color.components[1], color.components[2], color.components[3]);
            } else {
                CGContextSetFillColorWithColor(context, _missingColor.CGColor);
            }
            CGContextFillRect(context, JHHeatmapCell(plot, width, height, gutter, row, column));
        }
    }
}

/// Reserve space for row and column titles and skip overlapping month labels in dense calendars.
- (void)drawLabelsInPlot:(CGRect)plot cellWidth:(CGFloat)width cellHeight:(CGFloat)height context:(CGContextRef)context {
    UIFont *xFont = [UIFont systemFontOfSize:self.xDescTextFontSize];
    UIFont *yFont = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGFloat xHeight = ceil(xFont.lineHeight), yHeight = ceil(yFont.lineHeight);
    CGFloat labelEnd = -CGFLOAT_MAX;
    CGFloat labelY = CGRectGetMaxY(plot) + 3;
    for (NSUInteger i = 0; labelY + xHeight <= CGRectGetMaxY(self.bounds) &&
         i < MIN(_columnCount, _renderedXLabels.count); i++) {
        NSString *label = _renderedXLabels[i];
        if (!label.length) continue;
        CGFloat size = MIN(self.bounds.size.width, ceil([label sizeWithAttributes:@{NSFontAttributeName:xFont}].width));
        CGRect frame = JHChartFrameInsideBounds(CGRectMake(plot.origin.x + width * (i + 0.5) - size / 2,
                                                           labelY, size, xHeight), self.bounds);
        if (CGRectGetMinX(frame) < labelEnd) continue;
        [self drawBoundedAxisLabel:label frame:frame color:self.xAndYLineColor font:xFont context:context];
        labelEnd = CGRectGetMaxX(frame) + 3;
    }
    labelEnd = -CGFLOAT_MAX;
    CGFloat availableLeft = MAX(0, plot.origin.x - CGRectGetMinX(self.bounds) - 4);
    for (NSUInteger i = 0; i < MIN(_rowCount, _renderedYLabels.count); i++) {
        NSString *label = _renderedYLabels[i];
        CGFloat size = MIN(availableLeft, ceil([label sizeWithAttributes:@{NSFontAttributeName:yFont}].width));
        CGRect frame = JHChartFrameInsideBounds(CGRectMake(plot.origin.x - size - 4,
            plot.origin.y + height * (i + 0.5) - yHeight / 2, size, yHeight), self.bounds);
        if (CGRectGetMinY(frame) < labelEnd) continue;
        [self drawBoundedAxisLabel:label frame:frame color:self.xAndYLineColor font:yFont context:context];
        labelEnd = CGRectGetMaxY(frame) + 2;
    }
}

/// Use the same gradient endpoints for the legend and cells to show the encoded data range.
- (void)drawScaleBelowPlot:(CGRect)plot from:(JHHeatmapColor)lower to:(JHHeatmapColor)upper context:(CGContextRef)context {
    UIFont *font = [UIFont systemFontOfSize:self.xDescTextFontSize];
    CGFloat fontHeight = ceil(font.lineHeight);
    CGRect legend = CGRectMake(plot.origin.x, CGRectGetMaxY(plot) + [self scaleOffsetForFontHeight:fontHeight],
                               plot.size.width, 6);
    if (_colorMinimum == _colorMaximum) lower = upper = JHHeatmapInterpolate(lower, upper, 0.5);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGFloat components[] = {lower.components[0], lower.components[1], lower.components[2], lower.components[3],
                            upper.components[0], upper.components[1], upper.components[2], upper.components[3]};
    CGGradientRef gradient = CGGradientCreateWithColorComponents(rgb, components, NULL, 2);
    CGContextSaveGState(context);
    CGContextClipToRect(context, legend);
    CGContextDrawLinearGradient(context, gradient, legend.origin, CGPointMake(CGRectGetMaxX(legend), legend.origin.y), 0);
    CGContextRestoreGState(context);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(rgb);
    NSString *low = [NSString stringWithFormat:@"%.4g", _colorMinimum], *high = [NSString stringWithFormat:@"%.4g", _colorMaximum];
    CGFloat y = CGRectGetMaxY(legend) + 2;
    CGFloat lowWidth = ceil([low sizeWithAttributes:@{NSFontAttributeName:font}].width);
    CGFloat highWidth = ceil([high sizeWithAttributes:@{NSFontAttributeName:font}].width);
    CGFloat slotWidth = _colorMinimum == _colorMaximum ? legend.size.width : MAX(0, (legend.size.width - 3) / 2);
    if (lowWidth + highWidth + 3 <= legend.size.width) slotWidth = legend.size.width;
    [self drawBoundedAxisLabel:low frame:CGRectMake(legend.origin.x, y, MIN(slotWidth, lowWidth), fontHeight)
                        color:self.xAndYLineColor font:font context:context];
    if (_colorMinimum != _colorMaximum) {
        CGFloat width = MIN(slotWidth, highWidth);
        [self drawBoundedAxisLabel:high frame:CGRectMake(CGRectGetMaxX(legend) - width, y, width, fontHeight)
                            color:self.xAndYLineColor font:font context:context];
    }
}

/// Hit-test the rendered rows, columns, and gutters. Preserve missing positions without treating them as zero values.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    CGRect plot = [self gridRect];
    NSUInteger row = JHChartSlotAtPoint(point, plot, _rowCount, YES);
    NSUInteger col = JHChartSlotAtPoint(point, plot, _columnCount, NO);
    if (row == NSNotFound || col == NSNotFound) return nil;
    CGFloat width = plot.size.width / _columnCount, height = plot.size.height / _rowCount;
    CGFloat gutter = MIN(1, MIN(width, height) / 4);
    if (point.x >= plot.origin.x + (col + 1) * width - gutter ||
        point.y >= plot.origin.y + (row + 1) * height - gutter) return nil;
    NSString *x = col < _renderedXLabels.count ? _renderedXLabels[col] : [@(col + 1) stringValue];
    NSString *y = row < _renderedYLabels.count ? _renderedYLabels[row] : [@(row + 1) stringValue];
    NSString *title = [NSString stringWithFormat:@"%@ · %@", x, y];
    if (_renderedPlacementCalendar) {
        NSUInteger index = col * 7 + row;
        if (!NSLocationInRange(index, _renderedCalendarDays)) return nil;
        NSDate *day = [_renderedCivilCalendar dateByAddingUnit:NSCalendarUnitDay value:index toDate:_renderedFirstWeek options:0];
        NSDate *date = JHHeatmapLocalDay(_renderedPlacementCalendar, _renderedCivilCalendar, day);
        if (!date) return nil;
        if (!_readoutDateFormatter) {
            _readoutDateFormatter = [NSDateFormatter new];
            _readoutDateFormatter.locale = _renderedPlacementCalendar.locale ?: NSLocale.autoupdatingCurrentLocale;
            _readoutDateFormatter.calendar = _renderedPlacementCalendar;
            _readoutDateFormatter.timeZone = _renderedPlacementCalendar.timeZone;
            _readoutDateFormatter.dateStyle = NSDateFormatterMediumStyle;
        }
        title = [_readoutDateFormatter stringFromDate:date];
    }
    NSData *data = row < _renderedRows.count ? _renderedRows[row] : nil;
    const double *values = data.bytes;
    double value = col < data.length / sizeof(double) ? values[col] : NAN;
    return [[JHChartDataSelection alloc] initWithIndex:row secondaryIndex:col title:title
        readings:isfinite(value) ? @{@"Value":@(value)} : @{}];
}

/// Visit visible cells only. Calendar padding outside the submitted range has no anchor.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = [self gridRect], visible = CGRectIntersection(plot,layout.visibleRect);
    if (CGRectIsEmpty(visible) || !_rowCount || !_columnCount) return;
    CGFloat w = plot.size.width / _columnCount, h = plot.size.height / _rowCount;
    CGFloat gutter = MIN(1,MIN(w,h)/4);
    NSUInteger first = MAX(0,floor((CGRectGetMinX(visible)-plot.origin.x)/w));
    NSUInteger end = MIN(_columnCount,ceil((CGRectGetMaxX(visible)-plot.origin.x)/w));
    NSUInteger row = MAX(0,floor((CGRectGetMinY(visible)-plot.origin.y)/h));
    NSUInteger limit = MIN(_rowCount,ceil((CGRectGetMaxY(visible)-plot.origin.y)/h));
    [layout enumerateRange:NSMakeRange(row,limit-row) usingBlock:^(NSUInteger i) {
        NSData *data = i < self->_renderedRows.count ? self->_renderedRows[i] : nil;
        const double *values = data.bytes;
        [layout enumerateColumns:NSMakeRange(first,end-first) row:i usingBlock:^(NSUInteger j) {
            if (self->_renderedPlacementCalendar && !NSLocationInRange(j*7+i,self->_renderedCalendarDays)) return;
            CGRect frame = CGRectMake(plot.origin.x+j*w,plot.origin.y+i*h,w-gutter,h-gutter);
            double value = j < data.length/sizeof(double) ? values[j] : NAN;
            [layout addIndex:i secondary:j point:JHOverlayCenter(frame) frame:frame value:value];
        }];
    }];
}
@end
