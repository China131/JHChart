#import "JHTreeChart.h"
#import "JHChartRenderingInternal.h"

@interface JHTreeChart () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *treeTable;
@property (nonatomic, strong) JHHierarchyNode *submittedRoot;
@property (nonatomic, strong) NSHashTable<JHHierarchyNode *> *expandedNodes;
@property (nonatomic, strong) NSHashTable<JHHierarchyNode *> *knownNodes;
@property (nonatomic, copy) NSArray<JHHierarchyNode *> *visibleNodes;
@property (nonatomic, copy) NSArray<NSNumber *> *visibleDepths;
@end

@implementation JHTreeChart

/// Expand the root initially and reuse table cells on demand.
- (void)configureTree {
    _initialExpandedDepth = 1;
    _expandedNodes = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    _knownNodes = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    _visibleNodes = @[];
    _treeTable = [[UITableView alloc] initWithFrame:self.bounds style:UITableViewStylePlain];
    _treeTable.dataSource = self;
    _treeTable.delegate = self;
    _treeTable.rowHeight = 44;
    _treeTable.separatorStyle = UITableViewCellSeparatorStyleNone;
    _treeTable.backgroundColor = UIColor.clearColor;
    [self addSubview:_treeTable];
}
/// Use the standard UIKit initialization path.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureTree];
    return self;
}
/// Create the node list when decoding as well.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureTree];
    return self;
}
/// Lay out the tree using chart insets.
- (void)layoutSubviews {
    [super layoutSubviews];
    _treeTable.frame = JHChartInsetPlot(self.bounds, self.contentInsets);
}

/// Rebuild expansion state for a new tree and display visible rows in depth-first order.
- (void)submitChartContent {
    if (_submittedRoot != _root) {
        _submittedRoot = _root;
        [_expandedNodes removeAllObjects];
        [_knownNodes removeAllObjects];
        [self buildTreeRows:YES];
    }
    [self buildTreeRows:NO];
    [self presentChartContent:_visibleNodes.count > 0];
}

/// Use an explicit stack for deep trees and omit collapsed descendants from the visible list.
- (void)buildTreeRows:(BOOL)initial {
    NSMutableArray<JHHierarchyNode *> *pending = [NSMutableArray array];
    NSMutableArray<NSNumber *> *depths = [NSMutableArray array];
    NSMutableArray<JHHierarchyNode *> *nodes = [NSMutableArray array];
    NSMutableArray<NSNumber *> *visibleDepths = [NSMutableArray array];
    if (_submittedRoot) {
        [pending addObject:_submittedRoot];
        [depths addObject:@0];
    }
    while (pending.count) {
        JHHierarchyNode *node = pending.lastObject;
        NSNumber *depth = depths.lastObject;
        [pending removeLastObject];
        [depths removeLastObject];
        if (initial) {
            if ([_knownNodes containsObject:node]) continue;
            [_knownNodes addObject:node];
            if (node.children.count && depth.unsignedIntegerValue < _initialExpandedDepth) [_expandedNodes addObject:node];
        } else {
            [nodes addObject:node];
            [visibleDepths addObject:depth];
        }
        if (initial || [self isNodeExpanded:node]) {
            for (JHHierarchyNode *child in node.children.reverseObjectEnumerator) {
                [pending addObject:child];
                [depths addObject:@(depth.unsignedIntegerValue + 1)];
            }
        }
    }
    if (!initial) {
        _visibleNodes = nodes;
        _visibleDepths = visibleDepths;
        [self dismissTooltip];
        [self reloadOverlays];
        [self performChartRender:@"tree" drawing:^{ [self->_treeTable reloadData]; }];
    }
}

/// Clear displayed nodes and expansion state so the current data can be resubmitted.
- (void)clearChartContent {
    [super clearChartContent];
    _submittedRoot = nil;
    [_expandedNodes removeAllObjects];
    [_knownNodes removeAllObjects];
    [self buildTreeRows:NO];
}
/// Look up expansion state by node object.
- (BOOL)isNodeExpanded:(JHHierarchyNode *)node { return [_expandedNodes containsObject:node]; }

/// Retain descendant expansion states when collapsing a branch so reopening restores the previous view.
- (BOOL)setNode:(JHHierarchyNode *)node expanded:(BOOL)expanded {
    if (!node.children.count || ![_knownNodes containsObject:node]) return NO;
    if ([self isNodeExpanded:node] == expanded) return YES;
    if (expanded) [_expandedNodes addObject:node];
    else [_expandedNodes removeObject:node];
    [self buildTreeRows:NO];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventExpansion
        details:@{@"source":@"branch", @"node":node, @"expanded":@(expanded)}];
    return YES;
}

/// UITableView requests views only for visible nodes.
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _visibleNodes.count;
}

/// Derive indentation and accessibility expansion state from each node's depth and state.
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"node"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"node"];
    JHHierarchyNode *node = _visibleNodes[indexPath.row];
    BOOL expanded = [self isNodeExpanded:node];
    NSString *symbol = node.children.count ? (expanded ? @"▾ " : @"▸ ") : @"• ";
    cell.textLabel.text = [symbol stringByAppendingString:node.title];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    if (@available(iOS 10.0, *)) cell.textLabel.adjustsFontForContentSizeCategory = YES;
    cell.indentationLevel = MIN(12, _visibleDepths[indexPath.row].integerValue);
    cell.indentationWidth = 15;
    cell.accessibilityLabel = node.title;
    cell.accessibilityValue = node.children.count ? (expanded ? NSLocalizedString(@"Expanded", nil) : NSLocalizedString(@"Collapsed", nil)) : nil;
    if (node.children.count) cell.accessibilityTraits |= UIAccessibilityTraitButton;
    else cell.accessibilityTraits &= ~UIAccessibilityTraitButton;
    return cell;
}

/// Toggle expansion on branch taps and report the model node for both leaves and branches.
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    JHHierarchyNode *node = _visibleNodes[indexPath.row];
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (node.children.count) {
        BOOL expanded = ![self isNodeExpanded:node];
        [self setNode:node expanded:expanded];
        if (_nodeExpansionHandler) _nodeExpansionHandler(self, node, expanded);
    }
    if (_nodeSelectionHandler) _nodeSelectionHandler(self, node);
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection
        details:@{@"source":@"node", @"index":@(indexPath.row), @"node":node}];
}

/// Report table movement even when inertia continues after the drag.
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self invalidateOverlayPositions];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
        details:@{@"source":@"tree", @"offset":[NSValue valueWithCGPoint:scrollView.contentOffset]}];
}

/// Limit work to visible table rows and preserve the row indexes sent by selection callbacks.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    for (NSIndexPath *path in _treeTable.indexPathsForVisibleRows) {
        if (path.row >= _visibleNodes.count) continue;
        CGRect frame = [_treeTable convertRect:[_treeTable rectForRowAtIndexPath:path] toView:self];
        if (!CGRectContainsPoint(_treeTable.frame,JHOverlayCenter(frame))) continue;
        [layout addIndex:path.row secondary:NSNotFound point:JHOverlayCenter(frame) frame:frame value:_visibleNodes[path.row].weight];
    }
}
@end
