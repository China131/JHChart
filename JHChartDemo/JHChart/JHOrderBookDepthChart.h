#import "JHLineChart.h"

NS_ASSUME_NONNULL_BEGIN

/// A single resting order book level.
@interface JHOrderBookLevel : NSObject
- (instancetype)initWithPrice:(double)price quantity:(double)quantity;
@property (nonatomic, readonly) double price;
@property (nonatomic, readonly) double quantity;
@end

/// Cumulative bid and ask quantities drawn on the numeric price axis.
@interface JHOrderBookDepthChart : JHLineChart
@property (nonatomic, copy) NSArray<JHOrderBookLevel *> *bids;
@property (nonatomic, copy) NSArray<JHOrderBookLevel *> *asks;
@property (nonatomic, strong, readonly, nullable) NSNumber *bestBid;
@property (nonatomic, strong, readonly, nullable) NSNumber *bestAsk;
@property (nonatomic, copy, readonly) NSArray<JHOrderBookLevel *> *cumulativeBids;
@property (nonatomic, copy, readonly) NSArray<JHOrderBookLevel *> *cumulativeAsks;
@end

NS_ASSUME_NONNULL_END
