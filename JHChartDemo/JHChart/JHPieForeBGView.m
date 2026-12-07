//
//  JHPieForeBGView.m
//  JHCALayer
//
//  Created by 简豪 on 16/4/28.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHPieForeBGView.h"

@implementation JHPieForeBGView

/// 透明方形覆盖层只接收饼图圆周内的触摸。
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGFloat dx = point.x - CGRectGetMidX(self.bounds);
    CGFloat dy = point.y - CGRectGetMidY(self.bounds);
    return hypot(dx, dy) <= CGRectGetWidth(self.bounds) / 2;
}

/// 使用极角判断扇区，忽略没有唯一方向的圆心。
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    CGPoint point = [touches.anyObject locationInView:self];
    CGFloat dx = point.x - CGRectGetMidX(self.bounds);
    CGFloat dy = point.y - CGRectGetMidY(self.bounds);
    if (![self pointInside:point withEvent:event] || (dx == 0 && dy == 0)) return;
    CGFloat angle = atan2(dy, dx);
    if (self.select) self.select(angle < 0 ? angle + 2 * M_PI : angle, point);
}
@end
