//
//  JHTableChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/8/24.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHTableChart.h"
#import "JHTableDataRowModel.h"
@interface JHTableChart ()

@property (nonatomic,assign)CGFloat tableWidth;
@property (nonatomic) NSUInteger columnCount;
@property (nonatomic, copy) NSArray<NSNumber *> *resolvedColumnWidths;
@property (nonatomic,assign) CGFloat tableHeight;
@property (nonatomic,assign) CGFloat lastY;
@property (nonatomic,assign) CGFloat bodyHeight;
@property (nonatomic,strong)NSMutableArray * dataModelArr;
@property (nonatomic,strong)NSMutableArray<UIView *> *contentViews;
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
    
    
    NSLog(@"视图大小%@\n",NSStringFromCGRect(self.frame));
    NSLog(@"起始点：%f\n",_beginSpace);
    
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
            
            NSLog(@"第%ld列 宽度 为 %f\n",i,wid);
            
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
                if (i==_colTitleArr.count - 1) {
                    
                }else{
                    //绘制列分割线
                    [self drawLineWithContext:context andStarPoint:P_M(lastX, _lastY) andEndPoint:P_M(lastX, _lastY + _bodyHeight) andIsDottedLine:NO andColor:_lineColor];
                }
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
            if (i==_colTitleArr.count - 1) {
                
            }else{
                [self drawLineWithContext:context andStarPoint:P_M(lastX, _lastY) andEndPoint:P_M(lastX, _lastY + _bodyHeight) andIsDottedLine:NO andColor:_lineColor];
            }
            
        }
        _lastY += self.colTitleHeight;
    }
    
    /*        列名分割线         */
    [self drawLineWithContext:context andStarPoint:P_M(_beginSpace, _lastY ) andEndPoint:P_M(_beginSpace + _tableWidth, _lastY ) andIsDottedLine:NO andColor:_lineColor];
    
    
    
    
    for (NSInteger i = 0; i<_dataModelArr.count; i++) {
        
        
        JHTableDataRowModel *model = _dataModelArr[i];
        
        [self drawLineWithContext:context andStarPoint:P_M(_beginSpace, _lastY + model.maxCount * _minHeightItems) andEndPoint:P_M(_beginSpace + _tableWidth, _lastY + model.maxCount * _minHeightItems) andIsDottedLine:NO andColor:_lineColor];
        
        CGFloat lastX = _beginSpace;
        
        for (NSInteger j = 0; j< model.dataArr.count; j++) {
            id rowItems = model.dataArr[j];
            CGFloat wid = [self widthForColumn:j];
            
            //绘制列数组元素
            if ([rowItems isKindOfClass:[NSArray class]]) {//列元素为数组时
                
                CGFloat perItemsHeightByMaxCount = [rowItems count] ? model.maxCount * _minHeightItems / [rowItems count] : 0;
                /*       具体某一列有多个元素时       */
                for (NSInteger n = 0; n<[rowItems count]; n++) {
                    
                    [self drawLineWithContext:context andStarPoint:P_M(lastX, _lastY + (n+1) * perItemsHeightByMaxCount) andEndPoint:P_M(lastX + wid, _lastY + (n+1) * perItemsHeightByMaxCount) andIsDottedLine:NO andColor:_lineColor];

                    CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(wid, perItemsHeightByMaxCount) textFont:_bodyTextFont.pointSize aimString:rowItems[n]];
                    BOOL drawText = true;
                    if ([_delegate respondsToSelector:@selector(tableChart:viewForContentAtRow:column:subRow:contentSize:)]) {
                        CGSize contentSize = CGSizeMake(MAX(0, wid - 2), _minHeightItems*model.maxCount/[rowItems count] - 2);

                        UIView *cacheView = [_delegate tableChart:self  viewForContentAtRow:i column:j subRow:n contentSize:contentSize];
                        if (cacheView) {
                            cacheView.frame = CGRectMake(lastX+1, _lastY+2 + n * _minHeightItems*model.maxCount/[rowItems count] , contentSize.width, contentSize.height);
                            drawText = false;
                            [self addTableContentView:cacheView];
                        }
                    }
                    
                    if (drawText) {
                        [self drawText:rowItems[n] context:context atPoint:CGRectMake(lastX + wid / 2 - size.width / 2.0, _lastY + (n+1) * perItemsHeightByMaxCount - perItemsHeightByMaxCount / 2.0 - size.height / 2.0, size.width, size.height) WithColor:[self colorForCol:j] font:_bodyTextFont];
                    }
                    
                }
                
            }else{//绘制列元素 非数组
                
                CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(wid, model.maxCount * _minHeightItems) textFont:_bodyTextFont.pointSize aimString:rowItems];

                BOOL drawText = true;
                if ([_delegate respondsToSelector:@selector(tableChart:viewForContentAtRow:column:subRow:contentSize:)]) {
                    CGSize contentSize = CGSizeMake(MAX(0, wid - 2), _minHeightItems * model.maxCount - 2);
                    UIView *cacheView = [_delegate tableChart:self  viewForContentAtRow:i column:j subRow:0 contentSize:contentSize];
                    if (cacheView) {
                        cacheView.frame = CGRectMake(lastX+1, _lastY+1, contentSize.width, contentSize.height);
                        drawText = false;
                        [self addTableContentView:cacheView];
                    }
                    
                }
                if (drawText) {
                    [self drawText:rowItems context:context atPoint:CGRectMake(lastX + wid / 2 - size.width / 2.0,  _lastY + model.maxCount * _minHeightItems - model.maxCount * _minHeightItems / 2.0 - size.height / 2.0, size.width, size.height) WithColor:[self colorForCol:j] font:_bodyTextFont];
                }
            }
            lastX += wid;
        }
        _lastY += model.maxCount * _minHeightItems;

        
    }
    
    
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

/**
 *  计算表格总高度和表格体高度
 */
- (void)countTableHeight{
    
    NSInteger rowCount = 0;
    for (NSArray * itemsArr in _dataArr) {
        
        NSInteger nowCount = 1;
        
        for (id obj in itemsArr) {
            
            if ([obj isKindOfClass:[NSArray class]]) {
                
                if (nowCount<=[obj count]) {
                    nowCount = [obj count];
                }
                
            }
            
        }
        rowCount += nowCount;
    }
    
    _bodyHeight = rowCount * _minHeightItems  + (_colTitleArr.count>0?self.colTitleHeight:0);
    _tableHeight = 0;
    _tableHeight += (_tableTitleString.length>0?_tableChartTitleItemsHeight:0) + _bodyHeight;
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
    [self countTableHeight];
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
