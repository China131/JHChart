//
//  JHWaveChart.m
//  JHChartDemo
//
//  Created by Jian Hao on 16/4/13.
//  Copyright © 2016 JH. All rights reserved.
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
/// Draw dense static waveforms directly on the canvas with the same path and round caps.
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
@property (nonatomic) double inspectionMaximum;
@property (nonatomic) BOOL inspectionSigned;
@property (nonatomic) JHWaveChartType waveChartType;
@property (nonatomic, strong) CAShapeLayer *waveLayer;
@property (nonatomic, strong) JHWaveCanvas *waveCanvas;
@property (nonatomic) CGRect drawnBounds;
@property (nonatomic) CGRect drawnPlot;
@property (nonatomic) CGFloat drawnScale;
@end

@implementation JHWaveChart

/// Default to a waveform above the X axis.
- (instancetype)initWithFrame:(CGRect)frame {
    return [self initWithFrame:frame andType:JHWaveChartUpType];
}

/// Set the initial style for the requested waveform mode.
- (instancetype)initWithFrame:(CGRect)frame andType:(JHWaveChartType)waveChartType {
    if ((self = [super initWithFrame:frame])) {
        [self configureWaveDefaults];
        _waveChartType = waveChartType;
    }
    return self;
}

/// Use the default waveform mode when decoding.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureWaveDefaults];
    return self;
}

/// Set default X ticks and insets.
- (void)configureWaveDefaults {
    self.backgroundColor = UIColor.whiteColor;
    self.contentInsets = UIEdgeInsetsMake(10, 10, 10, 10);
    _xLineDataArr = @[@0,@1,@2,@3,@4,@5,@6,@7];
    self.contentMode = UIViewContentModeRedraw;
}

/// Refresh the waveform when data is assigned.
- (void)setValueDataArr:(NSArray *)valueDataArr {
    _valueDataArr = [valueDataArr copy];
    [self renderWaveWithAnimation:NO];
}

/// Realign the waveform and labels when X ticks change.
- (void)setXLineDataArr:(NSArray *)xLineDataArr {
    if (![_xLineDataArr isEqualToArray:xLineDataArr]) [self clearDataSelection];
    NSUInteger oldCount = MAX(_valueDataArr.count, _xLineDataArr.count);
    _xLineDataArr = [xLineDataArr copy];
    if (oldCount != MAX(_valueDataArr.count, _xLineDataArr.count) ||
        !CGRectEqualToRect(_drawnPlot, [self plotBounds])) {
        [self renderWaveWithAnimation:NO];
    } else {
        [self setNeedsDisplay];
    }
}

/// Redraw at the new size after layout.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_drawnBounds, self.bounds) || _drawnScale != self.contentScaleFactor) {
        [self renderWaveWithAnimation:NO];
    }
}

/// Derive plot bounds and the zero baseline from insets and waveform mode.
- (CGRect)plotBounds {
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    if (plot.size.width <= 0 || plot.size.height <= 0) return CGRectZero;
    return plot;
}

/// Use the bottom baseline for positive-only waves and the center baseline for signed waves.
- (CGFloat)baselineForPlot:(CGRect)plot {
    return _waveChartType == JHWaveChartUpAndDownType ? CGRectGetMidY(plot) : CGRectGetMaxY(plot);
}

/// Space data and X ticks by the same index interval.
- (CGFloat)xStepForPlot:(CGRect)plot {
    NSUInteger count = MAX(_valueDataArr.count, _xLineDataArr.count);
    return count > 1 ? CGRectGetWidth(plot) / (count - 1) : 0;
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw the zero baseline and its X-axis labels.
- (void)drawChartContentInRect:(CGRect)rect {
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

/// Connect successive samples with curves and break the path at missing values.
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
    _inspectionMaximum = maximum;
    _inspectionSigned = signedWave;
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
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGPoint previous = CGPointZero;
    BOOL hasPrevious = NO;
    for (NSUInteger i = 0; i < count; i++) {
        CGPoint point = points[i];
        if (!isfinite(point.y)) {
            hasPrevious = NO;
            continue;
        }
        if (keep && !keep[i]) continue;
        if (hasPrevious) {
            JHPathAppendSegment(path, previous, point, curveIsVisible, scale);
        } else {
            [path moveToPoint:CGPointMake(point.x - 0.5, point.y)];
            [path addLineToPoint:point];
        }
        previous = point;
        hasPrevious = YES;
    }
    if (path.empty) {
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
    _waveLayer.path = path.CGPath;
    _waveLayer.strokeColor = self.xAndYLineColor.CGColor;
    [_waveLayer removeAnimationForKey:@"strokeEnd"];
    [self presentWaveAnimated:animated && [self effectiveAnimationDuration] > 0];
    [CATransaction commit];
    if (animated) [self animateWave];
}

/// Use a fixed-size buffer for dense static waves and keep the original vector layer for explicit stroke animation.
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

/// Clear the path and canvas together when data is empty.
- (void)removeWaveLayers {
    [_waveCanvas removeFromSuperlayer];
    [_waveLayer removeFromSuperlayer];
    _waveCanvas = nil;
    _waveLayer = nil;
}

/// Animate the generated path explicitly.
- (void)animateWave {
    if ([self effectiveAnimationDuration] > 0) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = [self effectiveAnimationDuration];
        [_waveLayer addAnimation:animation forKey:@"strokeEnd"];
    }
}

/// Start drawing the waveform.
- (void)submitChartContent {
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

/// Clear waveform data and remove the curve.
- (void)clearChartContent {
    [super clearChartContent];
    self.valueDataArr = nil;
}
/// Select the original sample by horizontal position and keep missing values absent.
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

/// Project original samples even when the displayed path was downsampled.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    CGRect plot = [self plotBounds];
    const double *samples = _inspectionSamples.bytes;
    CGFloat base = self.chartOrigin.y, height = base - plot.origin.y;
    [layout enumerateRange:NSMakeRange(0,_inspectionSamples.length/sizeof(double)) usingBlock:^(NSUInteger i) {
        double value = samples[i];
        if (!isfinite(value)) return;
        double plotted = self->_inspectionSigned ? value : MAX(0,value);
        CGFloat y = self->_inspectionMaximum ? base - plotted/self->_inspectionMaximum*height : base;
        [layout addIndex:i point:CGPointMake(plot.origin.x+i*self->_inspectionStep,y) value:value];
    }];
}
@end
