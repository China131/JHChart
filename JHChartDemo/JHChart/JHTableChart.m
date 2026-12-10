//
//  JHTableChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/8/24.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHTableChart.h"
#import "JHChartRenderingInternal.h"

static void *JHTableViewportObservation = &JHTableViewportObservation;
static const NSUInteger JHTableMeasurementWidthLimit = 8;
static const CGFloat JHTableDefaultBodyFontSize = 15;

@interface JHTableBackingLayer : CALayer
@property (nonatomic) BOOL drawsInViewport;
@end

@implementation JHTableBackingLayer
/// 长表格的正文由小画布绘制，父图层不创建与整表等高的位图。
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
/// 将局部画布转换回表格坐标，复用同一套网格、文字和单元格代理。
- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, -CGRectGetMinX(self.frame), -CGRectGetMinY(self.frame));
    [self.table drawTableInRect:self.frame];
    CGContextRestoreGState(context);
}
@end

/// 正文的段落样式与单元格无关，多个单元格可共用这份不可变配置。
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

/// 用绘制时的字体测量文本，避免粗体和等宽字形超出测量宽度。
static CGSize JHMeasureTableText(id value, CGSize available, UIFont *font) {
    return [[value description] boundingRectWithSize:available
                   options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                attributes:@{NSFontAttributeName:font} context:nil].size;
}

/// 普通不可变文本和数字的显示内容不会原地改变。
static BOOL JHTableHasStableText(id value) {
    return ([value isKindOfClass:NSString.class] && [value copy] == value) ||
           [value isKindOfClass:NSNumber.class] || value == NSNull.null;
}

/// 只有无法原地改变高度的行和子行可以复用完整布局。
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

/// 比较行引用及顺序，遇到替换就重新读取当前数据和可变性。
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
@property (nonatomic,assign) CGFloat lastY;
@property (nonatomic, copy) NSArray<NSArray *> *layoutRows;
@property (nonatomic,strong)NSMutableArray<UIView *> *contentViews;
@property (nonatomic, strong) NSMutableData *rowBottoms;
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

/// 以原始正文坐标保存矩形，表格根据当前数据边界校验。
- (instancetype)initWithRows:(NSRange)rows columns:(NSRange)columns {
    if (!(self = [super init])) return nil;
    _rows = rows;
    _columns = columns;
    return self;
}

@end

@implementation JHTableChart

/// 使用同一个父图层保留普通绘制和视口绘制入口。
+ (Class)layerClass {
    return JHTableBackingLayer.class;
}

/// 为代码创建的表格设置绘制默认值。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureTableDefaults];
    return self;
}

/// 解档后的表格与代码创建的表格使用相同的布局配置。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureTableDefaults];
    return self;
}

/// 初始化绘图颜色、字号和代理视图缓存。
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

/// 在滚动容器更换前解除原有观察。
- (void)willMoveToSuperview:(UIView *)newSuperview {
    [self stopObservingViewport];
    [super willMoveToSuperview:newSuperview];
}

/// 进入新的容器时重新判断是否需要视口绘制。
- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    [self updateViewport];
}

/// 容器随窗口变化时同步更新可见范围。
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self updateViewport];
}

/// 表格或滚动容器调整尺寸后重新布局小画布。
- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateViewport];
}

/// 释放图表时解除滚动观察。
- (void)dealloc {
    [self stopObservingViewport];
}

/// 从原滚动容器移除观察，不保留对父视图的强引用。
- (void)stopObservingViewport {
    UIScrollView *scroll = _viewportScrollView;
    if (!scroll) return;
    [scroll removeObserver:self forKeyPath:@"contentOffset" context:JHTableViewportObservation];
    [scroll removeObserver:self forKeyPath:@"bounds" context:JHTableViewportObservation];
    _viewportScrollView = nil;
}

/// 仅对嵌入滚动容器的高表格启用视口绘制。自定义 drawRect: 的子类沿用自身绘制。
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

/// 创建覆盖视口和前后缓冲区的画布，滚动未越过缓冲区时复用现有内容。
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

/// UIScrollView 原有代理保持不变，偏移或视口变化时更新表格可见范围。
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context == JHTableViewportObservation) [self updateViewport];
    else [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

/// 将刷新请求发给当前实际绘制正文的画布。
- (void)setNeedsDisplay {
    _rowBottoms = nil;
    if (_viewportView) [_viewportView setNeedsDisplay];
    else [super setNeedsDisplay];
}

/// 任意脏矩形都在小画布重绘，表格的字体和布局不依赖旧的像素内容。
- (void)setNeedsDisplayInRect:(CGRect)rect {
    _rowBottoms = nil;
    if (_viewportView) [_viewportView setNeedsDisplay];
    else [super setNeedsDisplayInRect:rect];
}

-(void)setBeginSpace:(CGFloat)beginSpace{
    
    _beginSpace = beginSpace;
    _lastY = beginSpace;
    
}


/// 更换数据源时使行高缓存失效，测量时再读取当前行和子行。
- (void)setDataArr:(NSArray *)dataArr {
    _dataArr = dataArr;
    _layoutRows = nil;
    _rowBottoms = nil;
    _fullHeightRows = nil;
    _fullHeightInputs = nil;
}


/**
 *  CoreGraphic 绘图
 *
 *  @param rect
 */
-(void)drawRect:(CGRect)rect{
    [self drawTableInRect:self.bounds];
}

/// 只绘制当前画布覆盖的表头和正文，坐标仍基于整张表。
- (void)drawTableInRect:(CGRect)visibleRect {
    if (_renderingCleared) return;
    CGPoint origin = self.bounds.origin;
    visibleRect = CGRectOffset(visibleRect, -origin.x, -origin.y);
    CGFloat visibleTop = CGRectGetMinY(visibleRect);
    CGFloat visibleBottom = CGRectGetMaxY(visibleRect);
    [self layoutThroughY:visibleBottom];
    NSUInteger first = [self firstRowEndingAfterY:visibleTop];
    NSUInteger visibleLast = [self firstRowEndingAfterY:visibleBottom];
    if (_spansByRow.count) {
        NSUInteger required = 0;
        NSUInteger measured = _rowBottoms.length / sizeof(CGFloat);
        for (NSUInteger row = first; row < MIN(measured, visibleLast + 1); row++) {
            for (JHTableCellSpan *span in _spansByRow[@(row)]) required = MAX(required, NSMaxRange(span.rows));
        }
        if (required > measured) [self measureRowsThroughY:CGFLOAT_MAX rowLimit:required];
    }
    __attribute__((objc_precise_lifetime)) NSData *rowBottoms = _rowBottoms;
    NSArray<NSArray *> *rows = _layoutRows;
    [self removeTableContentViews];
    _lastY = _beginSpace;
    
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, origin.x, origin.y);
    /*        表格四周线条         */
    
    /*        上         */
    [self drawLineWithContext:context andStarPoint:P_M(_beginSpace, _beginSpace) andEndPoint:P_M(CGRectGetWidth(self.bounds) - _beginSpace , _beginSpace) andIsDottedLine:NO andColor:_lineColor];
    
    /*        下         */
    [self drawLineWithContext:context andStarPoint:P_M(_beginSpace, _beginSpace + _tableHeight) andEndPoint:P_M(CGRectGetWidth(self.bounds) - _beginSpace ,_beginSpace + _tableHeight) andIsDottedLine:NO andColor:_lineColor];
    /*        左         */
    [self drawLineWithContext:context andStarPoint:P_M(_beginSpace, _beginSpace) andEndPoint:P_M(_beginSpace,  _beginSpace + _tableHeight) andIsDottedLine:NO andColor:_lineColor];
    
    /*        右         */
    [self drawLineWithContext:context andStarPoint:P_M(CGRectGetWidth(self.bounds) - _beginSpace, _beginSpace) andEndPoint:P_M(CGRectGetWidth(self.bounds) - _beginSpace,  _beginSpace + _tableHeight) andIsDottedLine:NO andColor:_lineColor];
    
    /*        表头         */
    if (_tableTitleString.length > 0 && visibleTop < _beginSpace + _tableChartTitleItemsHeight) {
        [self drawLineWithContext:context andStarPoint:P_M(_beginSpace, _beginSpace +_tableChartTitleItemsHeight) andEndPoint:P_M(CGRectGetWidth(self.bounds) - _beginSpace , _beginSpace+_tableChartTitleItemsHeight) andIsDottedLine:NO andColor:_lineColor];

        BOOL drawText = true;
        if ([_delegate respondsToSelector:@selector(tableChart:viewForTableHeaderWithContentSize:)]) {
            UIView *header = [_delegate tableChart:self viewForTableHeaderWithContentSize:CGSizeMake(_tableWidth, _tableChartTitleItemsHeight)];
            if (header) {
                header.frame = CGRectMake(_beginSpace+1, _beginSpace+1, MAX(0, _tableWidth - 2), _tableChartTitleItemsHeight-2);
                drawText = false;
                [self addTableContentView:header];
            }
        }
        CGSize size = JHMeasureTableText(_tableTitleString, CGSizeMake(_tableWidth, _tableChartTitleItemsHeight), _tableTitleFont);
        if (drawText) {
            [self drawText:_tableTitleString context:context atPoint:CGRectMake(CGRectGetWidth(self.bounds)/2.0 - size.width / 2, _beginSpace + _tableChartTitleItemsHeight/2 - size.height / 2.0, _tableWidth, _tableChartTitleItemsHeight) WithColor:_tableTitleColor font:_tableTitleFont];
        }
        
    }
    if (_tableTitleString.length > 0) _lastY += _tableChartTitleItemsHeight;
    
    
    /*        绘制列的分割线         */
    if (_colTitleArr.count > 0 && visibleTop < _lastY + self.colTitleHeight) {
        
        CGFloat lastX = _beginSpace;
        //属性头绘制
        for (NSInteger i = 0; i<_colTitleArr.count; i++) {
            
            
            
            CGFloat wid = [self widthForColumn:i];
            CGSize available = CGSizeMake(wid, self.colTitleHeight);
            CGSize size = JHMeasureTableText(_colTitleArr[i], available, self.colTitleFont);
            
            BOOL drawText = true;
            
            if ([_delegate respondsToSelector:@selector(tableChart:viewForPropertyAtColumn:contentSize:)]) {
                UIView *proView = [_delegate tableChart:self viewForPropertyAtColumn:i contentSize:CGSizeMake(MAX(0, wid - 2), self.colTitleHeight-2)];
                if (proView) {
                    proView.frame = CGRectMake(lastX+1, _lastY+1, MAX(0, wid - 2), self.colTitleHeight-2);
                    drawText = false;
                    [self addTableContentView:proView];
                }
            }
            
            if (!drawText) {
                lastX += wid;
                continue;
            }
            if (i==0) {
                
                NSArray *firArr = [_colTitleArr[0] componentsSeparatedByString:@"|"];
                if (firArr.count>=2) {
                    [self drawLineWithContext:context andStarPoint:P_M(lastX, _lastY) andEndPoint:P_M(lastX + wid, _lastY + self.colTitleHeight) andIsDottedLine:NO andColor:_lineColor];
                    size = JHMeasureTableText(firArr[0], available, self.colTitleFont);
                    
                    [self drawText:firArr[0] context:context atPoint:CGRectMake(lastX + wid / 2.0 + wid / 4.0 - size.width / 2, _lastY + self.colTitleHeight / 4.0 -size.height / 2.0, wid, self.colTitleHeight / 2.0) WithColor:[self colorForColTitle:i] font:self.colTitleFont];
                    size = JHMeasureTableText(firArr[1], available, self.colTitleFont);
                    
                    [self drawText:firArr[1] context:context atPoint:CGRectMake(lastX + wid / 4.0 - size.width / 2.0, _lastY + self.colTitleHeight / 2.0 + self.colTitleHeight / 4.0 - size.height / 2.0, size.width+5, self.colTitleHeight / 2.0) WithColor:[self colorForColTitle:i] font:self.colTitleFont];
                }else{
                    
                    [self drawText:_colTitleArr[i] context:context atPoint:CGRectMake(lastX + wid / 2.0 - size.width / 2, _lastY + self.colTitleHeight / 2.0 -size.height / 2.0, wid, size.height) WithColor:[self colorForColTitle:i] font:self.colTitleFont];
                }
                
                
            }else{
                
                [self drawText:_colTitleArr[i] context:context atPoint:CGRectMake(lastX + wid / 2.0 - size.width / 2, _lastY + self.colTitleHeight / 2.0 -size.height / 2.0, wid, self.colTitleHeight) WithColor:[self colorForColTitle:i] font:self.colTitleFont];
            }
            lastX += wid;
        }
    }
    if (_colTitleArr.count > 0) _lastY += self.colTitleHeight;

    CGFloat columnX = _beginSpace;
    CGFloat columnTop = _lastY - (_colTitleArr.count ? self.colTitleHeight : 0);
    for (NSUInteger column = 1; column < _columnCount; column++) {
        columnX += [self widthForColumn:column - 1];
        [self drawLineWithContext:context andStarPoint:CGPointMake(columnX, columnTop)
                     andEndPoint:CGPointMake(columnX, _spansByRow.count ? _lastY : _beginSpace + _tableHeight) andIsDottedLine:NO andColor:_lineColor];
    }

    /*        列名分割线         */
    [self drawLineWithContext:context andStarPoint:P_M(_beginSpace, _lastY ) andEndPoint:P_M(_beginSpace + _tableWidth, _lastY ) andIsDottedLine:NO andColor:_lineColor];
    
    
    
    
    const CGFloat *bottoms = rowBottoms.bytes;
    NSUInteger count = rowBottoms.length / sizeof(CGFloat);
    if (first) _lastY = bottoms[first - 1];
    for (NSUInteger row = first; row < count && _lastY < visibleBottom; row++) {
        NSArray *rowValues = rows[row];
        CGFloat bottom = bottoms[row];
        CGFloat height = bottom - _lastY;
        NSArray<JHTableCellSpan *> *spans = _spansByRow[@(row)];
        if (_spansByRow.count) {
            [self drawGridAtRow:row top:_lastY bottom:bottom spans:spans context:context];
        } else {
            [self drawLineWithContext:context andStarPoint:P_M(_beginSpace, bottom)
                andEndPoint:CGPointMake(_beginSpace + _tableWidth, bottom) andIsDottedLine:NO andColor:_lineColor];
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
                    CGRect cell = CGRectMake(x, _lastY + subRow * cellHeight, width, cellHeight);
                    if (CGRectGetMinY(cell) >= visibleBottom) break;
                    if (CGRectGetMaxY(cell) <= visibleTop) continue;
                    [self drawDataCell:values[subRow] frame:cell row:row column:column subRow:subRow context:context];
                    if (subRow + 1 < values.count) {
                        CGFloat y = CGRectGetMaxY(cell);
                        [self drawLineWithContext:context andStarPoint:CGPointMake(x, y)
                                     andEndPoint:CGPointMake(x + width, y) andIsDottedLine:NO andColor:_lineColor];
                    }
                }
            } else {
                [self drawDataCell:value frame:CGRectMake(x, _lastY, width, height)
                               row:row column:column subRow:0 context:context];
            }
            x += width;
        }
        for (JHTableCellSpan *span in spans) {
            if (row == MAX(first, span.rows.location)) [self drawMergedCell:span bottoms:bottoms context:context];
        }
        _lastY = bottom;
    }
    CGContextRestoreGState(context);
}

/// 自定义视图与默认文本共用单元格布局。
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

/// 使用测量时的整列宽度换行，避免根据字形宽度再次换行而截掉最后一行。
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

/// 同一种字体下保留各个列宽的测量结果。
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

/// 为一列取得宽度对应的文字测量缓存。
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

/// 按字体、实际列宽与当前文字复用换行结果，布局、点击和绘制均使用这份测量。
- (CGFloat)measuredBodyTextHeight:(NSString *)text width:(CGFloat)width {
    if (!text.length) return 0;
    [self prepareBodyMeasurementCaches];
    return [self measuredBodyTextHeight:text width:width measurements:[self bodyMeasurementsForWidth:width]];
}

/// 批量布局重用当前列的缓存引用，单独绘制时再查找对应列宽。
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

/// 采集会改变列宽和行高的布局属性，并保存调用方可能原地更新的列宽。
- (NSArray *)currentTableLayoutInputs {
    return @[@(CGRectGetWidth(self.bounds)), @(_beginSpace), @(_colTitleArr.count),
        @(self.colTitleHeight), @(_tableTitleString.length ? _tableChartTitleItemsHeight : 0),
        @(_minHeightItems), @(_automaticallySizesRows), _bodyTextFont, [_colWidthArr copy] ?: @[]];
}

/// 绘制和点击只测量覆盖目标范围的行，计算完整高度时传入无限制的范围。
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


/// 保留原始列宽配置。前几列放不下时，本轮使用等宽布局。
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

/// 标题和正文使用同一份计算后的列宽。
- (CGFloat)widthForColumn:(NSUInteger)column {
    return _resolvedColumnWidths ? _resolvedColumnWidths[column].doubleValue : _tableWidth / MAX(_columnCount, 1u);
}

/// 从已经测完的行继续累计，滚回前面的行时直接复用已有坐标。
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

/// 用累计的行底坐标定位可见首行和点击行。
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

/// 仅在调用方实现选择回调时启用单击手势。
- (void)setDelegate:(id<JHTableChartDelegate>)delegate {
    _delegate = delegate;
    [self updateCellTap];
}

/// 清空期间禁用选择，重新展示时按当前代理恢复。
- (void)updateCellTap {
    id<JHTableChartDelegate> delegate = _delegate;
    _cellTap.enabled = !_renderingCleared &&
        ([delegate respondsToSelector:@selector(tableChart:didSelectCellAtRow:column:subRow:value:)] ||
         [delegate respondsToSelector:@selector(tableChart:didSelectColumnTitleAtIndex:)] ||
         [delegate respondsToSelector:@selector(tableChartDidSelectTitle:)]);
}

/// 自定义单元格中的按钮等控件保留自己的点击行为。
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    for (UIView *view = touch.view; view && view != self; view = view.superview) {
        if ([view isKindOfClass:UIControl.class]) return NO;
    }
    return YES;
}

/// 把视图坐标转换为与绘制一致的行、列和子行。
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
            return;
        }
    }
    if (![delegate respondsToSelector:@selector(tableChart:didSelectCellAtRow:column:subRow:value:)]) return;
    NSUInteger row = [self firstRowEndingAfterY:point.y];
    if (row >= _rowBottoms.length / sizeof(CGFloat)) return;
    JHTableCellSpan *span = [self spanInRow:_spansByRow[@(row)] column:column];
    if (span) {
        row = span.rows.location;
        column = span.columns.location;
        [delegate tableChart:self didSelectCellAtRow:row column:column subRow:0 value:_layoutRows[row][column]];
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
    [delegate tableChart:self didSelectCellAtRow:row column:column subRow:subRow value:value];
}

/// 处理系统识别出的单击。
- (void)handleCellTap:(UITapGestureRecognizer *)recognizer {
    [self selectCellAtPoint:[recognizer locationInView:self]];
}

/**
 *  绘制图形
 */
-(void)showAnimation{
    _renderingCleared = NO;
    [self updateCellTap];
    [self updateViewport];
    [self setNeedsDisplay];
    [self presentChartContent:_dataArr.count > 0 || _colTitleArr.count > 0 || _tableTitleString.length > 0];
}

/// 配置和数据均稳定时复用整表高度，原地可变的数据仍按当前内容测量。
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
/// 清空自定义字体时，测量和绘制都恢复为表格的默认字号。
- (void)setBodyTextFont:(UIFont *)bodyTextFont {
    _bodyTextFont = bodyTextFont ?: [UIFont systemFontOfSize:JHTableDefaultBodyFontSize];
}

/// 没有显式指定列标题字体时，持续使用当前的正文字体。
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
/// 登记由代理交给表格管理的视图，保留使用者自行添加的视图。
- (void)addTableContentView:(UIView *)view {
    view.frame = CGRectOffset(view.frame, CGRectGetMinX(self.bounds), CGRectGetMinY(self.bounds));
    [_contentViews addObject:view];
    [self addSubview:view];
}

/// 在重绘前移走上一轮由代理生成的视图。
- (void)removeTableContentViews {
    for (UIView *sub in _contentViews) {
        [sub removeFromSuperview];
    }
    [_contentViews removeAllObjects];
}

/// 清空普通画布、视口画布和选择状态，保留配置供下次展示。
- (void)clear {
    [super clear];
    _renderingCleared = YES;
    [self updateCellTap];
    [self removeTableContentViews];
    self.layer.contents = nil;
    _viewportView.layer.contents = nil;
}


/// 修改合并区域时重建表格布局和单元格高度。
- (void)setCellSpans:(NSArray<JHTableCellSpan *> *)cellSpans {
    _cellSpans = [cellSpans copy];
    _fullHeightRows = nil;
    _fullHeightInputs = nil;
    _rowBottoms = nil;
    _spansByRow = nil;
    [self setNeedsDisplay];
}

/// 按行保存稀疏的列区间，不为合并矩形中的每个单元格分配对象。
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

/// 使用有序的跨度定位单元格。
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

/// 对外暴露有效区域，与同坐标的点击回调一致。
- (JHTableCellSpan *)cellSpanAtRow:(NSUInteger)row column:(NSUInteger)column {
    [self layoutThroughY:0];
    return [self spanInRow:_spansByRow[@(row)] column:column];
}

/// 跳过合并区域内部的行线和列线，批量描边可见网格。
- (void)drawGridAtRow:(NSUInteger)row top:(CGFloat)top bottom:(CGFloat)bottom
                spans:(NSArray<JHTableCellSpan *> *)spans context:(CGContextRef)context {
    const CGFloat *edges = _columnEdges.bytes;
    CGContextBeginPath(context);
    NSUInteger interval = 0;
    for (NSUInteger column = 1; column < _columnCount; column++) {
        while (interval < spans.count && NSMaxRange(spans[interval].columns) <= column) interval++;
        if (interval < spans.count && spans[interval].columns.location < column) continue;
        CGContextMoveToPoint(context, edges[column], top);
        CGContextAddLineToPoint(context, edges[column], bottom);
    }
    CGFloat left = edges[0];
    for (JHTableCellSpan *span in spans) {
        if (row + 1 >= NSMaxRange(span.rows)) continue;
        CGFloat right = edges[span.columns.location];
        CGContextMoveToPoint(context, left, bottom);
        CGContextAddLineToPoint(context, right, bottom);
        left = edges[NSMaxRange(span.columns)];
    }
    CGContextMoveToPoint(context, left, bottom);
    CGContextAddLineToPoint(context, edges[_columnCount], bottom);
    CGContextSetStrokeColorWithColor(context, _lineColor.CGColor);
    CGContextSetLineWidth(context, 0.3);
    CGContextStrokePath(context);
}

/// 视口从合并区域中间开始时也绘制锚点内容和自定义视图。
- (void)drawMergedCell:(JHTableCellSpan *)span bottoms:(const CGFloat *)bottoms context:(CGContextRef)context {
    const CGFloat *edges = _columnEdges.bytes;
    NSUInteger row = span.rows.location, column = span.columns.location;
    CGFloat top = row ? bottoms[row - 1] : _beginSpace + (_colTitleArr.count ? self.colTitleHeight : 0) +
        (_tableTitleString.length ? _tableChartTitleItemsHeight : 0);
    CGRect frame = CGRectMake(edges[column], top, edges[NSMaxRange(span.columns)] - edges[column],
                              bottoms[NSMaxRange(span.rows) - 1] - top);
    [self drawDataCell:_layoutRows[row][column] frame:frame row:row column:column subRow:0 context:context];
}
@end
