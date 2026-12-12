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

/// Wait for a completed tap so scrolling and cancelled touches never select slices.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self installSliceTap];
    return self;
}

/// Give decoded overlays the same touch behavior.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self installSliceTap];
    return self;
}

/// Leave the containing scroll view free to recognize drags.
- (void)installSliceTap {
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(selectSlice:)]];
}

/// Ignore the center, where the polar angle is undefined.
- (void)selectSlice:(UITapGestureRecognizer *)tap {
    CGPoint point = [tap locationInView:self];
    CGFloat dx = point.x - CGRectGetMidX(self.bounds);
    CGFloat dy = point.y - CGRectGetMidY(self.bounds);
    if (![self pointInside:point withEvent:nil] || (dx == 0 && dy == 0)) return;
    CGFloat angle = atan2(dy, dx);
    if (self.select) self.select(angle < 0 ? angle + 2 * M_PI : angle, point);
}
@end
