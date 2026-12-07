//
//  JHPieChart.m
//  JHCALayer
//
//  Created by 简豪 on 16/5/3.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHPieChart.h"
#import "JHPieItemsView.h"
#import "JHPieForeBGView.h"
#import "JHShowInfoView.h"
#define k_COLOR_STOCK @[[UIColor colorWithRed:244/255.0 green:161/255.0 blue:100/255.0 alpha:1],[UIColor colorWithRed:87/255.0 green:255/255.0 blue:191/255.0 alpha:1],[UIColor colorWithRed:254/255.0 green:224/255.0 blue:90/255.0 alpha:1],[UIColor colorWithRed:240/255.0 green:58/255.0 blue:63/255.0 alpha:1],[UIColor colorWithRed:147/255.0 green:111/255.0 blue:255/255.0 alpha:1],[UIColor colorWithRed:255/255.0 green:255/255.0 blue:199/255.0 alpha:1],[UIColor colorWithRed:90/255.0 green:159/255.0 blue:229/255.0 alpha:1],[UIColor colorWithRed:100/255.0 green:230/255.0 blue:95/255.0 alpha:1],[UIColor colorWithRed:33/255.0 green:255/255.0 blue:255/255.0 alpha:1],[UIColor colorWithRed:249/255.0 green:110/255.0 blue:176/255.0 alpha:1],[UIColor colorWithRed:192/255.0 green:168/255.0 blue:250/255.0 alpha:1],[UIColor colorWithRed:166/255.0 green:134/255.0 blue:54/255.0 alpha:1],[UIColor colorWithRed:217/255.0 green:221/255.0 blue:228/255.0 alpha:1],[UIColor colorWithRed:99/255.0 green:106/255.0 blue:192/255.0 alpha:1]]

@interface JHPieChart () <JHPieChartDelegate>
@property (nonatomic, strong) JHPieForeBGView *pieForeView;
@property (nonatomic, strong) JHShowInfoView *showInfoView;
@property (nonatomic, strong) NSMutableArray<JHPieItemsView *> *layersArr;
@property (nonatomic, strong) NSArray<NSNumber *> *endAngles;
@property (nonatomic, copy) NSArray *displayValues;
@property (nonatomic) double allValueCount;
@property (nonatomic) NSInteger saveIndex;
@property (nonatomic) CGFloat chartArcLength;
@property (nonatomic) NSUInteger legendRowCount;
@property (nonatomic, weak) JHPieItemsView *animatingSlice;
@end

@implementation JHPieChart

/// 为代码或归档创建的饼图设置同样的初始状态。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configurePieDefaults];
    return self;
}

/// 恢复图例和扇区缓存默认值。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configurePieDefaults];
    return self;
}

/// 初始化图例和点击状态。
- (void)configurePieDefaults {
    _showDescripotion = YES;
    _saveIndex = NSNotFound;
    _layersArr = [NSMutableArray array];
}

/// 返回扇区和图例共用的颜色。
- (UIColor *)colorAtIndex:(NSUInteger)index {
    NSArray *colors = _colorArr.count == _displayValues.count ? _colorArr : k_COLOR_STOCK;
    return colors[index % colors.count];
}

/// 保留原始数量的精度，使用绘制时的总量生成提示。
- (NSString *)descriptionAtIndex:(NSUInteger)index {
    id value = _displayValues[index];
    NSString *name = index < _descArr.count ? _descArr[index] : @"";
    return [NSString stringWithFormat:@"%@ 数量:%@ 占比:%.1f%%", name, value,
            [value doubleValue] / _allValueCount * 100];
}

/// 绘制与当前扇区对应的图例。
- (void)drawRect:(CGRect)rect {
    if (!_legendRowCount || !_showDescripotion || _descArr.count != _displayValues.count) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIFont *font = [UIFont fontWithName:@"CourierNewPSMT" size:8] ?: [UIFont systemFontOfSize:8];
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary *attributes = @{NSFontAttributeName:font, NSForegroundColorAttributeName:UIColor.blackColor,
                                 NSParagraphStyleAttributeName:paragraph};
    NSUInteger slots = _legendRowCount * 2;
    NSUInteger count = _displayValues.count > slots ? slots - 1 : _displayValues.count;
    CGFloat columnWidth = CGRectGetWidth(self.bounds) / 2;
    for (NSUInteger i = 0; i <= count && i < _displayValues.count; i++) {
        CGFloat x = 10 + columnWidth * (i % 2);
        CGFloat y = 16 + _chartArcLength * 2 + 20 * (i / 2);
        CGRect textRect = CGRectMake(x, y, MAX(0, columnWidth - 14), ceil(font.lineHeight));
        NSString *text;
        if (i == count) {
            text = [NSString stringWithFormat:@"+%lu 项", (unsigned long)(_displayValues.count - count)];
        } else {
            [self drawQuartWithColor:[self colorAtIndex:i] andBeginPoint:CGPointMake(x, y) andContext:context];
            textRect.origin.x += 14;
            textRect.size.width = MAX(0, textRect.size.width - 14);
            text = [self descriptionAtIndex:i];
        }
        [text drawInRect:textRect withAttributes:attributes];
    }
}

/// 仅移除图表创建的视图，并取消上次选中状态和串行动画回调。
- (void)clear {
    for (JHPieItemsView *slice in _layersArr) {
        slice.delegate = nil;
        [slice removeFromSuperview];
    }
    [_layersArr removeAllObjects];
    [_pieForeView removeFromSuperview];
    _pieForeView = nil;
    _showInfoView = nil;
    _saveIndex = NSNotFound;
    _legendRowCount = 0;
    _animatingSlice = nil;
    _displayValues = nil;
    _endAngles = nil;
    _allValueCount = 0;
    [self setNeedsDisplay];
}

/// 只推进仍属于这一轮绘制的扇区动画。
- (void)pieChart:(JHPieItemsView *)slice animationDidEnd:(BOOL)finished {
    if (!finished || slice != _animatingSlice) return;
    [self animateSliceAfterIndex:slice.tag + 1];
}

/// 启动下一个有可见面积的扇区。全部完成后解除点击限制。
- (void)animateSliceAfterIndex:(NSUInteger)index {
    _animatingSlice = nil;
    for (NSUInteger i = index; i < _layersArr.count; i++) {
        double start = i ? _endAngles[i - 1].doubleValue : 0;
        if (_endAngles[i].doubleValue <= start) continue;
        _animatingSlice = _layersArr[i];
        [_animatingSlice showAnimation];
        break;
    }
}

/// 按数值的累计占比建立扇区，直径同时受可用宽高限制。
- (void)showAnimation {
    [self clear];
    _displayValues = [_valueArr copy];
    for (id value in _displayValues) {
        double amount = [value doubleValue];
        if (!isfinite(amount) || amount < 0) {
            NSLog(@"JHPieChart: invalid slice value %@", value);
            _allValueCount = 0;
            return;
        }
        _allValueCount += amount;
    }
    if (_allValueCount <= 0 || !isfinite(_allValueCount)) return;

    NSUInteger rows = _showDescripotion && _descArr.count == _displayValues.count ? (_descArr.count + 1) / 2 : 0;
    CGFloat maxDiameter = MIN(CGRectGetWidth(self.bounds) - 20, CGRectGetHeight(self.bounds) - 20);
    if (maxDiameter <= 0) return;
    CGFloat minimumDiameter = MIN(maxDiameter, 64);
    CGFloat legendRoom = CGRectGetHeight(self.bounds) - 20 - minimumDiameter;
    _legendRowCount = MIN(rows, (NSUInteger)floor(MAX(0, legendRoom) / 20));
    CGFloat diameter = MIN(maxDiameter, CGRectGetHeight(self.bounds) - 20 - _legendRowCount * 20);
    _chartArcLength = diameter / 2;
    self.chartOrigin = CGPointMake(CGRectGetMidX(self.bounds), 10 + _chartArcLength);
    NSMutableArray *angles = [NSMutableArray array];
    double sum = 0, start = 0;
    BOOL ordered = _animationType == JHPieChartAnimationByOrder && self.animationDuration > 0;
    for (NSUInteger i = 0; i < _displayValues.count; i++) {
        sum += [_displayValues[i] doubleValue];
        double end = sum / _allValueCount * (2 * M_PI);
        [angles addObject:@(end)];
        JHPieItemsView *slice = [[JHPieItemsView alloc] initWithFrame:CGRectMake(0, 0, _chartArcLength, _chartArcLength)
                andBeginAngle:start andEndAngle:end andFillColor:[self colorAtIndex:i]];
        slice.tag = i;
        if (ordered) slice.delegate = self;
        slice.center = self.chartOrigin;
        slice.animationDuration = ordered ? (end - start) / (2 * M_PI) * self.animationDuration : self.animationDuration;
        [_layersArr addObject:slice];
        [self addSubview:slice];
        start = end;
    }
    _endAngles = angles;
    if (ordered) {
        [self animateSliceAfterIndex:0];
    } else {
        for (NSUInteger i = 0; i < _layersArr.count; i++) {
            double startAngle = i ? _endAngles[i - 1].doubleValue : 0;
            if (_endAngles[i].doubleValue > startAngle) [_layersArr[i] showAnimation];
        }
    }
    _pieForeView = [[JHPieForeBGView alloc] initWithFrame:CGRectMake(0, 0, diameter, diameter)];
    _pieForeView.center = self.chartOrigin;
    _pieForeView.backgroundColor = UIColor.clearColor;
    _showInfoView = [[JHShowInfoView alloc] init];
    _showInfoView.hidden = YES;
    _showInfoView.userInteractionEnabled = NO;
    [_pieForeView addSubview:_showInfoView];
    __weak typeof(self) weakSelf = self;
    _pieForeView.select = ^(CGFloat angle, CGPoint point) {
        [weakSelf judgeWhitchOneIsNowAngle:angle andShowPoint:point];
    };
    [self addSubview:_pieForeView];
}

/// 根据角度切换提示；重复点击同一扇区时收起。
- (void)judgeWhitchOneIsNowAngle:(CGFloat)angle andShowPoint:(CGPoint)point {
    for (NSUInteger i = 0; i < _endAngles.count; i++) {
        if (angle >= _endAngles[i].doubleValue) continue;
        if (_animatingSlice && i >= (NSUInteger)_animatingSlice.tag) return;
        BOOL deselect = _saveIndex == i;
        if (_didClickType == JHPieChartDidClickTranslateToBig) {
            if (_saveIndex != NSNotFound) [_layersArr[_saveIndex] itemDidClickWithRediusChange:self.positionChangeLengthWhenClick];
            if (!deselect) [_layersArr[i] itemDidClickWithRediusChange:self.positionChangeLengthWhenClick];
        } else {
            if (_saveIndex != NSNotFound) _layersArr[_saveIndex].center = self.chartOrigin;
            if (!deselect) {
                CGFloat start = i ? _endAngles[i - 1].doubleValue : 0;
                CGFloat middle = (start + _endAngles[i].doubleValue) / 2;
                _layersArr[i].center = CGPointMake(self.chartOrigin.x + cos(middle) * self.positionChangeLengthWhenClick,
                                                   self.chartOrigin.y + sin(middle) * self.positionChangeLengthWhenClick);
            }
        }
        _saveIndex = deselect ? NSNotFound : (NSInteger)i;
        _showInfoView.hidden = deselect;
        if (!deselect) [_showInfoView updateFrameTo:(CGRect){point, _showInfoView.bounds.size}
                                         andBGColor:[self colorAtIndex:i] andShowContentString:[self descriptionAtIndex:i]];
        return;
    }
}
@end
