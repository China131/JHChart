#import "JHHeatmapChart.h"
#import "JHChartRenderingInternal.h"

typedef struct { CGFloat components[4]; } JHHeatmapColor;

enum { JHHeatmapColorSteps = 1024, JHHeatmapMissingBucket = JHHeatmapColorSteps + 1 };

/// UIKit 颜色转换到渐变共用的 RGB 分量。
static JHHeatmapColor JHHeatmapColorComponents(UIColor *color, JHHeatmapColor fallback) {
    JHHeatmapColor result;
    CGFloat *c = result.components;
    return [color getRed:&c[0] green:&c[1] blue:&c[2] alpha:&c[3]] ? result : fallback;
}

/// 让图例和网格共享分量插值规则。
static JHHeatmapColor JHHeatmapInterpolate(JHHeatmapColor lower, JHHeatmapColor upper, double fraction) {
    JHHeatmapColor result = {0};
    for (NSUInteger i = 0; i < 4; i++) {
        result.components[i] = lower.components[i] + (upper.components[i] - lower.components[i]) * fraction;
    }
    return result;
}

/// 取普通矩阵和日历均可接受的有限数值。
static double JHHeatmapValue(id value) {
    double number = [value isKindOfClass:NSNumber.class] ? [value doubleValue] : NAN;
    return isfinite(number) ? number : NAN;
}

/// 钳制颜色范围，允许包含跨度超出浮点上限的正负组合。
static double JHHeatmapColorFraction(double value, double lower, double upper) {
    if (value < lower) return 0;
    if (value > upper) return 1;
    if (lower == upper) return 0.5;
    double width = upper - lower;
    return isfinite(width) ? (value - lower) / width : (value / 2 - lower / 2) / (upper / 2 - lower / 2);
}

/// 按行列计算同一单元格的边缘和间隙。
static CGRect JHHeatmapCell(CGRect plot, CGFloat width, CGFloat height, CGFloat gutter, NSUInteger row, NSUInteger column) {
    return CGRectMake(plot.origin.x + width * column, plot.origin.y + height * row, width - gutter, height - gutter);
}

/// 只提取民用日期，不携带本地时钟或时区偏移。
static NSDateComponents *JHHeatmapDayComponents(NSCalendar *calendar, NSDate *date) {
    return [calendar components:NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                        fromDate:date];
}

/// UTC 用于安排连续日期格子。转换回原时区时跳过当地不存在的日期。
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

/// 初始化程序创建的热力图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureHeatmap];
    return self;
}

/// 解档时使用同样的调色板与边距。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureHeatmap];
    return self;
}

/// 配置连续色阶与用于标识缺测的中性色。
- (void)configureHeatmap {
    self.contentInsets = UIEdgeInsetsMake(10, 42, 24, 12);
    self.contentMode = UIViewContentModeRedraw;
    self.backgroundColor = UIColor.whiteColor;
    _minimumColor = [UIColor colorWithRed:0.87 green:0.94 blue:0.98 alpha:1];
    _maximumColor = [UIColor colorWithRed:0.07 green:0.32 blue:0.62 alpha:1];
    _missingColor = [UIColor colorWithWhite:0.94 alpha:1];
    _showsColorScale = YES;
}

/// 切回矩阵时清除自动日期标签，保留调用方自行设置的标签。
- (void)setValues:(NSArray<NSArray *> *)values {
    _values = [values copy];
    if (_usesCalendarXLabels) self.xLabels = nil;
    if (_usesCalendarYLabels) self.yLabels = nil;
    _placementCalendar = nil;
    _civilCalendar = nil;
    _firstWeek = nil;
    _calendarDays = NSMakeRange(0, 0);
}

/// 显式赋值的列标签可继续用于普通矩阵。
- (void)setXLabels:(NSArray<NSString *> *)xLabels {
    _xLabels = [xLabels copy];
    _usesCalendarXLabels = NO;
}

/// 显式赋值的行标签可继续用于普通矩阵。
- (void)setYLabels:(NSArray<NSString *> *)yLabels {
    _yLabels = [yLabels copy];
    _usesCalendarYLabels = NO;
}

/// 用民用日期确定周列，夏令时和国际日期变更线不会改变格子的星期位置。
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

    // 把实际时间加上当时的时区偏移，就能直接与 UTC 民用周起点比较。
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
    // 稀疏日历仅转换有值的日期和月份边界，不逐日往返两个时区。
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

/// 还原日期格，跳过首尾周空白以及原时区不存在的日期。
- (NSDate *)dateForRow:(NSUInteger)row column:(NSUInteger)column {
    if (row >= 7 || !_placementCalendar || column >= NSMaxRange(_calendarDays) / 7 + 1) return nil;
    NSUInteger index = column * 7 + row;
    if (!NSLocationInRange(index, _calendarDays)) return nil;
    NSDate *civilDay = [_civilCalendar dateByAddingUnit:NSCalendarUnitDay value:(NSInteger)index toDate:_firstWeek options:0];
    return JHHeatmapLocalDay(_placementCalendar, _civilCalendar, civilDay);
}

/// 每行只缓存实际输入。标签或较长的行可以扩展网格，但不创建填充值。
- (void)showAnimation {
    _rowCount = MAX(_values.count, _yLabels.count);
    _columnCount = _xLabels.count;
    for (NSArray *row in _values) _columnCount = MAX(_columnCount, row.count);
    if (!_rowCount || !_columnCount) {
        [self clear];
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

/// 移除已经提交的网格与色阶。
- (void)clear {
    [super clear];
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

/// 让日历接近方格，普通矩阵填满为网格保留的区域。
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

/// 避免字号较大时列标题盖住色条。
- (CGFloat)scaleOffsetForFontHeight:(CGFloat)height {
    return MAX(19, height + 6);
}

/// 按列裁剪以保留间隙，每行末尾的隐式缺失单元格合并填充。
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
        // 从前一格的右边缘开始，避免首个缺失格的左边缘重复抗锯齿。
        CGFloat x = plot.origin.x + cellWidth * count - gutter;
        CGContextFillRect(context, CGRectMake(x, plot.origin.y + cellHeight * row,
                                              CGRectGetMaxX(plot) - x, cellHeight - gutter));
    }
    CGContextRestoreGState(context);
}

/// 密集网格按色阶批量填充。分段限制临时矩形数组，同一颜色保持完整的透明度。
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

/// 按色阶绘制网格。同一行的相邻边缘使用相同表达式计算，防止累积舍入误差。
- (void)drawRect:(CGRect)rect {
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
    // 只有相邻单元格之间至少隔一个设备像素时，重排填色才不会改变边缘混色。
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

/// 普通网格直接绘制每个单元格。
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

/// 为行列标题保留足够的字符空间，遇到密集日期时跳过重叠的月份标题。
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

/// 图例与单元格共用渐变端点，展示实际用于颜色编码的数值范围。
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

/// 使用网格绘制的行列和间隔，缺失格保留坐标而不填入零值。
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

@end
