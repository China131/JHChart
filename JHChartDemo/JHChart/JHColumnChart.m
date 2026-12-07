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
    [self clear];
    NSUInteger count = 0;
    BOOL singleColumnGroups = YES;
    for (NSArray *group in _valueArr) {
        count += group.count;
        if (group.count != 1) singleColumnGroups = NO;
    }
    self.BGScrollView.frame = self.bounds;
    if (count == 0) {
        self.BGScrollView.contentSize = CGSizeZero;
        return;
    }
    [self updateScale];
    _columnWidth = (_columnWidth <= 0 ? 30 : _columnWidth);
    _typeSpace = (_typeSpace <= 0 ? 15 : _typeSpace);
    _maxWidth = _originSize.x + _drawFromOriginX + count * _columnWidth + (_valueArr.count + 1) * _typeSpace;
    self.BGScrollView.contentSize = CGSizeMake(_maxWidth, 0);
    self.BGScrollView.backgroundColor = _bgVewBackgoundColor;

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
        
        
        if (self.animationDuration > 0) [layer addAnimation:basic forKey:nil];
        
        [self.BGScrollView.layer addSublayer:layer];
        
//        _maxHeight += 4;
        
        /*        设置虚线辅助线         */
        UIBezierPath *second = [UIBezierPath bezierPath];
        for (NSInteger i = 0; i<5; i++) {
            NSInteger pace = (_maxHeight) / 5;
            CGFloat height = _perHeight * (i+1)*pace;
            [second moveToPoint:P_M(_originSize.x, CGRectGetHeight(self.frame) - _originSize.y -height)];
            [second addLineToPoint:P_M(_maxWidth, CGRectGetHeight(self.frame) - _originSize.y - height)];
            
            
            
            CATextLayer *textLayer = [CATextLayer layer];
            
            textLayer.contentsScale = [UIScreen mainScreen].scale;
            NSString *text =[NSString stringWithFormat:@"%ld",(i + 1) * pace];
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
        
        if (self.animationDuration > 0) [shapeLayer addAnimation:basic2 forKey:nil];
        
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
            NSUInteger colorIndex = singleColumnGroups && _columnBGcolorsArr.count == _valueArr.count ? i : j;
            id colors = colorIndex < _columnBGcolorsArr.count ? _columnBGcolorsArr[colorIndex] : nil;
            if (![arr[j] isKindOfClass:NSArray.class] && [colors isKindOfClass:NSArray.class]) {
                colors = [colors firstObject];
            }
            CGFloat x = groupX + j * _columnWidth;
            CGRect frame = CGRectMake(x, baseline - height, _columnWidth, height);
            JHColumnItem *itemsView = [[JHColumnItem alloc] initWithFrame:frame perHeight:_perHeight
                                                               valueArray:arr[j] colors:colors ?: UIColor.greenColor];
            itemsView.clipsToBounds = YES;
            itemsView.delegate = self;
            itemsView.index = [NSIndexPath indexPathForRow:j inSection:i];
            itemsView.indexPath = [JHIndexPath indexPathWithSection:(int)i row:(int)j index:0];
            [self.showViewArr addObject:itemsView];
            itemsView.frame = CGRectMake(x, baseline, _columnWidth, 0);
            [self.BGScrollView addSubview:itemsView];

            if (self.animationDuration <= 0) {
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
    if (_drawLineValue.count) [self drawOverlayLine];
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
- (void)drawOverlayLine {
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
    if (self.animationDuration > 0) {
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
