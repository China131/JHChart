#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

/// Common presentation for the category and matrix plots. Instantiate one of the concrete chart types.
@interface JHPlotChart : JHChart
/// Colors repeat in original input order. Nil uses the built-in palette.
@property (nonatomic, copy, nullable) NSArray<UIColor *> *palette;
/// Source values and headings from the last submission. Use CSVDataForRows: for spreadsheet export.
@property (nonatomic, copy, readonly) NSArray<NSArray *> *submittedRows;
@end

/// One value per category. Missing values preserve their input index.
@interface JHValuePlot : JHPlotChart
@property (nonatomic, copy, nullable) NSArray *values;
@property (nonatomic, copy, nullable) NSArray<NSString *> *labels;
@end

/// One array per observation, with optional row and column names.
@interface JHMatrixPlot : JHPlotChart
@property (nonatomic, copy, nullable) NSArray<NSArray *> *rows;
@property (nonatomic, copy, nullable) NSArray<NSString *> *rowTitles;
@property (nonatomic, copy, nullable) NSArray<NSString *> *columnTitles;
@end

NS_ASSUME_NONNULL_END
