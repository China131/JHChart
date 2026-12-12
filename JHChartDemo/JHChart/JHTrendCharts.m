#import "JHTrendCharts.h"
#import "JHPlotInternal.h"

@interface JHSparklineChart ()
@property (nonatomic) JHSparklineStyle displayedStyle;
@property (nonatomic) double displayedBase;
@end

@implementation JHSparklineChart

/// Keep the encoding and its zero point consistent with the submitted samples.
- (NSArray *)snapshotRows {
    _displayedStyle = _style;
    _displayedBase = isfinite(_baseline) ? _baseline : 0;
    return [super snapshotRows];
}

/// Shade the interval down to the reference line with the correct positive or negative color.
- (void)shadeFrom:(CGPoint)a to:(CGPoint)b zero:(CGFloat)y {
    UIColor *ink = [self colorAt:_displayedStyle == JHSparklineStyleBaseline && a.y + b.y > 2*y ? 1 : 0];
    UIBezierPath *band = JHPlotLine(a,b);
    [band addLineToPoint:CGPointMake(b.x, y)];
    [band addLineToPoint:CGPointMake(a.x, y)];
    [band closePath];
    [self fill:band color:[ink colorWithAlphaComponent:0.22] selection:nil];
    [self stroke:JHPlotLine(a,b) color:ink width:2 selection:nil];
}

/// Normalize before subtraction to support signed values at both ends of the finite range.
- (void)buildPlot:(CGRect)area {
    BOOL bars = _displayedStyle == JHSparklineStyleColumn || _displayedStyle == JHSparklineStyleWinLoss;
    BOOL split = _displayedStyle == JHSparklineStyleBaseline;
    BOOL winLoss = _displayedStyle == JHSparklineStyleWinLoss;
    double low = _displayedStyle == JHSparklineStyleLine ? INFINITY : _displayedBase;
    double high = _displayedStyle == JHSparklineStyleLine ? -INFINITY : _displayedBase;
    for (NSUInteger i = 0; i < self.valueCount; i++) {
        low = fmin(low, [self valueAt:i]);
        high = fmax(high, [self valueAt:i]);
    }
    if (!isfinite(low) || !isfinite(high)) return;
    double unit = MAX(1, MAX(fabs(low), fabs(high))), range = high/unit - low/unit;
    CGFloat base = winLoss || range == 0 || _displayedStyle == JHSparklineStyleLine ? 0.5 :
        (high/unit - _displayedBase/unit) / range;
    CGFloat step = area.size.width / self.valueCount, y = JHPlotPoint(area, 0, base).y;
    if (bars || split) [self stroke:JHPlotLine(JHPlotPoint(area,0,base), JHPlotPoint(area,1,base))
                             color:[UIColor colorWithWhite:0.72 alpha:1] width:1 selection:nil];
    CGPoint last = CGPointZero;
    BOOL connected = NO;
    for (NSUInteger i = 0; i < self.valueCount; i++) {
        double value = [self valueAt:i];
        if (!isfinite(value)) { connected = NO; continue; }
        CGFloat fraction = range == 0 ? 0.5 : (high/unit - value/unit) / range;
        if (winLoss) fraction = value == _displayedBase ? 0.5 : (value > _displayedBase ? 0 : 1);
        CGPoint p = JHPlotPoint(area, (i+0.5)/self.valueCount, fraction);
        UIColor *ink = [self colorAt:(bars || split) && value < _displayedBase ? 1 : 0];
        if (bars) {
            CGRect rect = CGRectMake(p.x-step*0.37, MIN(p.y, y), step*0.74, MAX(1, fabs(p.y-y)));
            [self fill:[UIBezierPath bezierPathWithRect:rect] color:ink selection:nil];
        } else {
            if (connected) {
                if (_displayedStyle == JHSparklineStyleLine) {
                    [self stroke:JHPlotLine(last,p) color:ink width:2 selection:nil];
                } else if (split && (last.y-y)*(p.y-y) < 0) {
                    CGPoint cross = CGPointMake(last.x+(p.x-last.x)*(y-last.y)/(p.y-last.y), y);
                    [self shadeFrom:last to:cross zero:y];
                    [self shadeFrom:cross to:p zero:y];
                } else [self shadeFrom:last to:p zero:y];
            }
            if (!connected || i + 1 == self.valueCount || !isfinite([self valueAt:i+1])) {
                [self fill:JHPlotCircle(p, 2.8) color:ink selection:nil];
            }
        }
        CGRect slot = CGRectMake(p.x-step/2, area.origin.y, step, area.size.height);
        [self hitPath:[UIBezierPath bezierPathWithRect:slot] selection:[self selectionAt:i]];
        [self anchorLastMarkAt:p];
        connected = YES;
        last = p;
    }
}
@end

/// Compute the band bounds without adding captions during overlay layout.
static CGRect JHBandArea(CGRect area, BOOL key) {
    if (key && area.size.height > 68) {
        area.origin.y += 24;
        area.size.height -= 24;
    }
    area.size.height = MAX(0, area.size.height - 22);
    return area;
}

/// Add the color key once, when the chart rebuilds its paths.
static CGRect JHBuildBandArea(JHMatrixPlot *plot, CGRect area, BOOL key) {
    CGRect bands = JHBandArea(area, key && plot.columnCount);
    if (bands.origin.y > area.origin.y) {
        CGFloat step = area.size.width / plot.columnCount;
        for (NSUInteger j = 0; j < plot.columnCount && step >= 27; j++) {
            [plot caption:[plot columnTitle:j] center:CGPointMake(area.origin.x+(j+0.5)*step, area.origin.y+9)
                    width:step-2 size:11 color:[plot colorAt:j]];
        }
    }
    return bands;
}

/// Normalize positive category weights before summation, preserving blank and zero categories.
static double JHMatrixUnit(JHMatrixPlot *plot) {
    double unit = 0;
    for (NSUInteger i = 0; i < plot.rowCount; i++) {
        for (NSUInteger j = 0; j < plot.columnCount; j++) unit = fmax(unit, [plot valueAtRow:i column:j]);
    }
    return unit;
}

/// Sum a single stack using a common scale.
static double JHStackTotal(JHMatrixPlot *plot, NSUInteger row, double unit) {
    double total = 0;
    for (NSUInteger j = 0; j < plot.columnCount; j++) total += fmax(0, [plot valueAtRow:row column:j]) / unit;
    return total;
}

@interface JHMekkoChart ()
@property (nonatomic) JHMekkoStyle displayedStyle;
@end

@implementation JHMekkoChart

/// Freeze the interpretation of each table row.
- (NSArray *)snapshotRows {
    _displayedStyle = _style;
    return [super snapshotRows];
}

/// Allocate widths by totals, equal slots, or a separate measure. Preserve raw and normalized values for inspection.
- (void)buildPlot:(CGRect)area {
    BOOL variable = _displayedStyle == JHMekkoStyleVariwide;
    if (!self.columnCount || (variable && self.columnCount != 2)) return;
    area = JHBuildBandArea(self, area, !variable);
    double unit = JHMatrixUnit(self);
    if (CGRectIsEmpty(area) || !unit) return;
    double totalWidth = 0, maxHeight = 0;
    NSMutableArray<NSNumber *> *weights = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.rowCount; i++) {
        double width = 1;
        if (variable) {
            width = fmax(0, [self valueAtRow:i column:1]) / unit;
            if (width > 0) maxHeight = fmax(maxHeight, [self valueAtRow:i column:0]);
        } else if (_displayedStyle == JHMekkoStyleMarimekko) width = JHStackTotal(self,i,unit);
        [weights addObject:@(width)];
        totalWidth += width;
    }
    if (!totalWidth || (variable && !maxHeight)) return;
    CGFloat left = area.origin.x;
    for (NSUInteger i = 0; i < self.rowCount; i++) {
        CGFloat width = weights[i].doubleValue / totalWidth * area.size.width;
        if (width <= 0) continue;
        double sum = variable ? maxHeight : JHStackTotal(self,i,unit);
        CGFloat y = CGRectGetMaxY(area);
        double cumulative = 0;
        for (NSUInteger j = 0; j < (variable ? 1 : self.columnCount) && sum > 0; j++) {
            double value = [self valueAtRow:i column:j];
            if (!(value > 0)) continue;
            double share = variable ? value / sum : value / unit / sum;
            // Difference rounded cumulative shares so complete labels sum to exactly 100%.
            long previous = lround(100 * cumulative);
            cumulative += share;
            long percent = lround(100 * cumulative) - previous;
            CGFloat height = share * area.size.height;
            CGRect block = CGRectMake(left, y - height, width, height);
            y -= height;
            NSString *name = variable ? [self rowTitle:i] : [NSString stringWithFormat:@"%@ · %@", [self rowTitle:i], [self columnTitle:j]];
            NSDictionary *details = variable ? @{@"Height":@(value), @"Width":@([self valueAtRow:i column:1])} :
                @{@"Value":@(value), @"Percent":@(share*100)};
            JHChartDataSelection *hit = JHPlotSelection(i,j,name,details);
            UIBezierPath *path = [UIBezierPath bezierPathWithRect:block];
            [self fill:path color:[self colorAt:variable ? i : j] selection:hit];
            [self stroke:path color:UIColor.whiteColor width:MIN(2, width/6) selection:nil];
            if (width > 31 && height > 19) {
                NSString *text = variable ? [NSString stringWithFormat:@"%.3g", value] : [NSString stringWithFormat:@"%ld%%",percent];
                [self caption:text center:JHPlotPoint(block,0.5,0.5) width:width-3 size:11 color:UIColor.whiteColor];
            }
        }
        if (width > 16) [self caption:[self rowTitle:i] center:CGPointMake(left+width/2,CGRectGetMaxY(area)+13)
                               width:width-2 size:10 color:nil];
        left += width;
    }
}
@end

@implementation JHStreamgraphChart {
    double _stackUnit;
    double _stackPeak;
}

/// Interpolate adjacent stacks with monotone horizontal tangents. Split hits at the nearest time step.
- (void)buildPlot:(CGRect)area {
    _stackPeak = 0;
    if (self.rowCount < 2 || !self.columnCount) return;
    area = JHBuildBandArea(self, area, YES);
    double unit = JHMatrixUnit(self);
    if (!unit || CGRectIsEmpty(area)) return;
    NSMutableData *storage = [NSMutableData dataWithLength:self.rowCount*sizeof(double)];
    double *base = storage.mutableBytes;
    double peak = 0;
    for (NSUInteger i = 0; i < self.rowCount; i++) {
        base[i] = JHStackTotal(self,i,unit);
        peak = MAX(peak, base[i]);
    }
    _stackUnit = unit;
    _stackPeak = peak;
    CGFloat step = area.size.width/(self.rowCount-1);
    NSUInteger stride = MAX(1, (NSUInteger)ceil(27/step));
    for (NSUInteger i = 0; i < self.rowCount; i++) {
        base[i] = CGRectGetMidY(area) + area.size.height * base[i] / peak / 2;
        if (!(i % stride)) [self caption:[self rowTitle:i] center:CGPointMake(area.origin.x+i*step,CGRectGetMaxY(area)+13)
                                  width:MAX(25,step) size:10 color:nil];
    }
    for (NSUInteger j = 0; j < self.columnCount; j++) {
        CGFloat prevTop = 0, prevBottom = 0;
        UIBezierPath *band = [UIBezierPath bezierPath];
        for (NSUInteger i = 0; i < self.rowCount; i++) {
            double value = [self valueAtRow:i column:j];
            CGFloat x = area.origin.x + i*step, bottom = base[i];
            CGFloat top = bottom - fmax(0,value) / unit / peak * area.size.height;
            base[i] = top;
            if (!i) [band moveToPoint:CGPointMake(x,bottom)];
            else [band addCurveToPoint:CGPointMake(x,bottom) controlPoint1:CGPointMake(x-step/2,prevBottom)
                         controlPoint2:CGPointMake(x-step/2,bottom)];
            prevBottom = bottom;
            prevTop = top;
        }
        [band addLineToPoint:CGPointMake(CGRectGetMaxX(area),prevTop)];
        for (NSInteger i = (NSInteger)self.rowCount-2; i >= 0; i--) {
            CGFloat x = area.origin.x + i*step;
            [band addCurveToPoint:CGPointMake(x,base[i]) controlPoint1:CGPointMake(x+step/2,base[i+1])
                    controlPoint2:CGPointMake(x+step/2,base[i])];
        }
        [band closePath];
        [self fill:band color:[self colorAt:j] selection:JHPlotSelection(NSNotFound,j,[self columnTitle:j],@{})];
    }
}

/// Reuse normalized stack totals to place a view in the center of its original band.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    if (self.rowCount < 2 || !self.columnCount) return;
    CGRect area = JHBandArea(JHChartInsetPlot(self.bounds,self.contentInsets),YES);
    double unit = _stackUnit, peak = _stackPeak;
    if (peak <= 0 || CGRectIsEmpty(area)) return;
    [layout enumerateRange:NSMakeRange(0,self.rowCount) usingBlock:^(NSUInteger i) {
        CGFloat bottom = 0.5 + JHStackTotal(self,i,unit) / peak / 2;
        for (NSUInteger j = 0; j < self.columnCount; j++) {
            double value = [self valueAtRow:i column:j];
            if (!(value > 0)) continue;
            CGFloat height = value / unit / peak;
            CGPoint p = JHPlotPoint(area,(double)i/(self.rowCount-1),bottom-height/2);
            [layout addIndex:i secondary:j point:p value:value];
            bottom -= height;
        }
    }];
}

/// Test the curved band before resolving its nearest original time step.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    JHChartDataSelection *band = [super dataSelectionAtPoint:point];
    if (!band) return nil;
    CGRect area = JHChartInsetPlot(self.bounds, self.contentInsets);
    double t = (point.x-area.origin.x)/area.size.width;
    NSUInteger i = lround(MAX(0, MIN(1, t)) * (self.rowCount - 1));
    NSUInteger j = band.secondaryIndex;
    NSString *title = [NSString stringWithFormat:@"%@ · %@",[self rowTitle:i],[self columnTitle:j]];
    return JHPlotSelection(i,j,title,@{@"Value":@(fmax(0, [self valueAtRow:i column:j]))});
}
@end
