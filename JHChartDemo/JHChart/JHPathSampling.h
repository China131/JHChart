#pragma once

#import <UIKit/UIKit.h>

/// 仅在采样比物理像素更密时压缩描边几何。
static inline BOOL JHPathShouldSample(NSUInteger count, CGFloat width, CGFloat scale) {
    return count >= 512 && count > fabs(width) * scale;
}

/// 每两个物理像素保留首、尾、峰、谷。调用方按原始索引读取，保持采样顺序。
static inline void JHPathKeepColumnExtrema(const CGPoint *points, NSUInteger first, NSUInteger end,
                                          CGFloat scale, uint8_t *keep) {
    const CGFloat origin = points[first].x;
    while (first < end) {
        CGFloat column = floor((points[first].x - origin) * scale / 2);
        NSUInteger min = first, max = first, next = first + 1;
        while (next < end && floor((points[next].x - origin) * scale / 2) == column) {
            if (points[next].y < points[min].y) min = next;
            if (points[next].y > points[max].y) max = next;
            next++;
        }
        keep[first] = keep[min] = keep[max] = keep[next - 1] = 1;
        first = next;
    }
}

/// 陡而窄的曲线段用折线近似，横向误差小于半个物理像素，保留原始端点。
static inline void JHPathAppendSegment(UIBezierPath *path, CGPoint start, CGPoint end, BOOL curved, CGFloat scale) {
    CGFloat dx = end.x - start.x;
    CGFloat width = fabs(dx) * scale;
    if (!curved || !(width >= 2)) {
        [path addLineToPoint:end];
        return;
    }
    CGFloat dy = end.y - start.y;
    if (width <= 5.8 && fabs(dy) > 4 * fabs(dx)) {
        if (width >= 3.4) {
            // 三次曲线在 t = 1/4、1/2、3/4 时的归一化坐标。
            [path addLineToPoint:CGPointMake(start.x + dx * 0.296875, start.y + dy * 0.15625)];
            [path addLineToPoint:CGPointMake(start.x + dx * 0.5, start.y + dy * 0.5)];
            [path addLineToPoint:CGPointMake(start.x + dx * 0.703125, start.y + dy * 0.84375)];
        }
        [path addLineToPoint:end];
        return;
    }
    CGFloat midpoint = (start.x + end.x) / 2;
    [path addCurveToPoint:end controlPoint1:CGPointMake(midpoint, start.y) controlPoint2:CGPointMake(midpoint, end.y)];
}
