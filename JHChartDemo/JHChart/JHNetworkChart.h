#import "JHChart.h"

/// Edges refer to original indexes in the node titles array.
@interface JHNetworkLink : NSObject
- (instancetype)initWithSourceIndex:(NSUInteger)sourceIndex targetIndex:(NSUInteger)targetIndex;
@property (nonatomic, readonly) NSUInteger sourceIndex;
@property (nonatomic, readonly) NSUInteger targetIndex;
@end

typedef NS_ENUM(NSInteger, JHNetworkLayout) {
    JHNetworkLayoutLayered,
    JHNetworkLayoutCircular,
};

@class JHNetworkChart;
typedef void (^JHNetworkSelectionHandler)(JHNetworkChart *chart, NSUInteger nodeIndex);

/// A node-link graph with support for cycles, disconnected nodes and self-links.
@interface JHNetworkChart : JHChart
@property (nonatomic, copy) NSArray<NSString *> *nodeTitles;
@property (nonatomic, copy) NSArray<JHNetworkLink *> *links;
/// Optional points in the unit square, one per node. Otherwise the selected layout is used.
@property (nonatomic, copy) NSArray<NSValue *> *nodePositions;
@property (nonatomic) JHNetworkLayout networkLayout;
@property (nonatomic) BOOL directed;
@property (nonatomic) BOOL showsLabels;
@property (nonatomic, strong) UIColor *nodeColor;
@property (nonatomic, strong) UIColor *linkColor;
@property (nonatomic, copy) JHNetworkSelectionHandler selectionHandler;
/// Returns the original node index or NSNotFound.
- (NSUInteger)nodeIndexAtPoint:(CGPoint)point;
/// Sets a finite scale and a translation in view points.
- (BOOL)setViewportScale:(CGFloat)scale translation:(CGPoint)translation;
/// Resets the magnification and translation of the plot.
- (void)resetViewport;
@end
