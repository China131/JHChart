#import "JHHierarchyChart.h"

NS_ASSUME_NONNULL_BEGIN

/// Expandable parent–child tree sharing the treemap and sunburst node model.
@interface JHTreeChart : JHChart
@property (nonatomic, strong, nullable) JHHierarchyNode *root;
/// Number of levels opened on first display. Zero leaves the root collapsed.
@property (nonatomic) NSUInteger initialExpandedDepth;
@property (nonatomic, copy, readonly) NSArray<JHHierarchyNode *> *visibleNodes;
@property (nonatomic, copy, nullable) void (^nodeSelectionHandler)(JHTreeChart *, JHHierarchyNode *);
@property (nonatomic, copy, nullable) void (^nodeExpansionHandler)(JHTreeChart *, JHHierarchyNode *, BOOL);
- (BOOL)isNodeExpanded:(JHHierarchyNode *)node;
- (BOOL)setNode:(JHHierarchyNode *)node expanded:(BOOL)expanded;
@end

NS_ASSUME_NONNULL_END
