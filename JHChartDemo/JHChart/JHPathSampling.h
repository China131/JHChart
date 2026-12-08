#pragma once

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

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
