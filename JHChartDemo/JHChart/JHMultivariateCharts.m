#import "JHMultivariateCharts.h"
#import "JHPlotInternal.h"

@interface JHParallelChart ()
@property (nonatomic) BOOL filtering;
@property (nonatomic) NSUInteger filterIndex;
@property (nonatomic) double filterLow;
@property (nonatomic) double filterHigh;
@end

@implementation JHParallelChart

/// A new submission starts a new set of dimension ranges.
- (NSArray *)snapshotRows {
    _filtering = NO;
    return [super snapshotRows];
}

/// Use the submitted rows for filtering, even if the caller has already assigned a new dataset.
- (BOOL)filterColumn:(NSUInteger)column minimum:(double)minimum maximum:(double)maximum {
    if (column >= self.columnCount || !isfinite(minimum) || !isfinite(maximum) || minimum > maximum) return NO;
    _filterIndex = column;
    _filterLow = minimum;
    _filterHigh = maximum;
    _filtering = YES;
    [self invalidatePlot];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventFilter
        details:@{@"source":@"column", @"index":@(column), @"minimum":@(minimum), @"maximum":@(maximum)}];
    return YES;
}

/// Restore the full set without replaying the initial animation.
- (void)clearFilter {
    if (!_filtering) return;
    _filtering = NO;
    [self invalidatePlot];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventFilter details:@{@"source":@"reset"}];
}

/// Keep the original scale while filtering and break a path at every missing dimension.
- (void)buildPlot:(CGRect)area {
    NSUInteger n = self.columnCount;
    if (n < 2 || area.size.height < 60 || area.size.width < 48) return;
    CGRect grid = CGRectMake(area.origin.x+19,area.origin.y+32,area.size.width-38,area.size.height-50);
    NSMutableData *ranges = [NSMutableData dataWithLength:n*2*sizeof(double)];
    double *low = ranges.mutableBytes, *high = low+n;
    for (NSUInteger j = 0; j < n; j++) {
        low[j] = INFINITY;
        high[j] = -INFINITY;
        for (NSUInteger i = 0; i < self.rowCount; i++) {
            double value = [self valueAtRow:i column:j];
            low[j] = fmin(low[j],value);
            high[j] = fmax(high[j],value);
        }
        CGPoint a = JHPlotPoint(grid,j/(double)(n-1),0), b = CGPointMake(a.x,CGRectGetMaxY(grid));
        [self stroke:JHPlotLine(a,b) color:[UIColor colorWithWhite:0.8 alpha:1] width:1.2 selection:nil];
        CGFloat width = MIN(72, grid.size.width/(n-1));
        [self caption:[self columnTitle:j] center:CGPointMake(a.x,a.y-25) width:width size:11 color:nil];
        if (!isfinite(high[j])) continue;
        [self caption:[NSString stringWithFormat:@"%.3g",high[j]] center:CGPointMake(a.x,a.y-10) width:width size:9 color:nil];
        [self caption:[NSString stringWithFormat:@"%.3g",low[j]] center:CGPointMake(a.x,b.y+10) width:width size:9 color:nil];
    }
    for (NSUInteger i = 0; i < self.rowCount; i++) {
        double key = _filtering ? [self valueAtRow:i column:_filterIndex] : 0;
        BOOL match = !_filtering || (key >= _filterLow && key <= _filterHigh);
        UIColor *ink = [[self colorAt:i] colorWithAlphaComponent:match ? 0.85 : 0.08];
        NSMutableDictionary *readings = [NSMutableDictionary dictionary];
        UIBezierPath *line = [UIBezierPath bezierPath], *dots = [UIBezierPath bezierPath];
        BOOL connected = NO;
        for (NSUInteger j = 0; j < n; j++) {
            double value = [self valueAtRow:i column:j];
            if (!isfinite(value)) { connected = NO; continue; }
            readings[[self columnTitle:j]] = @(value);
            double unit = MAX(fabs(high[j]),fabs(low[j]));
            double y = high[j] == low[j] ? 0.5 : (high[j]/unit-value/unit)/(high[j]/unit-low[j]/unit);
            CGPoint p = JHPlotPoint(grid,j/(double)(n-1),y);
            if (connected) [line addLineToPoint:p];
            else [line moveToPoint:p];
            [dots appendPath:JHPlotCircle(p, 3)];
            connected = YES;
        }
        if (!readings.count) continue;
        JHChartDataSelection *hit = match ? JHPlotSelection(i,NSNotFound,[self rowTitle:i],readings) : nil;
        [self stroke:line color:ink width:match ? 2 : 1 selection:hit];
        [self anchorLastMarkAt:line.currentPoint];
        [self fill:dots color:ink selection:hit];
    }
}
@end

@implementation JHTernaryChart

/// Map the three fractions to barycentric coordinates in an equilateral triangle.
- (void)buildPlot:(CGRect)area {
    if (self.columnCount != 3) return;
    CGFloat side = MIN(area.size.width - 46, (area.size.height-48)*2/sqrt(3));
    if (side < 1) return;
    CGFloat h = side*sqrt(3)/2;
    CGRect box = CGRectMake(CGRectGetMidX(area)-side/2,CGRectGetMidY(area)-h/2,side,h);
    CGPoint a = JHPlotPoint(box,0.5,0), b = JHPlotPoint(box,0,1), c = JHPlotPoint(box,1,1);
    UIColor *grid = [UIColor colorWithWhite:0.87 alpha:1];
    for (NSUInteger i = 1; i < 5; i++) {
        double t = i / 5.0;
        CGPoint left = JHPlotPoint(box,(1-t)/2,t), right = JHPlotPoint(box,(1+t)/2,t);
        [self stroke:JHPlotLine(left,right) color:grid width:0.8 selection:nil];
        [self stroke:JHPlotLine(left,JHPlotPoint(box,1-t,1)) color:grid width:0.8 selection:nil];
        [self stroke:JHPlotLine(right,JHPlotPoint(box,t,1)) color:grid width:0.8 selection:nil];
    }
    UIBezierPath *triangle = JHPlotLine(a,b);
    [triangle addLineToPoint:c];
    [triangle closePath];
    [self stroke:triangle color:UIColor.grayColor width:1 selection:nil];
    [self caption:[self columnTitle:0] center:CGPointMake(a.x,a.y-13) width:100 size:12 color:nil];
    [self caption:[self columnTitle:1] center:CGPointMake(b.x,b.y+14) width:90 size:12 color:nil];
    [self caption:[self columnTitle:2] center:CGPointMake(c.x,c.y+14) width:90 size:12 color:nil];
    for (NSUInteger i = 0; i < self.rowCount; i++) {
        double x = [self valueAtRow:i column:0], y = [self valueAtRow:i column:1], z = [self valueAtRow:i column:2];
        if (!(x >= 0 && y >= 0 && z >= 0)) continue;
        double unit = MAX(x,MAX(y,z));
        if (!unit) continue;
        x /= unit; y /= unit; z /= unit;
        double total = x+y+z;
        CGPoint p = JHPlotPoint(box,(0.5*x+z)/total,(y+z)/total);
        NSDictionary *details = @{[self columnTitle:0]:@(100*x/total),[self columnTitle:1]:@(100*y/total),
                                  [self columnTitle:2]:@(100*z/total)};
        JHChartDataSelection *hit = JHPlotSelection(i,NSNotFound,[self rowTitle:i],details);
        [self fill:JHPlotCircle(p,6) color:[self colorAt:i] selection:hit];
        [self stroke:JHPlotCircle(p,6) color:UIColor.whiteColor width:1.5 selection:nil];
        [self hitPath:JHPlotCircle(p,10) selection:hit];
    }
}
@end

@implementation JHChordChart

/// Allocate each node's circumference to its incoming and outgoing links, then join matching arc pairs.
- (void)buildPlot:(CGRect)area {
    NSUInteger n = self.rowCount;
    CGFloat radius = MIN(area.size.width-86, area.size.height-52)/2;
    if (n < 2 || n != self.columnCount || radius < 2) return;
    double maximum = 0;
    for (NSUInteger i = 0; i < n; i++) {
        for (NSUInteger j = 0; j < n; j++) if (i != j) maximum = fmax(maximum,[self valueAtRow:i column:j]);
    }
    if (!maximum) return;
    NSMutableData *storage = [NSMutableData dataWithLength:n*2*sizeof(double)];
    double *totals = storage.mutableBytes, *angles = totals+n;
    double sum = 0;
    for (NSUInteger i = 0; i < n; i++) {
        for (NSUInteger j = 0; j < n; j++) {
            if (i == j) continue;
            double weight = fmax(0,[self valueAtRow:i column:j])/maximum;
            totals[i] += weight;
            totals[j] += weight;
            sum += 2*weight;
        }
    }
    CGPoint center = JHPlotPoint(area,0.5,0.5);
    double gap = MIN(0.07, M_PI/n), unit = (M_PI*2-n*gap)/sum, cursor = -M_PI_2;
    for (NSUInteger i = 0; i < n; i++) {
        angles[i] = cursor;
        double next = cursor + totals[i]*unit;
        if (totals[i] > 0) {
            UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:center radius:radius+6
                         startAngle:cursor endAngle:next clockwise:YES];
            [self stroke:arc color:[self colorAt:i] width:8 selection:nil];
            [self caption:[self rowTitle:i] center:JHPolarPoint(center,radius+23,(cursor+next)/2)
                    width:65 size:11 color:[self colorAt:i]];
        }
        cursor = next + gap;
    }
    for (NSUInteger i = 0; i < n; i++) {
        for (NSUInteger j = 0; j < n; j++) {
            double value = [self valueAtRow:i column:j];
            if (i == j || !(value > 0)) continue;
            double width = value/maximum*unit;
            UIBezierPath *ribbon = [UIBezierPath bezierPathWithArcCenter:center radius:radius
                            startAngle:angles[i] endAngle:angles[i]+width clockwise:YES];
            [ribbon addCurveToPoint:JHPolarPoint(center,radius,angles[j]) controlPoint1:center controlPoint2:center];
            [ribbon addArcWithCenter:center radius:radius startAngle:angles[j] endAngle:angles[j]+width clockwise:YES];
            [ribbon addCurveToPoint:JHPolarPoint(center,radius,angles[i]) controlPoint1:center controlPoint2:center];
            [ribbon closePath];
            NSString *name = [NSString stringWithFormat:@"%@ → %@",[self rowTitle:i],[self rowTitle:j]];
            [self fill:ribbon color:[[self colorAt:i] colorWithAlphaComponent:0.55]
                selection:JHPlotSelection(i,j,name,@{@"Flow":@(value)})];
            [self anchorLastMarkAt:JHPolarPoint(center,radius*0.95,angles[i]+width/2)];
            angles[i] += width;
            angles[j] += width;
        }
    }
}
@end
