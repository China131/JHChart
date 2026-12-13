//
//  JHScatterChart.m
//  JHChartDemo
//
//  Created by Jian Hao on 2016/12/22.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHScatterChart.h"
#import "JHStatisticsInternal.h"
#import "JHChartRenderingInternal.h"
#import "JHMarkerPixels.h"

static const NSUInteger JHDenseScatterPointCount = 128;
static const NSUInteger JHScatterCoverageThreshold = 1024;
static const CGFloat JHScatterCoverageLimit = 64 * 1024;
static const CGFloat JHScatterCoverageInsetPixels = 2;
static const NSUInteger JHScatterRasterThreshold = 2048;
static const NSUInteger JHScatterSmallMarkerRasterThreshold = 8192;
static const NSUInteger JHScatterUncachedRasterThreshold = 8192;
static const NSUInteger JHScatterRasterSampleCount = 2048;
static const NSUInteger JHScatterSubpixels = 4096;
static const NSUInteger JHScatterMaxRasterPixels = 2000000;
static const NSUInteger JHScatterMaxDirectRasterPixels = 6000000;
static const NSUInteger JHScatterStampBudget = 8 * 1024 * 1024;
static const NSUInteger JHScatterStampCanvasExtent = 132;
static const CGFloat JHScatterIntegralMaxRadius = 64;
enum { JHScatterMaxBands = 6, JHScatterWorkBins = 256 };
static const CGFloat JHScatterParallelWorkPixels = 4000000;

typedef struct {
    CGRect bounds;
    NSUInteger colorIndex;
    NSUInteger sourceIndex;
} JHScatterDot;

/// Walk backward through points to discard fully covered points while preserving their antialiased edges.
static uint8_t *JHScatterVisibleDots(const JHScatterDot *dots, NSUInteger count, NSArray *colors, CGRect clip, CGFloat scale) {
    if (count < JHScatterCoverageThreshold || CGRectIsEmpty(clip) || CGRectIsInfinite(clip)) return NULL;
    CGFloat tile = MAX(2 / scale, ceil(2 * sqrt(clip.size.width * clip.size.height / JHScatterCoverageLimit)) / 2);
    CGFloat inset = JHScatterCoverageInsetPixels / scale;
    CGFloat columns = ceil(clip.size.width / tile), rows = ceil(clip.size.height / tile);
    if (!(columns * rows > 0 && columns * rows <= JHScatterCoverageLimit)) return NULL;
    NSUInteger stride = (NSUInteger)columns;
    NSUInteger rowCount = (NSUInteger)rows;

    uint8_t *opaque = calloc(colors.count, sizeof(uint8_t));
    if (!opaque) return NULL;
    for (NSUInteger i = 0; i < colors.count; i++) {
        CGColorRef color = (__bridge CGColorRef)colors[i];
        opaque[i] = CGColorGetAlpha(color) == 1 && !CGColorGetPattern(color);
    }
    CGFloat minDiameter = 2 * inset + tile * M_SQRT2;
    BOOL canCoverTile = NO;
    for (NSUInteger i = 0; i < count; i++) {
        if (dots[i].bounds.size.width >= minDiameter && opaque[dots[i].colorIndex]) {
            canCoverTile = YES;
            break;
        }
    }
    if (!canCoverTile) {
        free(opaque);
        return NULL;
    }

    uint8_t *covered = calloc(stride * rowCount, sizeof(uint8_t));
    uint8_t *visible = calloc(count, sizeof(uint8_t));
    if (!covered || !visible) {
        free(opaque);
        free(covered);
        free(visible);
        return NULL;
    }

    const CGFloat left = CGRectGetMinX(clip), top = CGRectGetMinY(clip);
    for (NSUInteger i = count; i > 0;) {
        JHScatterDot dot = dots[--i];
        CGRect hit = CGRectIntersection(clip, dot.bounds);
        if (CGRectIsEmpty(hit)) continue;
        NSUInteger x0 = (NSUInteger)floor((CGRectGetMinX(hit) - left) / tile);
        NSUInteger x1 = MIN(stride, (NSUInteger)ceil((CGRectGetMaxX(hit) - left) / tile));
        NSUInteger y0 = (NSUInteger)floor((CGRectGetMinY(hit) - top) / tile);
        NSUInteger y1 = MIN(rowCount, (NSUInteger)ceil((CGRectGetMaxY(hit) - top) / tile));
        for (NSUInteger y = y0; y < y1; y++) {
            if (memchr(covered + y * stride + x0, 0, x1 - x0)) {
                visible[i] = 1;
                break;
            }
        }
        CGFloat radius = dot.bounds.size.width / 2 - inset;
        if (!visible[i] || !opaque[dot.colorIndex] || radius <= 0) continue;

        CGFloat cx = CGRectGetMidX(dot.bounds) - left, cy = CGRectGetMidY(dot.bounds) - top;
        for (NSUInteger y = y0; y < y1; y++) {
            // A grid cell is fully covered only when both horizontal sides lie inside the circle.
            CGFloat dy = MAX(fabs(y * tile - cy), fabs((y + 1) * tile - cy));
            if (dy >= radius) continue;
            CGFloat dx = sqrt(radius * radius - dy * dy);
            NSUInteger first = (NSUInteger)MAX(0, ceil((cx - dx) / tile));
            NSUInteger end = (NSUInteger)MAX(0, MIN(columns, floor((cx + dx) / tile)));
            if (end > first) memset(covered + y * stride + first, 1, end - first);
        }
    }
    free(opaque);
    free(covered);
    return visible;
}

typedef struct { NSUInteger width, height; } JHScatterStampSize;

@interface JHScatterStampCache : NSObject
@property (nonatomic, copy) NSArray *colors;
@property (nonatomic, strong) id colorSpace;
@property (nonatomic, strong) NSCache<NSNumber *, NSData *> *images;
@property (nonatomic, copy) NSData *palette;
@property (nonatomic, copy) NSData *discPalette;
@property (nonatomic, strong) id discColorSpace;
@property (nonatomic) BOOL alphaOnly;
@property (nonatomic, strong) id stampCanvas;
@end

@implementation JHScatterStampCache
/// Keep marker bitmaps within a fixed memory budget so the system can reclaim them under memory pressure.
- (instancetype)init {
    if ((self = [super init])) {
        _images = [NSCache new];
        _images.totalCostLimit = JHScatterStampBudget;
    }
    return self;
}
@end

/// Key circles by device-pixel diameter and subpixel offset so integral translations can reuse the bitmap.
static uint64_t JHScatterStampKey(JHScatterDot dot, CGRect area, CGFloat scale, NSInteger *left, NSInteger *bottom) {
    CGFloat diameterPixels = dot.bounds.size.width * scale;
    if (!(diameterPixels > 0 && diameterPixels < 128)) return 0;
    CGFloat x = (CGRectGetMinX(dot.bounds) - CGRectGetMinX(area)) * scale;
    CGFloat y = (CGRectGetMinY(dot.bounds) - CGRectGetMinY(area)) * scale;
    int64_t px = llround(x * JHScatterSubpixels);
    int64_t py = llround(y * JHScatterSubpixels);
    uint64_t subX = (uint64_t)px & (JHScatterSubpixels - 1);
    uint64_t subY = (uint64_t)py & (JHScatterSubpixels - 1);
    uint64_t diameter = llround(diameterPixels * JHScatterSubpixels);
    *left = (NSInteger)((px - (int64_t)subX) / (int64_t)JHScatterSubpixels) - 1;
    *bottom = (NSInteger)((py - (int64_t)subY) / (int64_t)JHScatterSubpixels) - 1;
    return (uint64_t)dot.colorIndex << 44 | diameter << 24 | subX << 12 | subY;
}

/// Reuse one small canvas to cache markers of different diameters.
static CGContextRef JHScatterCreateStampCanvas(CGColorSpaceRef rgb, BOOL alphaOnly) {
    CGBitmapInfo format = alphaOnly ? (CGBitmapInfo)kCGImageAlphaOnly : kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast;
    return CGBitmapContextCreate(NULL, JHScatterStampCanvasExtent, JHScatterStampCanvasExtent, 8, 0,
                                 alphaOnly ? NULL : rgb, format);
}

/// Use Quartz to generate premultiplied markers or coverage masks with the original antialiased edges.
static NSData *JHScatterMakeStamp(uint64_t key, CGColorRef color, CGContextRef bitmap, BOOL alphaOnly) {
    CGFloat diameter = ((key >> 24) & 0xfffff) / (CGFloat)JHScatterSubpixels;
    CGFloat dx = ((key >> 12) & 0xfff) / (CGFloat)JHScatterSubpixels;
    CGFloat dy = (key & 0xfff) / (CGFloat)JHScatterSubpixels;
    JHScatterStampSize size = {ceil(diameter + dx) + 2, ceil(diameter + dy) + 2};
    NSUInteger bytesPerRow = size.width * (alphaOnly ? 1 : 4);
    NSMutableData *image = [NSMutableData dataWithLength:sizeof(size) + bytesPerRow * size.height];
    uint8_t *bytes = image.mutableBytes;
    memcpy(bytes, &size, sizeof(size));
    CGContextClearRect(bitmap, CGRectMake(0, 0, size.width, size.height));
    if (alphaOnly) CGContextSetGrayFillColor(bitmap, 0, CGColorGetAlpha(color));
    else CGContextSetFillColorWithColor(bitmap, color);
    CGContextFillEllipseInRect(bitmap, CGRectMake(dx + 1, dy + 1, diameter, diameter));
    NSUInteger canvasStride = CGBitmapContextGetBytesPerRow(bitmap);
    const uint8_t *source = (const uint8_t *)CGBitmapContextGetData(bitmap) +
                            (JHScatterStampCanvasExtent - size.height) * canvasStride;
    uint8_t *target = bytes + sizeof(size);
    for (NSUInteger row = 0; row < size.height; row++) {
        memcpy(target + row * bytesPerRow, source + row * canvasStride, bytesPerRow);
    }
    return image;
}

/// Blend premultiplied pixels in source order to preserve translucency.
static void JHScatterBlendRow(uint32_t *restrict destination, const uint32_t *restrict source, NSUInteger count) {
    for (NSUInteger i = 0; i < count; i++) {
        destination[i] = JHMarkerBlendPixel(source[i], destination[i], ((const uint8_t *)&source[i])[3]);
    }
}

/// Reuse high-resolution circles as single-channel masks to reduce cache and eviction cost.
static void JHScatterBlendMaskRow(uint32_t *restrict destination, const uint8_t *restrict source,
                                  const uint32_t *palette, NSUInteger count) {
    for (NSUInteger i = 0; i < count; i++) {
        uint8_t alpha = source[i];
        destination[i] = JHMarkerBlendPixel(palette[alpha], destination[i], alpha);
    }
}

/// Build a bitmap cache only for data with enough repeated shapes.
static BOOL JHScatterHasRepeatedStamps(const JHScatterDot *dots, NSUInteger count, const uint8_t *visible,
                                       CGRect area, CGFloat scale) {
    NSMutableSet<NSNumber *> *keys = [NSMutableSet setWithCapacity:JHScatterRasterSampleCount];
    NSUInteger repeat = 0;
    for (NSUInteger i = 0; i < JHScatterRasterSampleCount; i++) {
        NSUInteger index = i * count / JHScatterRasterSampleCount;
        if (visible ? !visible[index] : !CGRectIntersectsRect(area, dots[index].bounds)) continue;
        NSInteger left, bottom;
        uint64_t key = JHScatterStampKey(dots[index], area, scale, &left, &bottom);
        if (!key) continue;
        NSNumber *entry = @(key);
        if ([keys containsObject:entry] && ++repeat >= JHScatterRasterSampleCount / 4) return YES;
        [keys addObject:entry];
    }
    return NO;
}

/// Integrate the unit circle area to find pixel coverage without inverse trigonometry at every edge pixel.
enum { JHScatterIntegralIntervals = 8192 };
static CGFloat JHScatterUnitIntegral[JHScatterIntegralIntervals + 1];

/// Build the integral table lazily when drawing continuous coordinates.
static void JHScatterPrepareIntegral(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSUInteger i = 0; i <= JHScatterIntegralIntervals; i++) {
            CGFloat x = i / (CGFloat)JHScatterIntegralIntervals;
            JHScatterUnitIntegral[i] = (x * sqrt(1 - x * x) + asin(x)) / 2;
        }
    });
}

/// Scale the unit-circle integral to the actual radius for inputs from zero to that radius.
static inline CGFloat JHScatterCirclePrimitive(CGFloat x, CGFloat radius) {
    CGFloat position = x / radius * JHScatterIntegralIntervals;
    NSUInteger index = MIN(JHScatterIntegralIntervals - 1, (NSUInteger)position);
    CGFloat first = JHScatterUnitIntegral[index];
    CGFloat next = JHScatterUnitIntegral[index + 1];
    return radius * radius * (first + (next - first) * (position - index));
}

typedef struct {
    CGFloat radius, nearY, height, inner, outer, offset, complete;
} JHCircularStrip;

/// Find the fully and partially covered spans of a row, reflecting across the center for symmetry.
static inline JHCircularStrip JHScatterCircularStrip(CGFloat nearY, CGFloat farY, CGFloat radius) {
    CGFloat inner = sqrt(MAX(0, radius * radius - farY * farY));
    CGFloat outer = sqrt(MAX(0, radius * radius - nearY * nearY));
    CGFloat offset = inner * farY - JHScatterCirclePrimitive(inner, radius);
    CGFloat complete = offset + JHScatterCirclePrimitive(outer, radius) - nearY * outer;
    return (JHCircularStrip){radius, nearY, farY - nearY, inner, outer, offset, complete};
}

/// Integrate from the circle center to X. The difference at a pixel's two boundaries gives its covered area.
static inline CGFloat JHScatterStripArea(JHCircularStrip strip, CGFloat x) {
    CGFloat distance = fabs(x);
    if (distance <= strip.inner) return x * strip.height;
    CGFloat area = distance >= strip.outer ? strip.complete :
        strip.offset + JHScatterCirclePrimitive(distance, strip.radius) - strip.nearY * distance;
    return copysign(area, x);
}

/// Blend each circle-edge pixel by its actual coverage.
static void JHScatterBlendDiscEdge(uint32_t *restrict destination, NSInteger first, NSInteger end,
                                  CGFloat center, JHCircularStrip strip, const JHCircularStrip *other,
                                  const uint32_t *palette) {
    if (first >= end) return;
    CGFloat x = first - center;
    CGFloat previous = JHScatterStripArea(strip, x);
    if (other) previous += JHScatterStripArea(*other, x);
    for (NSInteger i = first; i < end; i++) {
        x = i + 1 - center;
        CGFloat next = JHScatterStripArea(strip, x);
        if (other) next += JHScatterStripArea(*other, x);
        uint8_t coverage = lrint(MAX(0, MIN(1, next - previous)) * 255);
        if (coverage) {
            uint32_t front = palette[coverage];
            destination[i] = JHMarkerBlendPixel(front, destination[i], ((const uint8_t *)&front)[3]);
        }
        previous = next;
    }
}

/// Blend fully covered runs together and calculate antialiasing coverage only at the circle edge.
static void JHScatterBlendDisc(uint32_t *pixels, NSUInteger width, NSInteger bandStart, NSInteger bandEnd, CGPoint center,
                               CGFloat radius, const uint32_t *palette) {
    NSInteger firstRow = MAX(bandStart, (NSInteger)floor(center.y - radius));
    NSInteger lastRow = MIN(bandEnd, (NSInteger)ceil(center.y + radius));
    uint32_t solid = palette[255];
    uint8_t alpha = ((const uint8_t *)&solid)[3];
    for (NSInteger row = firstRow; row < lastRow; row++) {
        CGFloat low = row - center.y, high = low + 1;
        BOOL crossesCenter = low < 0 && high > 0;
        CGFloat nearY = crossesCenter ? 0 : MIN(fabs(low), fabs(high));
        CGFloat farY = MIN(radius, MAX(fabs(low), fabs(high)));
        JHCircularStrip strip = JHScatterCircularStrip(nearY, farY, radius);
        JHCircularStrip remainder;
        const JHCircularStrip *other = NULL;
        if (crossesCenter) {
            remainder = JHScatterCircularStrip(0, MIN(radius, MIN(-low, high)), radius);
            other = &remainder;
        }
        NSInteger first = MAX(0, (NSInteger)floor(center.x - strip.outer));
        NSInteger last = MIN((NSInteger)width, (NSInteger)ceil(center.x + strip.outer));
        if (last <= first) continue;
        NSInteger left = MIN(last, MAX(first, (NSInteger)ceil(center.x - strip.inner)));
        NSInteger right = MIN(last, MAX(left, (NSInteger)floor(center.x + strip.inner)));
        uint32_t *destination = pixels + row * width;
        JHScatterBlendDiscEdge(destination, first, left, center.x, strip, other, palette);
        JHMarkerBlendSolidRow(destination + left, right - left, solid, alpha);
        JHScatterBlendDiscEdge(destination, right, last, center.x, strip, other, palette);
    }
}

typedef struct {
    NSUInteger count;
    NSUInteger edges[JHScatterMaxBands + 1];
} JHScatterBands;

/// Partition dense rows by estimated blend work to keep the middle rows from taking most of the rendering time.
static void JHScatterBalanceBands(const JHScatterDot *dots, NSUInteger count, const uint8_t *visible,
                                  CGRect area, CGFloat scale, JHScatterBands *bands) {
    NSUInteger first = bands->edges[0], last = bands->edges[bands->count];
    NSUInteger rows = last - first;
    NSUInteger step = (rows + JHScatterWorkBins - 1) / JHScatterWorkBins;
    NSUInteger bins = (rows + step - 1) / step;
    CGFloat work[JHScatterWorkBins + 1] = {0};
    for (NSUInteger i = 0; i < count; i++) {
        CGRect bounds = dots[i].bounds;
        if (visible ? !visible[i] : !CGRectIntersectsRect(area, bounds)) continue;
        CGFloat low = floor((CGRectGetMinY(bounds) - area.origin.y) * scale);
        CGFloat high = ceil((CGRectGetMaxY(bounds) - area.origin.y) * scale);
        NSUInteger start = (NSUInteger)MAX(first, low) - first;
        NSUInteger end = (NSUInteger)MIN(last, high) - first;
        CGFloat diameter = bounds.size.width * scale;
        // A marker's estimated work per row is proportional to its pixel diameter.
        work[start / step] += diameter;
        work[(end + step - 1) / step] -= diameter;
    }
    CGFloat rowWork = 0, total = 0;
    for (NSUInteger i = 0; i < bins; i++) {
        rowWork += work[i];
        total += rowWork * MIN(step, rows - i * step);
        work[i] = total;
    }
    NSUInteger bin = 0;
    for (NSUInteger i = 1; i < bands->count; i++) {
        CGFloat target = total * i / bands->count;
        while (bin + 1 < bins && work[bin] < target) bin++;
        CGFloat previous = bin ? work[bin - 1] : 0;
        CGFloat mass = work[bin] - previous;
        CGFloat offset = mass > 0 ? (target - previous) / mass * MIN(step, rows - bin * step) : 0;
        NSUInteger split = first + bin * step + (NSUInteger)round(MAX(0, offset));
        bands->edges[i] = MIN(last - (bands->count - i), MAX(bands->edges[i - 1] + 1, split));
    }
}

/// Partition only expensive draws and assign concentrated points according to the rows they actually cover.
static JHScatterBands JHScatterChooseBands(const JHScatterDot *dots, NSUInteger count, const uint8_t *visible,
                                           CGRect area, CGFloat scale, NSUInteger height) {
    JHScatterBands serial = {1, {0, height}};
    NSUInteger workers = MIN(JHScatterMaxBands, NSProcessInfo.processInfo.activeProcessorCount);
    if (workers < 2) return serial;
    // Skip small-radius cases before scanning the data again, since they are inexpensive to render.
    NSUInteger samples = MIN(64, count);
    CGFloat sampledPixels = 0;
    for (NSUInteger i = 0; i < samples; i++) {
        CGFloat diameter = dots[i * count / samples].bounds.size.width * scale;
        sampledPixels += diameter * diameter;
    }
    // Many small circles spend more time antialiasing the perimeter per covered pixel.
    CGFloat diameter = sqrt(sampledPixels / samples);
    CGFloat threshold = MIN(JHScatterParallelWorkPixels, MAX(300000, 16000 * diameter));
    if (sampledPixels * count < threshold * samples / 2) return serial;
    CGFloat top = CGRectGetMaxY(area), bottom = CGRectGetMinY(area);
    CGFloat estimatedPixels = 0;
    for (NSUInteger i = 0; i < count; i++) {
        CGRect bounds = dots[i].bounds;
        if (visible ? !visible[i] : !CGRectIntersectsRect(area, bounds)) continue;
        CGFloat diameter = bounds.size.width * scale;
        // Blend Quartz fallback circles and analytically rasterized circles in order on the same thread.
        if (diameter > 2 * JHScatterIntegralMaxRadius) return serial;
        estimatedPixels += diameter * diameter;
        top = MIN(top, CGRectGetMinY(bounds));
        bottom = MAX(bottom, CGRectGetMaxY(bounds));
    }
    if (estimatedPixels < threshold) return serial;
    // Use extra partitions only for very dense, wide viewports to keep parallel overhead low in ordinary charts.
    if (estimatedPixels < 3 * threshold) workers = MIN(workers, 3u);
    NSUInteger first = (NSUInteger)MAX(0, floor((top - area.origin.y) * scale));
    NSUInteger last = (NSUInteger)MIN(height, ceil((bottom - area.origin.y) * scale));
    if (last <= first || last - first < workers) return serial;
    JHScatterBands bands = {.count = workers};
    NSUInteger rows = last - first;
    for (NSUInteger i = 0; i <= workers; i++) bands.edges[i] = first + rows * i / workers;
    // Varying radii can produce very different row workloads even when points cover the entire viewport.
    JHScatterBalanceBands(dots, count, visible, area, scale, &bands);
    return bands;
}

/// Each partition writes only its own pixel rows and draws intersecting circles in source order.
static void JHScatterDrawDiscBand(const JHScatterDot *dots, NSUInteger count, const uint8_t *visible,
                                 uint32_t *pixels, const uint32_t *palette, CGRect area, CGFloat scale,
                                 NSUInteger width, NSInteger first, NSInteger last,
                                 CGContextRef bitmap, NSArray *colors) {
    CGRect clip = CGRectMake(area.origin.x, area.origin.y + first / scale, area.size.width, (last - first) / scale);
    for (NSUInteger i = 0; i < count; i++) {
        JHScatterDot dot = dots[i];
        if (visible && !visible[i]) continue;
        if ((!visible || !bitmap) && !CGRectIntersectsRect(clip, dot.bounds)) continue;
        const uint32_t *color = palette + dot.colorIndex * 256;
        if (((const uint8_t *)&color[255])[3] == 0) continue;
        CGFloat radius = dot.bounds.size.width * scale / 2;
        if (radius > JHScatterIntegralMaxRadius) {
            if (bitmap) {
                CGContextSetFillColorWithColor(bitmap, (__bridge CGColorRef)colors[dot.colorIndex]);
                CGContextFillEllipseInRect(bitmap, dot.bounds);
            }
        } else if (radius > 0) {
            CGPoint center = CGPointMake((CGRectGetMidX(dot.bounds) - area.origin.x) * scale,
                                         (CGRectGetMidY(dot.bounds) - area.origin.y) * scale);
            JHScatterBlendDisc(pixels, width, first, last, center, radius, color);
        }
    }
}

/// Draw continuous coordinates in source order on one canvas without allocating a separate mask for each circle.
static CGImageRef JHScatterCreateDiscImage(const JHScatterDot *dots, NSUInteger count, const uint8_t *visible,
                                          JHScatterStampCache *cache, CGColorSpaceRef rgb, CGRect area, CGFloat scale,
                                          NSUInteger width, NSUInteger height) {
    JHScatterPrepareIntegral();
    CGBitmapInfo format = kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst;
    if (!cache.discPalette || !CFEqual((__bridge CFTypeRef)cache.discColorSpace, rgb)) {
        cache.discPalette = JHMarkerPaletteWithFormat(cache.colors, rgb, YES, format);
        cache.discColorSpace = (__bridge id)rgb;
    }
    NSData *palette = cache.discPalette;
    if (!palette) return NULL;
    // Match the display's premultiplied BGRA layout and keep the existing alpha byte at offset three.
    CGContextRef bitmap = CGBitmapContextCreate(NULL, width, height, 8, width * 4, rgb, format);
    if (!bitmap) return NULL;
    CGContextTranslateCTM(bitmap, 0, height);
    CGContextScaleCTM(bitmap, scale, -scale);
    CGContextTranslateCTM(bitmap, -area.origin.x, -area.origin.y);
    uint32_t *pixels = CGBitmapContextGetData(bitmap);
    const uint32_t *entries = palette.bytes;
    JHScatterBands bands = JHScatterChooseBands(dots, count, visible, area, scale, height);
    if (bands.count == 1) {
        JHScatterDrawDiscBand(dots, count, visible, pixels, entries, area, scale, width,
                              bands.edges[0], bands.edges[1], bitmap, cache.colors);
    } else {
        dispatch_apply(bands.count, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t index) {
            JHScatterDrawDiscBand(dots, count, visible, pixels, entries, area, scale, width,
                                  bands.edges[index], bands.edges[index + 1], NULL, nil);
        });
    }
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    return image;
}

/// Choose compositing based on remaining point count and projected coverage. A few large bubbles can warrant a bitmap.
static BOOL JHScatterShouldRasterUncached(const JHScatterDot *dots, NSUInteger count, const uint8_t *visible,
                                         CGRect clip, CGFloat scale) {
    if (count >= JHScatterUncachedRasterThreshold) {
        if (!visible) return YES;
        NSUInteger remaining = JHScatterUncachedRasterThreshold;
        for (NSUInteger i = 0; i < count; i++) {
            if (visible[i] && --remaining == 0) return YES;
        }
    }
    NSUInteger samples = MIN(64, count);
    CGFloat sampledArea = 0;
    for (NSUInteger sample = 0; sample < samples; sample++) {
        NSUInteger i = sample * count / samples;
        if (visible && !visible[i]) continue;
        CGRect hit = CGRectIntersection(clip, dots[i].bounds);
        if (!CGRectIsEmpty(hit)) sampledArea += hit.size.width * hit.size.height * scale * scale;
    }
    return sampledArea * count >= samples * JHScatterParallelWorkPixels;
}

/// Blend markers onto a device-pixel-aligned canvas and reuse masks at repeated positions.
static CGImageRef JHScatterRenderCachedDots(const JHScatterDot *dots, NSUInteger count, const uint8_t *visible,
                                            JHScatterStampCache *cache, CGRect clip, CGAffineTransform transform,
                                            CGColorSpaceRef rgb, BOOL forContents, CGRect *drawnArea) {
    CGFloat scale = fabs(transform.a);
    if (count < JHScatterRasterThreshold || !cache || scale < 1 || fabs(transform.d) != scale ||
        transform.b || transform.c || CGRectIsEmpty(clip) || CGRectIsInfinite(clip)) return NULL;
    if (!rgb || CGColorSpaceGetModel(rgb) != kCGColorSpaceModelRGB) return NULL;

    CGFloat phaseX = copysign(1, transform.a) * transform.tx;
    CGFloat phaseY = copysign(1, transform.d) * transform.ty;
    CGFloat minX = floor(CGRectGetMinX(clip) * scale + phaseX);
    CGFloat minY = floor(CGRectGetMinY(clip) * scale + phaseY);
    CGFloat widthPixels = ceil(CGRectGetMaxX(clip) * scale + phaseX) - minX;
    CGFloat heightPixels = ceil(CGRectGetMaxY(clip) * scale + phaseY) - minY;
    CGFloat pixelCount = widthPixels * heightPixels;
    NSUInteger limit = forContents ? JHScatterMaxDirectRasterPixels : JHScatterMaxRasterPixels;
    if (!(pixelCount > 0 && pixelCount <= limit)) return NULL;
    NSUInteger width = (NSUInteger)widthPixels, height = (NSUInteger)heightPixels;
    CGRect area = CGRectMake((minX - phaseX) / scale, (minY - phaseY) / scale, width / scale, height / scale);
    BOOL largeCanvas = pixelCount > JHScatterMaxRasterPixels;
    BOOL repeated = !largeCanvas && JHScatterHasRepeatedStamps(dots, count, visible, area, scale);
    if (!repeated) {
        if (!forContents || (!largeCanvas && !JHScatterShouldRasterUncached(dots, count, visible, area, scale)) ||
            !JHMarkerColorsSupportRaster(cache.colors)) return NULL;
        CGImageRef image = JHScatterCreateDiscImage(dots, count, visible, cache, rgb, area, scale, width, height);
        if (image) *drawnArea = area;
        return image;
    }
    BOOL alphaOnly = scale > 2;
    if (!cache.colorSpace || !CFEqual((__bridge CFTypeRef)cache.colorSpace, rgb) || cache.alphaOnly != alphaOnly) {
        [cache.images removeAllObjects];
        cache.colorSpace = (__bridge id)rgb;
        cache.alphaOnly = alphaOnly;
        cache.palette = alphaOnly ? JHMarkerPalette(cache.colors, rgb, NO) : nil;
        cache.stampCanvas = CFBridgingRelease(JHScatterCreateStampCanvas(rgb, alphaOnly));
    }
    if (!cache.stampCanvas || (alphaOnly && !cache.palette)) return NULL;
    const uint32_t *palette = cache.palette.bytes;
    CGContextRef stampCanvas = (__bridge CGContextRef)cache.stampCanvas;

    CGContextRef bitmap = CGBitmapContextCreate(NULL, width, height, 8, width * 4, rgb,
                                                 kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
    if (!bitmap) return NULL;
    if (forContents) CGContextTranslateCTM(bitmap, 0, height);
    CGContextScaleCTM(bitmap, scale, forContents ? -scale : scale);
    CGContextTranslateCTM(bitmap, -area.origin.x, -area.origin.y);
    uint32_t *pixels = CGBitmapContextGetData(bitmap);
    for (NSUInteger i = 0; i < count; i++) {
        JHScatterDot dot = dots[i];
        if (visible ? !visible[i] : !CGRectIntersectsRect(clip, dot.bounds)) continue;
        NSInteger left, bottom;
        uint64_t key = JHScatterStampKey(dot, area, scale, &left, &bottom);
        CGColorRef color = (__bridge CGColorRef)cache.colors[dot.colorIndex];
        NSNumber *cacheKey = key ? @(key) : nil;
        NSData *stamp = cacheKey ? [cache.images objectForKey:cacheKey] : nil;
        if (!stamp && cacheKey) {
            @autoreleasepool {
                stamp = JHScatterMakeStamp(key, color, stampCanvas, alphaOnly);
                if (stamp) [cache.images setObject:stamp forKey:cacheKey cost:stamp.length];
            }
        }
        if (!stamp) {
            CGContextSetFillColorWithColor(bitmap, color);
            CGContextFillEllipseInRect(bitmap, dot.bounds);
            continue;
        }
        const JHScatterStampSize *size = stamp.bytes;
        NSInteger top = forContents ? bottom : (NSInteger)height - bottom - (NSInteger)size->height;
        NSInteger startX = MAX(0, left), startY = MAX(0, top);
        NSInteger endX = MIN((NSInteger)width, left + (NSInteger)size->width);
        NSInteger endY = MIN((NSInteger)height, top + (NSInteger)size->height);
        if (endX <= startX) continue;
        for (NSInteger y = startY; y < endY; y++) {
            NSInteger row = forContents ? (NSInteger)size->height - 1 - (y - top) : y - top;
            NSUInteger offset = row * size->width + startX - left;
            uint32_t *destination = pixels + y * width + startX;
            if (alphaOnly) {
                JHScatterBlendMaskRow(destination, (const uint8_t *)(size + 1) + offset, palette + dot.colorIndex * 256,
                                      endX - startX);
            } else {
                JHScatterBlendRow(destination, (const uint32_t *)(size + 1) + offset, endX - startX);
            }
        }
    }
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    *drawnArea = area;
    return image;
}

@interface JHScatterPointsLayer : CALayer
@property (nonatomic, strong) NSData *dots;
@property (nonatomic, copy) NSArray *colors;
@property (nonatomic) CGFloat maxRadius;
@property (nonatomic, strong) JHScatterStampCache *stampCache;
@property (nonatomic) BOOL triedRasterForDisplay;
@property (nonatomic, strong) UIBezierPath *marker;
@property (nonatomic) BOOL directDiscs;
@end

@implementation JHScatterPointsLayer

/// Present the composed bitmap directly during normal display to avoid an extra canvas copy.
- (void)display {
    CGFloat scale = self.contentsScale;
    CGRect area = self.bounds;
    if (_stampCache && CGPointEqualToPoint(area.origin, CGPointZero) &&
        floor(area.size.width * scale) == area.size.width * scale &&
        floor(area.size.height * scale) == area.size.height * scale) {
        CGColorSpaceRef rgb = NULL;
        if (@available(iOS 9.0, *)) {
            if (_directDiscs) rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        }
        if (!rgb) rgb = _stampCache.colorSpace ?
            CGColorSpaceRetain((__bridge CGColorSpaceRef)_stampCache.colorSpace) : CGColorSpaceCreateDeviceRGB();
        const JHScatterDot *dots = _dots.bytes;
        NSUInteger count = _dots.length / sizeof(JHScatterDot);
        uint8_t *visible = _maxRadius >= 4 ? JHScatterVisibleDots(dots, count, _colors, area, scale) : NULL;
        CGImageRef image = _directDiscs
            ? JHScatterCreateDiscImage(dots, count, visible, _stampCache, rgb, area, scale,
                                       area.size.width * scale, area.size.height * scale)
            : JHScatterRenderCachedDots(dots, count, visible, _stampCache, area,
                                        CGAffineTransformMakeScale(scale, scale), rgb, YES, &area);
        free(visible);
        CGColorSpaceRelease(rgb);
        if (image) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            self.contents = (__bridge id)image;
            [CATransaction commit];
            CGImageRelease(image);
            return;
        }
        _triedRasterForDisplay = YES;
    }
    [super display];
    _triedRasterForDisplay = NO;
}

/// Draw points on one canvas in data order, preserving overlap order and alpha.
- (void)drawInContext:(CGContextRef)context {
    const JHScatterDot *dots = _dots.bytes;
    NSUInteger count = _dots.length / sizeof(JHScatterDot);
    NSUInteger currentColor = NSNotFound;
    CGRect clip = CGContextGetClipBoundingBox(context);
    CGAffineTransform transform = CGContextGetCTM(context);
    CGFloat scale = MIN(fabs(transform.a), fabs(transform.d));
    BOOL axisAligned = transform.b == 0 && transform.c == 0;
    uint8_t *visible = !_marker && axisAligned && scale >= 1 && _maxRadius >= 4 ?
        JHScatterVisibleDots(dots, count, _colors, clip, scale) : NULL;
    if (_stampCache && !_triedRasterForDisplay && CGBitmapContextGetBitsPerComponent(context) == 8) {
        CGRect area = CGRectZero;
        CGImageRef image = JHScatterRenderCachedDots(dots, count, visible, _stampCache, clip, transform,
                                                    CGBitmapContextGetColorSpace(context), NO, &area);
        if (image) {
            CGContextSaveGState(context);
            CGContextSetInterpolationQuality(context, kCGInterpolationNone);
            CGContextDrawImage(context, area, image);
            CGContextRestoreGState(context);
            CGImageRelease(image);
            free(visible);
            return;
        }
    }
    for (NSUInteger i = 0; i < count; i++) {
        JHScatterDot dot = dots[i];
        if (visible ? !visible[i] : !CGRectIntersectsRect(clip, dot.bounds)) continue;
        if (dot.colorIndex != currentColor) {
            currentColor = dot.colorIndex;
            CGContextSetFillColorWithColor(context, (__bridge CGColorRef)_colors[currentColor]);
        }
        JHChartPaintMarker(context, _marker, dot.bounds);
    }
    free(visible);
}
@end

@interface JHScatterChart ()
@property (nonatomic) CGFloat minX;
@property (nonatomic) CGFloat maxX;
@property (nonatomic) CGFloat minY;
@property (nonatomic) CGFloat maxY;
@property (nonatomic) CGFloat plotWidth;
@property (nonatomic) CGFloat plotHeight;
@property (nonatomic) CGFloat bubbleInset;
@property (nonatomic) double maxBubbleSize;
@property (nonatomic, copy) NSArray *displayTicks;
@property (nonatomic, strong) CALayer *pointsLayer;
@property (nonatomic) CGRect renderedBounds;
@property (nonatomic) CGPoint renderedOrigin;
@property (nonatomic) BOOL hasRendered;
@property (nonatomic, copy) NSArray *renderedInputs;
@property (nonatomic, copy) NSArray *renderedTicks;
@property (nonatomic, copy) NSArray *renderedLevelValues;
@property (nonatomic, copy) NSArray<UIColor *> *renderedLevelColors;
@property (nonatomic, copy) NSArray<NSValue *> *renderedPoints;
@property (nonatomic, copy) NSArray<NSNumber *> *renderedBubbleSizes;
@property (nonatomic) CGFloat renderedRadius;
@property (nonatomic) BOOL fixedRadius;
@property (nonatomic) JHChartMarkerShape renderedShape;
@property (nonatomic) CGFloat renderedHoleRatio;
@property (nonatomic, strong) UIBezierPath *renderedMarker;
@property (nonatomic, strong) UIColor *renderedMarkerColor;
@property (nonatomic, strong) UIColor *renderedTrendlineColor;
@property (nonatomic) JHLinearFit fit;
@property (nonatomic, strong) JHScatterStampCache *stampCache;
@end

@implementation JHScatterChart

/// Keep decorated charts on UIKit's normal drawing path.
+ (Class)layerClass {
    return JHCanvasLayerClass(self, JHScatterChart.class);
}

/// Do not allocate an empty bitmap behind the layer-rendered marks.
- (BOOL)needsChartCanvas { return _showsAxes || _renderedTrendlineColor; }

/// Set the default scatter chart style.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureScatterDefaults];
    return self;
}

/// Restore the default radius and background color when decoding.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureScatterDefaults];
    return self;
}

/// Share styling between both initializers.
- (void)configureScatterDefaults {
    _fit = (JHLinearFit){NAN,NAN,NAN};
    _showsAxes = YES;
    _maxRadius = 15;
    self.backgroundColor = UIColor.whiteColor;
}

/// Derive the coordinate domain from numeric ticks and share their transform with the points.
- (void)updateScaleWithTicks:(NSArray *)ticks {
    _displayTicks = ticks;
    self.chartOrigin = CGPointMake(CGRectGetMinX(self.bounds) + self.contentInsets.left, CGRectGetMaxY(self.bounds) - self.contentInsets.bottom);
    _renderedOrigin = self.chartOrigin;
    _plotWidth = MAX(0, CGRectGetWidth(self.bounds) - self.contentInsets.left - self.contentInsets.right - 10);
    _plotHeight = MAX(0, CGRectGetHeight(self.bounds) - self.contentInsets.top - self.contentInsets.bottom - 10);
    _minX = [_displayTicks.firstObject doubleValue];
    _maxX = _minX;
    for (id tick in _displayTicks) {
        double x = [tick doubleValue];
        _minX = MIN(_minX, x);
        _maxX = MAX(_maxX, x);
    }
    if (_renderedBubbleSizes || _fixedRadius) {
        [self updateBubbleScale];
        return;
    }
    _minY = _bubbleInset = 0;
    CGFloat maximum = 0;
    for (NSValue *value in _renderedPoints) {
        CGPoint point = value.CGPointValue;
        if (isfinite(point.x) && isfinite(point.y)) maximum = MAX(maximum, point.y);
    }
    _maxY = maximum > 0 && maximum < 1 ? maximum : MAX(5, ceil(maximum / 5) * 5);
}

/// Read bubble area by source index and exclude missing or invalid areas from domain calculation.
- (double)bubbleSizeAtIndex:(NSUInteger)index {
    if (_fixedRadius) return 1;
    NSNumber *size = index < _renderedBubbleSizes.count ? _renderedBubbleSizes[index] : nil;
    double value = [size isKindOfClass:NSNumber.class] ? size.doubleValue : 0;
    return isfinite(value) && value > 0 ? value : 0;
}

/// Support signed bubble coordinates. Scale from valid data when X ticks are omitted and leave room for the largest circle.
- (void)updateBubbleScale {
    _minY = 0;
    _maxY = 0;
    _maxBubbleSize = 0;
    _bubbleInset = MIN(isfinite(_renderedRadius) ? MAX(0, _renderedRadius) : 0, MIN(_plotWidth, _plotHeight) / 3);
    CGFloat minimumX = INFINITY, maximumX = -INFINITY;
    NSUInteger count = _fixedRadius ? _renderedPoints.count : MIN(_renderedPoints.count, _renderedBubbleSizes.count);
    for (NSUInteger i = 0; i < count; i++) {
        CGPoint point = _renderedPoints[i].CGPointValue;
        double size = [self bubbleSizeAtIndex:i];
        if (!size || !isfinite(point.x) || !isfinite(point.y)) continue;
        minimumX = MIN(minimumX, point.x);
        maximumX = MAX(maximumX, point.x);
        _minY = MIN(_minY, point.y);
        _maxY = MAX(_maxY, point.y);
        _maxBubbleSize = MAX(_maxBubbleSize, size);
    }
    if (_minY == _maxY) _maxY = 1;
    if (!_displayTicks.count && _maxBubbleSize > 0) {
        _minX = minimumX;
        _maxX = maximumX;
        NSMutableArray *ticks = [NSMutableArray array];
        NSUInteger tickCount = minimumX < maximumX ? 5 : 1;
        for (NSUInteger i = 0; i < tickCount; i++) {
            CGFloat fraction = i / 4.0;
            [ticks addObject:@(minimumX * (1 - fraction) + maximumX * fraction)];
        }
        _displayTicks = ticks;
    }
}

/// Interpolate over finite bounds, scaling opposite extremes before subtracting when needed.
static CGFloat JHScatterFraction(CGFloat value, CGFloat minimum, CGFloat maximum) {
    CGFloat width = maximum - minimum;
    if (isfinite(width)) return (value - minimum) / width;
    return (value / 2 - minimum / 2) / (maximum / 2 - minimum / 2);
}

/// Put a single X tick at the origin and preserve proportional placement across a range.
- (CGFloat)xForValue:(double)value {
    CGFloat span = _plotWidth - _bubbleInset * 2;
    if (_maxX <= _minX) return _renderedOrigin.x + (_renderedBubbleSizes || _fixedRadius ? _plotWidth / 2 : 0);
    return _renderedOrigin.x + _bubbleInset + JHScatterFraction(value, _minX, _maxX) * span;
}

/// Normalize bubbles and their ticks to the same available height.
- (CGFloat)yForFraction:(CGFloat)fraction {
    return _renderedOrigin.y - _bubbleInset - (_plotHeight - _bubbleInset * 2) * fraction;
}

/// Choose the color from the Y interval, defaulting to blue when it has no configured color.
- (UIColor *)colorForValue:(CGFloat)value {
    NSUInteger index = [self levelIndexForValue:value];
    return index < _renderedLevelColors.count ? _renderedLevelColors[index] : _renderedMarkerColor;
}

/// Return the original level index, using the default color when levels are disabled.
- (NSUInteger)levelIndexForValue:(CGFloat)value {
    if (!_renderedLevelColors.count) return NSNotFound;
    NSUInteger index = 0;
    while (index < _renderedLevelValues.count && value > [_renderedLevelValues[index] doubleValue]) index++;
    return index;
}

/// Remove only layers owned by the scatter chart.
- (void)clearChartContent {
    [super clearChartContent];
    _hasRendered = NO;
    _renderedInputs = nil;
    _renderedTrendlineColor = nil;
    _fit = (JHLinearFit){NAN,NAN,NAN};
    _renderedTicks = nil;
    _renderedLevelValues = nil;
    _renderedLevelColors = nil;
    _renderedPoints = nil;
    _renderedBubbleSizes = nil;
    _renderedMarker = nil;
    _renderedMarkerColor = nil;
    _fixedRadius = NO;
    [_pointsLayer removeFromSuperlayer];
    _pointsLayer = nil;
    _stampCache = nil;
    _displayTicks = nil;
    [self setNeedsDisplay];
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw axes and ticks in the same domain, formatting decimals with significant digits.
- (void)drawChartContentInRect:(CGRect)rect {
    if (!_hasRendered) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGPoint origin = _renderedOrigin;
    if (_renderedTrendlineColor && isfinite(_fit.slope) && isfinite(_fit.intercept) && _maxX > _minX) {
        double first = fma(_minX, _fit.slope, _fit.intercept);
        double last = fma(_maxX, _fit.slope, _fit.intercept);
        CGFloat a = [self yForFraction:JHScatterFraction(first, _minY, _maxY)];
        CGFloat b = [self yForFraction:JHScatterFraction(last, _minY, _maxY)];
        if (isfinite(a) && isfinite(b)) {
            CGContextSaveGState(context);
            CGContextClipToRect(context, CGRectMake(origin.x,origin.y-_plotHeight,_plotWidth,_plotHeight));
            [_renderedTrendlineColor setStroke];
            CGContextSetLineWidth(context, 2);
            CGContextMoveToPoint(context, [self xForValue:_minX], a);
            CGContextAddLineToPoint(context, [self xForValue:_maxX], b);
            CGContextStrokePath(context);
            CGContextRestoreGState(context);
        }
    }
    if (!_showsAxes) return;
    [self drawLineWithContext:context andStarPoint:origin andEndPoint:CGPointMake(origin.x, CGRectGetMinY(self.bounds) + self.contentInsets.top)
             andIsDottedLine:NO andColor:self.xAndYLineColor];
    [self drawLineWithContext:context andStarPoint:origin
                  andEndPoint:CGPointMake(CGRectGetMaxX(self.bounds) - self.contentInsets.right, origin.y)
             andIsDottedLine:NO andColor:self.xAndYLineColor];

    for (NSUInteger i = 0; i <= 6; i++) {
        CGFloat fraction = i / 6.0;
        CGPoint point = CGPointMake(origin.x, [self yForFraction:fraction]);
        [self drawLineWithContext:context andStarPoint:point andEndPoint:CGPointMake(point.x - 3, point.y)
                 andIsDottedLine:NO andColor:self.xAndYLineColor];
        CGFloat value = _minY * (1 - fraction) + _maxY * fraction;
        // Remove interpolation error at internal zero ticks while retaining fractional domain endpoints.
        if (i > 0 && i < 6 && fabs(value) <= MAX(fabs(_minY), fabs(_maxY)) * DBL_EPSILON) value = 0;
        NSString *format = _renderedBubbleSizes || _maxY < 1 ? @"%.3g" : @"%.1f";
        NSString *text = [NSString stringWithFormat:format, value];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
        [self drawText:text andContext:context atPoint:CGPointMake(point.x - size.width - 3, point.y - size.height / 2)
             WithColor:self.xAndYLineColor andFontSize:self.yDescTextFontSize];
    }

    NSArray *ticks = _displayTicks;
    [self drawHorizontalTicks:ticks origin:origin width:_plotWidth labelOffset:5 position:^CGFloat(NSUInteger index) {
        return [self xForValue:[ticks[index] doubleValue]];
    } context:context];
}

/// Return the submitted slope independently of the viewport.
- (double)trendlineSlope { return _fit.slope; }
/// Return the predicted value at x = 0.
- (double)trendlineIntercept { return _fit.intercept; }
/// Constant series do not have a defined coefficient of determination.
- (double)trendlineRSquared { return _fit.correlation * _fit.correlation; }

/// Snapshot the point data and its encoding once, before any size-dependent projection.
- (void)submitChartContent {
    _renderedPoints = [_valueDataArray copy] ?: @[];
    _renderedBubbleSizes = [_bubbleSizeArray copy];
    _fixedRadius = !_renderedBubbleSizes && isfinite(_markerRadius) && _markerRadius > 0;
    _renderedRadius = _fixedRadius ? _markerRadius : _maxRadius;
    _renderedShape = _markerShape;
    _renderedHoleRatio = _markerHoleRatio;
    _renderedMarker = JHChartMarkerTemplate(_renderedShape, _renderedHoleRatio);
    _renderedMarkerColor = _markerColor ?: UIColor.blueColor;
    _renderedTrendlineColor = _trendlineColor;
    _renderedTicks = [[NSArray alloc] initWithArray:_xLineDataArray ?: @[] copyItems:YES];
    _renderedLevelColors = _levelEnable ? ([_levelColorArray copy] ?: @[]) : @[];
    _renderedLevelValues = _levelEnable ? [[NSArray alloc] initWithArray:_levelValueArray ?: @[] copyItems:YES] : @[];
    [self renderPoints];
    [self presentChartContent:_pointsLayer != nil];
}

/// Update coordinates, ticks, and marker layers for the current size.
- (void)renderPoints {
    NSArray *inputs = [self pointRenderingInputs];
    CGPoint axisOrigin = CGPointMake(CGRectGetMinX(self.bounds) + self.contentInsets.left, CGRectGetMaxY(self.bounds) - self.contentInsets.bottom);
    if (_hasRendered && CGPointEqualToPoint(self.chartOrigin, axisOrigin) && [_renderedInputs isEqualToArray:inputs]) return;

    [_pointsLayer removeFromSuperlayer];
    _pointsLayer = nil;
    _hasRendered = YES;
    _renderedInputs = inputs;
    [self clearDataSelection];
    _renderedBounds = self.bounds;
    [self updateScaleWithTicks:_renderedTicks];
    _fit = (JHLinearFit){NAN,NAN,NAN};
    if (_renderedTrendlineColor && _displayTicks.count) {
        _fit = JHFitPairs(_renderedPoints.count, ^BOOL(NSUInteger i, double *x, double *y) {
            CGPoint point = self->_renderedPoints[i].CGPointValue;
            if (CGRectIsNull([self dotBoundsForPoint:point index:i])) return NO;
            *x = point.x;
            *y = point.y;
            return YES;
        });
    }
    [self setNeedsDisplay];
    if (_displayTicks.count && _renderedPoints.count >= JHDenseScatterPointCount && !CGRectIsEmpty(self.bounds)) {
        [self drawDensePoints];
        return;
    }
    _stampCache = nil;
    if (!_displayTicks.count) return;

    for (NSUInteger i = 0; i < _renderedPoints.count; i++) {
        CGPoint point = _renderedPoints[i].CGPointValue;
        CGRect dotBounds = [self dotBoundsForPoint:point index:i];
        if (CGRectIsNull(dotBounds)) continue;
        if (!_pointsLayer) {
            _pointsLayer = [CALayer layer];
            [self.layer addSublayer:_pointsLayer];
        }
        CAShapeLayer *dot = [CAShapeLayer layer];
        JHChartSetMarker(dot, _renderedMarker, dotBounds);
        dot.fillColor = [self colorForValue:point.y].CGColor;
        [_pointsLayer addSublayer:dot];
    }
}

/// Reuse the existing canvas when the submitted data and projection are unchanged.
- (NSArray *)pointRenderingInputs {
    return @[[NSValue valueWithCGRect:self.bounds], [NSValue valueWithUIEdgeInsets:self.contentInsets],
             @(self.contentScaleFactor), @(_renderedRadius), @(_fixedRadius), @(_showsAxes),
             @(_renderedShape), @(_renderedHoleRatio), _renderedMarkerColor,
             @[@(self.xDescTextFontSize), @(self.yDescTextFontSize), self.xAndYLineColor ?: NSNull.null],
             _renderedPoints, _renderedTicks, _renderedLevelValues, _renderedLevelColors,
             _renderedBubbleSizes ?: NSNull.null, _renderedTrendlineColor ?: NSNull.null, self.traitCollection];
}

/// Update the point canvas and ticks together when Auto Layout changes the size.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_hasRendered && !CGRectEqualToRect(_renderedBounds, self.bounds)) [self renderPoints];
}

/// Resolve the original marker colors again when the appearance changes.
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (@available(iOS 13.0, *)) {
        if (_hasRendered && [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous])
            [self renderPoints];
    }
}

/// Share the transform and radius calculation between sparse and dense rendering.
- (CGRect)dotBoundsForPoint:(CGPoint)point index:(NSUInteger)index {
    if (!isfinite(point.x) || !isfinite(point.y)) return CGRectNull;
    CGFloat fraction = JHScatterFraction(point.y, _minY, _maxY);
    CGFloat radius;
    if (_fixedRadius) {
        radius = _bubbleInset;
    } else if (_renderedBubbleSizes) {
        double size = [self bubbleSizeAtIndex:index];
        if (!size) return CGRectNull;
        radius = sqrt(size / _maxBubbleSize) * _bubbleInset;
    } else {
        if (point.y <= 0) return CGRectNull;
        radius = fraction * MAX(0, _renderedRadius);
    }
    CGPoint center = CGPointMake([self xForValue:point.x], [self yForFraction:fraction]);
    if (!isfinite(center.x) || !isfinite(center.y) || !isfinite(radius) || radius <= 0) return CGRectNull;
    return CGRectMake(center.x - radius, center.y - radius, 2 * radius, 2 * radius);
}

/// Use a single layer and compact coordinate storage for dense scatter plots.
- (void)drawDensePoints {
    NSMutableArray *colors = [NSMutableArray array];
    for (UIColor *color in _renderedLevelColors) [colors addObject:(__bridge id)color.CGColor];
    NSUInteger defaultIndex = colors.count;
    [colors addObject:(__bridge id)_renderedMarkerColor.CGColor];
    NSMutableData *dots = [NSMutableData dataWithLength:_renderedPoints.count * sizeof(JHScatterDot)];
    JHScatterDot *records = dots.mutableBytes;
    NSUInteger count = 0;
    for (NSUInteger i = 0; i < _renderedPoints.count; i++) {
        CGPoint point = _renderedPoints[i].CGPointValue;
        CGRect bounds = [self dotBoundsForPoint:point index:i];
        if (CGRectIsNull(bounds)) continue;
        records[count++] = (JHScatterDot){bounds, MIN(defaultIndex, [self levelIndexForValue:point.y]), i};
    }
    dots.length = count * sizeof(JHScatterDot);
    if (!count) {
        _stampCache = nil;
        return;
    }
    BOOL translucent = NO, usesPattern = NO;
    for (id entry in colors) {
        CGColorRef color = (__bridge CGColorRef)entry;
        CGFloat alpha = CGColorGetAlpha(color);
        translucent |= alpha > 0 && alpha < 1;
        usesPattern |= CGColorGetPattern(color) != NULL;
    }
    NSUInteger rasterThreshold = _renderedRadius < 4 ? JHScatterSmallMarkerRasterThreshold : JHScatterRasterThreshold;
    BOOL solid = !_renderedMarker.usesEvenOddFillRule && !translucent && !usesPattern && colors.count == 1;
    // Simple polygons cost fewer path elements than cubic circles. Hollow markers require per-point filling.
    if (_fixedRadius && solid && count < (_renderedMarker ? 2048 : 512)) {
        _stampCache = nil;
        CGMutablePathRef path = CGPathCreateMutable();
        const JHScatterDot *marks = dots.bytes;
        for (NSUInteger i = 0; i < count; i++) JHChartAppendMarker(path, _renderedMarker, marks[i].bounds);
        CAShapeLayer *shape = [CAShapeLayer layer];
        shape.path = path;
        CGPathRelease(path);
        shape.fillColor = (__bridge CGColorRef)colors.firstObject;
        _pointsLayer = shape;
        [self.layer addSublayer:shape];
        return;
    }
    CGFloat scale = self.contentScaleFactor;
    CGFloat pixels = self.bounds.size.width * self.bounds.size.height * scale * scale;
    // Opaque bubble series use the same exact center and radius calculation as fixed circles.
    BOOL directDiscs = count >= 512 && (_fixedRadius || _renderedBubbleSizes) && solid && !_renderedMarker &&
                       _renderedRadius * scale <= JHScatterIntegralMaxRadius &&
                      pixels > 0 && pixels <= JHScatterMaxDirectRasterPixels && JHMarkerColorsSupportRaster(colors);
    if (directDiscs || (!_renderedMarker && count >= rasterThreshold && translucent && !usesPattern && colors.count <= 128)) {
        if (![_stampCache.colors isEqualToArray:colors]) {
            _stampCache = [JHScatterStampCache new];
            _stampCache.colors = colors;
        }
    } else {
        _stampCache = nil;
    }
    JHScatterPointsLayer *layer = [JHScatterPointsLayer layer];
    layer.frame = self.bounds;
    layer.bounds = self.bounds;
    layer.contentsScale = self.contentScaleFactor;
    layer.colors = colors;
    layer.dots = dots;
    layer.maxRadius = _renderedRadius;
    layer.marker = _renderedMarker;
    layer.directDiscs = directDiscs;
    layer.stampCache = _stampCache;
    _pointsLayer = layer;
    [self.layer addSublayer:layer];
    [layer setNeedsDisplay];
}
/// Hit-test the nearest rendered marker, preferring the last drawn point when markers overlap.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    if (!_pointsLayer || !CGRectContainsPoint(self.bounds, point)) return nil;
    NSUInteger selected = NSNotFound;
    CGFloat bestDistance = INFINITY;
    JHScatterPointsLayer *denseLayer = [_pointsLayer isKindOfClass:JHScatterPointsLayer.class] ? (id)_pointsLayer : nil;
    NSData *geometry = denseLayer.dots;
    const JHScatterDot *dots = geometry.bytes;
    NSUInteger count = dots ? geometry.length / sizeof(*dots) : _renderedPoints.count;
    for (NSUInteger i = 0; i < count; i++) {
        CGRect bounds = dots ? dots[i].bounds : [self dotBoundsForPoint:_renderedPoints[i].CGPointValue index:i];
        if (CGRectIsNull(bounds)) continue;
        CGFloat dx = point.x - CGRectGetMidX(bounds), dy = point.y - CGRectGetMidY(bounds);
        CGFloat limit = MIN(bestDistance, MAX(7, bounds.size.width / 2));
        if (fabs(dx) > limit || fabs(dy) > limit) continue;
        CGFloat distance = hypot(dx, dy);
        if (_renderedShape == JHChartMarkerShapeSquare) distance = MAX(fabs(dx), fabs(dy));
        if (distance <= limit) {
            selected = dots ? dots[i].sourceIndex : i;
            bestDistance = distance;
        }
    }
    if (selected == NSNotFound) return nil;
    CGPoint raw = _renderedPoints[selected].CGPointValue;
    NSMutableDictionary *readings = [@{@"X":@(raw.x), @"Y":@(raw.y)} mutableCopy];
    if (_renderedBubbleSizes) readings[@"Size"] = @([self bubbleSizeAtIndex:selected]);
    return [[JHChartDataSelection alloc] initWithIndex:selected secondaryIndex:NSNotFound
        title:[@(selected + 1) stringValue] readings:readings];
}

/// Project by original point index for both vector markers and rasterized density layers.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    if (!_pointsLayer) return;
    [layout enumerateRange:NSMakeRange(0,_renderedPoints.count) usingBlock:^(NSUInteger i) {
        CGPoint raw = self->_renderedPoints[i].CGPointValue;
        CGRect frame = [self dotBoundsForPoint:raw index:i];
        if (!CGRectIsNull(frame)) [layout addIndex:i secondary:NSNotFound point:JHOverlayCenter(frame) frame:frame value:raw.y];
    }];
}
@end
