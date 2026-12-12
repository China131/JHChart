#import "JHPlotChart.h"

NS_ASSUME_NONNULL_BEGIN

/// Equal-angle sectors with area proportional to each positive value.
@interface JHRoseChart : JHValuePlot
@end

/// Concentric progress tracks, ordered from the outside in. Defaults to a target of 100.
@interface JHRadialBarChart : JHValuePlot
@property (nonatomic) double target;
@end

/// Horizontal slices of a triangle, ordered top to bottom and sized by area.
@interface JHPyramidChart : JHValuePlot
@end

/// A 10 by 10 unit chart. Round cumulative shares to assign exactly 100 cells.
@interface JHWaffleChart : JHValuePlot
@end

/// Non-overlapping circles with area proportional to weight.
@interface JHPackedBubbleChart : JHValuePlot
@end

/// Labels are words and values are their weights. Words that cannot fit are omitted.
@interface JHWordCloudChart : JHValuePlot
@end

/// Values are [size of A, size of B, size of their intersection]. Labels name the two sets.
@interface JHVennChart : JHValuePlot
@end

NS_ASSUME_NONNULL_END
