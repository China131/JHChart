//
//  JHColumnChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/5/10.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHColumnChart.h"
#import "JHIndexPath.h"
#import "JHColumnItem.h"

@interface JHColumnItem (HorizontalLayout)
- (instancetype)initWithHorizontalFrame:(CGRect)frame originX:(CGFloat)originX scale:(CGFloat)scale
                                  values:(id)values colors:(id)colors;
@end

@interface JHColumnChart ()<JHColumnItemActionDelegate>

//背景图
@property (nonatomic,strong)UIScrollView *BGScrollView;

//峰值
@property (nonatomic,assign) CGFloat maxHeight;

//横向最大值
@property (nonatomic,assign) CGFloat maxWidth;

//Y轴辅助线数据源
@property (nonatomic,strong)NSMutableArray * yLineDataArr;

//所有的图层数组
@property (nonatomic,strong)NSMutableArray * layerArr;

//所有的柱状图数组
@property (nonatomic,strong)NSMutableArray * showViewArr;

@property (nonatomic,assign) CGFloat perHeight;

@property (nonatomic , strong) NSMutableArray * drawLineValue;
@property (nonatomic) BOOL renderedHorizontally;
@end

@implementation JHColumnChart

-(NSMutableArray *)drawLineValue{
    if (!_drawLineValue) {
        _drawLineValue = [NSMutableArray array];
    }
    return _drawLineValue;
}

-(NSMutableArray *)showViewArr{
    
    
    if (!_showViewArr) {
        _showViewArr = [NSMutableArray array];
    }
    
    return _showViewArr;
    
}

-(NSMutableArray *)layerArr{
    
    
    if (!_layerArr) {
        _layerArr = [NSMutableArray array];
    }
    
    return _layerArr;
}


-(UIScrollView *)BGScrollView{
    
    
    if (!_BGScrollView) {

        _BGScrollView = [[UIScrollView alloc] initWithFrame:self.bounds];
        _BGScrollView.showsHorizontalScrollIndicator = NO;
        _BGScrollView.backgroundColor = _bgVewBackgoundColor;
        [self addSubview:_BGScrollView];
        
    }
    
    return _BGScrollView;
    
    
}


-(void)setBgVewBackgoundColor:(UIColor *)bgVewBackgoundColor{
    
    _bgVewBackgoundColor = bgVewBackgoundColor;
    self.BGScrollView.backgroundColor = _bgVewBackgoundColor;
    
}


-(NSMutableArray *)yLineDataArr{
    
    
    if (!_yLineDataArr) {
        _yLineDataArr = [NSMutableArray array];
    }
    return _yLineDataArr;
    
}


/// 为代码创建的柱状图配置默认坐标轴和折线样式。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureColumnDefaults];
    return self;
}

/// 解档时恢复相同的默认样式。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureColumnDefaults];
    return self;
}

/// 初始化坐标轴和混合折线的颜色。
- (void)configureColumnDefaults {
    _needXandYLine = YES;
    _gridLineCount = 5;
    _isShowYLine = YES;
    _lineChartPathColor = UIColor.blueColor;
    _lineChartValuePointColor = UIColor.yellowColor;
}

/// 普通柱取自身数值，堆叠柱取各段之和。
- (CGFloat)totalForColumn:(id)column {
    if (![column isKindOfClass:NSArray.class]) return [column doubleValue];
    CGFloat sum = 0;
    for (id value in column) sum += [value doubleValue];
    return sum;
}

/// 单柱组允许逐组配色，多柱组按组内位置复用颜色。
- (id)colorsForBar:(id)value row:(NSUInteger)row group:(NSUInteger)group singleColumnGroups:(BOOL)singleColumnGroups {
    NSUInteger index = singleColumnGroups && _columnBGcolorsArr.count == _valueArr.count ? group : row;
    id colors = index < _columnBGcolorsArr.count ? _columnBGcolorsArr[index] : nil;
    if (![value isKindOfClass:NSArray.class] && [colors isKindOfClass:NSArray.class]) colors = [colors firstObject];
    return colors ?: UIColor.greenColor;
}

/// 切换方向时把滚动位置重置到新坐标的起点。
- (void)setOrientation:(JHColumnChartOrientation)orientation {
    if (_orientation == orientation) return;
    _orientation = orientation;
    _BGScrollView.contentOffset = CGPointZero;
}

/// 按当前边距、柱和折线共同计算比例，避免 setter 调用顺序影响高度。
- (void)updateScale {
    CGFloat maximum = 0;
    for (NSArray *group in _valueArr) {
        for (id column in group) maximum = MAX(maximum, [self totalForColumn:column]);
    }
    if (_isShowLineChart) {
        for (id value in _lineValueArray) maximum = MAX(maximum, [value doubleValue]);
    }
    _maxHeight = (maximum < 5 ? 5 : MAX(10, maximum)) + 4;
    CGFloat labelSpace = MAX(30, ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight) + 5);
    _perHeight = MAX(0, CGRectGetHeight(self.bounds) - labelSpace - _originSize.y - self.contentInsets.top) / _maxHeight;
}

/// 绘制本次数据，空结果清除上一轮所有柱、标签和折线。
- (void)showAnimation {
    [self renderChartAnimated:self.animationDuration > 0];
}

/// 横条在 Auto Layout 确定或改变图表宽度后更新比例，滚动高度变化只调整视口。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_renderedHorizontally || _orientation != JHColumnChartOrientationHorizontal ||
        CGRectEqualToRect(_BGScrollView.frame, self.bounds)) return;
    if (CGRectGetWidth(_BGScrollView.frame) == CGRectGetWidth(self.bounds)) {
        _BGScrollView.frame = self.bounds;
    } else {
        [self renderChartAnimated:NO];
    }
}

/// 首次展示可以带动画，尺寸变化时立即应用新的坐标。
- (void)renderChartAnimated:(BOOL)animated {
    [self clear];
    NSUInteger count = 0;
    BOOL singleColumnGroups = YES;
    for (NSArray *group in _valueArr) {
        count += group.count;
        if (group.count != 1) singleColumnGroups = NO;
    }
    self.BGScrollView.frame = self.bounds;
    _renderedHorizontally = count > 0 && _orientation == JHColumnChartOrientationHorizontal;
    if (count == 0) {
        self.BGScrollView.contentSize = CGSizeZero;
        return;
    }
    _columnWidth = (_columnWidth <= 0 ? 30 : _columnWidth);
    _typeSpace = (_typeSpace <= 0 ? 15 : _typeSpace);
    self.BGScrollView.backgroundColor = _bgVewBackgoundColor;
    if (_renderedHorizontally) {
        [self drawHorizontalBarsWithCount:count singleColumnGroups:singleColumnGroups animated:animated];
        return;
    }
    [self updateScale];
    _maxWidth = _originSize.x + _drawFromOriginX + count * _columnWidth + (_valueArr.count + 1) * _typeSpace;
    self.BGScrollView.contentSize = CGSizeMake(_maxWidth, 0);

    if (_needXandYLine) {
        
        CAShapeLayer *layer = [CAShapeLayer layer];
        
        [self.layerArr addObject:layer];
        
        UIBezierPath *bezier = [UIBezierPath bezierPath];
        
        if (self.isShowYLine) {
            [bezier moveToPoint:CGPointMake(self.originSize.x, CGRectGetHeight(self.frame) - self.originSize.y)];
             [bezier addLineToPoint:P_M(self.originSize.x, 20)];
        }
        
        [bezier moveToPoint:CGPointMake(self.originSize.x, CGRectGetHeight(self.frame) - self.originSize.y)];
    
        [bezier addLineToPoint:P_M(_maxWidth , CGRectGetHeight(self.frame) - self.originSize.y)];
        
        
        layer.path = bezier.CGPath;
        
        layer.strokeColor = (_colorForXYLine==nil?([UIColor blackColor].CGColor):_colorForXYLine.CGColor);
        
        
        CABasicAnimation *basic = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        
        
        basic.duration = self.isShowYLine?1.5:0.75;
        
        basic.fromValue = @(0);
        
        basic.toValue = @(1);
        
        basic.autoreverses = NO;
        
        basic.fillMode = kCAFillModeForwards;
        
        
        if (animated) [layer addAnimation:basic forKey:nil];
        
        [self.BGScrollView.layer addSublayer:layer];
        
//        _maxHeight += 4;
        
        /*        设置虚线辅助线         */
        UIBezierPath *second = [UIBezierPath bezierPath];
        NSUInteger gridCount = MIN(_gridLineCount, 100);
        CGFloat pace = gridCount ? floor(_maxHeight / gridCount) : 0;
        if (gridCount && pace == 0) pace = _maxHeight / gridCount;
        for (NSUInteger i = 0; i < gridCount; i++) {
            CGFloat height = _perHeight * (i+1)*pace;
            [second moveToPoint:P_M(_originSize.x, CGRectGetHeight(self.frame) - _originSize.y -height)];
            [second addLineToPoint:P_M(_maxWidth, CGRectGetHeight(self.frame) - _originSize.y - height)];
            
            
            
            CATextLayer *textLayer = [CATextLayer layer];
            
            textLayer.contentsScale = [UIScreen mainScreen].scale;
            NSString *text = [NSString stringWithFormat:@"%g", (i + 1) * pace];
            UIFont *font = [UIFont systemFontOfSize:self.yDescTextFontSize];
            CGFloat width = ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width);
            CGFloat labelHeight = ceil(font.lineHeight);
            CGFloat tickY = CGRectGetHeight(self.bounds) - _originSize.y - height;
            textLayer.frame = CGRectMake(_originSize.x - width - 3, tickY - labelHeight / 2, width, labelHeight);
            CFStringRef fontName = (__bridge CFStringRef)font.fontName;
            CGFontRef fontRef = CGFontCreateWithFontName(fontName);
            textLayer.font = fontRef;
            textLayer.fontSize = font.pointSize;
            CGFontRelease(fontRef);
            
            textLayer.string = text;
            
            textLayer.foregroundColor = (_drawTextColorForX_Y==nil?[UIColor blackColor].CGColor:_drawTextColorForX_Y.CGColor);
            [_BGScrollView.layer addSublayer:textLayer];
            [self.layerArr addObject:textLayer];

        }
        
        CAShapeLayer *shapeLayer = [CAShapeLayer layer];
        
        shapeLayer.path = second.CGPath;
        
        shapeLayer.strokeColor = (_dashColor==nil?([UIColor darkGrayColor].CGColor):_dashColor.CGColor);
        
        shapeLayer.lineWidth = 0.5;
        
        [shapeLayer setLineDashPattern:@[@(3),@(3)]];
        
        CABasicAnimation *basic2 = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        
        
        basic2.duration = 1.5;
        
        basic2.fromValue = @(0);
        
        basic2.toValue = @(1);
        
        basic2.autoreverses = NO;
        
        
        
        basic2.fillMode = kCAFillModeForwards;
        
        if (animated) [shapeLayer addAnimation:basic2 forKey:nil];
        
        [self.BGScrollView.layer addSublayer:shapeLayer];
        [self.layerArr addObject:shapeLayer];
        
    }
    
    
    

    CGFloat groupX = _originSize.x + _drawFromOriginX + _typeSpace;
    for (NSInteger i = 0; i<_valueArr.count; i++) {
        
        
        NSArray *arr = _valueArr[i];

        CGFloat groupWidth = arr.count * _columnWidth;
        if (_xShowInfoText.count == _valueArr.count && arr.count) {
            NSString *text = [_xShowInfoText[i] description];
            UIFont *font = [UIFont systemFontOfSize:self.xDescTextFontSize];
            CGSize size = [text boundingRectWithSize:CGSizeMake(groupWidth, CGFLOAT_MAX)
                                             options:NSStringDrawingUsesLineFragmentOrigin
                                          attributes:@{NSFontAttributeName:font} context:nil].size;
            CATextLayer *label = [CATextLayer layer];
            label.frame = CGRectMake(groupX, CGRectGetHeight(self.bounds) - _originSize.y + 5, groupWidth, ceil(size.height));
            label.string = text;
            label.fontSize = font.pointSize;
            label.contentsScale = UIScreen.mainScreen.scale;
            label.alignmentMode = kCAAlignmentCenter;
            label.foregroundColor = (_drawTextColorForX_Y ?: UIColor.blackColor).CGColor;
            [self.layerArr addObject:label];
            [self.BGScrollView.layer addSublayer:label];
        }
        CGFloat baseline = CGRectGetHeight(self.bounds) - _originSize.y - 1;
        if (_isShowLineChart && i < _lineValueArray.count && arr.count) {
            CGPoint point = CGPointMake(groupX + groupWidth / 2, baseline - [_lineValueArray[i] doubleValue] * _perHeight);
            [self.drawLineValue addObject:[NSValue valueWithCGPoint:point]];
        }
        for (NSInteger j = 0; j < arr.count; j++) {
            CGFloat value = [self totalForColumn:arr[j]];
            CGFloat height = value * _perHeight;
            id colors = [self colorsForBar:arr[j] row:j group:i singleColumnGroups:singleColumnGroups];
            CGFloat x = groupX + j * _columnWidth;
            CGRect frame = CGRectMake(x, baseline - height, _columnWidth, height);
            JHColumnItem *itemsView = [[JHColumnItem alloc] initWithFrame:frame perHeight:_perHeight
                                                               valueArray:arr[j] colors:colors];
            itemsView.clipsToBounds = YES;
            itemsView.delegate = self;
            itemsView.index = [NSIndexPath indexPathForRow:j inSection:i];
            itemsView.indexPath = [JHIndexPath indexPathWithSection:(int)i row:(int)j index:0];
            [self.showViewArr addObject:itemsView];
            itemsView.frame = CGRectMake(x, baseline, _columnWidth, 0);
            [self.BGScrollView addSubview:itemsView];

            if (!animated) {
                itemsView.frame = frame;
                [self addValueLabel:value aboveColumn:itemsView];
            } else {
                [UIView animateWithDuration:1 animations:^{
                    itemsView.frame = frame;
                } completion:^(BOOL finished) {
                    if (finished && itemsView.superview == self.BGScrollView) {
                        [self addValueLabel:value aboveColumn:itemsView];
                    }
                }];
            }
        }
        groupX += groupWidth + _typeSpace;
    }
    if (_drawLineValue.count) [self drawOverlayLineAnimated:animated];
}

/// 返回同一根横条正负分段各自累加后的两端范围。
- (CGPoint)rangeForHorizontalBar:(id)value {
    NSArray *segments = [value isKindOfClass:NSArray.class] ? value : @[value];
    CGPoint range = CGPointZero;
    for (id segment in segments) {
        double amount = [segment doubleValue];
        if (!isfinite(amount)) continue;
        if (amount < 0) range.x += amount;
        else range.y += amount;
    }
    return range;
}

/// 依据共享数据源绘制横向分组条形图，数值范围跨零时可同时比较两侧。
- (void)drawHorizontalBarsWithCount:(NSUInteger)count singleColumnGroups:(BOOL)singleColumnGroups animated:(BOOL)animated {
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0) {
        self.BGScrollView.contentSize = CGSizeZero;
        return;
    }
    UIFont *categoryFont = [UIFont systemFontOfSize:self.xDescTextFontSize];
    UIFont *numberFont = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGFloat categoryHeight = ceil(categoryFont.lineHeight);
    CGFloat numberHeight = ceil(numberFont.lineHeight);
    CGFloat top = 8 + numberHeight;
    CGFloat contentHeight = top + count * _columnWidth + (_valueArr.count + 1) * _typeSpace + MAX(0, _originSize.y);
    self.BGScrollView.contentSize = CGSizeMake(width, contentHeight);

    CGFloat minimum = 0, maximum = 0;
    for (NSArray *group in _valueArr) {
        for (id value in group) {
            CGPoint range = [self rangeForHorizontalBar:value];
            minimum = MIN(minimum, range.x);
            maximum = MAX(maximum, range.y);
        }
    }
    if (_isShowLineChart) {
        for (id value in _lineValueArray) {
            double amount = [value doubleValue];
            if (!isfinite(amount)) continue;
            minimum = MIN(minimum, amount);
            maximum = MAX(maximum, amount);
        }
    }
    if (minimum == maximum) maximum = 1;
    CGFloat categoryWidth = MIN(88, width * 0.28);
    CGFloat signMargin = minimum < 0 ? [self horizontalValueLabelWidth:minimum font:numberFont] + 6 : 0;
    CGFloat left = MAX(MIN(_originSize.x, width * 0.45), categoryWidth + MIN(width * 0.18, signMargin));
    CGFloat right = width - MIN(width * 0.18, [self horizontalValueLabelWidth:maximum font:numberFont] + 6);
    CGFloat scale = (right - left) / (maximum - minimum);
    CGFloat zero = left - minimum * scale;
    if (_needXandYLine) [self drawHorizontalAxesFrom:left to:right top:top height:contentHeight
                                              minValue:minimum maxValue:maximum zeroX:zero];

    CGFloat y = top + _typeSpace;
    for (NSUInteger i = 0; i < _valueArr.count; i++) {
        NSArray *group = _valueArr[i];
        CGFloat groupHeight = group.count * _columnWidth;
        if (i < _xShowInfoText.count && group.count) {
            CGRect labelFrame = CGRectMake(2, y + (groupHeight - categoryHeight) / 2, MAX(0, categoryWidth - 4), categoryHeight);
            [self addHorizontalLabel:[_xShowInfoText[i] description] fontSize:categoryFont.pointSize
                              frame:labelFrame alignment:kCAAlignmentRight];
        }
        if (_isShowLineChart && i < _lineValueArray.count && group.count && isfinite([_lineValueArray[i] doubleValue])) {
            CGPoint point = CGPointMake(zero + [_lineValueArray[i] doubleValue] * scale, y + groupHeight / 2);
            [self.drawLineValue addObject:[NSValue valueWithCGPoint:point]];
        }
        for (NSUInteger j = 0; j < group.count; j++) {
            id value = group[j];
            CGPoint range = [self rangeForHorizontalBar:value];
            CGRect frame = CGRectMake(zero + range.x * scale, y + j * _columnWidth,
                                      (range.y - range.x) * scale, _columnWidth);
            id colors = [self colorsForBar:value row:j group:i singleColumnGroups:singleColumnGroups];
            JHColumnItem *bar = [[JHColumnItem alloc] initWithHorizontalFrame:frame
                               originX:zero - frame.origin.x scale:scale values:value colors:colors];
            bar.delegate = self;
            bar.index = [NSIndexPath indexPathForRow:j inSection:i];
            bar.indexPath = [JHIndexPath indexPathWithSection:(int)i row:(int)j index:0];
            bar.clipsToBounds = YES;
            [self.showViewArr addObject:bar];
            [self.BGScrollView addSubview:bar];

            if (range.x < 0) [self addHorizontalValue:range.x forBar:frame font:numberFont leftLimit:categoryWidth];
            if (range.y > 0 || range.x == 0) [self addHorizontalValue:range.y forBar:frame font:numberFont leftLimit:categoryWidth];
            if (animated) {
                bar.frame = CGRectMake(zero, frame.origin.y, 0, frame.size.height);
                [UIView animateWithDuration:self.animationDuration animations:^{ bar.frame = frame; }];
            }
        }
        y += groupHeight + _typeSpace;
    }
    if (_drawLineValue.count) [self drawOverlayLineAnimated:animated];
}

/// 测量两位小数的数值标签，用左右留白将它们和分类名分开。
- (CGFloat)horizontalValueLabelWidth:(CGFloat)value font:(UIFont *)font {
    NSString *text = [NSString stringWithFormat:@"%.2f", value];
    return ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width);
}

/// 正负堆叠分别标注两端累计值。
- (void)addHorizontalValue:(CGFloat)value forBar:(CGRect)bar font:(UIFont *)font leftLimit:(CGFloat)leftLimit {
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = ceil(font.lineHeight);
    CGFloat labelWidth = MIN(width * 0.18, [self horizontalValueLabelWidth:value font:font]);
    CGFloat x = value < 0 ? CGRectGetMinX(bar) - labelWidth - 3 : CGRectGetMaxX(bar) + 3;
    x = MAX(leftLimit, MIN(x, width - labelWidth));
    [self addHorizontalLabel:[NSString stringWithFormat:@"%.2f", value] fontSize:font.pointSize
                       frame:CGRectMake(x, CGRectGetMidY(bar) - height / 2, labelWidth, height) alignment:kCAAlignmentCenter];
}

/// 绘制横条的数值刻度和零值轴，避免和竖向柱图的分类标签混用。
- (void)drawHorizontalAxesFrom:(CGFloat)left to:(CGFloat)right top:(CGFloat)top height:(CGFloat)height
                      minValue:(CGFloat)minimum maxValue:(CGFloat)maximum zeroX:(CGFloat)zero {
    UIBezierPath *axes = [UIBezierPath bezierPath];
    [axes moveToPoint:CGPointMake(left, top)];
    [axes addLineToPoint:CGPointMake(right, top)];
    if (self.isShowYLine) {
        [axes moveToPoint:CGPointMake(zero, top)];
        [axes addLineToPoint:CGPointMake(zero, height)];
    }
    CAShapeLayer *axis = [CAShapeLayer layer];
    axis.path = axes.CGPath;
    axis.strokeColor = (_colorForXYLine ?: UIColor.blackColor).CGColor;
    axis.fillColor = UIColor.clearColor.CGColor;
    [self.layerArr addObject:axis];
    [self.BGScrollView.layer addSublayer:axis];

    NSUInteger count = MIN(_gridLineCount, 100);
    if (!count) return;
    UIBezierPath *grid = [UIBezierPath bezierPath];
    UIFont *font = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGFloat chartWidth = CGRectGetWidth(self.bounds);
    CGFloat nextLabelX = 0;
    for (NSUInteger i = 0; i <= count; i++) {
        CGFloat ratio = i / (CGFloat)count;
        CGFloat x = left + (right - left) * ratio;
        if (i > 0 && (fabs(x - zero) >= 0.5 || !self.isShowYLine)) {
            [grid moveToPoint:CGPointMake(x, top)];
            [grid addLineToPoint:CGPointMake(x, height)];
        }
        NSString *text = [NSString stringWithFormat:@"%g", minimum + (maximum - minimum) * ratio];
        CGFloat width = MIN(chartWidth, ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width));
        CGFloat labelX = MAX(0, MIN(x - width / 2, chartWidth - width));
        if (labelX < nextLabelX) continue;
        [self addHorizontalLabel:text fontSize:font.pointSize frame:CGRectMake(labelX, 0, width, ceil(font.lineHeight))
                      alignment:kCAAlignmentCenter];
        nextLabelX = labelX + width + 3;
    }
    CAShapeLayer *guides = [CAShapeLayer layer];
    guides.path = grid.CGPath;
    guides.strokeColor = (_dashColor ?: UIColor.darkGrayColor).CGColor;
    guides.lineWidth = 0.5;
    guides.lineDashPattern = @[@3,@3];
    [self.layerArr addObject:guides];
    [self.BGScrollView.layer addSublayer:guides];
}

/// 按同一套样式绘制横条的数据、分类和数值轴标签。
- (void)addHorizontalLabel:(NSString *)text fontSize:(CGFloat)fontSize frame:(CGRect)frame alignment:(NSString *)alignment {
    CATextLayer *label = [CATextLayer layer];
    label.frame = frame;
    label.string = text;
    label.fontSize = fontSize;
    label.contentsScale = UIScreen.mainScreen.scale;
    label.alignmentMode = alignment;
    label.truncationMode = kCATruncationEnd;
    label.foregroundColor = (_drawTextColorForX_Y ?: UIColor.blackColor).CGColor;
    [self.layerArr addObject:label];
    [self.BGScrollView.layer addSublayer:label];
}

/// 柱顶文字按相同字号测量与绘制，在静态展示时同步添加。
- (void)addValueLabel:(CGFloat)value aboveColumn:(JHColumnItem *)column {
    NSString *text = [NSString stringWithFormat:@"%.2f", value];
    UIFont *font = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGSize size = [text sizeWithAttributes:@{NSFontAttributeName:font}];
    CATextLayer *label = [CATextLayer layer];
    label.frame = CGRectMake(CGRectGetMidX(column.frame) - ceil(size.width) / 2,
                             CGRectGetMinY(column.frame) - ceil(size.height) - 5, ceil(size.width), ceil(size.height));
    label.string = text;
    label.fontSize = font.pointSize;
    label.contentsScale = UIScreen.mainScreen.scale;
    label.alignmentMode = kCAAlignmentCenter;
    label.foregroundColor = (column.backgroundColor ?: self.drawTextColorForX_Y ?: UIColor.blackColor).CGColor;
    [self.layerArr addObject:label];
    [self.BGScrollView.layer addSublayer:label];
}

/// 仅使用当前分组中心的坐标，折线与折点使用同一组值。
- (void)drawOverlayLineAnimated:(BOOL)animated {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:[_drawLineValue.firstObject CGPointValue]];
    for (NSUInteger i = 1; i < _drawLineValue.count; i++) {
        [path addLineToPoint:[_drawLineValue[i] CGPointValue]];
    }
    CAShapeLayer *line = [CAShapeLayer layer];
    line.path = path.CGPath;
    line.fillColor = UIColor.clearColor.CGColor;
    line.strokeColor = _lineChartPathColor.CGColor;
    line.lineWidth = 2.5;
    [self.layerArr addObject:line];
    [self.BGScrollView.layer addSublayer:line];
    if (animated) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = 1;
        [line addAnimation:animation forKey:@"strokeEnd"];
    }
    for (NSValue *value in _drawLineValue) {
        CGPoint p = value.CGPointValue;
        CAShapeLayer *marker = [CAShapeLayer layer];
        marker.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(p.x - 4.5, p.y - 4.5, 9, 9)].CGPath;
        marker.fillColor = _lineChartValuePointColor.CGColor;
        [self.layerArr addObject:marker];
        [self.BGScrollView.layer addSublayer:marker];
    }
}

/// 移除图表自有内容并释放缓存，取消中的柱动画不能回写旧标签。
- (void)clear {
    _renderedHorizontally = NO;
    for (UIView *view in _showViewArr) {
        [view removeFromSuperview];
        [view.layer removeAllAnimations];
    }
    for (CALayer *layer in _layerArr) {
        [layer removeAllAnimations];
        [layer removeFromSuperlayer];
    }
    [_showViewArr removeAllObjects];
    [_layerArr removeAllObjects];
    [_drawLineValue removeAllObjects];
}

/// 同时兼容两版点击回调。
-(void)columnItem:(JHColumnItem *)item didClickAtIndexPath:(JHIndexPath *)indexPath{
    if (_delegate) {
        if ([_delegate respondsToSelector:@selector(columnChart:columnItem:didClickAtIndexPath:)]) {
            [_delegate columnChart:self columnItem:item didClickAtIndexPath:indexPath];
        }
        
        if ([_delegate respondsToSelector:@selector(columnChart:columnItem:didClickAtIndexRow:)]) {
            [_delegate columnChart:self columnItem:item didClickAtIndexRow:item.index];
        }
    }
}






@end
