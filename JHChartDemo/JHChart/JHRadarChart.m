//
//  JHRadarChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/9/9.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHRadarChart.h"

@interface JHRadarChart ()

@property (nonatomic,assign)CGFloat chartRadius;
@property (nonatomic,strong)NSMutableArray *chartLayers;
@property (nonatomic,strong)NSMutableArray *axisLabels;
@property (nonatomic,strong)NSMutableArray * drawPointArray;

@property (nonatomic,strong)NSMutableArray * baseDrawPointArray;
@property (nonatomic, copy) NSArray<NSArray *> *displayedValues;
@property (nonatomic, strong) UILabel *axisValueLabel;
@property (nonatomic) BOOL customOrigin;
@property (nonatomic) CGRect renderedBounds;
@end


@implementation JHRadarChart


-(NSMutableArray *)drawPointArray{
    
    if (!_drawPointArray) {
        _drawPointArray = [NSMutableArray array];
    }
    
    return _drawPointArray;
}


-(NSMutableArray *)baseDrawPointArray{
    
    if (!_baseDrawPointArray) {
        _baseDrawPointArray = [NSMutableArray array];
    }
    return _baseDrawPointArray;
}

-(void)setLayerCount:(NSInteger)layerCount{
    
    if (layerCount<=0) {
        return;
    }
    
    _layerCount = layerCount;
    
}

/// 初始化程序创建的雷达图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureRadarDefaults];
    return self;
}

/// 解档后也需要刻度、颜色和图层缓存。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureRadarDefaults];
    return self;
}

/// 使用当前尺寸设置雷达图的默认绘制属性。
- (void)configureRadarDefaults {
    _chartLayers = [NSMutableArray array];
    _axisLabels = [NSMutableArray array];
    self.layerCount = 3;
    [self updateRadarGeometry];
    self.layerFillColor = [UIColor colorWithWhite:0.5 alpha:0.3];
    self.layerBoardColor = [UIColor colorWithWhite:0.5 alpha:0.3];
    self.speraLineColor = UIColor.whiteColor;
    self.perfectNumber = 100;
    self.descTextFont = [UIFont systemFontOfSize:14];
    self.descTextColor = UIColor.darkGrayColor;
}

/// 保留调用方显式设置的中心点。
- (void)setChartOrigin:(CGPoint)chartOrigin {
    [super setChartOrigin:chartOrigin];
    _customOrigin = YES;
}

/// 根据短边确定半径，为雷达维度名称保留可点击空间。
- (void)updateRadarGeometry {
    CGFloat size = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
    _chartRadius = MAX(0, (size - 100) / 2);
    if (!_customOrigin) {
        [super setChartOrigin:CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds))];
    }
}

/// 尺寸变化时重建当前图形和标签，避免继续点击旧位置。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_axisLabels.count && !CGRectEqualToRect(_renderedBounds, self.bounds)) [self showAnimation];
}

/**
 *  初始化点数组
 */
- (void)configDrawingData{
    
    
    if (self.valueDataArray.count==0) {
        return;
    }
    

    CGFloat perAngle = M_PI * 2 / self.valueDescArray.count;
    for (NSInteger i = 0; i<self.valueDataArray.count; i++) {
        
        NSArray *valueArray = [self.valueDataArray objectAtIndex:i];
        NSMutableArray *cacheArray = [NSMutableArray array];
        
        for (NSInteger j = 0; j<valueArray.count; j++) {
            CGFloat value = [[valueArray objectAtIndex:j] floatValue];
            
            value = (value>self.perfectNumber?self.perfectNumber:value);
            
            CGPoint cachePoint = CGPointMake(self.chartOrigin.x + value / self.perfectNumber * self.chartRadius * sin(j * perAngle), self.chartOrigin.y - value / self.perfectNumber * self.chartRadius * cos(j * perAngle));
            [cacheArray addObject:[NSValue valueWithCGPoint:cachePoint]];
            
        }
        
        [self.drawPointArray addObject:[cacheArray copy]];
        
    }
    
}


- (void)configBaseViewDataArray{
    
    [self.baseDrawPointArray removeAllObjects];
    CGFloat perLength = self.chartRadius / self.layerCount;
    
    CGFloat perAngle = M_PI * 2 / self.valueDescArray.count;
    
    for (NSInteger i = 0; i<self.layerCount; i++) {
        
        NSMutableArray *cacheArray = [NSMutableArray array];
        CGFloat cacheLength = (i+1) * perLength;
        for (NSInteger j = 0; j<self.valueDescArray.count; j++) {
            
            CGPoint cachePoint = CGPointMake(self.chartOrigin.x + cacheLength * sin(j * perAngle) , self.chartOrigin.y - cacheLength * cos(j * perAngle));
            
//            NSLog(@"-----%-----i== %ld     ======%@",j * perAngle,i,NSStringFromCGPoint(cachePoint));
            NSValue *cacheValue = [NSValue valueWithCGPoint:cachePoint];
            [cacheArray addObject:cacheValue];
            
            
            if (i==0) {
                
                CGFloat widthLimit = MIN(100, CGRectGetWidth(self.bounds));
                CGFloat width = MIN(widthLimit, ceil([self sizeOfStringWithMaxSize:CGSizeMake(widthLimit, 20)
                                                                                 textFont:self.descTextFont.pointSize
                                                                                aimString:self.valueDescArray[j]].width));
                CGFloat height = MIN(20, CGRectGetHeight(self.bounds));
                UILabel *cacheLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, width, height)];
                cacheLabel.font = self.descTextFont;
                CGFloat x = self.chartOrigin.x + (self.chartRadius + width / 2 + 5) * sin(j * perAngle);
                CGFloat y = self.chartOrigin.y - (self.chartRadius + 15) * cos(j * perAngle);
                x = MIN(CGRectGetMaxX(self.bounds) - width / 2, MAX(CGRectGetMinX(self.bounds) + width / 2, x));
                CGFloat halfHeight = height / 2;
                y = MIN(CGRectGetMaxY(self.bounds) - halfHeight, MAX(CGRectGetMinY(self.bounds) + halfHeight, y));
                cacheLabel.center = CGPointMake(x, y);
                cacheLabel.text = self.valueDescArray[j];
                cacheLabel.textColor = self.descTextColor;
                cacheLabel.tag = j;
                if (_showsAxisValuesOnTap) {
                    cacheLabel.userInteractionEnabled = YES;
                    [cacheLabel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleAxisTap:)]];
                }
                [_axisLabels addObject:cacheLabel];
                [self addSubview:cacheLabel];
            }

            
        }
        
        [self.baseDrawPointArray addObject:[cacheArray copy]];
        [cacheArray removeAllObjects];
        
    }
    
    
    
}


/**
 *  添加基本的视图模块
 */
- (void)drawBaseView{
    for (NSInteger i = self.baseDrawPointArray.count-1; i>=0; i--) {
        CAShapeLayer *shapeLayer = [CAShapeLayer layer];
        
        UIBezierPath *path = [UIBezierPath bezierPath];
        NSArray * cacheArray = [self.baseDrawPointArray objectAtIndex:i];
        for (NSInteger j = 0; j<cacheArray.count; j++) {
            
            NSValue *cacheValue = [cacheArray objectAtIndex:j];
            CGPoint currentCachePoint = [cacheValue CGPointValue];
            
            
            if (j==0) {
                [path moveToPoint:currentCachePoint];
            }else if(j==cacheArray.count){
                [path addLineToPoint:currentCachePoint];
                [path moveToPoint:currentCachePoint];
            }else{
                [path addLineToPoint:currentCachePoint];
            }
        }
        
        [path closePath];
        shapeLayer.path = path.CGPath;
        shapeLayer.fillColor = self.layerFillColor.CGColor;
        shapeLayer.strokeColor = self.layerBoardColor.CGColor;
        [_chartLayers addObject:shapeLayer];
        [self.layer addSublayer:shapeLayer];
    }
    
    CAShapeLayer *shapeLayer = [CAShapeLayer layer];
    
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path closePath];
    [path moveToPoint:self.chartOrigin];
    NSMutableArray * cacheArray = [self.baseDrawPointArray lastObject];
    for (NSInteger j = 0; j<cacheArray.count; j++) {
        NSValue *cacheValue = [cacheArray objectAtIndex:j];
        CGPoint currentCachePoint = [cacheValue CGPointValue];
        
        [path addLineToPoint:currentCachePoint];
        [path moveToPoint:self.chartOrigin];
    }
    shapeLayer.path = path.CGPath;
    shapeLayer.strokeColor = self.speraLineColor.CGColor;
    [_chartLayers addObject:shapeLayer];
    [self.layer addSublayer:shapeLayer];
    
    
    

}


- (void)drawValueView{
    
    
    if (self.drawPointArray.count==0) {
        return;
    }
    
    
    for (NSInteger i = 0 ; i<self.drawPointArray.count; i++) {
        
        NSArray *cacheArray = [self.drawPointArray objectAtIndex:i];
        UIBezierPath *path = [UIBezierPath bezierPath];
        for (NSInteger j = 0; j<cacheArray.count; j++) {
            
            
            
            if (j==0) {
                [path moveToPoint:[[cacheArray objectAtIndex:j] CGPointValue]];
            }else{
                [path addLineToPoint:[[cacheArray objectAtIndex:j] CGPointValue]];
            }

        }
        [path closePath];
        CAShapeLayer *shaper = [CAShapeLayer layer];
        shaper.path = path.CGPath;
        shaper.borderWidth = 1.0;
        UIColor *cacheColor = [UIColor clearColor];
        if (self.valueDrawFillColorArray.count>i) {
            cacheColor = self.valueDrawFillColorArray[i];
        }
        shaper.fillColor = cacheColor.CGColor;
        
        
        if (self.valueBoardColorArray.count>i) {
            cacheColor = self.valueBoardColorArray[i];
        }else{
            cacheColor = [UIColor clearColor];
        }
        shaper.strokeColor = cacheColor.CGColor;
        
        
        [_chartLayers addObject:shaper];
        [self.layer addSublayer:shaper];
        
    }
    
    
    
}

/// 移除所有自有图层、轴标签和数据点，包括每一级背景网格。
- (void)clear {
    for (CALayer *layer in _chartLayers) [layer removeFromSuperlayer];
    for (UIView *label in _axisLabels) [label removeFromSuperview];
    [_chartLayers removeAllObjects];
    [_axisLabels removeAllObjects];
    [_axisValueLabel removeFromSuperview];
    _axisValueLabel = nil;
    _displayedValues = nil;
    [_drawPointArray removeAllObjects];
    [_baseDrawPointArray removeAllObjects];
}

/// 根据新数据完整重建雷达图。
-(void)showAnimation{
    [self clear];
    if (_valueDescArray.count == 0 || self.perfectNumber <= 0) return;
    _renderedBounds = self.bounds;
    [self updateRadarGeometry];
    if (_showsAxisValuesOnTap) {
        _displayedValues = [[NSArray alloc] initWithArray:self.valueDataArray ?: @[] copyItems:YES];
    }
    [self configBaseViewDataArray];
    [self configDrawingData];
    [self drawBaseView];
    [self drawValueView];
    
}





/// 显示点击的维度对应的所有系列数值。
- (void)handleAxisTap:(UITapGestureRecognizer *)tap {
    if (tap.view.superview != self) return;
    [self showValuesForAxis:(NSUInteger)tap.view.tag];
}

/// 取本轮绘制的数据，并把提示限制在雷达图的边界内。
- (void)showValuesForAxis:(NSUInteger)index {
    if (!_showsAxisValuesOnTap || index >= _axisLabels.count) return;
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSArray *row in _displayedValues) {
        if (index < row.count) [values addObject:[row[index] description]];
    }
    if (!values.count) {
        [_axisValueLabel removeFromSuperview];
        _axisValueLabel = nil;
        return;
    }
    CGRect inset = CGRectInset(self.bounds, 4, 4);
    if (CGRectIsEmpty(inset)) return;
    UILabel *axis = _axisLabels[index];
    if (!_axisValueLabel) {
        _axisValueLabel = [UILabel new];
        _axisValueLabel.font = [UIFont systemFontOfSize:12];
        _axisValueLabel.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.9];
        _axisValueLabel.textColor = UIColor.whiteColor;
        _axisValueLabel.textAlignment = NSTextAlignmentCenter;
        _axisValueLabel.numberOfLines = 0;
        _axisValueLabel.layer.cornerRadius = 4;
        _axisValueLabel.clipsToBounds = YES;
        [self addSubview:_axisValueLabel];
    }
    _axisValueLabel.text = [NSString stringWithFormat:@"%@  %@", axis.text, [values componentsJoinedByString:@" / "]];
    CGFloat widthLimit = CGRectGetWidth(inset);
    CGFloat heightLimit = CGRectGetHeight(inset);
    CGSize size = [_axisValueLabel sizeThatFits:CGSizeMake(widthLimit, heightLimit)];
    CGFloat width = MIN(widthLimit, ceil(size.width) + 12), height = MIN(heightLimit, ceil(size.height) + 8);
    CGFloat x = MIN(CGRectGetMaxX(inset) - width, MAX(CGRectGetMinX(inset), axis.center.x - width / 2));
    CGFloat y = CGRectGetMaxY(axis.frame) + 4;
    if (y + height > CGRectGetMaxY(inset)) y = CGRectGetMinY(axis.frame) - height - 4;
    y = MIN(CGRectGetMaxY(inset) - height, MAX(CGRectGetMinY(inset), y));
    _axisValueLabel.frame = CGRectMake(x, y, width, height);
}
@end
