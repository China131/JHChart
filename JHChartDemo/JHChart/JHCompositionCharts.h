#import "JHPlotChart.h"

NS_ASSUME_NONNULL_BEGIN

/// Equal-angle sectors with area proportional to each positive value.
@interface JHRoseChart : JHValuePlot
@end

/// Concentric progress tracks, ordered from the outside in. Defaults to a target of 100.
@interface JHRadialBarChart : JHValuePlot
@property (nonatomic) double target;
/// Optional targets by original index. Missing, nonpositive and nonfinite entries use target.
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *targetValues;
/// Use a complete track starting at twelve o'clock, without inline captions. Defaults to NO.
@property (nonatomic) BOOL fullCircle;
/// Track thickness in points. Zero chooses a proportional size.
@property (nonatomic) CGFloat ringWidth;
/// Gap in points for a custom width. Oversized tracks and gaps shrink together to fit.
@property (nonatomic) CGFloat ringSpacing;
/// Round the ends of partial progress strokes. Defaults to NO.
@property (nonatomic) BOOL roundedEnds;
/// Optional color for the inactive part of each track. The default uses a translucent series tint.
@property (nonatomic, strong, nullable) UIColor *trackColor;
/// Optional left-to-right gradient from this color to each series tint for full circles.
@property (nonatomic, strong, nullable) UIColor *progressGradientStartColor;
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
