#import "JHGanttChart.h"

@implementation JHGanttTask

/// 仅接受有序日期及可用于绘制的进度值。
- (instancetype)initWithTitle:(NSString *)title startDate:(NSDate *)startDate endDate:(NSDate *)endDate
                       progress:(double)progress {
    if (!startDate || !endDate || !isfinite(startDate.timeIntervalSinceReferenceDate) ||
        !isfinite(endDate.timeIntervalSinceReferenceDate) || [startDate compare:endDate] == NSOrderedDescending ||
        !isfinite(progress) || progress < 0 || progress > 1) return nil;
    if ((self = [super init])) {
        _title = [title copy];
        _startDate = [startDate copy];
        _endDate = [endDate copy];
        _progress = progress;
    }
    return self;
}

@end

@interface JHGanttChart ()
@property (nonatomic, copy) NSArray<JHGanttTask *> *renderedTasks;
@property (nonatomic, copy) NSDictionary<NSNumber *, NSIndexSet *> *renderedPredecessors;
@property (nonatomic, strong) NSDateFormatter *renderedFormatter;
@property (nonatomic) NSTimeInterval firstTime;
@property (nonatomic) NSTimeInterval lastTime;
@end

@implementation JHGanttChart

/// 初始化代码创建的甘特图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureGantt];
    return self;
}

/// 归档后的甘特图也具有相同的标签、默认颜色和手势。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureGantt];
    return self;
}

/// 配置日期、标题、排期条与依赖线所用的共同绘制样式。
- (void)configureGantt {
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    self.contentInsets = UIEdgeInsetsMake(16, 10, 24, 14);
    self.yDescTextFontSize = 10;
    _taskColor = [UIColor colorWithRed:0.77 green:0.87 blue:0.96 alpha:1];
    _progressColor = [UIColor colorWithRed:0.13 green:0.44 blue:0.70 alpha:1];
    _dependencyColor = UIColor.darkGrayColor;
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)]];
}

/// 从当前快照读取原始行的有效任务。
- (JHGanttTask *)taskAtIndex:(NSUInteger)index {
    if (index >= _renderedTasks.count) return nil;
    id task = _renderedTasks[index];
    return [task isKindOfClass:JHGanttTask.class] ? task : nil;
}

/// 提交任务快照，日期轴覆盖起止范围。仅有一个里程碑时仍保留非零坐标域。
- (void)showAnimation {
    _renderedTasks = [_tasks copy];
    _renderedPredecessors = _predecessorsByTaskIndex ? [[NSDictionary alloc] initWithDictionary:_predecessorsByTaskIndex copyItems:YES] : nil;
    NSTimeInterval first = INFINITY, last = -INFINITY;
    for (NSUInteger i = 0; i < _renderedTasks.count; i++) {
        JHGanttTask *task = [self taskAtIndex:i];
        if (!task) continue;
        first = fmin(first, task.startDate.timeIntervalSinceReferenceDate);
        last = fmax(last, task.endDate.timeIntervalSinceReferenceDate);
    }
    if (!isfinite(first)) {
        [self clear];
        return;
    }
    if (first == last) {
        double pad = fmax(1800, fabs(first) * 0.001);
        first = fmax(-DBL_MAX, first - pad);
        last = fmin(DBL_MAX, last + pad);
    }
    _firstTime = first;
    _lastTime = last;
    _renderedFormatter = [_dateFormatter copy];
    if (!_renderedFormatter) {
        _renderedFormatter = [NSDateFormatter new];
        BOOL intraday = last - first < 86400;
        _renderedFormatter.dateStyle = intraday ? NSDateFormatterNoStyle : NSDateFormatterShortStyle;
        _renderedFormatter.timeStyle = intraday ? NSDateFormatterShortStyle : NSDateFormatterNoStyle;
    }
    [self setNeedsDisplay];
}

/// 清空显示内容，保留最后传入的配置。
- (void)clear {
    _renderedTasks = nil;
    _renderedPredecessors = nil;
    _renderedFormatter = nil;
    [self setNeedsDisplay];
}

/// 左侧为任务标题保留空间，右侧是线性时间轴。
- (CGRect)timelineRect {
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    CGFloat titleWidth = MAX(0, MIN(112, plot.size.width * 0.32));
    return CGRectMake(plot.origin.x + titleWidth, plot.origin.y, MAX(0, plot.size.width - titleWidth), MAX(0, plot.size.height));
}

/// 保留里程碑的半宽，使时间轴首尾的标记也能完整显示。
- (CGFloat)xForFraction:(double)fraction inPlot:(CGRect)plot {
    CGFloat padding = MIN(6, plot.size.width / 4);
    return plot.origin.x + padding + (plot.size.width - padding * 2) * fraction;
}

/// 依据日期的时间间隔计算横向位置。
- (CGFloat)xForDate:(NSDate *)date inPlot:(CGRect)plot {
    NSTimeInterval time = date.timeIntervalSinceReferenceDate, span = _lastTime - _firstTime;
    double fraction = isfinite(span) ? (time - _firstTime) / span :
        (time / 2 - _firstTime / 2) / (_lastTime / 2 - _firstTime / 2);
    return [self xForFraction:fraction inPlot:plot];
}

/// 任务条和里程碑使用相同的行中心，依赖线与命中检测复用其矩形。
- (CGRect)frameForTask:(JHGanttTask *)task index:(NSUInteger)index inPlot:(CGRect)plot {
    CGFloat rowHeight = plot.size.height / _renderedTasks.count;
    CGFloat x = [self xForDate:task.startDate inPlot:plot], end = [self xForDate:task.endDate inPlot:plot];
    CGFloat y = plot.origin.y + rowHeight * (index + 0.5);
    if ([task.startDate isEqualToDate:task.endDate]) {
        CGFloat side = MIN(12, MIN(rowHeight * 0.60, plot.size.width / 2));
        return CGRectMake(x - side / 2, y - side / 2, side, side);
    }
    CGFloat height = MIN(20, rowHeight * 0.55);
    return CGRectMake(x, y - height / 2, MAX(0, end - x), height);
}

/// 用真实图形的边界进行点击定位，避免在里程碑外角误选。
- (NSUInteger)taskIndexAtPoint:(CGPoint)point {
    CGRect plot = [self timelineRect];
    if (!_renderedTasks.count || CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return NSNotFound;
    NSUInteger index = (NSUInteger)((point.y - plot.origin.y) / plot.size.height * _renderedTasks.count);
    JHGanttTask *task = [self taskAtIndex:index];
    if (!task) return NSNotFound;
    CGRect frame = [self frameForTask:task index:index inPlot:plot];
    if (!CGRectContainsPoint(frame, point)) return NSNotFound;
    if ([task.startDate isEqualToDate:task.endDate]) {
        CGFloat distance = fabs(point.x - CGRectGetMidX(frame)) + fabs(point.y - CGRectGetMidY(frame));
        if (distance > frame.size.width / 2) return NSNotFound;
    }
    return index;
}

/// 在同一快照上返回点击对应的任务和原始索引。
- (void)handleTap:(UITapGestureRecognizer *)tap {
    id<JHGanttChartDelegate> delegate = self.delegate;
    if (![delegate respondsToSelector:@selector(ganttChart:didSelectTask:index:)]) return;
    NSUInteger index = [self taskIndexAtPoint:[tap locationInView:self]];
    if (index != NSNotFound) [delegate ganttChart:self didSelectTask:[self taskAtIndex:index] index:index];
}

/// 绘制单条完工到开工的依赖线，箭头朝向后置任务的起点。
- (void)drawDependenciesInPlot:(CGRect)plot context:(CGContextRef)context {
    CGContextSetLineWidth(context, 1);
    CGContextSetStrokeColorWithColor(context, _dependencyColor.CGColor);
    [_renderedPredecessors enumerateKeysAndObjectsUsingBlock:^(NSNumber *target, NSIndexSet *sources, BOOL *stop) {
        NSUInteger end = target.unsignedIntegerValue;
        JHGanttTask *successor = [self taskAtIndex:end];
        if (!successor) return;
        CGRect destination = [self frameForTask:successor index:end inPlot:plot];
        [sources enumerateIndexesUsingBlock:^(NSUInteger start, BOOL *halt) {
            JHGanttTask *predecessor = [self taskAtIndex:start];
            if (!predecessor || start == end) return;
            CGRect source = [self frameForTask:predecessor index:start inPlot:plot];
            CGFloat fromX = CGRectGetMaxX(source), fromY = CGRectGetMidY(source);
            CGFloat toX = CGRectGetMinX(destination), toY = CGRectGetMidY(destination);
            CGFloat bend = toX >= fromX ? (fromX + toX) / 2 : MIN(CGRectGetMaxX(plot), fromX + 8);
            CGFloat arrowSide = toX >= fromX ? -4 : 4;
            CGContextMoveToPoint(context, fromX, fromY);
            CGContextAddLineToPoint(context, bend, fromY);
            CGContextAddLineToPoint(context, bend, toY);
            CGContextAddLineToPoint(context, toX, toY);
            CGContextMoveToPoint(context, toX + arrowSide, toY - 2.5);
            CGContextAddLineToPoint(context, toX, toY);
            CGContextAddLineToPoint(context, toX + arrowSide, toY + 2.5);
            CGContextStrokePath(context);
        }];
    }];
}

/// 排期需要区分进度，例如 40% 进度只占任务条前 40%，里程碑绘制为菱形。
- (void)drawTask:(JHGanttTask *)task frame:(CGRect)frame context:(CGContextRef)context {
    if ([task.startDate isEqualToDate:task.endDate]) {
        CGContextSetFillColorWithColor(context, _progressColor.CGColor);
        CGContextMoveToPoint(context, CGRectGetMidX(frame), CGRectGetMinY(frame));
        CGContextAddLineToPoint(context, CGRectGetMaxX(frame), CGRectGetMidY(frame));
        CGContextAddLineToPoint(context, CGRectGetMidX(frame), CGRectGetMaxY(frame));
        CGContextAddLineToPoint(context, CGRectGetMinX(frame), CGRectGetMidY(frame));
        CGContextClosePath(context);
        CGContextFillPath(context);
    } else {
        CGContextSetFillColorWithColor(context, _taskColor.CGColor);
        CGContextFillRect(context, frame);
        CGContextSetFillColorWithColor(context, _progressColor.CGColor);
        frame.size.width *= task.progress;
        CGContextFillRect(context, frame);
    }
}

/// 在相同的时间坐标上绘制依赖、任务进度和时间标签。
- (void)drawRect:(CGRect)rect {
    CGRect plot = [self timelineRect];
    if (!_renderedTasks.count || CGRectIsEmpty(plot)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextClipToRect(context, plot);
    [self drawDependenciesInPlot:plot context:context];
    for (NSUInteger i = 0; i < _renderedTasks.count; i++) {
        JHGanttTask *task = [self taskAtIndex:i];
        if (task) [self drawTask:task frame:[self frameForTask:task index:i inPlot:plot] context:context];
    }
    CGContextRestoreGState(context);
    UIFont *font = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGFloat rowHeight = plot.size.height / _renderedTasks.count;
    CGFloat left = CGRectGetMinX(self.bounds) + self.contentInsets.left;
    if (rowHeight >= font.lineHeight) {
        for (NSUInteger i = 0; i < _renderedTasks.count; i++) {
            JHGanttTask *task = [self taskAtIndex:i];
            if (!task) continue;
            CGRect label = CGRectMake(left, plot.origin.y + (i + 0.5) * rowHeight - font.lineHeight / 2,
                                      MAX(0, plot.origin.x - left - 5), ceil(font.lineHeight));
            [self drawText:task.title context:context atPoint:label WithColor:self.xAndYLineColor font:font];
        }
    }
    self.chartOrigin = CGPointMake(plot.origin.x, CGRectGetMaxY(plot));
    [self drawLineWithContext:context andStarPoint:self.chartOrigin andEndPoint:CGPointMake(CGRectGetMaxX(plot), self.chartOrigin.y)
             andIsDottedLine:NO andColor:self.xAndYLineColor];
    NSMutableArray<NSString *> *ticks = [NSMutableArray arrayWithCapacity:5];
    for (NSUInteger i = 0; i <= 4; i++) {
        double fraction = i / 4.0;
        NSDate *date = [NSDate dateWithTimeIntervalSinceReferenceDate:_firstTime * (1 - fraction) + _lastTime * fraction];
        [ticks addObject:[_renderedFormatter stringFromDate:date] ?: @""];
    }
    [self drawHorizontalTicks:ticks origin:self.chartOrigin width:plot.size.width labelOffset:5 position:^CGFloat(NSUInteger index) {
        return [self xForFraction:index / 4.0 inPlot:plot];
    } context:context];
}

@end
