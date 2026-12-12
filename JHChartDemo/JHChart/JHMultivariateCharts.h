#import "JHPlotChart.h"

NS_ASSUME_NONNULL_BEGIN

/// Independent numeric axes with an optional inclusive filter on one dimension.
@interface JHParallelChart : JHMatrixPlot
/// Fade unmatched observations and remove them from inspection. Returns NO for invalid limits or axes.
- (BOOL)filterColumn:(NSUInteger)column minimum:(double)minimum maximum:(double)maximum;
- (void)clearFilter;
@end

/// Each nonnegative [top, left, right] triplet is normalized to a unit sum.
@interface JHTernaryChart : JHMatrixPlot
@end

/// A directed square flow matrix. Row headings name nodes. Diagonal entries are ignored.
@interface JHChordChart : JHMatrixPlot
@end

NS_ASSUME_NONNULL_END
