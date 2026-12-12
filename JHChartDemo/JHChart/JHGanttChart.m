#import "JHGanttChart.h"
#import "JHChartRenderingInternal.h"

@implementation JHGanttTask

/// Accept ordered dates and drawable progress values.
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

typedef struct {
    CGRect frame;
    BOOL milestone;
} JHGanttTaskFrame;

@interface JHGanttChart ()
@property (nonatomic, copy) NSArray<JHGanttTask *> *renderedTasks;
@property (nonatomic, copy) NSDictionary<NSNumber *, NSIndexSet *> *renderedPredecessors;
@property (nonatomic, strong) NSDateFormatter *renderedFormatter;
@property (nonatomic, strong) NSDateFormatter *defaultFormatter;
@property (nonatomic, copy) NSArray<NSString *> *renderedTicks;
@property (nonatomic, strong) NSData *taskFrames;
@property (nonatomic) CGRect framePlot;
@property (nonatomic) NSTimeInterval firstTime;
@property (nonatomic) NSTimeInterval lastTime;
@end

@implementation JHGanttChart

/// Initialize a programmatically created Gantt chart.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureGantt];
    return self;
}

/// Restore labels, default colors, and gestures when decoding a Gantt chart.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureGantt];
    return self;
}

/// Configure shared styling for dates, titles, task bars, and dependencies.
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

/// Read the valid task at its original row in the current snapshot.
- (JHGanttTask *)taskAtIndex:(NSUInteger)index {
    if (index >= _renderedTasks.count) return nil;
    id task = _renderedTasks[index];
    return [task isKindOfClass:JHGanttTask.class] ? task : nil;
}

/// Submit the task snapshot and span the start and end dates. Keep a nonzero date domain for a single milestone.
- (void)submitChartContent {
    _renderedTasks = [_tasks copy];
    _renderedPredecessors = _predecessorsByTaskIndex ? [[NSDictionary alloc] initWithDictionary:_predecessorsByTaskIndex copyItems:YES] : nil;
    _taskFrames = nil;
    NSTimeInterval first = INFINITY, last = -INFINITY;
    for (NSUInteger i = 0; i < _renderedTasks.count; i++) {
        JHGanttTask *task = [self taskAtIndex:i];
        if (!task) continue;
        first = fmin(first, task.startDate.timeIntervalSinceReferenceDate);
        last = fmax(last, task.endDate.timeIntervalSinceReferenceDate);
    }
    if (!isfinite(first)) {
        [self clearChartContent];
        return;
    }
    if (first == last) {
        double pad = fmax(1800, fabs(first) * 0.001);
        first = fmax(-DBL_MAX, first - pad);
        last = fmin(DBL_MAX, last + pad);
    }
    NSDateFormatter *formatter = _dateFormatter ? [_dateFormatter copy] : [self defaultFormatterForIntraday:last - first < 86400];
    if (formatter != _renderedFormatter || first != _firstTime || last != _lastTime) _renderedTicks = nil;
    _renderedFormatter = formatter;
    _firstTime = first;
    _lastTime = last;
    [self setNeedsDisplay];
    [self presentChartContent:_renderedTasks.count > 0];
}

/// Reuse the default date formatter until display granularity, locale, or time zone changes.
- (NSDateFormatter *)defaultFormatterForIntraday:(BOOL)intraday {
    NSDateFormatterStyle dateStyle = intraday ? NSDateFormatterNoStyle : NSDateFormatterShortStyle;
    NSLocale *locale = NSLocale.currentLocale;
    NSTimeZone *timeZone = NSTimeZone.defaultTimeZone;
    if (!_defaultFormatter || _defaultFormatter.dateStyle != dateStyle ||
        ![_defaultFormatter.locale isEqual:locale] || ![_defaultFormatter.timeZone isEqual:timeZone]) {
        NSDateFormatter *formatter = [NSDateFormatter new];
        formatter.locale = locale;
        formatter.timeZone = timeZone;
        formatter.dateStyle = dateStyle;
        formatter.timeStyle = intraday ? NSDateFormatterShortStyle : NSDateFormatterNoStyle;
        _defaultFormatter = formatter;
    }
    return _defaultFormatter;
}

/// Clear the displayed chart and keep the last provided settings.
- (void)clearChartContent {
    [super clearChartContent];
    _renderedTasks = nil;
    _renderedPredecessors = nil;
    _renderedFormatter = nil;
    _renderedTicks = nil;
    _taskFrames = nil;
    [self setNeedsDisplay];
}

/// Reserve the left side for task titles and the right side for the linear timeline.
- (CGRect)timelineRect {
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    CGFloat titleWidth = MAX(0, MIN(112, plot.size.width * 0.32));
    return CGRectMake(plot.origin.x + titleWidth, plot.origin.y, MAX(0, plot.size.width - titleWidth), MAX(0, plot.size.height));
}

/// Inset the timeline by a milestone's half-width so endpoint markers fit.
- (CGFloat)xForFraction:(double)fraction inPlot:(CGRect)plot {
    CGFloat padding = MIN(6, plot.size.width / 4);
    return plot.origin.x + padding + (plot.size.width - padding * 2) * fraction;
}

/// Map horizontal position from the elapsed time between dates.
- (CGFloat)xForDate:(NSDate *)date inPlot:(CGRect)plot {
    NSTimeInterval time = date.timeIntervalSinceReferenceDate, span = _lastTime - _firstTime;
    double fraction = isfinite(span) ? (time - _firstTime) / span :
        (time / 2 - _firstTime / 2) / (_lastTime / 2 - _firstTime / 2);
    return [self xForFraction:fraction inPlot:plot];
}

/// Center task bars and milestones on their rows and share their frames with dependency drawing and hit testing.
- (JHGanttTaskFrame)frameForTask:(JHGanttTask *)task index:(NSUInteger)index inPlot:(CGRect)plot {
    if (!task) return (JHGanttTaskFrame){CGRectNull, NO};
    CGFloat rowHeight = plot.size.height / _renderedTasks.count;
    CGFloat x = [self xForDate:task.startDate inPlot:plot];
    CGFloat y = plot.origin.y + rowHeight * (index + 0.5);
    if ([task.startDate isEqualToDate:task.endDate]) {
        CGFloat side = MIN(12, MIN(rowHeight * 0.60, plot.size.width / 2));
        return (JHGanttTaskFrame){CGRectMake(x - side / 2, y - side / 2, side, side), YES};
    }
    CGFloat end = [self xForDate:task.endDate inPlot:plot];
    CGFloat height = MIN(20, rowHeight * 0.55);
    return (JHGanttTaskFrame){CGRectMake(x, y - height / 2, MAX(0, end - x), height), NO};
}

/// Compute each task's screen rectangle once per timeline projection.
- (NSData *)taskFramesInPlot:(CGRect)plot {
    if (_taskFrames && CGRectEqualToRect(_framePlot, plot)) return _taskFrames;
    NSUInteger count = _renderedTasks.count;
    NSMutableData *data = [NSMutableData dataWithLength:count * sizeof(JHGanttTaskFrame)];
    JHGanttTaskFrame *frames = data.mutableBytes;
    for (NSUInteger i = 0; i < count; i++) frames[i] = [self frameForTask:[self taskAtIndex:i] index:i inPlot:plot];
    _taskFrames = data;
    _framePlot = plot;
    return data;
}

/// Hit-test the actual shape to exclude the empty corners around milestones.
- (NSUInteger)taskIndexAtPoint:(CGPoint)point {
    CGRect plot = [self timelineRect];
    if (!_renderedTasks.count || CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return NSNotFound;
    NSUInteger index = (NSUInteger)((point.y - plot.origin.y) / plot.size.height * _renderedTasks.count);
    if (index >= _renderedTasks.count) return NSNotFound;
    const JHGanttTaskFrame *frames = _taskFrames.bytes;
    JHGanttTaskFrame layout = frames && CGRectEqualToRect(_framePlot, plot) ? frames[index] :
                              [self frameForTask:[self taskAtIndex:index] index:index inPlot:plot];
    CGRect frame = layout.frame;
    if (!CGRectContainsPoint(frame, point)) return NSNotFound;
    if (layout.milestone) {
        CGFloat distance = fabs(point.x - CGRectGetMidX(frame)) + fabs(point.y - CGRectGetMidY(frame));
        if (distance > frame.size.width / 2) return NSNotFound;
    }
    return index;
}

/// Return the tapped task and original index from the same rendered snapshot.
- (void)handleTap:(UITapGestureRecognizer *)tap {
    id<JHGanttChartDelegate> delegate = self.delegate;
    NSUInteger index = [self taskIndexAtPoint:[tap locationInView:self]];
    if (index == NSNotFound) { [self dismissTooltip]; return; }
    JHGanttTask *task = [self taskAtIndex:index];
    if ([delegate respondsToSelector:@selector(ganttChart:didSelectTask:index:)]) [delegate ganttChart:self didSelectTask:task index:index];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection
        details:@{@"source":@"task", @"index":@(index), @"task":task}];
}

/// Draw a finish-to-start dependency with its arrow pointing at the dependent task's start.
- (void)drawDependenciesInPlot:(CGRect)plot frames:(const JHGanttTaskFrame *)frames context:(CGContextRef)context {
    CGContextSetLineWidth(context, 1);
    CGContextSetStrokeColorWithColor(context, _dependencyColor.CGColor);
    NSUInteger taskCount = _renderedTasks.count;
    [_renderedPredecessors enumerateKeysAndObjectsUsingBlock:^(NSNumber *target, NSIndexSet *sources, BOOL *stop) {
        NSUInteger end = target.unsignedIntegerValue;
        if (end >= taskCount || CGRectIsNull(frames[end].frame)) return;
        CGRect destination = frames[end].frame;
        [sources enumerateIndexesUsingBlock:^(NSUInteger start, BOOL *halt) {
            if (start >= taskCount || start == end || CGRectIsNull(frames[start].frame)) return;
            CGRect source = frames[start].frame;
            CGFloat fromX = CGRectGetMaxX(source), fromY = CGRectGetMidY(source);
            CGFloat toX = CGRectGetMinX(destination), toY = CGRectGetMidY(destination);
            CGFloat bend = toX >= fromX ? (fromX + toX) / 2 : MIN(CGRectGetMaxX(plot), fromX + 8);
            CGFloat arrowSide = toX >= fromX ? -4 : 4;
            CGPoint elbow[] = {{fromX, fromY}, {bend, fromY}, {bend, toY}, {toX, toY}};
            CGPoint arrow[] = {{toX + arrowSide, toY - 2.5}, {toX, toY}, {toX + arrowSide, toY + 2.5}};
            CGContextAddLines(context, elbow, 4);
            CGContextAddLines(context, arrow, 3);
            CGContextStrokePath(context);
        }];
    }];
}

/// Fill only the completed portion of a task bar and draw milestones as diamonds.
- (void)drawTask:(JHGanttTask *)task layout:(JHGanttTaskFrame)layout context:(CGContextRef)context {
    CGRect frame = layout.frame;
    if (layout.milestone) {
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

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw dependencies, progress, and date labels in the same time coordinates.
- (void)drawChartContentInRect:(CGRect)rect {
    CGRect plot = [self timelineRect];
    if (!_renderedTasks.count || CGRectIsEmpty(plot)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    __attribute__((objc_precise_lifetime)) NSData *layout = [self taskFramesInPlot:plot];
    const JHGanttTaskFrame *frames = layout.bytes;
    CGContextSaveGState(context);
    CGContextClipToRect(context, plot);
    [self drawDependenciesInPlot:plot frames:frames context:context];
    for (NSUInteger i = 0; i < _renderedTasks.count; i++) {
        if (!CGRectIsNull(frames[i].frame)) [self drawTask:_renderedTasks[i] layout:frames[i] context:context];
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
    [self drawHorizontalTicks:[self ganttTimeTicks] origin:self.chartOrigin width:plot.size.width labelOffset:5 position:^CGFloat(NSUInteger index) {
        return [self xForFraction:index / 4.0 inPlot:plot];
    } context:context];
}

/// Reuse timeline labels on progress updates and rotation. Reformat them when the date style or range changes.
- (NSArray<NSString *> *)ganttTimeTicks {
    if (!_renderedTicks) {
        NSMutableArray<NSString *> *ticks = [NSMutableArray arrayWithCapacity:5];
        for (NSUInteger i = 0; i <= 4; i++) {
            double fraction = i / 4.0;
            NSDate *date = [NSDate dateWithTimeIntervalSinceReferenceDate:_firstTime * (1 - fraction) + _lastTime * fraction];
            [ticks addObject:[_renderedFormatter stringFromDate:date] ?: @""];
        }
        _renderedTicks = ticks;
    }
    return _renderedTicks;
}

/// Use task and milestone frames from the submitted timeline.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = [self timelineRect];
    if (CGRectIsEmpty(plot)) return;
    [layout enumerateRange:NSMakeRange(0,_renderedTasks.count) usingBlock:^(NSUInteger i) {
        JHGanttTask *task = [self taskAtIndex:i];
        if (!task) return;
        CGRect frame = [self frameForTask:task index:i inPlot:plot].frame;
        if (!CGRectIsEmpty(frame)) [layout addIndex:i secondary:NSNotFound point:JHOverlayCenter(frame) frame:frame value:task.progress];
    }];
}
@end
