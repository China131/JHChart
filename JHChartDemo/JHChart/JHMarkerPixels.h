#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

/// 图案和超出 sRGB 范围的颜色须由矢量绘制保留。
static BOOL JHMarkerColorsSupportRaster(NSArray *colors) {
    if (colors.count > 128) return NO;
    for (id entry in colors) {
        CGColorRef color = (__bridge CGColorRef)entry;
        if (CGColorGetPattern(color)) return NO;
        CGColorSpaceRef space = CGColorGetColorSpace(color);
        if (@available(iOS 10, *)) {
            if (CGColorSpaceIsWideGamutRGB(space)) {
                CFStringRef name = CGColorSpaceCopyName(space);
                BOOL extendedSRGB = name && CFEqual(name, kCGColorSpaceExtendedSRGB);
                if (name) CFRelease(name);
                if (!extendedSRGB) return NO;
            }
        }
        const CGFloat *components = CGColorGetComponents(color);
        for (NSUInteger i = 0; i < CGColorGetNumberOfComponents(color); i++) {
            if (!(components[i] >= 0 && components[i] <= 1)) return NO;
        }
    }
    return YES;
}

/// 将遮罩的 256 档覆盖率映射到画布色域中的预乘颜色。
static NSData *JHMarkerPalette(NSArray *colors, CGColorSpaceRef rgb, BOOL applyColorOpacity) {
    NSMutableData *palette = [NSMutableData dataWithLength:colors.count * 256 * sizeof(uint32_t)];
    uint32_t *entries = palette.mutableBytes;
    for (NSUInteger i = 0; i < colors.count; i++) {
        CGContextRef row = CGBitmapContextCreate(entries + i * 256, 256, 1, 8, 256 * 4, rgb,
                                                 kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
        if (!row) return nil;
        CGContextSetShouldAntialias(row, NO);
        CGColorRef source = (__bridge CGColorRef)colors[i];
        CGFloat opacity = applyColorOpacity ? CGColorGetAlpha(source) : 1;
        for (NSUInteger coverage = 0; coverage < 256; coverage++) {
            CGColorRef color = CGColorCreateCopyWithAlpha(source, opacity * coverage / 255.0);
            CGContextSetFillColorWithColor(row, color);
            CGContextFillRect(row, CGRectMake(coverage, 0, 1, 1));
            CGColorRelease(color);
        }
        CGContextRelease(row);
    }
    return palette;
}

/// 对预乘像素做 source-over 混合，每个半字各计算一个色道。
static inline uint32_t JHMarkerBlendPixel(uint32_t front, uint32_t back, uint8_t alpha) {
    uint32_t inverseAlpha = 255 - alpha;
    uint32_t lo = (back & 0x00ff00ff) * inverseAlpha + 0x00800080;
    uint32_t hi = ((back >> 8) & 0x00ff00ff) * inverseAlpha + 0x00800080;
    lo += (lo >> 8) & 0x00ff00ff;
    hi += (hi >> 8) & 0x00ff00ff;
    return front + ((lo >> 8) & 0x00ff00ff) + (hi & 0xff00ff00);
}
