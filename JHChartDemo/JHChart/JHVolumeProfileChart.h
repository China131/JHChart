#import "JHChart.h"

/// A traded price and its total volume. Supply trade or price-aggregated data.
@interface JHPriceVolumeSample : NSObject
- (instancetype)initWithPrice:(double)price volume:(double)volume;
@property (nonatomic, readonly) double price;
@property (nonatomic, readonly) double volume;
@end

/// Bins traded volume by price and identifies the point of control and value area.
@interface JHVolumeProfileChart : JHChart
@property (nonatomic, copy) NSArray<JHPriceVolumeSample *> *samples;
/// Range endpoints are optional; both must be finite and increasing when supplied.
@property (nonatomic, strong) NSNumber *minimumPrice;
@property (nonatomic, strong) NSNumber *maximumPrice;
/// The requested number of equal-width price bins, clamped to 1–512. Defaults to 24.
@property (nonatomic) NSUInteger binCount;
/// Target fraction for the contiguous value area around the point of control. Defaults to 0.70.
@property (nonatomic) double valueAreaFraction;
/// Optional axis formatter for prices and tick precision.
@property (nonatomic, copy) NSNumberFormatter *priceFormatter;
@property (nonatomic, strong) UIColor *valueAreaColor;
@property (nonatomic, strong) UIColor *outsideValueAreaColor;
@property (nonatomic, strong) UIColor *pointOfControlColor;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *binEdges;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *binVolumes;
@property (nonatomic, readonly) NSUInteger pointOfControlIndex;
@property (nonatomic, readonly) NSRange valueArea;
/// Returns a price bin or NSNotFound outside the plot.
- (NSUInteger)binIndexAtPoint:(CGPoint)point;
@end
