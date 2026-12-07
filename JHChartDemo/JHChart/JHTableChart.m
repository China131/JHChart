//
//  JHTableChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/8/24.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHTableChart.h"
#import "JHTableDataRowModel.h"
@interface JHTableChart () <UIGestureRecognizerDelegate>

@property (nonatomic,assign)CGFloat tableWidth;
@property (nonatomic) NSUInteger columnCount;
@property (nonatomic, copy) NSArray<NSNumber *> *resolvedColumnWidths;
@property (nonatomic,assign) CGFloat tableHeight;
@property (nonatomic,assign) CGFloat lastY;
@property (nonatomic,strong)NSMutableArray * dataModelArr;
@property (nonatomic,strong)NSMutableArray<UIView *> *contentViews;
@property (nonatomic, copy) NSArray<NSNumber *> *rowHeights;
@property (nonatomic, strong) UITapGestureRecognizer *cellTap;
@end

@implementation JHTableChart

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
    _bodyTextFont = [UIFont systemFontOfSize:15];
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

-(void)setBeginSpace:(CGFloat)beginSpace{
    
    _beginSpace = beginSpace;
    _lastY = beginSpace;
    
}


-(void)setDataArr:(NSArray *)dataArr{
    
    
    _dataArr = dataArr;
    
    _dataModelArr = [NSMutableArray array];
    
    for (NSInteger i = 0; i<_dataArr.count; i++) {
        
        JHTableDataRowModel *model = [JHTableDataRowModel new];
        model.maxCount = 1;
        
        for (id obj in _dataArr[i]) {
            
            if ([obj isKindOfClass:[NSArray class]]) {
                if (model.maxCount<=[obj count]) {
                    model.maxCount = [obj count];
                }
            }
        }
        model.dataArr = dataArr[i];
      
        [_dataModelArr addObject:model];
    }
    
}


/**
 *  CoreGraphic 绘图
 *
 *  @param rect
 */
-(void)drawRect:(CGRect)rect{
    [self configBaseData];
    [self clear];
    _lastY = _beginSpace;
    
    CGContextRef context = UIGraphicsGetCurrentContext();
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
    if (_tableTitleString.length>0) {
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
        CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(_tableWidth, _tableChartTitleItemsHeight) textFont:_tableTitleFont.pointSize aimString:_tableTitleString];
        if (drawText) {
            [self drawText:_tableTitleString context:context atPoint:CGRectMake(CGRectGetWidth(self.bounds)/2.0 - size.width / 2, _beginSpace + _tableChartTitleItemsHeight/2 - size.height / 2.0, _tableWidth, _tableChartTitleItemsHeight) WithColor:_tableTitleColor font:_tableTitleFont];
        }
        
        _lastY = _beginSpace + _tableChartTitleItemsHeight;
    }
    
    
    /*        绘制列的分割线         */
    if (_colTitleArr.count>0) {
        
        CGFloat lastX = _beginSpace;
        //属性头绘制
        for (NSInteger i = 0; i<_colTitleArr.count; i++) {
            
            
            
            CGFloat wid = [self widthForColumn:i];
            CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(wid, self.colTitleHeight) textFont:self.colTitleFont.pointSize aimString:_colTitleArr[i]];
            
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
                    size = [self sizeOfStringWithMaxSize:CGSizeMake(wid, self.colTitleHeight) textFont:14 aimString:firArr[0]];
                    
                    [self drawText:firArr[0] context:context atPoint:CGRectMake(lastX + wid / 2.0 + wid / 4.0 - size.width / 2, _lastY + self.colTitleHeight / 4.0 -size.height / 2.0, wid, self.colTitleHeight / 2.0) WithColor:[self colorForColTitle:i] font:self.colTitleFont];
                    size = [self sizeOfStringWithMaxSize:CGSizeMake(wid, self.colTitleHeight) textFont:14 aimString:firArr[1]];
                    
                    [self drawText:firArr[1] context:context atPoint:CGRectMake(lastX + wid / 4.0 - size.width / 2.0, _lastY + self.colTitleHeight / 2.0 + self.colTitleHeight / 4.0 - size.height / 2.0, size.width+5, self.colTitleHeight / 2.0) WithColor:[self colorForColTitle:i] font:self.colTitleFont];
                }else{
                    
                    [self drawText:_colTitleArr[i] context:context atPoint:CGRectMake(lastX + wid / 2.0 - size.width / 2, _lastY + self.colTitleHeight / 2.0 -size.height / 2.0, wid, size.height) WithColor:[self colorForColTitle:i] font:self.colTitleFont];
                }
                
                
            }else{
                
                [self drawText:_colTitleArr[i] context:context atPoint:CGRectMake(lastX + wid / 2.0 - size.width / 2, _lastY + self.colTitleHeight / 2.0 -size.height / 2.0, wid, self.colTitleHeight) WithColor:[self colorForColTitle:i] font:self.colTitleFont];
            }
            lastX += wid;
        }
        _lastY += self.colTitleHeight;
    }

    CGFloat columnX = _beginSpace;
    CGFloat columnTop = _lastY - (_colTitleArr.count ? self.colTitleHeight : 0);
    for (NSUInteger column = 1; column < _columnCount; column++) {
        columnX += [self widthForColumn:column - 1];
        [self drawLineWithContext:context andStarPoint:CGPointMake(columnX, columnTop)
                     andEndPoint:CGPointMake(columnX, _beginSpace + _tableHeight) andIsDottedLine:NO andColor:_lineColor];
    }

    /*        列名分割线         */
    [self drawLineWithContext:context andStarPoint:P_M(_beginSpace, _lastY ) andEndPoint:P_M(_beginSpace + _tableWidth, _lastY ) andIsDottedLine:NO andColor:_lineColor];
    
    
    
    
    for (NSUInteger row = 0; row < _dataModelArr.count; row++) {
        JHTableDataRowModel *model = _dataModelArr[row];
        CGFloat height = _rowHeights[row].doubleValue;
        CGFloat bottom = _lastY + height;
        [self drawLineWithContext:context andStarPoint:CGPointMake(_beginSpace, bottom)
                andEndPoint:CGPointMake(_beginSpace + _tableWidth, bottom) andIsDottedLine:NO andColor:_lineColor];

        CGFloat x = _beginSpace;
        for (NSUInteger column = 0; column < model.dataArr.count; column++) {
            id value = model.dataArr[column];
            CGFloat width = [self widthForColumn:column];
            if ([value isKindOfClass:NSArray.class]) {
                NSArray *values = value;
                CGFloat cellHeight = values.count ? height / values.count : 0;
                for (NSUInteger subRow = 0; subRow < values.count; subRow++) {
                    CGRect cell = CGRectMake(x, _lastY + subRow * cellHeight, width, cellHeight);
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
        _lastY = bottom;
    }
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
    CGSize size = [self sizeOfStringWithMaxSize:available textFont:_bodyTextFont.pointSize aimString:value];
    CGRect text = CGRectMake(CGRectGetMidX(frame) - ceil(size.width) / 2, CGRectGetMidY(frame) - ceil(size.height) / 2,
                             ceil(size.width), ceil(size.height));
    [self drawText:value context:context atPoint:text WithColor:[self colorForCol:column] font:_bodyTextFont];
}

/// 使用测量时的整列宽度换行，避免根据字形宽度再次换行而截掉最后一行。
- (void)drawWrappedBodyText:(id)value inFrame:(CGRect)frame color:(UIColor *)color {
    CGRect content = CGRectInset(frame, 1, 1);
    if (CGRectIsEmpty(content)) return;
    CGFloat textHeight = ceil([self sizeForBodyText:value constrainedTo:CGSizeMake(content.size.width, CGFLOAT_MAX)].height);
    CGFloat y = MAX(content.origin.y, CGRectGetMidY(frame) - textHeight / 2);
    CGRect textFrame = CGRectMake(content.origin.x, y, content.size.width, CGRectGetMaxY(content) - y);
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.alignment = NSTextAlignmentCenter;
    [[value description] drawWithRect:textFrame options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                           attributes:@{NSFontAttributeName:_bodyTextFont, NSForegroundColorAttributeName:color,
                                        NSParagraphStyleAttributeName:style} context:nil];
}

/// 以与正文绘制相同的字体测量自动行高。
- (CGSize)sizeForBodyText:(id)value constrainedTo:(CGSize)size {
    NSString *text = [value description];
    return [text boundingRectWithSize:size options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                         attributes:@{NSFontAttributeName:_bodyTextFont} context:nil].size;
}

/**
 *  绘图前数据构建
 */
- (void)configBaseData{
    _tableWidth = MAX(0, CGRectGetWidth(self.bounds) - _beginSpace * 2);
    
    _columnCount = _colTitleArr.count;
    for (NSArray *row in _dataArr) _columnCount = MAX(_columnCount, row.count);
    [self configColWidthArr];
    [self countTableHeight];
    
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

/// 根据每列的实际宽度计算正文高度，子行仍均分父行。
- (void)countTableHeight {
    NSMutableArray *heights = [NSMutableArray array];
    CGFloat bodyHeight = _colTitleArr.count ? self.colTitleHeight : 0;
    for (JHTableDataRowModel *row in _dataModelArr) {
        CGFloat height = row.maxCount * _minHeightItems;
        if (_automaticallySizesRows) {
            for (NSUInteger i = 0; i < row.dataArr.count; i++) {
                CGFloat width = [self widthForColumn:i] - 2;
                if (width <= 0) continue;
                id value = row.dataArr[i];
                NSArray *cells = [value isKindOfClass:NSArray.class] ? value : @[value];
                for (id cell in cells) {
                    CGSize size = [self sizeForBodyText:cell constrainedTo:CGSizeMake(width, CGFLOAT_MAX)];
                    height = MAX(height, (ceil(size.height) + 8) * cells.count);
                }
            }
        }
        [heights addObject:@(height)];
        bodyHeight += height;
    }
    _rowHeights = heights;
    _tableHeight = bodyHeight + (_tableTitleString.length ? _tableChartTitleItemsHeight : 0);
}

/// 仅在调用方实现选择回调时启用单击手势。
- (void)setDelegate:(id<JHTableChartDelegate>)delegate {
    _delegate = delegate;
    _cellTap.enabled = [delegate respondsToSelector:@selector(tableChart:didSelectCellAtRow:column:subRow:value:)] ||
                       [delegate respondsToSelector:@selector(tableChart:didSelectColumnTitleAtIndex:)] ||
                       [delegate respondsToSelector:@selector(tableChartDidSelectTitle:)];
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
    id<JHTableChartDelegate> delegate = self.delegate;
    [self configBaseData];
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
    for (NSUInteger row = 0; row < _rowHeights.count; row++) {
        CGFloat height = _rowHeights[row].doubleValue;
        if (point.y < y + height) {
            NSArray *values = [_dataModelArr[row] dataArr];
            if (column >= values.count) return;
            id value = values[column];
            NSUInteger subRow = 0;
            if ([value isKindOfClass:NSArray.class]) {
                NSArray *cells = value;
                if (cells.count == 0) return;
                subRow = MIN(cells.count - 1, (NSUInteger)((point.y - y) / height * cells.count));
                value = cells[subRow];
            }
            [delegate tableChart:self didSelectCellAtRow:row column:column subRow:subRow value:value];
            return;
        }
        y += height;
    }
}

/// 处理系统识别出的单击。
- (void)handleCellTap:(UITapGestureRecognizer *)recognizer {
    [self selectCellAtPoint:[recognizer locationInView:self]];
}

/**
 *  绘制图形
 */
-(void)showAnimation{
    [self setNeedsDisplay];
}

/**
 *  返回该图表所需的高度
 *
 *  @return 高度
 */
- (CGFloat)heightFromThisDataSource{
    [self configBaseData];
    return _tableHeight + _beginSpace * 2;
    
}

#pragma mark - 数据行高及字体颜色处理
- (UIFont *)colTitleFont{
    if (!_colTitleFont) {
        _colTitleFont = self.bodyTextFont;
    }
    return _colTitleFont;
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
///清空表格
/// 登记由代理交给表格管理的视图，保留使用者自行添加的视图。
- (void)addTableContentView:(UIView *)view {
    [_contentViews addObject:view];
    [self addSubview:view];
}

/// 在重绘前移走上一轮生成的表格内容。
-(void)clear{
    //移除视图上的所有子视图
    for (UIView *sub in _contentViews) {
        [sub removeFromSuperview];
    }
    [_contentViews removeAllObjects];
}

@end
