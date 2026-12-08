#import "JHHeatmapChart.h"

typedef struct { CGFloat components[4]; } JHHeatmapColor;

/// UIKit 颜色转换到渐变共用的 RGB 分量。
static JHHeatmapColor JHHeatmapColorComponents(UIColor *color, JHHeatmapColor fallback) {
    JHHeatmapColor result;
    CGFloat *c = result.components;
    return [color getRed:&c[0] green:&c[1] blue:&c[2] alpha:&c[3]] ? result : fallback;
}

/// 让图例和网格共享分量插值规则。
static JHHeatmapColor JHHeatmapInterpolate(JHHeatmapColor lower, JHHeatmapColor upper, double fraction) {
    JHHeatmapColor result;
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
@property (nonatomic) BOOL hasMissingTails;
@property (nonatomic, copy) NSArray<NSString *> *renderedXLabels;
@property (nonatomic, copy) NSArray<NSString *> *renderedYLabels;
@property (nonatomic) NSUInteger rowCount;
@property (nonatomic) NSUInteger columnCount;
@property (nonatomic) double colorMinimum;
@property (nonatomic) double colorMaximum;
@property (nonatomic) BOOL renderedCalendar;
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

    NSMutableDictionary<NSDate *, NSDate *> *latest = [NSMutableDictionary dictionary];
    for (NSDate *date in values) {
        if (!isfinite(date.timeIntervalSinceReferenceDate) || !isfinite(JHHeatmapValue(values[date]))) continue;
        NSDate *day = [calendar startOfDayForDate:date];
        if ([day compare:start] == NSOrderedAscending || [day compare:end] == NSOrderedDescending) continue;
        if (!latest[day] || [latest[day] compare:date] == NSOrderedAscending) latest[day] = date;
    }
    for (NSDate *day in latest) {
        NSDate *civilDay = [civilCalendar dateFromComponents:JHHeatmapDayComponents(calendar, day)];
        if (!civilDay) continue;
        NSInteger index = [civilCalendar components:NSCalendarUnitDay fromDate:firstWeek toDate:civilDay options:0].day;
        if (index >= (NSInteger)offset && index <= days) grid[index % 7][index / 7] = values[latest[day]];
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
    double lower = INFINITY, upper = -INFINITY;
    for (NSArray *values in _values) {
        NSUInteger count = values.count;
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
    _renderedCalendar = _placementCalendar != nil;
    [self setNeedsDisplay];
}

/// 移除已经提交的网格与色阶。
- (void)clear {
    _renderedRows = nil;
    _hasMissingTails = NO;
    _renderedXLabels = nil;
    _renderedYLabels = nil;
    _rowCount = _columnCount = 0;
    [self setNeedsDisplay];
}

/// 让日历接近方格，普通矩阵填满为网格保留的区域。
- (CGRect)gridRect {
    CGRect bounds = self.bounds;
    UIEdgeInsets insets = self.contentInsets;
    CGFloat width = MAX(0, bounds.size.width - insets.left - insets.right);
    CGFloat height = MAX(0, bounds.size.height - insets.top - insets.bottom - (_showsColorScale ? 24 : 0));
    if (_renderedCalendar) {
        CGFloat side = MIN(width / _columnCount, height / _rowCount);
        width = side * _columnCount;
        height = side * _rowCount;
    }
    return CGRectMake(bounds.origin.x + insets.left, bounds.origin.y + insets.top, width, height);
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
            CGContextFillRect(context, CGRectMake(plot.origin.x + cellWidth * column, plot.origin.y + cellHeight * row,
                                                  cellWidth - gutter, cellHeight - gutter));
        }
    }
    [self drawLabelsInPlot:plot cellWidth:cellWidth cellHeight:cellHeight context:context];
    if (_showsColorScale) [self drawScaleBelowPlot:plot from:lower to:upper context:context];
}

/// 为行列标题保留足够的字符空间，遇到密集日期时跳过重叠的月份标题。
- (void)drawLabelsInPlot:(CGRect)plot cellWidth:(CGFloat)width cellHeight:(CGFloat)height context:(CGContextRef)context {
    CGFloat labelEnd = -CGFLOAT_MAX;
    for (NSUInteger i = 0; i < MIN(_columnCount, _renderedXLabels.count); i++) {
        NSString *label = _renderedXLabels[i];
        if (!label.length) continue;
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.xDescTextFontSize aimString:label];
        CGFloat x = MAX(CGRectGetMinX(self.bounds), MIN(plot.origin.x + width * (i + 0.5) - size.width / 2,
                                                      CGRectGetMaxX(self.bounds) - size.width));
        if (x < labelEnd) continue;
        [self drawText:label andContext:context atPoint:CGPointMake(x, CGRectGetMaxY(plot) + 3)
             WithColor:self.xAndYLineColor andFontSize:self.xDescTextFontSize];
        labelEnd = x + size.width + 3;
    }
    labelEnd = -CGFLOAT_MAX;
    for (NSUInteger i = 0; i < MIN(_rowCount, _renderedYLabels.count); i++) {
        NSString *label = _renderedYLabels[i];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:label];
        CGFloat y = plot.origin.y + height * (i + 0.5) - size.height / 2;
        if (y < labelEnd) continue;
        CGFloat x = MAX(CGRectGetMinX(self.bounds), plot.origin.x - size.width - 4);
        [self drawText:label andContext:context atPoint:CGPointMake(x, y)
             WithColor:self.xAndYLineColor andFontSize:self.yDescTextFontSize];
        labelEnd = y + size.height + 2;
    }
}

/// 图例与单元格共用渐变端点，展示实际用于颜色编码的数值范围。
- (void)drawScaleBelowPlot:(CGRect)plot from:(JHHeatmapColor)lower to:(JHHeatmapColor)upper context:(CGContextRef)context {
    CGRect legend = CGRectMake(plot.origin.x, CGRectGetMaxY(plot) + 19, plot.size.width, 6);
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
    CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.xDescTextFontSize aimString:high];
    CGFloat y = CGRectGetMaxY(legend) + 2;
    [self drawText:low andContext:context atPoint:CGPointMake(legend.origin.x, y)
         WithColor:self.xAndYLineColor andFontSize:self.xDescTextFontSize];
    if (_colorMinimum != _colorMaximum) {
        [self drawText:high andContext:context atPoint:CGPointMake(CGRectGetMaxX(legend) - size.width, y)
             WithColor:self.xAndYLineColor andFontSize:self.xDescTextFontSize];
    }
}

@end
