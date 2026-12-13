#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

/// Keep patterns and out-of-sRGB colors in the vector rendering path.
static inline BOOL JHMarkerColorsSupportRaster(NSArray *colors) {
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

/// Map the mask's 256 coverage levels to premultiplied colors in the canvas color space.
static inline NSData *JHMarkerPaletteWithFormat(NSArray *colors, CGColorSpaceRef rgb, BOOL applyColorOpacity,
                                                CGBitmapInfo format) {
    NSMutableData *palette = [NSMutableData dataWithLength:colors.count * 256 * sizeof(uint32_t)];
    uint32_t *entries = palette.mutableBytes;
    for (NSUInteger i = 0; i < colors.count; i++) {
        CGContextRef row = CGBitmapContextCreate(entries + i * 256, 256, 1, 8, 256 * 4, rgb,
                                                 format);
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

/// Build an RGBA table for existing stamps and marker masks.
static inline NSData *JHMarkerPalette(NSArray *colors, CGColorSpaceRef rgb, BOOL applyColorOpacity) {
    return JHMarkerPaletteWithFormat(colors, rgb, applyColorOpacity, kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
}

/// Blend premultiplied pixels with source-over, processing a color channel in each halfword.
static inline uint32_t JHMarkerBlendPixel(uint32_t front, uint32_t back, uint8_t alpha) {
    uint32_t inverseAlpha = 255 - alpha;
    uint32_t lo = (back & 0x00ff00ff) * inverseAlpha + 0x00800080;
    uint32_t hi = ((back >> 8) & 0x00ff00ff) * inverseAlpha + 0x00800080;
    lo += (lo >> 8) & 0x00ff00ff;
    hi += (hi >> 8) & 0x00ff00ff;
    return front + ((lo >> 8) & 0x00ff00ff) + (hi & 0xff00ff00);
}

/// Share the foreground color across a run of interior pixels while preserving per-pixel rounding.
static inline void JHMarkerBlendSolidRow(uint32_t *destination, size_t count, uint32_t front, uint8_t alpha) {
    if (alpha == 128) {
        // Multiplying a channel by 127/255 and rounding gives the same result as halving it and rounding down.
        for (size_t i = 0; i < count; i++) {
            uint32_t half = (destination[i] & 0xfefefefeu) >> 1;
            destination[i] = front + half;
        }
        return;
    }
    if (alpha == 255) {
        for (size_t i = 0; i < count; i++) destination[i] = front;
        return;
    }
    typedef uint32_t JHMarkerPixels __attribute__((ext_vector_type(4)));
    const JHMarkerPixels color = (JHMarkerPixels)front;
    const JHMarkerPixels inverse = (JHMarkerPixels)(255u - alpha);
    size_t i = 0;
    for (; count - i >= 4; i += 4) {
        JHMarkerPixels back;
        __builtin_memcpy(&back, destination + i, sizeof(back));
        JHMarkerPixels lo = (back & 0x00ff00ffu) * inverse + 0x00800080u;
        JHMarkerPixels hi = ((back >> 8) & 0x00ff00ffu) * inverse + 0x00800080u;
        lo += (lo >> 8) & 0x00ff00ffu;
        hi += (hi >> 8) & 0x00ff00ffu;
        JHMarkerPixels blended = color + ((lo >> 8) & 0x00ff00ffu) + (hi & 0xff00ff00u);
        __builtin_memcpy(destination + i, &blended, sizeof(blended));
    }
    for (; i < count; i++) destination[i] = JHMarkerBlendPixel(front, destination[i], alpha);
}
