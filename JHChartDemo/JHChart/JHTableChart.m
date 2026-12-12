//
//  JHTableChart.m
//  JHChartDemo
//
//  Created by Jian Hao on 16/8/24.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHTableChart.h"
#import "JHChartRenderingInternal.h"

static void *JHTableViewportObservation = &JHTableViewportObservation;
static const NSUInteger JHTableMeasurementWidthLimit = 8;
static const CGFloat JHTableDefaultBodyFontSize = 15;

/// Use the bitmap context's actual scale so table rules are exactly one device pixel on Retina displays.
static CGFloat JHTableRuleWidth(CGContextRef context) {
    CGAffineTransform transform = CGContextGetCTM(context);
    CGFloat scale = hypot(transform.a, transform.b);
    return scale > 0 ? 1 / scale : 0.3;
}

/// Snap perpendicular to each grid line, preserving row heights, column widths, and merged-cell hit coordinates.
static void JHTableAddRule(CGContextRef context, CGPoint start, CGPoint end) {
    CGPoint aligned = CGContextConvertPointToDeviceSpace(context, start);
    if (start.x == end.x) {
        aligned.x = floor(aligned.x) + 0.5;
        start.x = end.x = CGContextConvertPointToUserSpace(context, aligned).x;
    } else {
        aligned.y = floor(aligned.y) + 0.5;
        start.y = end.y = CGContextConvertPointToUserSpace(context, aligned).y;
    }
    CGContextMoveToPoint(context, start.x, start.y);
    CGContextAddLineToPoint(context, end.x, end.y);
}

@interface JHTableBackingLayer : CALayer
@property (nonatomic) BOOL drawsInViewport;
@end

@implementation JHTableBackingLayer
/// Draw tall table bodies on a small canvas and avoid a full-height backing bitmap.
- (void)display {
    if (self.drawsInViewport) self.contents = nil;
    else [super display];
}
@end

@interface JHTableChart (ViewportDrawing)
- (void)drawTableInRect:(CGRect)visibleRect;
@end

@interface JHTableViewportView : UIView
@property (nonatomic, weak) JHTableChart *table;
@end

@implementation JHTableViewportView
/// Convert the viewport canvas back to table coordinates to reuse grid, text, and cell delegate drawing.
- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, -CGRectGetMinX(self.frame), -CGRectGetMinY(self.frame));
    [self.table drawTableInRect:self.frame];
    CGContextRestoreGState(context);
}
@end

/// Share immutable body paragraph styling across cells.
static NSParagraphStyle *JHCenteredTableTextStyle(void) {
    static NSParagraphStyle *paragraph;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
        style.alignment = NSTextAlignmentCenter;
        paragraph = [style copy];
    });
    return paragraph;
}

/// Measure text with the actual drawing font so bold and monospaced glyphs fit.
static CGSize JHMeasureTableText(id value, CGSize available, UIFont *font) {
    return [[value description] boundingRectWithSize:available
                   options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                attributes:@{NSFontAttributeName:font} context:nil].size;
}

/// Ordinary immutable text and numbers cannot change their display contents in place.
static BOOL JHTableHasStableText(id value) {
    return ([value isKindOfClass:NSString.class] && [value copy] == value) ||
           [value isKindOfClass:NSNumber.class] || value == NSNull.null;
}

/// Reuse full layout only for rows and subrows whose height cannot change in place.
static BOOL JHTableHasStableRows(NSArray<NSArray *> *rows, BOOL measuresText) {
    for (NSArray *row in rows) {
        if ([row isKindOfClass:NSMutableArray.class]) return NO;
        for (id cell in row) {
            if ([cell isKindOfClass:NSMutableArray.class]) return NO;
            if (!measuresText) continue;
            if ([cell isKindOfClass:NSArray.class]) {
                for (id value in cell) if (!JHTableHasStableText(value)) return NO;
            } else if (!JHTableHasStableText(cell)) {
                return NO;
            }
        }
    }
    return YES;
}

/// Compare row identities in order and reread current data and mutability when a row is replaced.
static BOOL JHTableHasSameRows(NSArray *current, NSArray *previous) {
    if (current == previous) return YES;
    if (current.count != previous.count) return NO;
    __unsafe_unretained id incoming[128], saved[128];
    for (NSUInteger offset = 0; offset < current.count; offset += 128) {
        NSRange range = NSMakeRange(offset, MIN(128, current.count - offset));
        [current getObjects:incoming range:range];
        [previous getObjects:saved range:range];
        if (memcmp(incoming, saved, range.length * sizeof(id))) return NO;
    }
    return YES;
}

@interface JHTableChart () <UIGestureRecognizerDelegate>

@property (nonatomic,assign)CGFloat tableWidth;
@property (nonatomic) NSUInteger columnCount;
@property (nonatomic, copy) NSArray<NSNumber *> *resolvedColumnWidths;
@property (nonatomic,assign) CGFloat tableHeight;
@property (nonatomic, copy) NSArray<NSArray *> *layoutRows;
@property (nonatomic,strong)NSMutableArray<UIView *> *contentViews;
@property (nonatomic, strong) NSMutableData *rowBottoms;
@property (nonatomic, strong) NSData *overlayRowBottoms;
@property (nonatomic, copy) NSArray *viewportLayoutInputs;
@property (nonatomic, copy) NSArray *fullHeightInputs;
@property (nonatomic, copy) NSArray<NSArray *> *fullHeightRows;
@property (nonatomic) CGFloat fullHeight;
@property (nonatomic, strong) UITapGestureRecognizer *cellTap;
@property (nonatomic) BOOL renderingCleared;
@property (nonatomic, strong) NSCache<NSNumber *, NSCache<NSString *, NSNumber *> *> *bodyHeightCache;
@property (nonatomic, copy) NSDictionary<NSAttributedStringKey, id> *bodyMeasurementAttributes;
@property (nonatomic, strong) UIFont *bodyHeightCacheFont;
@property (nonatomic, weak) UIScrollView *viewportScrollView;
@property (nonatomic, strong) JHTableViewportView *viewportView;
@property (nonatomic) CGRect viewportTableBounds;
@property (nonatomic) CGSize viewportScrollSize;
@property (nonatomic, copy) NSDictionary<NSNumber *, NSArray<JHTableCellSpan *> *> *spansByRow;
@property (nonatomic, strong) NSData *columnEdges;
@end

@implementation JHTableCellSpan

/// Store rectangles in original body coordinates and validate against the current data bounds.
- (instancetype)initWithRows:(NSRange)rows columns:(NSRange)columns {
    if (!(self = [super init])) return nil;
    _rows = rows;
    _columns = columns;
    return self;
}

@end

@implementation JHTableChart

/// Use one backing layer for standard and viewport drawing.
+ (Class)layerClass {
    return JHTableBackingLayer.class;
}

/// Set rendering defaults for programmatically created tables.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureTableDefaults];
    return self;
}

/// Use the same layout configuration when decoding a table.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureTableDefaults];
    return self;
}

/// Initialize colors, fonts, and the delegate view cache.
- (void)configureTableDefaults {
    _minHeightItems = 40;
    _beginSpace = 15;
    _tableChartTitleItemsHeight = 50;
    _lineColor = UIColor.darkGrayColor;
    _tableTitleFont = [UIFont systemFontOfSize:15];
    _bodyTextFont = [UIFont systemFontOfSize:JHTableDefaultBodyFontSize];
    _tableTitleColor = UIColor.darkGrayColor;
    _bodyTextColor = UIColor.darkGrayColor;
    _contentViews = [NSMutableArray array];
    _cellTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleCellTap:)];
    _cellTap.cancelsTouchesInView = NO;
    _cellTap.delegate = self;
    _cellTap.enabled = NO;
    [self addGestureRecognizer:_cellTap];
    self.contentMode = UIViewContentModeRedraw;
}

/// Stop observing the old scroll container before it changes.
- (void)willMoveToSuperview:(UIView *)newSuperview {
    [self stopObservingViewport];
    [super willMoveToSuperview:newSuperview];
}

/// Reevaluate viewport drawing when moving into a new container.
- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    [self updateViewport];
}

/// Update the visible area when the container's window changes.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self updateViewport];
}

/// Relayout the small canvas when the table or scroll container resizes.
- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateViewport];
}

/// Stop observing scrolling when the chart deallocates.
- (void)dealloc {
    [self stopObservingViewport];
}

/// Remove observation from the old scroll container without retaining its view.
- (void)stopObservingViewport {
    UIScrollView *scroll = _viewportScrollView;
    if (!scroll) return;
    [scroll removeObserver:self forKeyPath:@"contentOffset" context:JHTableViewportObservation];
    [scroll removeObserver:self forKeyPath:@"bounds" context:JHTableViewportObservation];
    _viewportScrollView = nil;
}

/// Use viewport drawing only for tall tables in a scroll container. Subclasses with custom drawRect: keep their own rendering.
- (UIScrollView *)scrollViewForViewport {
    if (![self isMemberOfClass:JHTableChart.class] || CGRectGetHeight(self.bounds) < 1024) return nil;
    if (@available(iOS 11.0, *)) {
        for (UIView *ancestor = self.superview; ancestor; ancestor = ancestor.superview) {
            if (![ancestor isKindOfClass:UIScrollView.class] || !ancestor.clipsToBounds) continue;
            CGFloat viewportHeight = CGRectGetHeight(ancestor.bounds);
            return viewportHeight > 0 && CGRectGetHeight(self.bounds) > viewportHeight * 3 ? (UIScrollView *)ancestor : nil;
        }
    }
    return nil;
}

/// Create a canvas covering the viewport and buffers on both sides. Reuse it while scrolling stays within the buffers.
- (void)updateViewport {
    UIScrollView *scroll = [self scrollViewForViewport];
    if (scroll != _viewportScrollView) {
        [self stopObservingViewport];
        _viewportScrollView = scroll;
        [scroll addObserver:self forKeyPath:@"contentOffset" options:0 context:JHTableViewportObservation];
        [scroll addObserver:self forKeyPath:@"bounds" options:0 context:JHTableViewportObservation];
    }
    JHTableBackingLayer *backing = (JHTableBackingLayer *)self.layer;
    if (!scroll) {
        if (_viewportView) {
            [_viewportView removeFromSuperview];
            _viewportView = nil;
            backing.drawsInViewport = NO;
            [self setNeedsDisplay];
        }
        return;
    }
    if (!_viewportView) {
        backing.drawsInViewport = YES;
        backing.contents = nil;
        _viewportView = [JHTableViewportView new];
        _viewportView.table = self;
        _viewportView.userInteractionEnabled = NO;
        _viewportView.contentMode = UIViewContentModeRedraw;
        [self insertSubview:_viewportView atIndex:0];
    }
    CGRect visible = CGRectIntersection(self.bounds, [self convertRect:scroll.bounds fromView:scroll]);
    for (UIView *ancestor = self.superview; ancestor && ancestor != scroll; ancestor = ancestor.superview) {
        if (ancestor.clipsToBounds) visible = CGRectIntersection(visible, [self convertRect:ancestor.bounds fromView:ancestor]);
    }
    if (CGRectIsEmpty(visible)) {
        if (!_viewportView.hidden) [self removeTableContentViews];
        _viewportView.hidden = YES;
        return;
    }
    CGRect padded = CGRectIntersection(self.bounds, CGRectInset(visible, -visible.size.width / 2, -visible.size.height / 2));
    if (_viewportView.hidden || !CGRectContainsRect(_viewportView.frame, visible) ||
        !CGSizeEqualToSize(_viewportScrollSize, scroll.bounds.size) ||
        !CGRectEqualToRect(_viewportTableBounds, self.bounds)) {
        _viewportTableBounds = self.bounds;
        _viewportScrollSize = scroll.bounds.size;
        _viewportView.hidden = NO;
        _viewportView.frame = padded;
        [_viewportView setNeedsDisplay];
    }
}

/// Keep the UIScrollView delegate and update the visible table area when offset or viewport changes.
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context == JHTableViewportObservation) {
        [self updateViewport];
        [self invalidateOverlayPositions];
        if (self.observesChartEvents && [keyPath isEqualToString:@"contentOffset"]) {
            [self emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
                details:@{@"source":@"table", @"offset":[NSValue valueWithCGPoint:_viewportScrollView.contentOffset]}];
        }
    }
    else [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

/// Send invalidation to the canvas currently drawing table rows.
- (void)setNeedsDisplay {
    _rowBottoms = nil;
    if (_viewportView) [_viewportView setNeedsDisplay];
    else [super setNeedsDisplay];
}

/// Redraw dirty rectangles in the small canvas without depending on pixels from previous layouts or fonts.
- (void)setNeedsDisplayInRect:(CGRect)rect {
    _rowBottoms = nil;
    if (_viewportView) [_viewportView setNeedsDisplay];
    else [super setNeedsDisplayInRect:rect];
}

/// Invalidate cached row heights when replacing the data source and read current rows and subrows at measurement time.
- (void)setDataArr:(NSArray *)dataArr {
    _dataArr = dataArr;
    _layoutRows = nil;
    _rowBottoms = nil;
    _fullHeightRows = nil;
    _fullHeightInputs = nil;
}


/// Use one drawing entry point for the standard canvas and scrolling viewport.
- (void)drawRect:(CGRect)rect {
    [self drawTableInRect:self.bounds];
}

/// Draw the border, headers, and visible body rows in table coordinates.
- (void)drawTableInRect:(CGRect)visibleRect {
    [self performChartRender:@"table" drawing:^{ [self paintTableInRect:visibleRect]; }];
}

/// Build the table content for the current viewport.
- (void)paintTableInRect:(CGRect)visibleRect {
    if (_renderingCleared) return;
    CGPoint origin = self.bounds.origin;
    visibleRect = CGRectOffset(visibleRect, -origin.x, -origin.y);
    CGFloat visibleTop = CGRectGetMinY(visibleRect);
    CGFloat visibleBottom = CGRectGetMaxY(visibleRect);
    [self layoutThroughY:visibleBottom];
    if (_tableWidth <= 0) {
        [self removeTableContentViews];
        return;
    }
    NSUInteger firstRow = [self firstRowEndingAfterY:visibleTop];
    [self measureMergedRowsFrom:firstRow throughY:visibleBottom];

    NSData *rowBottoms = _rowBottoms;
    NSArray<NSArray *> *rows = _layoutRows;
    [self removeTableContentViews];

    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, origin.x, origin.y);
    [self drawTableBorderInContext:context];
    CGFloat columnHeaderTop = [self drawTableTitleAbove:visibleTop context:context];
    CGFloat bodyTop = [self drawColumnHeadersAtY:columnHeaderTop visibleTop:visibleTop context:context];
    [self drawBodyRows:rows bottoms:rowBottoms firstRow:firstRow bodyTop:bodyTop visibleRect:visibleRect context:context];
    CGContextRestoreGState(context);
}

/// Measure any missing rows needed by merged cells that intersect the viewport.
- (void)measureMergedRowsFrom:(NSUInteger)firstRow throughY:(CGFloat)visibleBottom {
    if (!_spansByRow.count) return;
    NSUInteger visibleLast = [self firstRowEndingAfterY:visibleBottom];
    NSUInteger measured = _rowBottoms.length / sizeof(CGFloat);
    NSUInteger required = 0;
    for (NSUInteger row = firstRow; row < MIN(measured, visibleLast + 1); row++) {
        for (JHTableCellSpan *span in _spansByRow[@(row)]) required = MAX(required, NSMaxRange(span.rows));
    }
    if (required > measured) [self measureRowsThroughY:CGFLOAT_MAX rowLimit:required];
}

/// Share line style and color across the border, headers, and body dividers.
- (void)drawTableRuleFrom:(CGPoint)start to:(CGPoint)end context:(CGContextRef)context {
    CGContextBeginPath(context);
    JHTableAddRule(context, start, end);
    CGContextSetStrokeColorWithColor(context, _lineColor.CGColor);
    CGContextSetLineWidth(context, JHTableRuleWidth(context));
    CGContextStrokePath(context);
}

/// Inset the outer border to device pixels to keep a complete one-pixel rule inside the bounds.
- (void)drawTableBorderInContext:(CGContextRef)context {
    CGRect border = CGRectMake(_beginSpace, _beginSpace, CGRectGetWidth(self.bounds) - 2 * _beginSpace, _tableHeight);
    if (border.size.width <= 0 || border.size.height <= 0) return;
    CGRect device = CGContextConvertRectToDeviceSpace(context, border);
    CGFloat x = ceil(CGRectGetMinX(device)), y = ceil(CGRectGetMinY(device));
    CGRect outer = CGRectMake(x, y, floor(CGRectGetMaxX(device)) - x, floor(CGRectGetMaxY(device)) - y);
    if (outer.size.width <= 0 || outer.size.height <= 0) return;
    CGContextBeginPath(context);
    CGContextAddRect(context, CGContextConvertRectToUserSpace(context, outer));
    if (outer.size.width > 2 && outer.size.height > 2)
        CGContextAddRect(context, CGContextConvertRectToUserSpace(context, CGRectInset(outer, 1, 1)));
    CGContextSetFillColorWithColor(context, _lineColor.CGColor);
    CGContextEOFillPath(context);
}

/// Draw the visible table title and return the column header's starting position.
- (CGFloat)drawTableTitleAbove:(CGFloat)visibleTop context:(CGContextRef)context {
    if (!_tableTitleString.length) return _beginSpace;
    CGFloat bottom = _beginSpace + _tableChartTitleItemsHeight;
    if (visibleTop < bottom) {
        CGFloat right = CGRectGetWidth(self.bounds) - _beginSpace;
        [self drawTableRuleFrom:CGPointMake(_beginSpace, bottom) to:CGPointMake(right, bottom) context:context];

        CGSize available = CGSizeMake(_tableWidth, _tableChartTitleItemsHeight);
        UIView *header = nil;
        if ([_delegate respondsToSelector:@selector(tableChart:viewForTableHeaderWithContentSize:)]) {
            header = [_delegate tableChart:self viewForTableHeaderWithContentSize:available];
        }
        if (header) {
            header.frame = CGRectMake(_beginSpace + 1, _beginSpace + 1, MAX(0, _tableWidth - 2),
                                      _tableChartTitleItemsHeight - 2);
            [self addTableContentView:header];
        } else {
            CGSize size = JHMeasureTableText(_tableTitleString, available, _tableTitleFont);
            CGRect frame = CGRectMake(CGRectGetWidth(self.bounds) / 2 - size.width / 2,
                                      _beginSpace + _tableChartTitleItemsHeight / 2 - size.height / 2,
                                      _tableWidth, _tableChartTitleItemsHeight);
            [self drawText:_tableTitleString context:context atPoint:frame WithColor:_tableTitleColor font:_tableTitleFont];
        }
    }
    return _tableTitleString.length ? _beginSpace + _tableChartTitleItemsHeight : _beginSpace;
}

/// Draw visible column headings and dividers, then return the body origin.
- (CGFloat)drawColumnHeadersAtY:(CGFloat)top visibleTop:(CGFloat)visibleTop context:(CGContextRef)context {
    if (_colTitleArr.count && visibleTop < top + self.colTitleHeight) {
        CGFloat x = _beginSpace;
        for (NSUInteger column = 0; column < _colTitleArr.count; column++) {
            CGFloat width = [self widthForColumn:column];
            CGRect frame = CGRectMake(x, top, width, self.colTitleHeight);
            [self drawColumnHeaderAtIndex:column frame:frame context:context];
            x += width;
        }
    }

    CGFloat headerHeight = _colTitleArr.count ? self.colTitleHeight : 0;
    CGFloat bodyTop = top + headerHeight;
    CGFloat columnTop = bodyTop - headerHeight;
    CGFloat columnBottom = _spansByRow.count ? bodyTop : _beginSpace + _tableHeight;
    CGFloat x = _beginSpace;
    for (NSUInteger column = 1; column < _columnCount; column++) {
        x += [self widthForColumn:column - 1];
        [self drawTableRuleFrom:CGPointMake(x, columnTop) to:CGPointMake(x, columnBottom) context:context];
    }
    [self drawTableRuleFrom:CGPointMake(_beginSpace, bodyTop)
                        to:CGPointMake(_beginSpace + _tableWidth, bodyTop) context:context];
    return bodyTop;
}

/// Prefer delegate views and preserve the diagonal heading layout in the first column.
- (void)drawColumnHeaderAtIndex:(NSUInteger)column frame:(CGRect)frame context:(CGContextRef)context {
    if ([_delegate respondsToSelector:@selector(tableChart:viewForPropertyAtColumn:contentSize:)]) {
        CGSize size = CGSizeMake(MAX(0, frame.size.width - 2), frame.size.height - 2);
        UIView *view = [_delegate tableChart:self viewForPropertyAtColumn:column contentSize:size];
        if (view) {
            view.frame = (CGRect){CGPointMake(frame.origin.x + 1, frame.origin.y + 1), size};
            [self addTableContentView:view];
            return;
        }
    }

    NSString *title = _colTitleArr[column];
    UIFont *font = self.colTitleFont;
    UIColor *color = [self colorForColTitle:column];
    NSArray<NSString *> *splitTitle = column == 0 ? [title componentsSeparatedByString:@"|"] : nil;
    if (splitTitle.count >= 2) {
        [self drawTableRuleFrom:frame.origin
                            to:CGPointMake(CGRectGetMaxX(frame), CGRectGetMaxY(frame)) context:context];
        CGSize upper = JHMeasureTableText(splitTitle[0], frame.size, font);
        CGSize lower = JHMeasureTableText(splitTitle[1], frame.size, font);
        CGFloat quarterWidth = frame.size.width / 4;
        CGFloat quarterHeight = frame.size.height / 4;
        CGRect upperFrame = CGRectMake(CGRectGetMidX(frame) + quarterWidth - upper.width / 2,
                                       frame.origin.y + quarterHeight - upper.height / 2,
                                       frame.size.width, frame.size.height / 2);
        CGRect lowerFrame = CGRectMake(frame.origin.x + quarterWidth - lower.width / 2,
                                       CGRectGetMidY(frame) + quarterHeight - lower.height / 2,
                                       lower.width + 5, frame.size.height / 2);
        [self drawText:splitTitle[0] context:context atPoint:upperFrame WithColor:color font:font];
        [self drawText:splitTitle[1] context:context atPoint:lowerFrame WithColor:color font:font];
        return;
    }
    CGSize size = JHMeasureTableText(title, frame.size, font);
    CGRect text = CGRectMake(CGRectGetMidX(frame) - size.width / 2, CGRectGetMidY(frame) - size.height / 2,
                             frame.size.width, column == 0 ? size.height : frame.size.height);
    [self drawText:title context:context atPoint:text WithColor:color font:font];
}

/// Draw only visible body content and advance row positions as it is drawn.
- (void)drawBodyRows:(NSArray<NSArray *> *)rows bottoms:(NSData *)rowBottoms firstRow:(NSUInteger)firstRow
             bodyTop:(CGFloat)bodyTop visibleRect:(CGRect)visibleRect context:(CGContextRef)context {
    __attribute__((objc_precise_lifetime)) NSData *bottomStorage = rowBottoms;
    const CGFloat *bottoms = bottomStorage.bytes;
    NSUInteger count = bottomStorage.length / sizeof(CGFloat);
    CGFloat visibleTop = CGRectGetMinY(visibleRect);
    CGFloat visibleBottom = CGRectGetMaxY(visibleRect);
    CGFloat top = firstRow ? bottoms[firstRow - 1] : bodyTop;
    for (NSUInteger row = firstRow; row < count && top < visibleBottom; row++) {
        NSArray *rowValues = rows[row];
        CGFloat bottom = bottoms[row];
        CGFloat height = bottom - top;
        NSArray<JHTableCellSpan *> *spans = _spansByRow[@(row)];
        if (_spansByRow.count) {
            [self drawGridAtRow:row top:top bottom:bottom spans:spans context:context];
        } else {
            [self drawTableRuleFrom:CGPointMake(_beginSpace, bottom)
                                to:CGPointMake(_beginSpace + _tableWidth, bottom) context:context];
        }

        CGFloat x = _beginSpace;
        for (NSUInteger column = 0; column < rowValues.count; column++) {
            id value = rowValues[column];
            CGFloat width = [self widthForColumn:column];
            if (spans.count && [self spanInRow:spans column:column]) {
                x += width;
                continue;
            }
            if ([value isKindOfClass:NSArray.class]) {
                NSArray *values = value;
                CGFloat cellHeight = values.count ? height / values.count : 0;
                for (NSUInteger subRow = 0; subRow < values.count; subRow++) {
                    CGRect cell = CGRectMake(x, top + subRow * cellHeight, width, cellHeight);
                    if (CGRectGetMinY(cell) >= visibleBottom) break;
                    if (CGRectGetMaxY(cell) <= visibleTop) continue;
                    [self drawDataCell:values[subRow] frame:cell row:row column:column subRow:subRow context:context];
                    if (subRow + 1 < values.count) {
                        CGFloat y = CGRectGetMaxY(cell);
                        [self drawTableRuleFrom:CGPointMake(x, y) to:CGPointMake(x + width, y) context:context];
                    }
                }
            } else {
                [self drawDataCell:value frame:CGRectMake(x, top, width, height)
                               row:row column:column subRow:0 context:context];
            }
            x += width;
        }
        for (JHTableCellSpan *span in spans) {
            if (row == MAX(firstRow, span.rows.location)) [self drawMergedCell:span bottoms:bottoms context:context];
        }
        top = bottom;
    }
}

/// Share cell layout between custom views and default text.
- (void)drawDataCell:(id)value frame:(CGRect)frame row:(NSUInteger)row column:(NSUInteger)column
               subRow:(NSUInteger)subRow context:(CGContextRef)context {
    CGSize available = CGSizeMake(MAX(0, frame.size.width - 2), MAX(0, frame.size.height - 2));
    if ([_delegate respondsToSelector:@selector(tableChart:viewForContentAtRow:column:subRow:contentSize:)]) {
        UIView *view = [_delegate tableChart:self viewForContentAtRow:row column:column subRow:subRow contentSize:available];
        if (view) {
            view.frame = (CGRect){CGPointMake(frame.origin.x + 1, frame.origin.y + 1), available};
            [self addTableContentView:view];
            return;
        }
    }
    if (_automaticallySizesRows) {
        [self drawWrappedBodyText:value inFrame:frame color:[self colorForCol:column]];
        return;
    }
    CGSize size = JHMeasureTableText(value, available, _bodyTextFont);
    CGRect text = CGRectMake(CGRectGetMidX(frame) - ceil(size.width) / 2, CGRectGetMidY(frame) - ceil(size.height) / 2,
                             ceil(size.width), ceil(size.height));
    [self drawText:value context:context atPoint:text WithColor:[self colorForCol:column] font:_bodyTextFont];
}

/// Wrap at the full width used for measurement so narrower glyph bounds do not cause an extra wrap or clip the last line.
- (void)drawWrappedBodyText:(id)value inFrame:(CGRect)frame color:(UIColor *)color {
    CGRect content = CGRectInset(frame, 1, 1);
    if (CGRectIsEmpty(content)) return;
    NSString *text = [value description];
    CGFloat textHeight = [self measuredBodyTextHeight:text width:content.size.width];
    CGFloat y = MAX(content.origin.y, CGRectGetMidY(frame) - textHeight / 2);
    CGRect textFrame = CGRectMake(content.origin.x, y, content.size.width, CGRectGetMaxY(content) - y);
    [text drawWithRect:textFrame options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
            attributes:@{NSFontAttributeName:_bodyTextFont, NSForegroundColorAttributeName:color,
                         NSParagraphStyleAttributeName:JHCenteredTableTextStyle()} context:nil];
}

/// Cache measurements for multiple column widths under the same font.
- (void)prepareBodyMeasurementCaches {
    if (!_bodyHeightCache) {
        _bodyHeightCache = [NSCache new];
        _bodyHeightCache.countLimit = JHTableMeasurementWidthLimit;
    }
    if (![_bodyHeightCacheFont isEqual:_bodyTextFont]) {
        _bodyHeightCacheFont = _bodyTextFont;
        _bodyMeasurementAttributes = @{NSFontAttributeName:_bodyTextFont};
        [_bodyHeightCache removeAllObjects];
    }
}

/// Get the text measurement cache for the column's width.
- (NSCache<NSString *, NSNumber *> *)bodyMeasurementsForWidth:(CGFloat)width {
    NSNumber *widthKey = @(width);
    NSCache<NSString *, NSNumber *> *measurements = [_bodyHeightCache objectForKey:widthKey];
    if (!measurements) {
        measurements = [NSCache new];
        measurements.countLimit = 1024;
        measurements.totalCostLimit = 64 * 1024;
        [_bodyHeightCache setObject:measurements forKey:widthKey];
    }
    return measurements;
}

/// Reuse wrapping results by font, actual column width, and current text for layout, hit testing, and drawing.
- (CGFloat)measuredBodyTextHeight:(NSString *)text width:(CGFloat)width {
    if (!text.length) return 0;
    [self prepareBodyMeasurementCaches];
    return [self measuredBodyTextHeight:text width:width measurements:[self bodyMeasurementsForWidth:width]];
}

/// Reuse cache references during batch layout and look up the current width when drawing a single cell.
- (CGFloat)measuredBodyTextHeight:(NSString *)text width:(CGFloat)width measurements:(NSCache<NSString *, NSNumber *> *)measurements {
    if (!text.length) return 0;
    if (!measurements) measurements = [self bodyMeasurementsForWidth:width];
    NSNumber *savedHeight = [measurements objectForKey:text];
    if (savedHeight) return savedHeight.doubleValue;

    CGRect bounds = [text boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX)
                                      options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                   attributes:_bodyMeasurementAttributes context:nil];
    CGFloat height = ceil(bounds.size.height);
    [measurements setObject:@(height) forKey:[text copy] cost:sizeof(CGFloat) + text.length * sizeof(unichar)];
    return height;
}

/// Capture settings that affect column widths and row heights, including widths the caller may mutate in place.
- (NSArray *)currentTableLayoutInputs {
    return @[@(CGRectGetWidth(self.bounds)), @(_beginSpace), @(_colTitleArr.count),
        @(self.colTitleHeight), @(_tableTitleString.length ? _tableChartTitleItemsHeight : 0),
        @(_minHeightItems), @(_automaticallySizesRows), _bodyTextFont, [_colWidthArr copy] ?: @[]];
}

/// Measure only rows needed for drawing or hit testing. Use an unbounded range to measure full height.
- (void)layoutThroughY:(CGFloat)bottom {
    NSArray *inputs = _viewportView ? [self currentTableLayoutInputs] : nil;
    if (!_rowBottoms || !inputs || ![_viewportLayoutInputs isEqualToArray:inputs]) {
        _viewportLayoutInputs = inputs;
        _layoutRows = [_dataArr copy];
        _tableWidth = MAX(0, CGRectGetWidth(self.bounds) - _beginSpace * 2);
        _columnCount = _colTitleArr.count;
        for (NSArray *row in _layoutRows) _columnCount = MAX(_columnCount, row.count);
        [self configColWidthArr];
        [self prepareCellSpans];
        _rowBottoms = [NSMutableData data];
        _tableHeight = (_colTitleArr.count ? self.colTitleHeight : 0) +
                       (_tableTitleString.length ? _tableChartTitleItemsHeight : 0);
    }
    [self measureRowsThroughY:bottom rowLimit:_layoutRows.count];
}


/// Keep the configured widths and fall back to equal widths when the preceding columns cannot fit.
- (void)configColWidthArr {
    _resolvedColumnWidths = nil;
    if (!_columnCount || _columnCount != _colWidthArr.count) return;

    CGFloat remaining = _tableWidth;
    NSMutableArray<NSNumber *> *widths = [NSMutableArray array];
    for (NSUInteger i = 0; i + 1 < _columnCount; i++) {
        CGFloat width = [_colWidthArr[i] doubleValue];
        if (!isfinite(width) || width <= 2 || remaining - width <= 2) return;
        [widths addObject:@(width)];
        remaining -= width;
    }
    if (remaining <= 2) return;
    [widths addObject:@(remaining)];
    _resolvedColumnWidths = widths;
}

/// Use the same resolved column widths for headings and body cells.
- (CGFloat)widthForColumn:(NSUInteger)column {
    return _resolvedColumnWidths ? _resolvedColumnWidths[column].doubleValue : _tableWidth / MAX(_columnCount, 1u);
}

/// Continue from already measured rows and reuse their coordinates when scrolling back.
- (void)measureRowsThroughY:(CGFloat)bottom rowLimit:(NSUInteger)limit {
    NSUInteger start = _rowBottoms.length / sizeof(CGFloat);
    if (start >= _layoutRows.count || _beginSpace + _tableHeight > bottom) return;
    NSCache<NSString *, NSNumber *> *sharedMeasurements = nil;
    NSMutableArray<NSCache<NSString *, NSNumber *> *> *columnMeasurements = nil;
    if (_automaticallySizesRows) {
        [self prepareBodyMeasurementCaches];
        if (!_resolvedColumnWidths) {
            sharedMeasurements = [self bodyMeasurementsForWidth:[self widthForColumn:0] - 2];
        } else if (_columnCount <= JHTableMeasurementWidthLimit) {
            columnMeasurements = [NSMutableArray arrayWithCapacity:_columnCount];
            for (NSUInteger column = 0; column < _columnCount; column++) {
                [columnMeasurements addObject:[self bodyMeasurementsForWidth:[self widthForColumn:column] - 2]];
            }
        }
    }
    for (NSUInteger index = start;
         index < limit && _beginSpace + _tableHeight <= bottom; index++) {
        NSArray *row = _layoutRows[index];
        CGFloat height = _minHeightItems;
        for (NSUInteger i = 0; i < row.count; i++) {
            id value = row[i];
            JHTableCellSpan *span = _spansByRow.count ? [self spanInRow:_spansByRow[@(index)] column:i] : nil;
            if (span) {
                if (_automaticallySizesRows && index == span.rows.location && i == span.columns.location) {
                    const CGFloat *edges = _columnEdges.bytes;
                    CGFloat width = edges[NSMaxRange(span.columns)] - edges[i] - 2;
                    CGFloat minimumOtherRows = (span.rows.length - 1) * _minHeightItems;
                    height = MAX(height, [self measuredBodyTextHeight:[value description] width:width] + 8 - minimumOtherRows);
                }
                continue;
            }
            NSArray *subrows = [value isKindOfClass:NSArray.class] ? value : nil;
            height = MAX(height, subrows.count * _minHeightItems);
            if (!_automaticallySizesRows) continue;
            CGFloat width = [self widthForColumn:i] - 2;
            if (width <= 0) continue;
            NSCache<NSString *, NSNumber *> *measurements = sharedMeasurements ?: columnMeasurements[i];
            if (subrows) {
                for (id cell in subrows) {
                    CGFloat textHeight = [self measuredBodyTextHeight:[cell description] width:width measurements:measurements];
                    height = MAX(height, (textHeight + 8) * subrows.count);
                }
            } else {
                height = MAX(height, [self measuredBodyTextHeight:[value description] width:width measurements:measurements] + 8);
            }
        }
        _tableHeight += height;
        CGFloat rowBottom = _beginSpace + _tableHeight;
        [_rowBottoms appendBytes:&rowBottom length:sizeof(CGFloat)];
    }
}

/// Find the first visible row and the tapped row using cumulative bottom coordinates.
- (NSUInteger)firstRowEndingAfterY:(CGFloat)y {
    const CGFloat *bottoms = _rowBottoms.bytes;
    NSUInteger first = 0, end = _rowBottoms.length / sizeof(CGFloat);
    while (first < end) {
        NSUInteger mid = first + (end - first) / 2;
        if (bottoms[mid] <= y) first = mid + 1;
        else end = mid;
    }
    return first;
}

/// Enable the tap gesture only when the caller implements a selection callback.
- (void)setDelegate:(id<JHTableChartDelegate>)delegate {
    _delegate = delegate;
    [self updateCellTap];
}

/// An event subscriber can inspect rows without installing a delegate.
- (void)chartEventObservationDidChange { [self updateCellTap]; }

/// Disable selection while cleared and restore it for the current delegate on display.
- (void)updateCellTap {
    id<JHTableChartDelegate> delegate = _delegate;
    _cellTap.enabled = !_renderingCleared &&
        (self.observesChartEvents || [delegate respondsToSelector:@selector(tableChart:didSelectCellAtRow:column:subRow:value:)] ||
         [delegate respondsToSelector:@selector(tableChart:didSelectColumnTitleAtIndex:)] ||
         [delegate respondsToSelector:@selector(tableChartDidSelectTitle:)]);
}

/// Let controls inside custom cells handle their own taps.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    for (UIView *view = touch.view; view && view != self; view = view.superview) {
        if ([view isKindOfClass:UIControl.class]) return NO;
    }
    return YES;
}

/// Convert view coordinates into the same row, column, and subrow used for drawing.
- (void)selectCellAtPoint:(CGPoint)point {
    if (_renderingCleared) return;
    id<JHTableChartDelegate> delegate = self.delegate;
    if (!CGRectContainsPoint(self.bounds, point)) return;
    point.x -= CGRectGetMinX(self.bounds);
    point.y -= CGRectGetMinY(self.bounds);
    [self layoutThroughY:point.y];
    if (point.x < _beginSpace || point.x >= _beginSpace + _tableWidth || point.y < _beginSpace) return;
    CGFloat y = _beginSpace;
    if (_tableTitleString.length) {
        y += _tableChartTitleItemsHeight;
        if (point.y < y) {
            if ([delegate respondsToSelector:@selector(tableChartDidSelectTitle:)]) [delegate tableChartDidSelectTitle:self];
            if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection details:@{@"source":@"title"}];
            return;
        }
    }
    CGFloat x = _beginSpace;
    NSUInteger column = 0;
    for (; column < _columnCount; column++) {
        x += [self widthForColumn:column];
        if (point.x < x) break;
    }
    if (_colTitleArr.count) {
        y += self.colTitleHeight;
        if (point.y < y) {
            if (column < _colTitleArr.count && [delegate respondsToSelector:@selector(tableChart:didSelectColumnTitleAtIndex:)]) {
                [delegate tableChart:self didSelectColumnTitleAtIndex:column];
            }
            if (self.observesChartEvents && column < _colTitleArr.count)
                [self emitChartEvent:JHChartEventSelection details:@{@"source":@"column", @"index":@(column)}];
            return;
        }
    }
    NSUInteger row = [self firstRowEndingAfterY:point.y];
    if (row >= _rowBottoms.length / sizeof(CGFloat)) return;
    JHTableCellSpan *span = [self spanInRow:_spansByRow[@(row)] column:column];
    if (span) {
        row = span.rows.location;
        column = span.columns.location;
        [self reportRow:row column:column subRow:0 value:_layoutRows[row][column]];
        return;
    }
    NSArray *values = _layoutRows[row];
    if (column >= values.count) return;
    id value = values[column];
    NSUInteger subRow = 0;
    if ([value isKindOfClass:NSArray.class]) {
        NSArray *cells = value;
        if (!cells.count) return;
        const CGFloat *bottoms = _rowBottoms.bytes;
        if (row) y = bottoms[row - 1];
        CGFloat height = bottoms[row] - y;
        subRow = MIN(cells.count - 1, (NSUInteger)((point.y - y) / height * cells.count));
        value = cells[subRow];
    }
    [self reportRow:row column:column subRow:subRow value:value];
}

/// Use the same source coordinates for merged cells, ordinary cells and nested rows.
- (void)reportRow:(NSUInteger)row column:(NSUInteger)column subRow:(NSUInteger)subRow value:(id)value {
    id<JHTableChartDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(tableChart:didSelectCellAtRow:column:subRow:value:)])
        [delegate tableChart:self didSelectCellAtRow:row column:column subRow:subRow value:value];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection details:@{@"source":@"cell",
        @"index":@(row), @"secondaryIndex":@(column), @"subRow":@(subRow), @"value":value ?: NSNull.null}];
}

/// Handle a recognized single tap.
- (void)handleCellTap:(UITapGestureRecognizer *)recognizer {
    [self selectCellAtPoint:[recognizer locationInView:self]];
}

/**
 *  Draw the table chart.
 */
- (void)submitChartContent {
    _renderingCleared = NO;
    [self updateCellTap];
    [self updateViewport];
    [self setNeedsDisplay];
    [self presentChartContent:_dataArr.count > 0 || _colTitleArr.count > 0 || _tableTitleString.length > 0];
}

/// Reuse full height when settings and data are stable and measure current contents for mutable data.
- (CGFloat)heightFromThisDataSource {
    NSArray *inputs = [self currentTableLayoutInputs];
    if (_fullHeightRows && [_fullHeightInputs isEqualToArray:inputs] && JHTableHasSameRows(_dataArr, _fullHeightRows)) {
        return _fullHeight;
    }
    _rowBottoms = nil;
    [self layoutThroughY:CGFLOAT_MAX];
    CGFloat height = _tableHeight + _beginSpace * 2;
    if (JHTableHasStableRows(_layoutRows, _automaticallySizesRows)) {
        _fullHeightRows = _layoutRows;
        _fullHeightInputs = inputs;
        _fullHeight = height;
    } else {
        _fullHeightRows = nil;
        _fullHeightInputs = nil;
    }
    return height;
}

#pragma mark - 数据行高及字体颜色处理
/// Restore the default table font size for both measurement and drawing when the custom font is cleared.
- (void)setBodyTextFont:(UIFont *)bodyTextFont {
    _bodyTextFont = bodyTextFont ?: [UIFont systemFontOfSize:JHTableDefaultBodyFontSize];
}

/// Use the current body font when no column header font is specified.
- (UIFont *)colTitleFont {
    return _colTitleFont ?: self.bodyTextFont;
}

- (CGFloat)colTitleHeight{
    return _colTitleHeight > 0 ? _colTitleHeight : self.minHeightItems;
}

- (UIColor *)colorForColTitle:(NSInteger)colTitleIndex{
    UIColor *defaultTitleColor = self.colTitleColor ?: self.bodyTextColor;
    if (self.colTitleColorArr) {
        if (colTitleIndex < self.colTitleColorArr.count) {
            if (![self.colTitleColorArr[colTitleIndex] isKindOfClass:[UIColor class]]) {
                return defaultTitleColor;
            }
            return self.colTitleColorArr[colTitleIndex];
        }
    }
    return defaultTitleColor;
}

- (UIColor *)colorForCol:(NSInteger)colIndex{
    if (self.bodyTextColorArr) {
        if (colIndex < self.bodyTextColorArr.count) {
            if (![self.bodyTextColorArr[colIndex] isKindOfClass:[UIColor class]]) {
                return self.bodyTextColor;
            }
            return self.bodyTextColorArr[colIndex];
        }
    }
    return self.bodyTextColor;
}
/// Track delegate-provided views owned by the table and retain other views added by callers.
- (void)addTableContentView:(UIView *)view {
    view.frame = CGRectOffset(view.frame, CGRectGetMinX(self.bounds), CGRectGetMinY(self.bounds));
    [_contentViews addObject:view];
    [self addSubview:view];
}

/// Remove the previous set of delegate views before redrawing.
- (void)removeTableContentViews {
    for (UIView *sub in _contentViews) {
        [sub removeFromSuperview];
    }
    [_contentViews removeAllObjects];
}

/// Clear both canvases and selection while keeping settings for the next display.
- (void)clearChartContent {
    [super clearChartContent];
    _renderingCleared = YES;
    [self updateCellTap];
    [self removeTableContentViews];
    self.layer.contents = nil;
    _viewportView.layer.contents = nil;
}


/// Rebuild layout and cell heights after merged ranges change.
- (void)setCellSpans:(NSArray<JHTableCellSpan *> *)cellSpans {
    _cellSpans = [cellSpans copy];
    _fullHeightRows = nil;
    _fullHeightInputs = nil;
    _rowBottoms = nil;
    _spansByRow = nil;
    [self setNeedsDisplay];
}

/// Store sparse column ranges by row without allocating an object for every merged cell.
- (void)prepareCellSpans {
    _spansByRow = nil;
    _columnEdges = nil;
    if (!_cellSpans.count) return;
    NSMutableDictionary<NSNumber *, NSMutableArray<JHTableCellSpan *> *> *rows = [NSMutableDictionary dictionary];
    for (JHTableCellSpan *span in _cellSpans) {
        NSRange rowRange = span.rows, columns = span.columns;
        if (rowRange.location >= _layoutRows.count || columns.location >= _columnCount ||
            !rowRange.length || rowRange.length > _layoutRows.count - rowRange.location ||
            !columns.length || columns.length > _columnCount - columns.location ||
            (rowRange.length == 1 && columns.length == 1)) continue;
        NSArray *anchor = _layoutRows[rowRange.location];
        if (columns.location >= anchor.count || [anchor[columns.location] isKindOfClass:NSArray.class]) continue;
        BOOL intersects = NO;
        for (NSUInteger row = rowRange.location; row < NSMaxRange(rowRange) && !intersects; row++) {
            for (JHTableCellSpan *existing in rows[@(row)]) {
                if (NSIntersectionRange(existing.columns, columns).length) {
                    intersects = YES;
                    break;
                }
            }
        }
        if (intersects) continue;
        for (NSUInteger row = rowRange.location; row < NSMaxRange(rowRange); row++) {
            NSNumber *key = @(row);
            if (!rows[key]) rows[key] = [NSMutableArray array];
            [rows[key] addObject:span];
        }
    }
    for (NSMutableArray *spans in rows.allValues) {
        [spans sortUsingComparator:^NSComparisonResult(JHTableCellSpan *left, JHTableCellSpan *right) {
            return [@(left.columns.location) compare:@(right.columns.location)];
        }];
    }
    _spansByRow = rows;
    if (!rows.count) return;
    NSMutableData *edges = [NSMutableData dataWithLength:(_columnCount + 1) * sizeof(CGFloat)];
    CGFloat *positions = edges.mutableBytes;
    positions[0] = _beginSpace;
    for (NSUInteger i = 0; i < _columnCount; i++) positions[i + 1] = positions[i] + [self widthForColumn:i];
    _columnEdges = edges;
}

/// Find a cell using ordered spans.
- (JHTableCellSpan *)spanInRow:(NSArray<JHTableCellSpan *> *)spans column:(NSUInteger)column {
    NSUInteger low = 0, high = spans.count;
    while (low < high) {
        NSUInteger middle = low + (high - low) / 2;
        JHTableCellSpan *span = spans[middle];
        if (column < span.columns.location) high = middle;
        else if (column >= NSMaxRange(span.columns)) low = middle + 1;
        else return span;
    }
    return nil;
}

/// Expose the valid span returned by a tap at the same coordinates.
- (JHTableCellSpan *)cellSpanAtRow:(NSUInteger)row column:(NSUInteger)column {
    if (!_cellSpans.count) return nil;
    // During a provider callback the span index already belongs to the current projection.
    if (!_overlayRowBottoms) [self layoutThroughY:0];
    return [self spanInRow:_spansByRow[@(row)] column:column];
}

/// Skip dividers inside merged cells and stroke visible grid lines in batches.
- (void)drawGridAtRow:(NSUInteger)row top:(CGFloat)top bottom:(CGFloat)bottom
                spans:(NSArray<JHTableCellSpan *> *)spans context:(CGContextRef)context {
    const CGFloat *edges = _columnEdges.bytes;
    CGContextBeginPath(context);
    NSUInteger interval = 0;
    for (NSUInteger column = 1; column < _columnCount; column++) {
        while (interval < spans.count && NSMaxRange(spans[interval].columns) <= column) interval++;
        if (interval < spans.count && spans[interval].columns.location < column) continue;
        JHTableAddRule(context, CGPointMake(edges[column], top), CGPointMake(edges[column], bottom));
    }
    CGFloat left = edges[0];
    for (JHTableCellSpan *span in spans) {
        if (row + 1 >= NSMaxRange(span.rows)) continue;
        CGFloat right = edges[span.columns.location];
        JHTableAddRule(context, CGPointMake(left, bottom), CGPointMake(right, bottom));
        left = edges[NSMaxRange(span.columns)];
    }
    JHTableAddRule(context, CGPointMake(left, bottom), CGPointMake(edges[_columnCount], bottom));
    CGContextSetStrokeColorWithColor(context, _lineColor.CGColor);
    CGContextSetLineWidth(context, JHTableRuleWidth(context));
    CGContextStrokePath(context);
}

/// Use the same body origin for row and span geometry.
- (CGFloat)bodyTop {
    return _beginSpace + (_colTitleArr.count ? self.colTitleHeight : 0) +
        (_tableTitleString.length ? _tableChartTitleItemsHeight : 0);
}

/// Compute the full merged rectangle in table-local coordinates, including any offscreen rows.
- (CGRect)frameForSpan:(JHTableCellSpan *)span bottoms:(const CGFloat *)bottoms {
    const CGFloat *edges = _columnEdges.bytes;
    NSUInteger row = span.rows.location, column = span.columns.location;
    CGFloat top = row ? bottoms[row - 1] : [self bodyTop];
    return CGRectMake(edges[column],top,edges[NSMaxRange(span.columns)] - edges[column],
                      bottoms[NSMaxRange(span.rows) - 1] - top);
}

/// Draw the anchor content and custom views even when the viewport starts inside a merged cell.
- (void)drawMergedCell:(JHTableCellSpan *)span bottoms:(const CGFloat *)bottoms context:(CGContextRef)context {
    NSUInteger row = span.rows.location, column = span.columns.location;
    CGRect frame = [self frameForSpan:span bottoms:bottoms];
    [self drawDataCell:_layoutRows[row][column] frame:frame row:row column:column subRow:0 context:context];
}

/// The table tracks its external scroll view and virtualizes rows within its clipped bounds.
- (CGRect)overlayBounds { return _viewportScrollView ? [self visibleReadoutBounds] : self.bounds; }

/// Resolve headers and nested rows separately from the main row and column anchors.
- (BOOL)resolveTooltip:(NSDictionary *)details frame:(CGRect *)frame {
    CGFloat y = self.bounds.origin.y + _beginSpace;
    if ([details[@"source"] isEqual:@"title"]) {
        *frame = CGRectMake(self.bounds.origin.x + _beginSpace,y,_tableWidth,_tableChartTitleItemsHeight);
        return YES;
    }
    BOOL cell = [details[@"source"] isEqual:@"cell"];
    if (!cell && ![details[@"source"] isEqual:@"column"]) return NO;
    NSUInteger row = [details[@"index"] unsignedIntegerValue];
    NSUInteger column = cell ? [details[@"secondaryIndex"] unsignedIntegerValue] : row;
    if (column >= _columnCount) return YES;
    CGFloat height = self.colTitleHeight;
    if (cell) {
        if (row >= _rowBottoms.length / sizeof(CGFloat) || column >= _layoutRows[row].count) return NO;
        NSArray *parts = _layoutRows[row][column];
        if (![parts isKindOfClass:NSArray.class]) return NO;
        NSUInteger subRow = [details[@"subRow"] unsignedIntegerValue];
        if (subRow >= parts.count) return YES;
        const CGFloat *bottoms = _rowBottoms.bytes;
        CGFloat top = row ? bottoms[row - 1] : [self bodyTop];
        height = (bottoms[row] - top) / parts.count;
        y = self.bounds.origin.y + top + height * subRow;
    } else {
        if (column >= _colTitleArr.count) return YES;
        if (_tableTitleString.length) y += _tableChartTitleItemsHeight;
    }
    CGFloat x = self.bounds.origin.x + _beginSpace;
    for (NSUInteger i = 0; i < column; i++) x += [self widthForColumn:i];
    *frame = CGRectMake(x,y,[self widthForColumn:column],height);
    return YES;
}

/// Emit the owner only once even when the first visible row is a covered row.
- (void)addMergedOverlay:(JHTableCellSpan *)span bottoms:(const CGFloat *)bottoms layout:(JHOverlayLayout *)layout {
    CGRect frame = CGRectOffset([self frameForSpan:span bottoms:bottoms],self.bounds.origin.x,self.bounds.origin.y);
    id raw = _layoutRows[span.rows.location][span.columns.location];
    double value = [raw isKindOfClass:NSNumber.class] ? [raw doubleValue] : NAN;
    [layout addIndex:span.rows.location secondary:span.columns.location point:JHOverlayCenter(frame) frame:frame value:value];
}

/// Use measured visible row heights, resolved widths and the top-left owner of each merged span.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    if (_renderingCleared || CGRectIsEmpty(layout.visibleRect)) return;
    CGFloat bottom = CGRectGetMaxY(layout.visibleRect) - self.bounds.origin.y;
    [self layoutThroughY:bottom];
    NSUInteger start = [self firstRowEndingAfterY:CGRectGetMinY(layout.visibleRect)-self.bounds.origin.y];
    [self measureMergedRowsFrom:start throughY:bottom];
    // A provider may synchronously measure the full table, replacing the backing buffer.
    _overlayRowBottoms = _rowBottoms;
    const CGFloat *bottoms = _overlayRowBottoms.bytes;
    NSUInteger end = MIN(_layoutRows.count,_overlayRowBottoms.length/sizeof(CGFloat));
    // An intersecting span can have its owner above the viewport or in a longer source row.
    for (JHTableCellSpan *span in _spansByRow[@(start)]) {
        if (span.rows.location < start && [layout wantsIndex:span.rows.location])
            [self addMergedOverlay:span bottoms:bottoms layout:layout];
    }
    for (NSUInteger row = start; row < end; row++) {
        CGFloat top = row ? bottoms[row-1] : [self bodyTop];
        if (top >= bottom) break;
        if (![layout wantsIndex:row]) continue;
        CGFloat x = _beginSpace;
        NSArray *cells = _layoutRows[row];
        for (NSUInteger col = 0; col < MIN(_columnCount,cells.count); col++) {
            CGFloat width = [self widthForColumn:col];
            JHTableCellSpan *span = [self spanInRow:_spansByRow[@(row)] column:col];
            if (!span) {
                CGRect frame = CGRectMake(self.bounds.origin.x+x,self.bounds.origin.y+top,width,bottoms[row]-top);
                id raw = cells[col];
                double value = [raw isKindOfClass:NSNumber.class] ? [raw doubleValue] : NAN;
                [layout addIndex:row secondary:col point:JHOverlayCenter(frame) frame:frame value:value];
            } else if (row == span.rows.location && col == span.columns.location) {
                [self addMergedOverlay:span bottoms:bottoms layout:layout];
            }
            x += width;
        }
    }
    _overlayRowBottoms = nil;
}
@end
