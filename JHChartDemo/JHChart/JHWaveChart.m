//
//  JHWaveChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/4/13.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHWaveChart.h"

@interface JHWaveChart ()
@property (nonatomic) JHWaveChartType waveChartType;
@property (nonatomic, strong) CAShapeLayer *waveLayer;
@property (nonatomic) CGRect drawnBounds;
@end

@implementation JHWaveChart

/// 默认绘制位于 X 轴上方的波形。
- (instancetype)initWithFrame:(CGRect)frame {
    return [self initWithFrame:frame andType:JHWaveChartUpType];
}

/// 为指定的波形模式设置初始样式。
- (instancetype)initWithFrame:(CGRect)frame andType:(JHWaveChartType)waveChartType {
    if ((self = [super initWithFrame:frame])) {
        [self configureWaveDefaults];
        _waveChartType = waveChartType;
    }
    return self;
}

/// 归档加载采用默认波形模式。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureWaveDefaults];
    return self;
}

/// 设置 X 轴默认刻度和边距。
- (void)configureWaveDefaults {
    self.backgroundColor = UIColor.whiteColor;
    self.contentInsets = UIEdgeInsetsMake(10, 10, 10, 10);
    _xLineDataArr = @[@0,@1,@2,@3,@4,@5,@6,@7];
    self.contentMode = UIViewContentModeRedraw;
}

/// 设置数据后刷新当前波形。
- (void)setValueDataArr:(NSArray *)valueDataArr {
    _valueDataArr = [valueDataArr copy];
    [self renderWaveWithAnimation:NO];
}

/// 修改 X 刻度后重新对齐波形与标签。
- (void)setXLineDataArr:(NSArray *)xLineDataArr {
    _xLineDataArr = [xLineDataArr copy];
    [self renderWaveWithAnimation:NO];
}

/// 布局确定尺寸后按新尺寸绘图。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_drawnBounds, self.bounds)) [self renderWaveWithAnimation:NO];
}

/// 以边距和模式确定波形画布与零线。
- (CGRect)plotBounds {
    CGRect plot = UIEdgeInsetsInsetRect(self.bounds, self.contentInsets);
    if (plot.size.width <= 0 || plot.size.height <= 0) return CGRectZero;
    return plot;
}

/// 正值模式以底部为零线，正负模式以中线为零线。
- (CGFloat)baselineForPlot:(CGRect)plot {
    return _waveChartType == JHWaveChartUpAndDownType ? CGRectGetMidY(plot) : CGRectGetMaxY(plot);
}

/// 数据与 X 刻度按相同的下标间距布局。
- (CGFloat)xStepForPlot:(CGRect)plot {
    NSUInteger count = MAX(_valueDataArr.count, _xLineDataArr.count);
    return count > 1 ? CGRectGetWidth(plot) / (count - 1) : 0;
}

/// 绘制零线与对应的 X 轴标签。
- (void)drawRect:(CGRect)rect {
    CGRect plot = [self plotBounds];
    if (CGRectIsEmpty(plot)) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat baseline = [self baselineForPlot:plot];
    CGFloat step = [self xStepForPlot:plot];
    [self drawLineWithContext:context andStarPoint:CGPointMake(CGRectGetMinX(plot), baseline)
                  andEndPoint:CGPointMake(CGRectGetMaxX(plot), baseline) andIsDottedLine:NO andColor:self.xAndYLineColor];
    for (NSUInteger i = 0; i < _xLineDataArr.count; i++) {
        CGFloat x = CGRectGetMinX(plot) + i * step;
        [self drawLineWithContext:context andStarPoint:CGPointMake(x, baseline)
                      andEndPoint:CGPointMake(x, baseline - 3) andIsDottedLine:NO andColor:self.xAndYLineColor];
        NSString *text = [_xLineDataArr[i] description];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.xDescTextFontSize aimString:text];
        [self drawText:text andContext:context atPoint:CGPointMake(x - size.width / 2, baseline + 3)
             WithColor:self.xAndYLineColor andFontSize:self.xDescTextFontSize];
    }
}

/// 将相邻采样点连成曲线，缺失数值开始新的线段。
- (void)renderWaveWithAnimation:(BOOL)animated {
    [_waveLayer removeFromSuperlayer];
    _waveLayer = nil;
    _drawnBounds = self.bounds;
    [self setNeedsDisplay];

    CGRect plot = [self plotBounds];
    if (CGRectIsEmpty(plot) || !_valueDataArr.count) return;
    CGFloat baseline = [self baselineForPlot:plot];
    self.chartOrigin = CGPointMake(CGRectGetMinX(plot), baseline);
    BOOL signedWave = _waveChartType == JHWaveChartUpAndDownType;
    double maximum = 0;
    for (id value in _valueDataArr) {
        if (![value respondsToSelector:@selector(doubleValue)]) continue;
        double number = [value doubleValue];
        if (isfinite(number)) maximum = MAX(maximum, signedWave ? fabs(number) : number);
    }
    CGFloat step = [self xStepForPlot:plot];
    CGFloat height = baseline - CGRectGetMinY(plot);
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGPoint previous = CGPointZero;
    BOOL hasPrevious = NO;
    for (NSUInteger i = 0; i < _valueDataArr.count; i++) {
        id value = _valueDataArr[i];
        double number = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : NAN;
        if (!isfinite(number)) {
            hasPrevious = NO;
            continue;
        }
        if (!signedWave) number = MAX(0, number);
        CGFloat y = maximum ? baseline - number / maximum * height : baseline;
        CGPoint point = CGPointMake(self.chartOrigin.x + i * step, y);
        if (hasPrevious) {
            CGFloat middleX = (previous.x + point.x) / 2;
            [path addCurveToPoint:point controlPoint1:CGPointMake(middleX, previous.y)
                                   controlPoint2:CGPointMake(middleX, point.y)];
        } else {
            [path moveToPoint:CGPointMake(point.x - 0.5, point.y)];
            [path addLineToPoint:point];
        }
        previous = point;
        hasPrevious = YES;
    }
    if (CGPathIsEmpty(path.CGPath)) return;
    _waveLayer = [CAShapeLayer layer];
    _waveLayer.path = path.CGPath;
    _waveLayer.strokeColor = self.xAndYLineColor.CGColor;
    _waveLayer.fillColor = UIColor.clearColor.CGColor;
    _waveLayer.lineWidth = 1.5;
    _waveLayer.lineCap = kCALineCapRound;
    [self.layer addSublayer:_waveLayer];
    if (animated && self.animationDuration > 0) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = self.animationDuration;
        [_waveLayer addAnimation:animation forKey:@"strokeEnd"];
    }
}

/// 开始绘制数据曲线。
- (void)showAnimation {
    [self renderWaveWithAnimation:YES];
}

/// 清空波形数据并移除曲线。
- (void)clear {
    self.valueDataArr = nil;
}
@end
