#import "JHPlotChart.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, JHSparklineStyle) {
    JHSparklineStyleLine,
    JHSparklineStyleArea,
    JHSparklineStyleColumn,
    JHSparklineStyleWinLoss,
    JHSparklineStyleBaseline
};

/// Compact inline trends. Missing samples break the path. Colors 0 and 1 denote above and below baseline.
@interface JHSparklineChart : JHValuePlot
@property (nonatomic) JHSparklineStyle style;
@property (nonatomic) double baseline;
@end

typedef NS_ENUM(NSInteger, JHMekkoStyle) {
    JHMekkoStyleMarimekko,
    JHMekkoStylePercent,
    JHMekkoStyleVariwide
};

/// Rows are categories and columns are stack components. Variwide rows contain [height, width].
@interface JHMekkoChart : JHMatrixPlot
@property (nonatomic) JHMekkoStyle style;
@end

/// Centered stacked bands. Each row is a time step and each column is a nonnegative series.
@interface JHStreamgraphChart : JHMatrixPlot
@end

NS_ASSUME_NONNULL_END
