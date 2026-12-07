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

/// 数值必须有限且大于零，起点和终点不能相同。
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

/// 节点位置与 links 中的索引相同。没有连线的节点不占据图面位置。
@property (nonatomic, copy, nullable) NSArray<NSString *> *nodeTitles;
@property (nonatomic, copy, nullable) NSArray<JHSankeyLink *> *links;
@property (nonatomic, copy, nullable) NSArray<UIColor *> *nodeColors;
@property (nonatomic, weak, nullable) id<JHSankeyChartDelegate> delegate;

/// 提交有向无环图后可读取布局结果。有环或存在越界连线时清空图形。
@property (nonatomic, readonly) JHSankeyLayoutError layoutError;

/// 在图表坐标中查询原始节点或连线索引，无命中时返回 NSNotFound。
- (NSUInteger)nodeIndexAtPoint:(CGPoint)point;
- (NSUInteger)linkIndexAtPoint:(CGPoint)point;

@end

NS_ASSUME_NONNULL_END
