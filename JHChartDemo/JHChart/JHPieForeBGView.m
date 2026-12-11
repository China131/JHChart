//
//  JHPieForeBGView.m
//  JHCALayer
//
//  Created by Jian Hao on 16/4/28.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHPieForeBGView.h"

@implementation JHPieForeBGView

/// The transparent square overlay accepts touches only inside the pie circle.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGFloat dx = point.x - CGRectGetMidX(self.bounds);
    CGFloat dy = point.y - CGRectGetMidY(self.bounds);
    return hypot(dx, dy) <= CGRectGetWidth(self.bounds) / 2;
}

/// Identify the slice by polar angle and ignore the center, where the direction is undefined.
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    CGPoint point = [touches.anyObject locationInView:self];
    CGFloat dx = point.x - CGRectGetMidX(self.bounds);
    CGFloat dy = point.y - CGRectGetMidY(self.bounds);
    if (![self pointInside:point withEvent:event] || (dx == 0 && dy == 0)) return;
    CGFloat angle = atan2(dy, dx);
    if (self.select) self.select(angle < 0 ? angle + 2 * M_PI : angle, point);
}
@end
