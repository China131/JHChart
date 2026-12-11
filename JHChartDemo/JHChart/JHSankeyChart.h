#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, JHSankeyLayoutError) {
    JHSankeyLayoutErrorNone,
    JHSankeyLayoutErrorInvalidLink,
    JHSankeyLayoutErrorCycle
};

@interface JHSankeyLink : NSObject
@property (nonatomic, readonly) NSUInteger sourceIndex;
@property (nonatomic, readonly) NSUInteger targetIndex;
@property (nonatomic, readonly) double value;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// Values must be finite and positive, and source and target must differ.
- (nullable instancetype)initWithSourceIndex:(NSUInteger)sourceIndex targetIndex:(NSUInteger)targetIndex
                                       value:(double)value NS_DESIGNATED_INITIALIZER;
@end

@class JHSankeyChart;

@protocol JHSankeyChartDelegate <NSObject>
@optional
- (void)sankeyChart:(JHSankeyChart *)chart didSelectNodeAtIndex:(NSUInteger)index;
- (void)sankeyChart:(JHSankeyChart *)chart didSelectLink:(JHSankeyLink *)link index:(NSUInteger)index;
@end

@interface JHSankeyChart : JHChart

/// Node positions match the indexes in links. Unconnected nodes take up no space.
@property (nonatomic, copy, nullable) NSArray<NSString *> *nodeTitles;
@property (nonatomic, copy, nullable) NSArray<JHSankeyLink *> *links;
@property (nonatomic, copy, nullable) NSArray<UIColor *> *nodeColors;
@property (nonatomic, weak, nullable) id<JHSankeyChartDelegate> delegate;

/// Read layout after submitting a directed acyclic graph. Cycles or out-of-range edges clear the chart.
@property (nonatomic, readonly) JHSankeyLayoutError layoutError;

/// Find the original node or link index at a chart coordinate. Return NSNotFound when nothing is hit.
- (NSUInteger)nodeIndexAtPoint:(CGPoint)point;
- (NSUInteger)linkIndexAtPoint:(CGPoint)point;

@end

NS_ASSUME_NONNULL_END
