#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, JHHierarchyChartStyle) {
    JHHierarchyChartStyleTreemap,
    JHHierarchyChartStyleSunburst
};

@interface JHHierarchyNode : NSObject

@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, readonly) double weight;
@property (nonatomic, copy, readonly) NSArray<JHHierarchyNode *> *children;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// 叶子权重为有限非负值。零权重可作为数据保留，但不产生图形。
- (nullable instancetype)initWithTitle:(NSString *)title weight:(double)weight;

/// 分支权重为子节点之和。和超出 double 表示范围时返回 nil。
- (nullable instancetype)initWithTitle:(NSString *)title children:(NSArray<JHHierarchyNode *> *)children;

@end

@class JHHierarchyChart;

@protocol JHHierarchyChartDelegate <NSObject>
@optional
- (void)hierarchyChart:(JHHierarchyChart *)chart didSelectNode:(JHHierarchyNode *)node;
@end

@interface JHHierarchyChart : JHChart

@property (nonatomic, strong, nullable) JHHierarchyNode *root;
@property (nonatomic, assign) JHHierarchyChartStyle style;
@property (nonatomic, assign) BOOL showsLabels;
@property (nonatomic, copy, nullable) NSArray<UIColor *> *groupColors;

/// 从根的直接子节点起计算的最大展示层数，0 表示由数据层级决定。
@property (nonatomic, assign) NSUInteger maximumDepth;
@property (nonatomic, weak, nullable) id<JHHierarchyChartDelegate> delegate;

/// 命中多个层级时返回最深的节点。旭日图的中心返回根节点。
- (nullable JHHierarchyNode *)nodeAtPoint:(CGPoint)point;

@end

NS_ASSUME_NONNULL_END
