 //
//  JHPieItemsView.m
//  JHCALayer
//
//  Created by Jian Hao on 16/4/28.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHPieItemsView.h"
@interface JHPieItemsView () <CAAnimationDelegate>
@property (nonatomic) CGFloat beginAngle;
@property (nonatomic) CGFloat endAngle;
@property (nonatomic, strong) UIColor *fillColor;
@property (nonatomic, strong) CAShapeLayer *shapeLayer;
@end

@implementation JHPieItemsView

/// Store one slice's geometry and fill color.
- (instancetype)initWithFrame:(CGRect)frame andBeginAngle:(CGFloat)beginAngle
                    andEndAngle:(CGFloat)endAngle andFillColor:(UIColor *)fillColor {
    if ((self = [super initWithFrame:frame])) {
        _beginAngle = beginAngle;
        _endAngle = endAngle;
        _fillColor = fillColor;
    }
    return self;
}

/// Reuse the layer so toggling selection does not interrupt its stroke animation.
- (void)updateArcWithExpansion:(CGFloat)expansion {
    if (!_shapeLayer) {
        _shapeLayer = [CAShapeLayer layer];
        _shapeLayer.strokeColor = _fillColor.CGColor;
        _shapeLayer.fillColor = UIColor.clearColor.CGColor;
        [self.layer addSublayer:_shapeLayer];
    }
    CGFloat radius = MAX(0, CGRectGetWidth(self.bounds) / 2 + expansion);
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:center radius:radius
                                                     startAngle:_beginAngle endAngle:_endAngle clockwise:YES];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _shapeLayer.path = path.CGPath;
    _shapeLayer.lineWidth = radius * 2;
    [CATransaction commit];
}

/// Expand or restore the slice according to its selection state.
- (void)itemDidClickWithRediusChange:(CGFloat)length {
    _hasClick = !_hasClick;
    [self updateArcWithExpansion:_hasClick ? length : 0];
}

/// The animation completion callback is optional.
- (void)notifyAnimationFinished:(BOOL)finished {
    id<JHPieChartDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(pieChart:animationDidEnd:)]) {
        [delegate pieChart:self animationDidEnd:finished];
    }
}

/// Forward the Core Animation result through the shared delegate notification path.
- (void)animationDidStop:(CAAnimation *)animation finished:(BOOL)finished {
    [self notifyAnimationFinished:finished];
}

/// Reveal the stroke from the slice's start angle, finishing synchronously in static mode.
- (void)showAnimation {
    _hasClick = NO;
    [self updateArcWithExpansion:0];
    [_shapeLayer removeAnimationForKey:@"strokeEnd"];
    if (self.animationDuration <= 0) {
        [self notifyAnimationFinished:YES];
        return;
    }
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    animation.duration = self.animationDuration;
    animation.fromValue = @0;
    animation.toValue = @1;
    animation.delegate = self;
    [_shapeLayer addAnimation:animation forKey:@"strokeEnd"];
}
@end
