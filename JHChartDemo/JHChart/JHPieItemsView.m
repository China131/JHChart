 //
//  JHPieItemsView.m
//  JHCALayer
//
//  Created by 简豪 on 16/4/28.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHPieItemsView.h"
@interface JHPieItemsView () <CAAnimationDelegate>
@property (nonatomic) CGFloat beginAngle;
@property (nonatomic) CGFloat endAngle;
@property (nonatomic, strong) UIColor *fillColor;
@property (nonatomic, strong) CAShapeLayer *shapeLayer;
@end

@implementation JHPieItemsView

/// 保存单个扇区的几何范围和填充色。
- (instancetype)initWithFrame:(CGRect)frame andBeginAngle:(CGFloat)beginAngle
                    andEndAngle:(CGFloat)endAngle andFillColor:(UIColor *)fillColor {
    if ((self = [super initWithFrame:frame])) {
        _beginAngle = beginAngle;
        _endAngle = endAngle;
        _fillColor = fillColor;
    }
    return self;
}

/// 复用已有图层，以免切换选中态时打断原来的描边动画。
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

/// 按当前选中状态放大或还原扇区。
- (void)itemDidClickWithRediusChange:(CGFloat)length {
    _hasClick = !_hasClick;
    [self updateArcWithExpansion:_hasClick ? length : 0];
}

/// 代理可以省略动画完成回调。
- (void)notifyAnimationFinished:(BOOL)finished {
    id<JHPieChartDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(pieChart:animationDidEnd:)]) {
        [delegate pieChart:self animationDidEnd:finished];
    }
}

/// 将 Core Animation 的结果交给同一条代理通知路径。
- (void)animationDidStop:(CAAnimation *)animation finished:(BOOL)finished {
    [self notifyAnimationFinished:finished];
}

/// 从扇区起始角开始描边，静态模式同步完成。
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
