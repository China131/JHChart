//
//  JHWaveChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/4/13.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHWaveChart.h"
#import "JHChartRenderingInternal.h"
#import "JHPathSampling.h"

static const NSUInteger JHWaveCanvasThreshold = 1024;
static const CGFloat JHWaveCanvasMaxPixels = 2000000;

@interface JHWaveCanvas : CALayer
@property (nonatomic, strong) CAShapeLayer *stroke;
@end

@implementation JHWaveCanvas
/// 使用同一条路径和圆端点描边，将密集静态波形直接绘制到画布。
- (void)drawInContext:(CGContextRef)context {
    if (!_stroke.path || !_stroke.strokeColor) return;
    CGContextSetLineWidth(context, _stroke.lineWidth);
    CGContextSetMiterLimit(context, _stroke.miterLimit);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetStrokeColorWithColor(context, _stroke.strokeColor);
    CGContextAddPath(context, _stroke.path);
    CGContextStrokePath(context);
}
@end

@interface JHWaveChart ()
@property (nonatomic, strong) NSData *inspectionSamples;
@property (nonatomic) CGFloat inspectionStep;
@property (nonatomic) JHWaveChartType waveChartType;
@property (nonatomic, strong) CAShapeLayer *waveLayer;
@property (nonatomic, strong) JHWaveCanvas *waveCanvas;
@property (nonatomic) CGRect drawnBounds;
@property (nonatomic) CGRect drawnPlot;
@property (nonatomic) CGFloat drawnScale;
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
    NSUInteger oldCount = MAX(_valueDataArr.count, _xLineDataArr.count);
    _xLineDataArr = [xLineDataArr copy];
    if (oldCount != MAX(_valueDataArr.count, _xLineDataArr.count) ||
        !CGRectEqualToRect(_drawnPlot, [self plotBounds])) {
        [self renderWaveWithAnimation:NO];
    } else {
        [self setNeedsDisplay];
    }
}

/// 布局确定尺寸后按新尺寸绘图。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_drawnBounds, self.bounds) || _drawnScale != self.contentScaleFactor) {
        [self renderWaveWithAnimation:NO];
    }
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
    CGPoint origin = CGPointMake(CGRectGetMinX(plot), baseline);
    [self drawLineWithContext:context andStarPoint:origin
                  andEndPoint:CGPointMake(CGRectGetMaxX(plot), baseline) andIsDottedLine:NO andColor:self.xAndYLineColor];
    [self drawHorizontalTicks:_xLineDataArr origin:origin width:CGRectGetWidth(plot) labelOffset:3
                     position:^CGFloat(NSUInteger index) { return origin.x + index * step; } context:context];
}

/// 将相邻采样点连成曲线，缺失数值开始新的线段。
- (void)renderWaveWithAnimation:(BOOL)animated {
    _drawnBounds = self.bounds;
    _drawnScale = self.contentScaleFactor;
    CGRect plot = [self plotBounds];
    _drawnPlot = plot;
    _inspectionSamples = nil;
    [self clearDataSelection];
    [self setNeedsDisplay];
    if (CGRectIsEmpty(plot) || !_valueDataArr.count) {
        [self removeWaveLayers];
        return;
    }
    CGFloat baseline = [self baselineForPlot:plot];
    self.chartOrigin = CGPointMake(CGRectGetMinX(plot), baseline);
    BOOL signedWave = _waveChartType == JHWaveChartUpAndDownType;
    NSUInteger count = _valueDataArr.count;
    CGFloat step = [self xStepForPlot:plot];
    CGFloat scale = MAX(1, _drawnScale);
    BOOL curveIsVisible = step >= 2 / scale;
    __attribute__((objc_precise_lifetime)) NSMutableData *samples = [NSMutableData dataWithLength:count * sizeof(double)];
    double *numbers = samples.mutableBytes;
    double maximum = 0;
    for (NSUInteger i = 0; i < count; i++) {
        id value = _valueDataArr[i];
        double number = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : NAN;
        numbers[i] = number;
        if (isfinite(number)) maximum = MAX(maximum, signedWave ? fabs(number) : number);
    }

    _inspectionSamples = samples;
    _inspectionStep = step;
    __attribute__((objc_precise_lifetime)) NSMutableData *geometry = [NSMutableData dataWithLength:count * sizeof(CGPoint)];
    CGPoint *points = geometry.mutableBytes;
    CGFloat height = baseline - CGRectGetMinY(plot);
    for (NSUInteger i = 0; i < count; i++) {
        double number = numbers[i];
        double plottedValue = signedWave ? number : MAX(0, number);
        CGFloat y = !isfinite(number) ? NAN : (maximum ? baseline - plottedValue / maximum * height : baseline);
        points[i] = CGPointMake(self.chartOrigin.x + i * step, y);
    }
    __attribute__((objc_precise_lifetime)) NSMutableData *selection = nil;
    if (JHPathShouldSample(count, step * (count - 1), scale)) {
        selection = [NSMutableData dataWithLength:count];
        for (NSUInteger i = 0; i < count;) {
            if (!isfinite(points[i].y)) {
                i++;
                continue;
            }
            NSUInteger first = i++;
            while (i < count && isfinite(points[i].y)) i++;
            JHPathKeepColumnExtrema(points, first, i, scale, selection.mutableBytes);
        }
    }
    const uint8_t *keep = selection.bytes;
    CGMutablePathRef path = CGPathCreateMutable();
    CGPoint previous = CGPointZero;
    BOOL hasPrevious = NO;
    for (NSUInteger i = 0; i < count; i++) {
        CGPoint point = points[i];
        if (!isfinite(point.y)) {
            hasPrevious = NO;
            continue;
        }
        if (keep && !keep[i]) continue;
        if (hasPrevious && curveIsVisible) {
            CGFloat middleX = (previous.x + point.x) / 2;
            CGPathAddCurveToPoint(path, NULL, middleX, previous.y, middleX, point.y, point.x, point.y);
        } else if (hasPrevious) {
            CGPathAddLineToPoint(path, NULL, point.x, point.y);
        } else {
            CGPathMoveToPoint(path, NULL, point.x - 0.5, point.y);
            CGPathAddLineToPoint(path, NULL, point.x, point.y);
        }
        previous = point;
        hasPrevious = YES;
    }
    if (CGPathIsEmpty(path)) {
        CGPathRelease(path);
        [self removeWaveLayers];
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!_waveLayer) {
        _waveLayer = [CAShapeLayer layer];
        _waveLayer.fillColor = UIColor.clearColor.CGColor;
        _waveLayer.lineWidth = 1.5;
        _waveLayer.lineCap = kCALineCapRound;
    }
    _waveLayer.path = path;
    CGPathRelease(path);
    _waveLayer.strokeColor = self.xAndYLineColor.CGColor;
    [_waveLayer removeAnimationForKey:@"strokeEnd"];
    [self presentWaveAnimated:animated && [self effectiveAnimationDuration] > 0];
    [CATransaction commit];
    if (animated) [self animateWave];
}

/// 静态密集波形使用定尺寸缓冲，显式描边动画直接使用原矢量图层。
- (void)presentWaveAnimated:(BOOL)animated {
    if (!animated && _valueDataArr.count >= JHWaveCanvasThreshold) {
        CGFloat margin = _waveLayer.lineWidth * _waveLayer.miterLimit;
        CGRect area = CGRectInset(CGPathGetPathBoundingBox(_waveLayer.path), -margin, -margin);
        if (self.clipsToBounds) area = CGRectIntersection(area, self.bounds);
        CGFloat scale = MAX(1, self.contentScaleFactor);
        area = CGRectIntegral(area);
        if (!CGRectIsEmpty(area) && area.size.width * area.size.height * scale * scale <= JHWaveCanvasMaxPixels) {
            [_waveLayer removeFromSuperlayer];
            if (!_waveCanvas) {
                _waveCanvas = [JHWaveCanvas layer];
                _waveCanvas.stroke = _waveLayer;
                [self.layer addSublayer:_waveCanvas];
            }
            _waveCanvas.frame = area;
            _waveCanvas.bounds = area;
            _waveCanvas.contentsScale = scale;
            [_waveCanvas setNeedsDisplay];
            return;
        }
    }
    [_waveCanvas removeFromSuperlayer];
    _waveCanvas = nil;
    if (!_waveLayer.superlayer) [self.layer addSublayer:_waveLayer];
}

/// 空数据时合并清理路径与画布。
- (void)removeWaveLayers {
    [_waveCanvas removeFromSuperlayer];
    [_waveLayer removeFromSuperlayer];
    _waveCanvas = nil;
    _waveLayer = nil;
}

/// 对已生成的路径执行显式动画。
- (void)animateWave {
    if ([self effectiveAnimationDuration] > 0) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = [self effectiveAnimationDuration];
        [_waveLayer addAnimation:animation forKey:@"strokeEnd"];
    }
}

/// 开始绘制数据曲线。
- (void)showAnimation {
    if (!_waveLayer || !CGRectEqualToRect(_drawnBounds, self.bounds) ||
        !CGRectEqualToRect(_drawnPlot, [self plotBounds]) || _drawnScale != self.contentScaleFactor) {
        [self renderWaveWithAnimation:YES];
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _waveLayer.strokeColor = self.xAndYLineColor.CGColor;
    [_waveLayer removeAnimationForKey:@"strokeEnd"];
    [self presentWaveAnimated:[self effectiveAnimationDuration] > 0];
    [CATransaction commit];
    [self animateWave];
    [self setNeedsDisplay];
}

/// 清空波形数据并移除曲线。
- (void)clear {
    [super clear];
    self.valueDataArr = nil;
}
/// 以水平位置选中原始波形样本，空值仍视为缺测。
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    CGRect plot = [self plotBounds];
    NSUInteger count = _inspectionSamples.length / sizeof(double);
    if (!count || CGRectIsEmpty(plot) || !CGRectContainsPoint(plot, point)) return nil;
    NSUInteger index = _inspectionStep > 0 ? (NSUInteger)llround((point.x - CGRectGetMinX(plot)) / _inspectionStep) : 0;
    if (index >= count) return nil;
    const double *samples = _inspectionSamples.bytes;
    if (!isfinite(samples[index])) return nil;
    NSString *title = index < _xLineDataArr.count ? [_xLineDataArr[index] description] : [@(index + 1) stringValue];
    return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound title:title readings:@{@"Value":@(samples[index])}];
}

@end
