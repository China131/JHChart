#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

/// One layout pass. Chart implementations provide the same geometry used for drawing and hit testing.
@interface JHOverlayLayout : NSObject
@property (nonatomic, readonly) CGRect visibleRect;
/// Restrict traversal to requested indexes once the provider budget is exhausted.
- (void)enumerateRange:(NSRange)range usingBlock:(void (^)(NSUInteger index))block;
- (void)enumerateColumns:(NSRange)range row:(NSUInteger)row usingBlock:(void (^)(NSUInteger column))block;
- (BOOL)wantsIndex:(NSUInteger)index;
- (void)addIndex:(NSUInteger)index point:(CGPoint)point value:(double)value;
- (void)addIndex:(NSUInteger)index secondary:(NSUInteger)secondary point:(CGPoint)point value:(double)value;
- (void)addIndex:(NSUInteger)index secondary:(NSUInteger)secondary point:(CGPoint)point frame:(CGRect)frame value:(double)value;
@end

/// A transparent container, created only on first use.
@interface JHChartOverlayManager : UIView
- (instancetype)initWithChart:(JHChart *)chart;
- (JHChartOverlay *)attach:(UIView *)view position:(NSInteger)position index:(NSUInteger)index secondary:(NSUInteger)secondary;
- (nullable JHChartOverlay *)overlayForIdentifier:(NSString *)identifier;
- (void)prepareForSubmission;
- (void)clearData;
- (void)reload;
- (void)reloadIndex:(NSUInteger)index details:(NSDictionary *)details;
- (void)resetProvider;
- (void)resetTooltip;
- (void)dismissTooltip;
- (void)selectElement:(NSDictionary *)details;
@property (nonatomic, copy, readonly, nullable) NSDictionary *selection;
- (void)removeAll;
- (void)performExport:(void (^)(void))render;
@end

@interface JHChartOverlay ()
/// Specialized anchors for existing column and financial chart coordinate systems.
@property (nonatomic) JHChartPosition alignment;
@property (nonatomic, copy, nullable) NSDate *candleDate;
@property (nonatomic) double price;
@end

@interface JHChart (OverlayGeometry)
- (void)collectOverlayElements:(JHOverlayLayout *)layout;
/// YES for chart-specific selections outside the normal mark list, with CGRectNull when unavailable.
- (BOOL)resolveTooltip:(NSDictionary *)details frame:(CGRect *)frame;
- (BOOL)resolveCandleDate:(NSDate *)date price:(double)price point:(CGPoint *)point;
- (void)invalidateOverlayPositions;
- (void)refreshSubmittedOverlays;
- (nullable NSDictionary *)retainedTooltipDetails;
- (nullable NSDictionary *)activeTooltipDetails;
- (void)restoreTooltipIfNeeded:(NSDictionary *)details;
- (void)reloadOverlayAtIndex:(NSUInteger)index details:(NSDictionary *)details;
- (CGRect)overlayBounds;
- (CGRect)visibleReadoutBounds;
@end

/// Center a mark inside a rectangular hit region.
static inline CGPoint JHOverlayCenter(CGRect rect) {
    return CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect));
}
NS_ASSUME_NONNULL_END
