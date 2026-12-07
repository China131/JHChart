//
//  JHScatterChart.m
//  JHChartDemo
//
//  Created by 简豪 on 2016/12/22.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHScatterChart.h"

@interface JHScatterChart ()
@property (nonatomic) CGFloat minX;
@property (nonatomic) CGFloat maxX;
@property (nonatomic) CGFloat maxY;
@property (nonatomic) CGFloat plotWidth;
@property (nonatomic) CGFloat plotHeight;
@property (nonatomic, copy) NSArray *displayTicks;
@property (nonatomic, strong) CALayer *pointsLayer;
@end

@implementation JHScatterChart

/// 设置默认散点样式。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureScatterDefaults];
    return self;
}

/// 解档时恢复默认半径和背景色。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureScatterDefaults];
    return self;
}

/// 为两个初始化入口提供同样的样式。
- (void)configureScatterDefaults {
    _maxRadius = 15;
    self.backgroundColor = UIColor.whiteColor;
}

/// 以数值刻度为坐标范围，散点与轴刻度共用相同的变换。
- (void)updateScale {
    _displayTicks = [_xLineDataArray copy];
    self.chartOrigin = CGPointMake(self.contentInsets.left, CGRectGetHeight(self.bounds) - self.contentInsets.bottom);
    _plotWidth = MAX(0, CGRectGetWidth(self.bounds) - self.contentInsets.left - self.contentInsets.right - 10);
    _plotHeight = MAX(0, CGRectGetHeight(self.bounds) - self.contentInsets.top - self.contentInsets.bottom - 10);
    _minX = [_displayTicks.firstObject doubleValue];
    _maxX = _minX;
    for (id tick in _displayTicks) {
        double x = [tick doubleValue];
        _minX = MIN(_minX, x);
        _maxX = MAX(_maxX, x);
    }
    CGFloat maximum = 0;
    for (NSValue *value in _valueDataArray) {
        CGFloat y = value.CGPointValue.y;
        if (isfinite(y)) maximum = MAX(maximum, y);
    }
    _maxY = maximum > 0 && maximum < 1 ? maximum : MAX(5, ceil(maximum / 5) * 5);
}

/// 单个 X 刻度落在原点；有范围时保留区间比例。
- (CGFloat)xForValue:(double)value {
    if (_maxX <= _minX) return self.chartOrigin.x;
    return self.chartOrigin.x + (value - _minX) / (_maxX - _minX) * _plotWidth;
}

/// 由 Y 值所属的区间选择颜色，缺少配置时使用默认蓝色。
- (UIColor *)colorForValue:(CGFloat)value {
    if (!_levelEnable) return UIColor.blueColor;
    NSUInteger index = 0;
    while (index < _levelValueArray.count && value > [_levelValueArray[index] doubleValue]) index++;
    return index < _levelColorArray.count ? _levelColorArray[index] : UIColor.blueColor;
}

/// 仅移除散点图自己的图层。
- (void)clear {
    [_pointsLayer removeFromSuperlayer];
    _pointsLayer = nil;
}

/// 绘制共享坐标范围的轴和刻度，小数值使用有效数字。
- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGPoint origin = self.chartOrigin;
    [self drawLineWithContext:context andStarPoint:origin andEndPoint:CGPointMake(origin.x, self.contentInsets.top)
             andIsDottedLine:NO andColor:self.xAndYLineColor];
    [self drawLineWithContext:context andStarPoint:origin
                  andEndPoint:CGPointMake(CGRectGetWidth(self.bounds) - self.contentInsets.right, origin.y)
             andIsDottedLine:NO andColor:self.xAndYLineColor];

    for (NSUInteger i = 0; i <= 6; i++) {
        CGFloat fraction = i / 6.0;
        CGPoint point = CGPointMake(origin.x, origin.y - _plotHeight * fraction);
        [self drawLineWithContext:context andStarPoint:point andEndPoint:CGPointMake(point.x - 3, point.y)
                 andIsDottedLine:NO andColor:self.xAndYLineColor];
        NSString *text = [NSString stringWithFormat:(_maxY < 1 ? @"%.3g" : @"%.1f"), _maxY * fraction];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
        [self drawText:text andContext:context atPoint:CGPointMake(point.x - size.width - 3, point.y - size.height / 2)
             WithColor:self.xAndYLineColor andFontSize:self.yDescTextFontSize];
    }

    for (id tick in _displayTicks) {
        CGPoint point = CGPointMake([self xForValue:[tick doubleValue]], origin.y);
        [self drawLineWithContext:context andStarPoint:point andEndPoint:CGPointMake(point.x, point.y - 3)
                 andIsDottedLine:NO andColor:self.xAndYLineColor];
        NSString *text = [tick description];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.xDescTextFontSize aimString:text];
        [self drawText:text andContext:context atPoint:CGPointMake(point.x - size.width / 2, point.y + 5)
             WithColor:self.xAndYLineColor andFontSize:self.xDescTextFontSize];
    }
}

/// 替换上一轮的散点，半径按当前 Y 轴的最大值确定。
- (void)showAnimation {
    [self clear];
    [self updateScale];
    [self setNeedsDisplay];
    if (!_displayTicks.count) return;

    for (NSValue *value in _valueDataArray) {
        CGPoint point = value.CGPointValue;
        if (point.y <= 0 || !isfinite(point.x) || !isfinite(point.y)) continue;
        if (!_pointsLayer) {
            _pointsLayer = [CALayer layer];
            [self.layer addSublayer:_pointsLayer];
        }
        CGFloat fraction = point.y / _maxY;
        CGPoint center = CGPointMake([self xForValue:point.x], self.chartOrigin.y - fraction * _plotHeight);
        CGFloat radius = fraction * MAX(0, _maxRadius);
        CAShapeLayer *dot = [CAShapeLayer layer];
        dot.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(center.x - radius, center.y - radius,
                                                                     2 * radius, 2 * radius)].CGPath;
        dot.fillColor = [self colorForValue:point.y].CGColor;
        [_pointsLayer addSublayer:dot];
    }
}
@end
