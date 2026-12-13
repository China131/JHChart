#import "JHPlotChart.h"
#import "JHChartRenderingInternal.h"

/// Shared geometry commands keep readout paths identical to the drawing.
@interface JHPlotChart (Geometry)
- (NSArray<NSArray *> *)snapshotRows;
- (void)buildPlot:(CGRect)area;
- (void)invalidatePlot;
/// Cache submitted paths on one surface when the projection has no captions.
- (void)cachePlotShapes;
/// Override the center of a hit path for curved or asymmetrical marks.
- (void)anchorLastMarkAt:(CGPoint)point;
- (UIColor *)colorAt:(NSUInteger)index;
- (void)fill:(UIBezierPath *)path color:(UIColor *)color selection:(JHChartDataSelection *)selection;
- (void)stroke:(UIBezierPath *)path color:(UIColor *)color width:(CGFloat)width selection:(JHChartDataSelection *)selection;
- (void)caption:(NSString *)text center:(CGPoint)center width:(CGFloat)width size:(CGFloat)size color:(UIColor *)color;
- (void)hitPath:(UIBezierPath *)path selection:(JHChartDataSelection *)selection;
@end

@interface JHValuePlot (Geometry)
- (NSUInteger)valueCount;
- (double)valueAt:(NSUInteger)index;
- (NSString *)labelAt:(NSUInteger)index;
- (JHChartDataSelection *)selectionAt:(NSUInteger)index;
@end

@interface JHMatrixPlot (Geometry)
- (NSUInteger)rowCount;
- (NSUInteger)columnCount;
- (double)valueAtRow:(NSUInteger)row column:(NSUInteger)column;
- (NSString *)rowTitle:(NSUInteger)index;
- (NSString *)columnTitle:(NSUInteger)index;
@end

/// Convert a polar coordinate to UIKit's clockwise local coordinates.
static inline CGPoint JHPolarPoint(CGPoint center, CGFloat radius, CGFloat angle) {
    return CGPointMake(center.x + radius * cos(angle), center.y + radius * sin(angle));
}

/// Obtain a point at normalized coordinates in the available drawing area.
static inline CGPoint JHPlotPoint(CGRect area, CGFloat x, CGFloat y) {
    return CGPointMake(area.origin.x + x * area.size.width, area.origin.y + y * area.size.height);
}

/// Join two plot positions.
static inline UIBezierPath *JHPlotLine(CGPoint a, CGPoint b) {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:a];
    [path addLineToPoint:b];
    return path;
}

/// Create a circle centered at a sample.
static inline UIBezierPath *JHPlotCircle(CGPoint point, CGFloat radius) {
    return [UIBezierPath bezierPathWithOvalInRect:CGRectMake(point.x-radius, point.y-radius, radius*2, radius*2)];
}

/// Keep the caller's original row and column indexes in every readout.
static inline JHChartDataSelection *JHPlotSelection(NSUInteger row, NSUInteger column, NSString *title, NSDictionary *values) {
    return [[JHChartDataSelection alloc] initWithIndex:row secondaryIndex:column title:title readings:values];
}
