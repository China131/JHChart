#import "JHPlotChart.h"

NS_ASSUME_NONNULL_BEGIN

/// All series use the same category positions and numeric Y axis.
typedef NS_ENUM(NSInteger, JHCombinedSeriesType) {
    JHCombinedSeriesTypeBar,
    JHCombinedSeriesTypeLine,
    JHCombinedSeriesTypeScatter,
    JHCombinedSeriesTypeBubble,
    JHCombinedSeriesTypeCandle
};

/// An immutable series for a shared plot. Preserve missing categories with NSNull.
@interface JHCombinedSeries : NSObject
@property (nonatomic, readonly) JHCombinedSeriesType type;
@property (nonatomic, copy, readonly) NSString *title;
/// Use numbers for bars, lines and scatter, [value, area] pairs for bubbles and JHFinancialSample for candles.
+ (instancetype)seriesWithType:(JHCombinedSeriesType)type title:(NSString *)title values:(NSArray *)values;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@end

/// Mix several marks on a single set of axes. Series paint back to front in input order.
/// The selection's index is the category and secondaryIndex is the original series index.
@interface JHCombinedChart : JHPlotChart
@property (nonatomic, copy, nullable) NSArray<JHCombinedSeries *> *series;
@property (nonatomic, copy, nullable) NSArray<NSString *> *categoryLabels;
/// Optional scrollable legend. Place this 44-point-high view alongside the chart.
@property (nonatomic, readonly) UIScrollView *seriesLegendView;
/// Update a filter immediately without changing the submitted table or renumbering series.
@property (nonatomic, copy, nullable) NSIndexSet *hiddenSeriesIndexes;
/// Draw grid ticks and category labels. Defaults to YES.
@property (nonatomic) BOOL showsAxes;
/// Override the default red used for a candle closing below its open.
@property (nonatomic, strong, nullable) UIColor *fallingColor;
@end

NS_ASSUME_NONNULL_END
