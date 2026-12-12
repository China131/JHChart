#import "JHChartRenderingInternal.h"
#import "JHOrderBookDepthChart.h"
#import <float.h>

@implementation JHOrderBookLevel
/// Store the price and resting order quantity supplied by the caller.
- (instancetype)initWithPrice:(double)price quantity:(double)quantity {
    if ((self = [super init])) {
        _price = price;
        _quantity = quantity;
    }
    return self;
}
@end

@interface JHOrderBookDepthChart ()
@property (nonatomic, strong) NSNumber *bestBid;
@property (nonatomic, strong) NSNumber *bestAsk;
@property (nonatomic, copy) NSArray<JHOrderBookLevel *> *cumulativeBids;
@property (nonatomic, copy) NSArray<JHOrderBookLevel *> *cumulativeAsks;
@end

@implementation JHOrderBookDepthChart

/// Combine duplicate prices and accumulate quantity outward from the best price.
- (NSArray<JHOrderBookLevel *> *)cumulativeLevels:(NSArray<JHOrderBookLevel *> *)levels bids:(BOOL)bids {
    NSMutableDictionary<NSNumber *, NSNumber *> *quantities = [NSMutableDictionary dictionary];
    for (JHOrderBookLevel *level in levels) {
        if (!isfinite(level.price) || level.price <= 0 || !isfinite(level.quantity) || level.quantity <= 0) continue;
        NSNumber *price = @(level.price);
        quantities[price] = @(MIN(DBL_MAX, quantities[price].doubleValue + level.quantity));
    }
    NSArray *prices = [quantities.allKeys sortedArrayUsingSelector:@selector(compare:)];
    id<NSFastEnumeration> ordered = bids ? (id)prices.reverseObjectEnumerator : prices;
    NSMutableArray *cumulative = [NSMutableArray arrayWithCapacity:prices.count];
    double total = 0;
    for (NSNumber *price in ordered) {
        total = MIN(DBL_MAX, total + quantities[price].doubleValue);
        [cumulative addObject:[[JHOrderBookLevel alloc] initWithPrice:price.doubleValue quantity:total]];
    }
    return cumulative;
}

/// Submit one actual cumulative value per price and use a step path for vertical jumps.
- (void)submitChartContent {
    _cumulativeBids = [self cumulativeLevels:_bids bids:YES];
    _cumulativeAsks = [self cumulativeLevels:_asks bids:NO];
    self.bestBid = _cumulativeBids.count ? @(_cumulativeBids.firstObject.price) : nil;
    self.bestAsk = _cumulativeAsks.count ? @(_cumulativeAsks.firstObject.price) : nil;
    NSArray<JHOrderBookLevel *> *bids = [_cumulativeBids.reverseObjectEnumerator allObjects];
    NSArray<JHOrderBookLevel *> *asks = _cumulativeAsks;
    NSMutableOrderedSet<NSNumber *> *unique = [NSMutableOrderedSet orderedSet];
    for (JHOrderBookLevel *level in bids) [unique addObject:@(level.price)];
    for (JHOrderBookLevel *level in asks) [unique addObject:@(level.price)];
    NSArray<NSNumber *> *prices = [unique.array sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray *xs = [NSMutableArray array], *buy = [NSMutableArray array], *sell = [NSMutableArray array];
    NSUInteger b = 0, a = 0;
    for (NSNumber *number in prices) {
        double price = number.doubleValue;
        while (b < bids.count && bids[b].price < price) b++;
        BOOL bidActive = b < bids.count && price >= bids.firstObject.price;
        id bid = bidActive ? @(bids[b].quantity) : NSNull.null;
        if (a < asks.count && asks[a].price == price) a++;
        BOOL askActive = a && price <= asks.lastObject.price;
        id ask = askActive ? @(asks[a - 1].quantity) : NSNull.null;
        [xs addObject:number];
        [buy addObject:bid];
        [sell addObject:ask];
    }
    self.xLineDataArr = @[];
    self.xValues = xs;
    self.valueArr = @[buy, sell];
    self.stepMode = JHLineChartStepModeAfter;
    self.contentFill = YES;
    self.hasPoint = YES;
    self.showPointDescription = NO;
    self.showValueLeadingLine = NO;
    if (!self.seriesNames.count) self.seriesNames = @[NSLocalizedString(@"Bids", nil), NSLocalizedString(@"Asks", nil)];
    if (self.valueLineColorArr.count < 2) {
        self.valueLineColorArr = @[[UIColor colorWithRed:0.09 green:0.45 blue:0.33 alpha:1],
                                  [UIColor colorWithRed:0.75 green:0.25 blue:0.22 alpha:1]];
    }
    self.pointColorArr = self.valueLineColorArr;
    if (self.contentFillColorArr.count < 2) {
        self.contentFillColorArr = @[[self.valueLineColorArr[0] colorWithAlphaComponent:0.20],
                                    [self.valueLineColorArr[1] colorWithAlphaComponent:0.20]];
    }
    [super submitChartContent];
}

/// Drop bids after passing their limit price and include asks at their limit price.
- (JHLineChartStepMode)stepModeForSeries:(NSUInteger)series {
    return series == 0 ? JHLineChartStepModeBefore : JHLineChartStepModeAfter;
}

/// Clear cumulative data and best-price snapshots.
- (void)clearChartContent {
    _cumulativeBids = @[];
    _cumulativeAsks = @[];
    self.bestBid = nil;
    self.bestAsk = nil;
    [super clearChartContent];
}
@end
