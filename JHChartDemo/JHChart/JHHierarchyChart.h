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

/// Leaf weights must be finite and nonnegative. Zero weights are retained as data but have no shape.
- (nullable instancetype)initWithTitle:(NSString *)title weight:(double)weight;

/// A branch weight is the sum of its children's weights. Return nil if it exceeds the double range.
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

/// Maximum display depth starting at the root's direct children. Zero uses the data depth.
@property (nonatomic, assign) NSUInteger maximumDepth;
@property (nonatomic, weak, nullable) id<JHHierarchyChartDelegate> delegate;

/// Return the deepest matching node. The center of a sunburst returns the root.
- (nullable JHHierarchyNode *)nodeAtPoint:(CGPoint)point;

@end

NS_ASSUME_NONNULL_END
