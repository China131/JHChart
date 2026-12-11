#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHFunnelChart : JHChart

/// Supply stage values in process order. Zero and invalid values retain their positions.
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *values;
@property (nonatomic, copy, nullable) NSArray<NSString *> *stageLabels;
@property (nonatomic, copy, nullable) NSArray<UIColor *> *stageColors;
@property (nonatomic, assign) BOOL showsLabels;

/// Show percentages relative to the first stage by default. When it is zero or missing, show only absolute values.
@property (nonatomic, assign) BOOL showsConversion;

@end

NS_ASSUME_NONNULL_END
