//
//  JHLineChart.m
//  JHChartDemo
//
//  Created by Jian Hao on 16/4/10.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHLineChart.h"
#import "JHChartRenderingInternal.h"
#import "JHChartAccessibilityInternal.h"
#import "JHMarkerPixels.h"
#import "JHPathSampling.h"
#define kXandYSpaceForSuperView 20.0
static const NSUInteger JHDenseLineMarkerCount = 64;
static const NSUInteger JHLineMarkerCanvasThreshold = 512;
static const NSUInteger JHLineMarkerRasterThreshold = 2048;
static const CGFloat JHLineMarkerMaxTilePixels = 2000000;
static const CGFloat JHLineMarkerMaxTotalPixels = 6000000;
static const CGFloat JHLineMarkerRadius = 2.5;
static const NSUInteger JHLineMarkerPhases = 64;
static const CGFloat JHMinimumAnnotationSpacing = 6;
static const CGFloat JHMinimumTickSpacing = 2;
static const double JHMinimumViewportSpan = 0.000001;

/// Accept NSNull for missing data while preserving conversion of numbers and numeric strings.
static double JHLineSampleValue(id sample) {
    return sample == NSNull.null ? NAN : [sample doubleValue];
}

typedef struct {
    double positiveBase, negativeBase, top, amount;
} JHLineStackedValue;

typedef struct {
    CGFloat positiveY, negativeY;
    double amount;
} JHLineStackedBase;

/// Interpolate the zero crossing on a sign change and close each area against its own baseline.
static CGPoint JHLineStackedCrossing(const CGPoint *points, const JHLineStackedBase *bases,
                                    NSUInteger left, BOOL negative) {
    NSUInteger right = left + 1;
    double first = fabs(bases[left].amount), second = fabs(bases[right].amount);
    double scale = MAX(first, second);
    double t = (first / scale) / (first / scale + second / scale);
    CGFloat firstY = negative ? bases[left].negativeY : bases[left].positiveY;
    CGFloat secondY = negative ? bases[right].negativeY : bases[right].positiveY;
    return CGPointMake(points[left].x + (points[right].x - points[left].x) * t, firstY + (secondY - firstY) * t);
}

/// Keep step transitions at the same X coordinate when the fill path is traversed in reverse.
static CGFloat JHLineStepX(CGFloat start, CGFloat end, JHLineChartStepMode mode) {
    if (mode == JHLineChartStepModeCenter) return start + (end - start) / 2;
    return mode == JHLineChartStepModeAfter ? MAX(start, end) : MIN(start, end);
}

/// Compute a circular marker's bounds from its original point.
static CGRect JHLineMarkerRect(CGPoint center, CGFloat radius) {
    return CGRectMake(center.x - radius, center.y - radius, radius * 2, radius * 2);
}

/// Store points as contiguous CGPoints so strokes, markers, and labels share the same coordinates.
static NSUInteger JHLinePointCount(NSData *points) {
    return points.length / sizeof(CGPoint);
}

/// Split at gaps and sign changes in stacked data before choosing points to render.
static void JHLineKeepPathPoints(NSData *points, NSData *bases, CGFloat scale, NSMutableData *selection) {
    const CGPoint *coordinates = points.bytes;
    const JHLineStackedBase *baseline = bases.bytes;
    NSUInteger count = JHLinePointCount(points);
    uint8_t *keep = selection.mutableBytes;
    for (NSUInteger i = 0; i < count;) {
        if (!isfinite(coordinates[i].y)) {
            i++;
            continue;
        }
        NSUInteger first = i++;
        BOOL negative = baseline && baseline[first].amount < 0;
        while (i < count && isfinite(coordinates[i].y) && (!baseline || (baseline[i].amount < 0) == negative)) i++;
        JHPathKeepColumnExtrema(coordinates, first, i, scale, keep);
    }
}

/// Cache the strictly increasing tick prefix and skip the first tick when it represents the baseline.
static NSData *JHLineTickMagnitudes(NSArray *ticks, double minimum) {
    NSUInteger start = ticks.count && [ticks.firstObject doubleValue] == minimum ? 1 : 0;
    NSMutableData *data = [NSMutableData dataWithLength:(ticks.count - start) * sizeof(double)];
    double *magnitudes = data.mutableBytes;
    double previous = minimum;
    for (NSUInteger i = start; i < ticks.count; i++) {
        double next = fabs([ticks[i] doubleValue]);
        if (!isfinite(next) || next <= previous) {
            // Interpolate within the valid prefix while a terminator prevents extrapolation across invalid ticks.
            magnitudes[i - start] = NAN;
            data.length = (i - start + 1) * sizeof(double);
            break;
        }
        magnitudes[i - start] = previous = next;
    }
    return data;
}

/// Binary-search for the tick interval and interpolate. Beyond the valid ticks, extrapolate from the last interval.
static CGFloat JHLineProjectedHeight(double value, double minimum, CGFloat spacing,
                                     const double *magnitudes, NSUInteger count) {
    double magnitude = minimum > 0 ? MAX(minimum, value) : fabs(value);
    if (!count) return 0;
    BOOL truncated = isnan(magnitudes[count - 1]);
    if (truncated) count--;
    if (!count || (truncated && magnitude > magnitudes[count - 1])) return 0;
    NSUInteger first = 0, last = count - 1;
    while (first < last) {
        NSUInteger middle = first + (last - first) / 2;
        if (magnitude > magnitudes[middle]) first = middle + 1;
        else last = middle;
    }
    double previous = first ? magnitudes[first - 1] : minimum;
    CGFloat height = (first + (magnitude - previous) / (magnitudes[first] - previous)) * spacing;
    return value < 0 ? -height : height;
}

/// Project a single value outside the series loop.
static CGFloat JHLineHeightForValue(double value, double minimum, CGFloat spacing, NSData *ticks) {
    return JHLineProjectedHeight(value, minimum, spacing, ticks.bytes, ticks.length / sizeof(double));
}

/// Copy the container once. Dates and numbers are immutable, while an edited label or numeric
/// string must not move a previously submitted chart when it is resized.
static NSArray *JHLineSnapshot(NSArray *input) {
    if (!input.count) return @[];
    Class mutableString = NSMutableString.class;
    for (id value in input) {
        if ([value isKindOfClass:mutableString]) return [[NSArray alloc] initWithArray:input copyItems:YES];
    }
    return [input copy];
}

@interface JHLineMarkerCache : NSObject
@property (nonatomic, copy, readonly) NSArray *colors;
@property (nonatomic, readonly) CGFloat scale;
@property (nonatomic, readonly) NSUInteger stampSize;
@property (nonatomic, strong, readonly) NSMutableData *stamps;
@property (nonatomic, strong, readonly) NSMutableData *ready;
@property (nonatomic, strong, readonly) NSData *palette;
@property (nonatomic, strong, readonly) id scratch;
@property (nonatomic, strong, readonly) id colorSpace;
- (instancetype)initWithColors:(NSArray *)colors scale:(CGFloat)scale;
@end

@implementation JHLineMarkerCache
/// Use a fixed marker radius and reuse masks by device-pixel phase across series.
- (instancetype)initWithColors:(NSArray *)colors scale:(CGFloat)scale {
    if (!(self = [super init])) return nil;
    _colors = [colors copy];
    _scale = scale;
    _stampSize = ceil(JHLineMarkerRadius * 2 * scale) + 3;
    NSUInteger phases = JHLineMarkerPhases * JHLineMarkerPhases;
    _stamps = [NSMutableData dataWithLength:phases * _stampSize * _stampSize];
    _ready = [NSMutableData dataWithLength:phases];
    CGContextRef scratch = CGBitmapContextCreate(NULL, _stampSize, _stampSize, 8, 0, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    if (!scratch) return nil;
    CGContextTranslateCTM(scratch, 0, _stampSize);
    CGContextScaleCTM(scratch, 1, -1);
    CGContextSetGrayFillColor(scratch, 0, 1);
    _scratch = CFBridgingRelease(scratch);
    _colorSpace = CFBridgingRelease(CGColorSpaceCreateDeviceRGB());
    _palette = JHMarkerPalette(colors, (__bridge CGColorSpaceRef)_colorSpace, YES);
    return _palette ? self : nil;
}
@end

/// Skip clear pixels, overwrite opaque pixels, and blend the remaining pixels in the original order.
static void JHLineBlendMarkerRow(uint32_t *restrict target, const uint8_t *restrict mask,
                                 const uint32_t *palette, NSUInteger count) {
    for (NSUInteger i = 0; i < count; i++) {
        uint8_t coverage = mask[i];
        if (!coverage) continue;
        uint32_t front = palette[coverage];
        uint8_t alpha = ((const uint8_t *)&front)[3];
        target[i] = alpha == 255 ? front : JHMarkerBlendPixel(front, target[i], alpha);
    }
}

/// Composite markers individually using Quartz circle masks cached at 1/64-device-pixel offsets.
static CF_RETURNS_RETAINED CGImageRef JHLineRenderMarkers(JHLineMarkerCache *cache, NSArray<NSData *> *series, CGRect area) {
    CGFloat scale = cache.scale;
    NSUInteger width = (NSUInteger)(area.size.width * scale), height = (NSUInteger)(area.size.height * scale);
    CGContextRef bitmap = CGBitmapContextCreate(NULL, width, height, 8, width * 4,
                                                 (__bridge CGColorSpaceRef)cache.colorSpace,
                                                 kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
    if (!bitmap) return NULL;
    uint32_t *pixels = CGBitmapContextGetData(bitmap);
    uint8_t *stamps = cache.stamps.mutableBytes, *ready = cache.ready.mutableBytes;
    const uint32_t *palette = cache.palette.bytes;
    NSUInteger size = cache.stampSize, stampLength = size * size;
    NSUInteger phases = JHLineMarkerPhases;
    CGContextRef scratch = (__bridge CGContextRef)cache.scratch;
    const uint8_t *scratchPixels = CGBitmapContextGetData(scratch);
    NSUInteger scratchStride = CGBitmapContextGetBytesPerRow(scratch);
    CGFloat diameter = JHLineMarkerRadius * scale * 2;
    for (NSUInteger m = 0; m < series.count; m++) {
        NSData *data = series[m];
        NSUInteger count = JHLinePointCount(data);
        const CGPoint *points = data.bytes;
        const uint32_t *color = palette + m * 256;
        for (NSUInteger i = 0; i < count; i++) {
            CGPoint point = points[i];
            CGFloat x = (point.x - area.origin.x - JHLineMarkerRadius) * scale;
            CGFloat y = (point.y - area.origin.y - JHLineMarkerRadius) * scale;
            if (!(x > -diameter && x < width && y > -diameter && y < height)) continue;
            NSInteger ix = llround(x * phases), iy = llround(y * phases);
            NSUInteger subX = (NSUInteger)ix & (phases - 1), subY = (NSUInteger)iy & (phases - 1);
            NSInteger left = (ix - (NSInteger)subX) / (NSInteger)phases - 1;
            NSInteger top = (iy - (NSInteger)subY) / (NSInteger)phases - 1;
            NSUInteger index = subY * phases + subX;
            uint8_t *stamp = stamps + index * stampLength;
            if (!ready[index]) {
                CGContextClearRect(scratch, CGRectMake(0, 0, size, size));
                CGContextFillEllipseInRect(scratch, CGRectMake(1 + subX / (CGFloat)phases,
                                                              1 + subY / (CGFloat)phases, diameter, diameter));
                for (NSUInteger row = 0; row < size; row++) {
                    memcpy(stamp + row * size, scratchPixels + row * scratchStride, size);
                }
                ready[index] = 1;
            }
            NSInteger firstX = MAX(left, 0), lastX = MIN(left + (NSInteger)size, (NSInteger)width);
            NSInteger firstY = MAX(top, 0), lastY = MIN(top + (NSInteger)size, (NSInteger)height);
            for (NSInteger row = firstY; row < lastY; row++) {
                const uint8_t *mask = stamp + (row - top) * size + firstX - left;
                uint32_t *target = pixels + row * width + firstX;
                JHLineBlendMarkerRow(target, mask, color, (NSUInteger)(lastX - firstX));
            }
        }
    }
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    return image;
}

@interface JHLineMarkerLayer : CALayer
@property (nonatomic, strong) UIBezierPath *marker;
@property (nonatomic) CGFloat radius;
@property (nonatomic, copy) NSArray<NSData *> *series;
@property (nonatomic, copy) NSArray *colors;
@property (nonatomic, strong) JHLineMarkerCache *markerCache;
@end

@implementation JHLineMarkerLayer
/// Submit the composed bitmap with the same point order and layer bounds used for vector drawing.
- (void)display {
    if (_markerCache) {
        CGImageRef image = JHLineRenderMarkers(_markerCache, _series, self.bounds);
        if (image) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            self.contents = (__bridge id)image;
            [CATransaction commit];
            CGImageRelease(image);
            return;
        }
    }
    [super display];
}

/// Draw in original series and point order so translucent markers still blend individually.
- (void)drawInContext:(CGContextRef)context {
    CGRect clip = CGContextGetClipBoundingBox(context);
    for (NSUInteger i = 0; i < _series.count; i++) {
        CGContextSetFillColorWithColor(context, (__bridge CGColorRef)_colors[i]);
        NSData *series = _series[i];
        const CGPoint *coordinates = series.bytes;
        NSUInteger count = JHLinePointCount(series);
        for (NSUInteger j = 0; j < count; j++) {
            CGPoint point = coordinates[j];
            if (!isfinite(point.y)) continue;
            CGRect marker = JHLineMarkerRect(point, _radius);
            if (CGRectIntersectsRect(clip, marker)) JHChartPaintMarker(context, _marker, marker);
        }
    }
}
@end

enum { JHLineViewportBlockSize = 16 };
typedef struct {
    NSUInteger lowest, highest;
    BOOL hasGap;
} JHLineViewportBlock;

@interface JHLineChart (Grid)
- (void)drawGridInContext:(CGContextRef)context;
- (NSArray *)gridInputs;
- (BOOL)canRetainGridPaths;
@end

/// Keep the grid underneath all data series, with its own transparent backing surface.
@interface JHLineGridLayer : CALayer
@property (nonatomic, weak) JHLineChart *chart;
@property (nonatomic, copy) NSArray *inputs;
@end

@implementation JHLineGridLayer
/// Reuse a committed grid only if every layout and appearance input still matches.
- (void)display {
    NSArray *inputs = [_chart gridInputs];
    if ((self.contents || self.sublayers.count) && [inputs isEqualToArray:_inputs]) return;
    _inputs = inputs;
    self.sublayers = nil;
    if (inputs && [_chart canRetainGridPaths]) {
        self.contents = nil;
        [_chart drawGridInContext:NULL];
    } else {
        [super display];
    }
}

/// Limit raster work to the label bounds when a compact chart is exported at a different scale.
- (void)addTitle:(NSString *)text frame:(CGRect)frame font:(UIFont *)font color:(UIColor *)color {
    if (CGRectIsEmpty(frame) || frame.size.height < font.lineHeight) return;
    CATextLayer *label = [CATextLayer layer];
    label.frame = frame;
    label.contentsScale = self.contentsScale;
    label.string = [[NSAttributedString alloc] initWithString:text
        attributes:@{NSFontAttributeName:font, NSForegroundColorAttributeName:color}];
    label.truncationMode = kCATruncationEnd;
    [self addSublayer:label];
}

/// Use the same tick positions and label collision rules as a normal chart draw.
- (void)drawInContext:(CGContextRef)context {
    UIGraphicsPushContext(context);
    [_chart drawGridInContext:context];
    UIGraphicsPopContext();
}
@end

@interface JHLineChart () <UIGestureRecognizerDelegate, JHChartSeriesVisibility>
@property (nonatomic, strong) JHLineGridLayer *gridLayer;

@property (assign, nonatomic)   CGFloat  xLength;
@property (assign , nonatomic)  CGFloat  yLength;
@property (assign , nonatomic)  CGFloat  perXLen ;
@property (nonatomic, strong) NSArray<NSData *> *pointSeries;
@property (nonatomic, strong) NSArray<NSData *> *stackedBases;
@property (nonatomic, strong) JHLineMarkerCache *markerCache;
@property (nonatomic, copy) NSArray *xLabels;
@property (nonatomic) BOOL hasExplicitXLabels;
@property (nonatomic, copy) NSArray *displayXOverrides;
@property (nonatomic, copy) NSArray *displayYTicks;
@property (nonatomic) NSUInteger leftSeriesCount;
@property (nonatomic, copy) NSArray *displaySeries;
@property (nonatomic, copy) NSArray *submittedLeftSeries;
@property (nonatomic, copy) NSArray *submittedRightSeries;
@property (nonatomic, strong) JHChartSeriesLegend *legendScroll;
@property (nonatomic, strong) NSMutableArray *streamX;
@property (nonatomic, strong) NSArray<NSMutableArray *> *streamSeries;
@property (nonatomic, strong) CALayer *rangeLayer;
@property (nonatomic) NSRange highlightedRange;
@property (nonatomic) double highlightStart, highlightEnd;
@property (nonatomic) NSUInteger rangeAnchor;
@property (nonatomic) NSUInteger firstDataIndex;
@property (nonatomic) NSUInteger leftXCount;
@property (nonatomic) NSUInteger renderGeneration;
@property (nonatomic) CGRect renderedBounds;
@property (nonatomic) CGFloat renderedScale;
@property (nonatomic) CGFloat renderedMarkerRadius;
@property (nonatomic, strong) UIBezierPath *renderedMarker;
@property (nonatomic) BOOL customYScale;
@property (nonatomic) BOOL drawingAxes;
@property (nonatomic) double viewportStart;
@property (nonatomic) double viewportEnd;
@property (nonatomic) BOOL viewportDirty;
@property (nonatomic) double gestureStart;
@property (nonatomic) double gestureEnd;
@property (nonatomic) double pinchAnchor;
@property (nonatomic, strong) NSData *continuousCoordinates;
@property (nonatomic, strong) NSArray<NSData *> *cachedViewportStacks;
@property (nonatomic, strong) CALayer *plotLayer;
@property (nonatomic, strong) NSArray<NSData *> *viewportRawValues;
@property (nonatomic, strong) NSArray<NSData *> *viewportBlocks;
@property (nonatomic, strong) NSData *viewportUpperTicks;
@property (nonatomic, strong) NSData *viewportOtherTicks;
@property (nonatomic) double viewportScaleMinimum;
@property (nonatomic) CGFloat viewportUpperSpacing;
@property (nonatomic) CGFloat viewportOtherSpacing;
@property (nonatomic) BOOL sampledViewport;
@property (nonatomic) NSInteger accessibilitySampleIndex;

@property (nonatomic, strong) CAShapeLayer *selectionGuide;
@property (nonatomic, strong) CATextLayer *selectionText;
@property (nonatomic, strong) NSArray<UIGestureRecognizer *> *lineGestures;
@property (assign , nonatomic) BOOL  isEndAnimation ;
@property (nonatomic,strong) NSMutableArray * layerArr;
@end

@interface JHLineChartGuide ()
@property (nonatomic) BOOL vertical;
@property (nonatomic) NSUInteger index;
@property (nonatomic) double value;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) UIColor *color;
@end

@implementation JHLineChartGuide
/// Keep the title and tint stable if the caller edits its source string.
- (instancetype)initWithTitle:(NSString *)title color:(UIColor *)color {
    if ((self = [super init])) {
        _title = [title copy];
        _color = color;
    }
    return self;
}

/// Project a raw measurement on the same Y scale as the left series.
+ (instancetype)horizontalAtValue:(double)value title:(NSString *)title color:(UIColor *)color {
    JHLineChartGuide *guide = [[self alloc] initWithTitle:title color:color];
    guide.value = value;
    return guide;
}

/// Follow a sample by original index even when the visible stroke is sampled.
+ (instancetype)verticalAtIndex:(NSUInteger)index title:(NSString *)title color:(UIColor *)color {
    JHLineChartGuide *guide = [[self alloc] initWithTitle:title color:color];
    guide.vertical = YES;
    guide.index = index;
    return guide;
}
@end

@implementation JHLineChart

/// Keep decorated charts on UIKit's normal drawing path.
+ (Class)layerClass {
    return JHCanvasLayerClass(self, JHLineChart.class);
}

/// Do not allocate an empty bitmap behind the layer-rendered marks.
- (BOOL)needsChartCanvas {
    return (_showsAxes && !_gridLayer) || _referenceLineValue || _guides.count || _topDescription.length ||
           _showPointDescription || _showValueLeadingLine;
}

@synthesize xValues = _xValues;
@synthesize valueArr = _valueArr;



/// Use the same rendering defaults in the standard initializer and the demo initializer.
- (instancetype)initWithFrame:(CGRect)frame {
    return [self initWithFrame:frame andLineChartType:JHChartLineEveryValueForEveryX];
}

/// Set the requested line chart type and initial drawing state.
- (instancetype)initWithFrame:(CGRect)frame andLineChartType:(JHLineChartType)lineChartType {
    if ((self = [super initWithFrame:frame])) {
        [self configureLineDefaults];
        _lineType = lineChartType;
    }
    return self;
}

/// Initialize colors, ticks, and the layer cache when loading from a storyboard or archive.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureLineDefaults];
    return self;
}

/// Configure default ticks, colors, and line rendering options.
- (void)configureLineDefaults {
    self.backgroundColor = UIColor.whiteColor;
    _markerRadius = JHLineMarkerRadius;
    _lineWidth = 0.5;
    _yLineDataArr = @[@"1",@"2",@"3",@"4",@"5",@"6",@"7"];
    _xLineDataArr = @[@"0",@"1",@"2",@"3",@"4",@"5",@"6",@"7"];
    _xDescriptionAngle = M_PI_2 / 15;
    _xDescMaxWidth = 20;
    _pointNumberColorArr = @[UIColor.redColor];
    _positionLineColorArr = @[UIColor.darkGrayColor];
    _pointColorArr = @[UIColor.orangeColor];
    _xAndYNumberColor = UIColor.darkGrayColor;
    _valueLineColorArr = @[UIColor.redColor];
    _layerArr = [NSMutableArray array];
    _hasPoint = YES;
    _showsAxes = YES;
    _showYLine = YES;
    _yGridLinesDashed = _xGridLinesDashed = YES;
    _referenceLineColor = UIColor.redColor;
    _showValueLeadingLine = YES;
    _valueFontSize = 8;
    _viewportEnd = 1;
    _followsLatestSamples = YES;
    _rangeAnchor = NSNotFound;
    _highlightStart = NAN;
    _highlightEnd = NAN;
    _accessibilitySampleIndex = -1;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits |= UIAccessibilityTraitAdjustable;
    self.accessibilityLabel = NSLocalizedString(@"Line chart", nil);
    _showPointDescription = YES;
    [self configChartXAndYLength];
    [self configChartOrigin];
}

/// Redraw axes after a width change. Nonpositive and nonfinite widths restore the default.
- (void)setLineWidth:(CGFloat)lineWidth {
    _lineWidth = isfinite(lineWidth) && lineWidth > 0 ? lineWidth : 0.5;
    [self setNeedsDisplay];
}

/// Use the configured width for axes, ticks, and grid lines. Reference and selection guides keep their shared default width.
- (CGFloat)chartStrokeWidth {
    return _drawingAxes ? _lineWidth : 0.3;
}

/**
 *  Clear chart content.
 */
- (void)clearChartContent {
    [super clearChartContent];
    _displaySeries = nil;
    _submittedLeftSeries = nil;
    _submittedRightSeries = nil;
    _xValues = nil;
    _streamX = nil;
    _streamSeries = nil;
    [self clearXRangeSelection];
    _xLabels = nil;
    _displayXOverrides = nil;
    _displayYTicks = nil;
    _valueArr = nil;
    _valueBaseRightYLineArray = nil;
    _markerCache = nil;
    _cachedViewportStacks = nil;
    _continuousCoordinates = nil;
    _viewportRawValues = nil;
    _viewportBlocks = nil;
    _viewportDirty = NO;
    _accessibilitySampleIndex = -1;
    [self invalidateChartAccessibility];
    [self removePlottedSeries];
    [_gridLayer removeFromSuperlayer];
    _gridLayer = nil;
    [self updateSeriesLegend];
}

/// Honor explicit category labels. Continuous axes generate date or numeric labels by default.
- (void)setXLineDataArr:(NSArray *)labels {
    _xLineDataArr = labels;
    _hasExplicitXLabels = YES;
}

/// Invalidate stale animation callbacks and remove only layers created by this component.
- (void)removePlottedSeries {
    _renderGeneration++;
    [_plotLayer removeFromSuperlayer];
    _plotLayer = nil;
    _selectionGuide.hidden = YES;
    _selectionText.hidden = YES;
    _isEndAnimation = NO;
    for (CALayer *layer in _layerArr) {
        [layer removeAllAnimations];
        [layer removeFromSuperlayer];
    }
    [_layerArr removeAllObjects];
    _pointSeries = nil;
    _stackedBases = nil;
    [self setNeedsDisplay];
}

/// Check whether the X axis crosses zero.
- (BOOL)hasNegativeX {
    return _lineChartQuadrantType == JHLineChartQuadrantTypeFirstAndSecondQuardrant ||
           _lineChartQuadrantType == JHLineChartQuadrantTypeAllQuardrant;
}

/// Check whether the Y axis includes negative ticks.
- (BOOL)hasNegativeY {
    return _lineChartQuadrantType == JHLineChartQuadrantTypeFirstAndFouthQuardrant ||
           _lineChartQuadrantType == JHLineChartQuadrantTypeAllQuardrant;
}

/// Dual Y axes are currently limited to the first quadrant.
- (BOOL)hasRightAxis {
    return _showDoubleYLevelLine && _lineChartQuadrantType == JHLineChartQuadrantTypeFirstQuardrant &&
           ![self usesStackedAreas];
}

/// Stacking applies only to lines with area fill enabled.
- (BOOL)usesStackedAreas {
    return _contentFill && _areaStacking != JHLineChartAreaStackingNone;
}

/// Place a single point at the origin and space ticks evenly on each side when the axis crosses zero.
- (CGFloat)xForIndex:(NSUInteger)index {
    if (![self hasNegativeX]) {
        if (_continuousCoordinates || _enablesViewportInteraction) {
            double start = _enablesViewportInteraction ? _viewportStart : 0;
            double span = _enablesViewportInteraction ? _viewportEnd - start : 1;
            return self.chartOrigin.x + MAX(0, _xLength - kXandYSpaceForSuperView) *
                ([self axisFractionAtIndex:index] - start) / span;
        }
        return self.chartOrigin.x + index * _perXLen;
    }
    CGFloat span = MAX(0, _xLength / 2 - kXandYSpaceForSuperView);
    if (index < _leftXCount) {
        return self.chartOrigin.x - span * (_leftXCount - index) / _leftXCount;
    }
    NSUInteger rightCount = _xLabels.count - _leftXCount;
    return self.chartOrigin.x + (rightCount > 1 ? span * (index - _leftXCount) / (rightCount - 1) : 0);
}

/// Recalculate the origin and automatic ticks when the quadrant changes.
-(void)setLineChartQuadrantType:(JHLineChartQuadrantType)lineChartQuadrantType{
    
    _lineChartQuadrantType = lineChartQuadrantType;
    [self updateYScale];
    [self configChartOrigin];
    
}



/**
 *  Get the X- and Y-axis lengths.
 */
- (void)configChartXAndYLength{
    _xLength = MAX(0, CGRectGetWidth(self.bounds) - self.contentInsets.left - self.contentInsets.right);
    _yLength = MAX(0, CGRectGetHeight(self.bounds) - self.contentInsets.top - self.contentInsets.bottom);
}


/**
 *  Update the Y-axis scale when valueArr is assigned.
 *
 */
-(void)setValueArr:(NSArray *)valueArr{
    
    _streamX = nil;
    _streamSeries = nil;
    _valueArr = valueArr;
    
    [self updateYScale];
    
    
}


/// Allow a nonzero automatic start on a single positive Y axis. Keep the existing rules for manual ticks and dual axes.
- (double)scaleMinimum {
    return !_customYScale && ![self usesStackedAreas] && ![self hasNegativeY] &&
        ![self hasRightAxis] && isfinite(_minimumYValue)
        ? MAX(0, _minimumYValue) : 0;
}

/// Refresh automatic ticks while honoring explicit ticks first.
- (void)updateYScale {
    if (_customYScale) return;
    NSArray<NSData *> *stack = [self stackedAreaValuesForSeries:_valueArr labelCount:[self currentXLabels].count];
    [self updateYScaleForLeftSeries:_valueArr rightSeries:_valueBaseRightYLineArray stack:stack];
}

/// Derive stacked domains from totals and space percentage ticks evenly in percent mode.
- (void)updateYScaleForLeftSeries:(NSArray *)leftSeries rightSeries:(NSArray *)rightSeries
                           stack:(NSArray<NSData *> *)stackedValues {
    BOOL signedAxis = [self hasNegativeY];
    double minimum = [self scaleMinimum];
    double maximum = minimum;
    double reference = _referenceLineValue.doubleValue;
    if (_referenceLineValue && isfinite(reference)) maximum = MAX(maximum, signedAxis ? fabs(reference) : reference);
    for (JHLineChartGuide *guide in _guides) {
        if (!guide.vertical && isfinite(guide.value)) maximum = MAX(maximum, signedAxis ? fabs(guide.value) : guide.value);
    }
    BOOL percent = stackedValues && _areaStacking == JHLineChartAreaStackingPercent;
    if (stackedValues) {
        for (NSData *data in stackedValues) {
            const JHLineStackedValue *values = data.bytes;
            for (NSUInteger i = 0; i < data.length / sizeof(JHLineStackedValue); i++) {
                if (isfinite(values[i].top)) maximum = MAX(maximum, signedAxis ? fabs(values[i].top) : values[i].top);
            }
        }
    } else {
        for (NSUInteger index = 0; index < leftSeries.count; index++) {
            if ([_hiddenSeriesIndexes containsIndex:index]) continue;
            NSArray *series = leftSeries[index];
            for (id value in series) {
                double number = JHLineSampleValue(value);
                if (isfinite(number)) maximum = MAX(maximum, signedAxis ? fabs(number) : number);
            }
        }
    }
    double rounded = ceil(maximum / 5) * 5;
    double step = 1;
    NSUInteger count = 5;
    if (rounded > 100) {
        step = floor(rounded / 10);
        count = 11;
    } else if (rounded > 10) {
        step = (signedAxis || rounded <= 50) ? 5 : 10;
        count = (NSUInteger)ceil(rounded / step);
        if (!signedAxis && rounded <= 50) count++;
    } else if (rounded > 5) {
        step = 2;
    }
    if (percent) {
        count = _yGridLineCount > 0 ? MIN(100, _yGridLineCount) : 5;
        step = 100.0 / count;
    } else if (_yGridLineCount > 0 || minimum > 0) {
        count = _yGridLineCount > 0 ? MIN(100, _yGridLineCount) : 5;
        double required = (maximum - minimum) / count;
        step = required > 0 && required < 1 ? required : MAX(1, ceil(required));
    }
    NSMutableArray *upper = [NSMutableArray array];
    if (minimum > 0) [upper addObject:[@(minimum) stringValue]];
    NSMutableArray *lower = [NSMutableArray array];
    // If rounding the step would overflow the last tick, divide the actual maximum evenly.
    BOOL useDataLimit = !percent && !isfinite(minimum + step * count);
    for (NSUInteger i = 1; i <= count; i++) {
        double tick = minimum + step * i;
        if (percent && i == count) tick = 100;
        if (useDataLimit) tick = i == count ? maximum : minimum + (maximum - minimum) * (i / (double)count);
        [upper addObject:useDataLimit ? @(tick) : [@(tick) stringValue]];
        if (signedAxis) [lower addObject:useDataLimit ? @(-tick) : [@(-tick) stringValue]];
    }
    if (signedAxis) {
        _yLineDataArr = @[upper, lower];
    } else if ([self hasRightAxis]) {
        double rightMaximum = 0;
        for (NSUInteger index = 0; index < rightSeries.count; index++) {
            if ([_hiddenSeriesIndexes containsIndex:leftSeries.count + index]) continue;
            NSArray *series = rightSeries[index];
            for (id value in series) {
                double number = JHLineSampleValue(value);
                if (isfinite(number)) rightMaximum = MAX(rightMaximum, number);
            }
        }
        double rightStep = MAX(1, ceil(rightMaximum / count));
        BOOL useRightLimit = !isfinite(rightStep * count);
        for (NSUInteger i = 1; i <= count; i++) {
            double tick = useRightLimit ? rightMaximum * (i / (double)count) : rightStep * i;
            [lower addObject:useRightLimit ? @(tick) : [@(tick) stringValue]];
        }
        _yLineDataArr = @[upper, lower];
    } else {
        _yLineDataArr = upper;
    }
    [self setNeedsDisplay];
}

/// Keep the scale paired with the series and stacked totals used by the current plot.
- (void)refreshSubmittedYTicks {
    if (!_customYScale) {
        [self updateYScaleForLeftSeries:_submittedLeftSeries rightSeries:_submittedRightSeries stack:_cachedViewportStacks];
    }
    _displayYTicks = [[NSArray alloc] initWithArray:_yLineDataArr ?: @[] copyItems:YES];
}

/// Keep explicit ticks on refresh. Clear them to restore automatic ticks.
- (void)setYLineDataArr:(NSArray *)ticks {
    _yLineDataArr = [ticks copy];
    _customYScale = ticks.count > 0;
    if (_displaySeries) {
        [self refreshSubmittedYTicks];
        _viewportDirty = YES;
        [self setNeedsLayout];
    } else {
        [self updateYScale];
    }
    [self setNeedsDisplay];
}

-(void)setContentInsets:(UIEdgeInsets)contentInsets{
    [super setContentInsets:contentInsets];
    [self configChartOrigin];
}

/**
 *  Calculate the line chart origin.
 */
- (void)configChartOrigin{
    
    CGFloat x = CGRectGetMinX(self.bounds) + self.contentInsets.left;
    CGFloat y = CGRectGetMaxY(self.bounds) - self.contentInsets.bottom;
    if ([self hasNegativeX]) x += _xLength / 2;
    if ([self hasNegativeY]) y = CGRectGetMinY(self.bounds) + self.contentInsets.top + _yLength / 2;
    self.chartOrigin = CGPointMake(x, y);
}




/// Place the explicit zero tick at the origin and divide the available space separately for both signs and the right axis.
- (CGFloat)spacingForTicks:(NSArray *)ticks {
    if (!ticks.count) return 0;
    NSUInteger intervals = ticks.count - ([ticks.firstObject doubleValue] == [self scaleMinimum] ? 1 : 0);
    CGFloat length = [self hasNegativeY] ? _yLength / 2 : _yLength;
    return intervals ? MAX(0, length - kXandYSpaceForSuperView) / intervals : 0;
}

/// Draw Y ticks on one side. Dual axes retain short ticks on the right even without grid lines.
- (void)drawYTicks:(NSArray *)ticks right:(BOOL)right descending:(BOOL)descending context:(CGContextRef)context {
    if (!ticks.count) return;
    CGFloat left = CGRectGetMinX(self.bounds) + self.contentInsets.left;
    CGFloat x = right ? left + _xLength : self.chartOrigin.x;
    CGFloat spacing = [self spacingForTicks:ticks];
    NSUInteger offset = [ticks.firstObject doubleValue] == [self scaleMinimum] ? 0 : 1;
    CGFloat labelSpacing = ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight) + 2;
    CGFloat minimumLabelDistance = 0;
    BOOL sharedOriginLabel = NO;
    if ([self hasNegativeY]) {
        NSArray *positive = [self ticksForSide:0], *negative = [self ticksForSide:1];
        BOOL positiveShowsZero = positive.count && [positive.firstObject doubleValue] == 0;
        BOOL negativeShowsZero = negative.count && [negative.firstObject doubleValue] == 0;
        sharedOriginLabel = descending && positiveShowsZero;
        minimumLabelDistance = positiveShowsZero || negativeShowsZero ? labelSpacing : labelSpacing / 2;
    }
    CGFloat lastDistance = (ticks.count - 1 + offset) * spacing;
    for (NSUInteger i = 0; i < ticks.count; i++) {
        BOOL originTick = i + offset == 0;
        CGFloat distance = (i + offset) * spacing;
        CGFloat y = self.chartOrigin.y + (descending ? distance : -distance);
        CGPoint point = CGPointMake(x, y);
        if (_showYLevelLine && !right) {
            if (!originTick) {
                [self drawGridLineWithContext:context andStarPoint:CGPointMake(left, y)
                     andEndPoint:CGPointMake(left + _xLength, y) andIsDottedLine:_yGridLinesDashed
                       andColor:_gridLineColor ?: self.xAndYLineColor];
            }
        } else {
            [self drawGridLineWithContext:context andStarPoint:point andEndPoint:CGPointMake(x + (right ? -3 : 3), y)
                     andIsDottedLine:NO andColor:self.xAndYLineColor];
        }
        // Keep dense grid lines but thin numeric labels to leave space for endpoint readings.
        if (originTick ? sharedOriginLabel : (distance < minimumLabelDistance ||
            (i + 1 < ticks.count && lastDistance - distance < labelSpacing))) continue;
        NSString *text = [self usesStackedAreas] && _areaStacking == JHLineChartAreaStackingPercent
            ? [NSString stringWithFormat:@"%.4g%%", [ticks[i] doubleValue]] : [ticks[i] description];
        if (_yAxisLabelFormatter) text = _yAxisLabelFormatter([ticks[i] doubleValue], right);
        if (!text.length) continue;
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
        CGPoint label = CGPointMake(right ? x + 3 : x - size.width - 3, y - size.height / 2);
        if (context) {
            [self drawText:text andContext:context atPoint:label WithColor:_xAndYNumberColor andFontSize:self.yDescTextFontSize];
        } else {
            UIFont *font = [UIFont systemFontOfSize:self.yDescTextFontSize];
            CGRect rect = CGRectMake(label.x,label.y,ceil(size.width)+1,ceil(font.lineHeight)+1);
            [_gridLayer addTitle:text frame:rect font:font color:_xAndYNumberColor];
        }
        minimumLabelDistance = distance + labelSpacing;
    }
}

/// Read ticks for one side. Leave an incomplete dual axis empty until the caller supplies its ticks.
- (NSArray *)ticksForSide:(NSUInteger)side {
    NSArray *ticks = _displayYTicks ?: _yLineDataArr;
    if (![self hasRightAxis] && ![self hasNegativeY]) {
        return [ticks.firstObject isKindOfClass:NSArray.class] ? ticks.firstObject : ticks;
    }
    if (ticks.count != 2 || ![ticks[side] isKindOfClass:NSArray.class]) return @[];
    return ticks[side];
}

/// Format and measure only when width is available. Draw rotated labels directly into the graphics context.
- (CGFloat)drawXLabel:(id)label atPoint:(CGPoint)point afterX:(CGFloat)previousEnd context:(CGContextRef)context {
    if (point.x <= previousEnd) return previousEnd;
    NSString *text = [label description];
    if (_showXDescVertical) {
        CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(_xDescMaxWidth, CGFLOAT_MAX)
                                           textFont:self.xDescTextFontSize aimString:text];
        size = CGSizeMake(ceil(size.width), ceil(size.height));
        CGFloat cosine = fabs(cos(_xDescriptionAngle)), sine = fabs(sin(_xDescriptionAngle));
        CGFloat width = cosine * size.width + sine * size.height;
        CGFloat height = sine * size.width + cosine * size.height;
        if (width > self.bounds.size.width || height > self.bounds.size.height) return previousEnd;
        CGRect frame = JHChartFrameInsideBounds(CGRectMake(point.x - width / 2,
            point.y + 2 + (size.height - height) / 2, width, height), self.bounds);
        if (CGRectGetMinX(frame) < previousEnd) return previousEnd;
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, CGRectGetMidX(frame), CGRectGetMidY(frame));
        CGContextRotateCTM(context, _xDescriptionAngle);
        [self drawText:text context:context atPoint:CGRectMake(-size.width / 2, -size.height / 2, ceil(size.width), ceil(size.height))
             WithColor:_xAndYNumberColor font:[UIFont systemFontOfSize:self.xDescTextFontSize]];
        CGContextRestoreGState(context);
        return CGRectGetMaxX(frame) + 2;
    } else {
        UIFont *font = [UIFont systemFontOfSize:self.xDescTextFontSize];
        CGFloat width = MIN(self.bounds.size.width, ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width));
        CGRect frame = JHChartFrameInsideBounds(CGRectMake(point.x - width / 2, point.y + 2,
                                                          width, ceil(font.lineHeight)), self.bounds);
        if (CGRectGetMinX(frame) < previousEnd) return previousEnd;
        if (context) [self drawBoundedAxisLabel:text frame:frame color:_xAndYNumberColor font:font context:context];
        else [_gridLayer addTitle:text frame:frame font:font color:_xAndYNumberColor];
        return CGRectGetMaxX(frame) + 2;
    }
}

/// Thin dense X ticks, preserving label ticks and original data coordinates.
- (void)drawXTicksInContext:(CGContextRef)context {
    CGFloat labelEnd = -CGFLOAT_MAX, lastTickX = -CGFLOAT_MAX;
    NSRange range = [self viewportIndexesIncludingNeighbors:NO];
    CGFloat spacing = (_enablesViewportInteraction || _continuousCoordinates) ? 12 : JHMinimumTickSpacing;
    NSUInteger stride = MAX((NSUInteger)1, range.length / (NSUInteger)MAX(1, _xLength / spacing));
    NSUInteger gridStride = _xGridLineCount ? MAX(1u, (NSUInteger)ceil(range.length / (double)_xGridLineCount)) : 1;
    CGFloat top = CGRectGetMinY(self.bounds) + self.contentInsets.top;
    NSUInteger nextGuide = range.location;
    for (NSUInteger i = range.location; i < NSMaxRange(range); i += stride) {
        CGPoint point = CGPointMake([self xForIndex:i], self.chartOrigin.y);
        id label = _xAxisLabelFormatter ? _xAxisLabelFormatter(i, _xLabels[i]) : [self displayLabelAtIndex:i];
        CGFloat nextLabelEnd = [[label description] length] ?
            [self drawXLabel:label atPoint:point afterX:labelEnd context:context] : labelEnd;
        if (_showXLevelLine && i >= nextGuide) {
            nextGuide = i + gridStride;
            if (!_showYLine || fabs(point.x - self.chartOrigin.x) > 0.5) {
                [self drawGridLineWithContext:context andStarPoint:CGPointMake(point.x, top)
                              andEndPoint:CGPointMake(point.x, top + _yLength) andIsDottedLine:_xGridLinesDashed
                                 andColor:_gridLineColor ?: self.xAndYLineColor];
            }
        }
        if (!_showXDescVertical && (nextLabelEnd > labelEnd || point.x - lastTickX >= JHMinimumTickSpacing)) {
            [self drawGridLineWithContext:context andStarPoint:point andEndPoint:CGPointMake(point.x, point.y - 3)
                     andIsDottedLine:NO andColor:self.xAndYLineColor];
            lastTickX = point.x;
        }
        labelEnd = nextLabelEnd;
    }
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Draw the axes, ticks, and point labels for the current snapshot.
- (void)drawChartContentInRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat left = CGRectGetMinX(self.bounds) + self.contentInsets.left;
    if (!_gridLayer) [self drawGridInContext:context];
    if (_referenceLineValue) {
        [self drawThreshold:_referenceLineValue.doubleValue title:_referenceLineTitle
                      color:_referenceLineColor ?: UIColor.redColor context:context];
    }
    for (JHLineChartGuide *guide in _guides) {
        if (guide.vertical) [self drawEventGuide:guide context:context];
        else [self drawThreshold:guide.value title:guide.title color:guide.color context:context];
    }
    if (_topDescription.length && self.contentInsets.top > 0) {
        [self drawText:_topDescription context:context atPoint:CGRectMake(left, CGRectGetMinY(self.bounds), MAX(0, _xLength), self.contentInsets.top)
             WithColor:_xAndYNumberColor font:[UIFont systemFontOfSize:self.xDescTextFontSize]];
    }
    if (_isEndAnimation && (_showPointDescription || _showValueLeadingLine)) {
        CGContextSaveGState(context);
        if (_plotLayer) CGContextClipToRect(context, _plotLayer.frame);
        [self drawPositionLineWithContext:context];
        CGContextRestoreGState(context);
    }
}

/// Use a bounded number of vector ticks for a small, fixed, unrotated category grid.
- (BOOL)canRetainGridPaths {
    return !_showXDescVertical && ![self hasNegativeX] && ![self hasNegativeY] && ![self hasRightAxis] &&
           _xLabels.count <= 24 && [self ticksForSide:0].count <= 12;
}

/// Grid projection shares the tick layout with UIKit. A null context records the geometry once.
- (void)drawGridLineWithContext:(CGContextRef)context andStarPoint:(CGPoint)start andEndPoint:(CGPoint)end
                andIsDottedLine:(BOOL)dotted andColor:(UIColor *)color {
    if (context) {
        [self drawLineWithContext:context andStarPoint:start andEndPoint:end andIsDottedLine:dotted andColor:color];
        return;
    }
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:start];
    [path addLineToPoint:end];
    CAShapeLayer *rule = [CAShapeLayer layer];
    rule.path = path.CGPath;
    rule.strokeColor = color.CGColor;
    rule.fillColor = nil;
    rule.lineWidth = _lineWidth;
    if (dotted) rule.lineDashPattern = @[@1.5,@2];
    [_gridLayer addSublayer:rule];
}

/// Resolve both axes from the submitted bounds, irrespective of the type of drawing surface.
- (void)drawGridInContext:(CGContextRef)context {
    CGFloat left = CGRectGetMinX(self.bounds) + self.contentInsets.left;
    CGFloat top = CGRectGetMinY(self.bounds) + self.contentInsets.top;
    [self drawAxesInContext:context left:left right:left + _xLength top:top];
}

/// Only cache fixed category grids. Date labels, caller formatters and viewports can change independently.
- (NSArray *)gridInputs {
    if (_continuousCoordinates || _enablesViewportInteraction || _xAxisLabelFormatter || _yAxisLabelFormatter ||
        _xLabels.count > 1024 || !_xLabels || !_displayYTicks) return nil;
    id empty = NSNull.null;
    return @[_xLabels, _displayYTicks, self.traitCollection, [NSValue valueWithCGRect:self.bounds],
             [NSValue valueWithUIEdgeInsets:self.contentInsets], [NSValue valueWithCGPoint:self.chartOrigin],
             @(_xLength), @(_yLength), @(_perXLen), @(_leftXCount), @(_lineChartQuadrantType), @(_lineType),
             @(_showYLine), @([self hasRightAxis]), @([self scaleMinimum]), @(_areaStacking), @(_showsAxes),
             @(_showYLevelLine), @(_showXLevelLine), @(_xGridLineCount), @(_xGridLinesDashed), @(_yGridLinesDashed),
             @(_showXDescVertical), @(_xDescriptionAngle), @(_xDescMaxWidth), @(_lineWidth), @(self.contentScaleFactor),
             @(self.xDescTextFontSize), @(self.yDescTextFontSize), self.xAndYLineColor ?: empty,
             _gridLineColor ?: empty, _xAndYNumberColor ?: empty];
}

/// Invalidate the separate grid on style changes as well as direct UIKit redraws.
- (void)setNeedsDisplay {
    [_gridLayer setNeedsDisplay];
    [super setNeedsDisplay];
}

/// Axis visibility is independent of reference guides, point values and touch interaction.
- (void)drawAxesInContext:(CGContextRef)context left:(CGFloat)left right:(CGFloat)right top:(CGFloat)top {
    if (!_showsAxes) return;
    _drawingAxes = YES;
    [self drawGridLineWithContext:context andStarPoint:CGPointMake(left, self.chartOrigin.y) andEndPoint:CGPointMake(right, self.chartOrigin.y)
             andIsDottedLine:NO andColor:self.xAndYLineColor];
    if (_showYLine) {
        [self drawGridLineWithContext:context andStarPoint:CGPointMake(self.chartOrigin.x, top + _yLength)
             andEndPoint:CGPointMake(self.chartOrigin.x, top) andIsDottedLine:NO andColor:self.xAndYLineColor];
    }
    if ([self hasRightAxis]) {
        [self drawGridLineWithContext:context andStarPoint:CGPointMake(right, self.chartOrigin.y)
             andEndPoint:CGPointMake(right, top) andIsDottedLine:NO andColor:self.xAndYLineColor];
    }
    [self drawXTicksInContext:context];
    [self drawYTicks:[self ticksForSide:0] right:NO descending:NO context:context];
    if ([self hasRightAxis] || [self hasNegativeY]) {
        [self drawYTicks:[self ticksForSide:1] right:[self hasRightAxis] descending:[self hasNegativeY] context:context];
    }
    _drawingAxes = NO;
}

/// Place a category event inside the current viewport and keep its caption within the plot.
- (void)drawEventGuide:(JHLineChartGuide *)guide context:(CGContextRef)context {
    if (guide.index >= _xLabels.count) return;
    CGRect plot = [self selectionPlot];
    CGFloat x = [self xForIndex:guide.index];
    if (CGRectIsEmpty(plot) || !isfinite(x) || x < CGRectGetMinX(plot) || x > CGRectGetMaxX(plot)) return;
    [self drawLineWithContext:context andStarPoint:CGPointMake(x, CGRectGetMinY(plot))
                  andEndPoint:CGPointMake(x, CGRectGetMaxY(plot)) andIsDottedLine:YES andColor:guide.color];
    if (guide.title.length) {
        UIFont *font = [UIFont systemFontOfSize:_valueFontSize];
        CGRect caption = CGRectMake(x + 3, CGRectGetMinY(plot), ceil([guide.title sizeWithAttributes:@{NSFontAttributeName:font}].width),
                                    ceil(font.lineHeight));
        [self drawBoundedAxisLabel:guide.title frame:JHChartFrameInsideBounds(caption,plot)
                             color:guide.color font:font context:context];
    }
}

/// Use the data point transform for the reference line and omit it outside explicit tick bounds.
- (void)drawThreshold:(double)value title:(NSString *)title color:(UIColor *)color context:(CGContextRef)context {
    double minimum = [self scaleMinimum];
    if (!isfinite(value) || (value < minimum && ![self hasNegativeY])) return;
    BOOL negative = [self hasNegativeY] && value < 0;
    if (value < 0 && !negative) return;
    NSArray *ticks = [self ticksForSide:negative ? 1 : 0];
    if (!ticks.count || fabs(value) > fabs([ticks.lastObject doubleValue])) return;
    CGFloat height = JHLineHeightForValue(value, minimum, [self spacingForTicks:ticks], JHLineTickMagnitudes(ticks, minimum));
    CGFloat y = self.chartOrigin.y - height;
    CGFloat left = CGRectGetMinX(self.bounds) + self.contentInsets.left, right = left + _xLength;
    [self drawLineWithContext:context andStarPoint:CGPointMake(left, y)
                  andEndPoint:CGPointMake(right, y) andIsDottedLine:YES andColor:color];
    if (title.length) {
        CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(MAX(0, _xLength), 30)
                                       textFont:_valueFontSize aimString:title];
        [self drawText:title andContext:context atPoint:CGPointMake(right - ceil(size.width), MAX(0, y - size.height - 2))
             WithColor:color andFontSize:_valueFontSize];
    }
}

/// Order data indexes by X tick, concatenating both sides into one sequence when the axis crosses zero.
- (NSArray *)currentXLabels {
    if (![self hasNegativeX]) return [(_continuousCoordinates ? _xValues : _xLineDataArr) copy];
    if (_xLineDataArr.count != 2 || ![_xLineDataArr[0] isKindOfClass:NSArray.class] ||
        ![_xLineDataArr[1] isKindOfClass:NSArray.class]) return @[];
    return [_xLineDataArr[0] arrayByAddingObjectsFromArray:_xLineDataArr[1]];
}

/// Accumulate positive and negative values by column. Missing cells remain gaps while other series continue to accumulate.
- (NSArray<NSData *> *)stackedAreaValuesForSeries:(NSArray *)samples labelCount:(NSUInteger)count {
    if (![self usesStackedAreas]) return nil;
    NSMutableArray<NSMutableData *> *series = [NSMutableArray arrayWithCapacity:samples.count];
    NSUInteger columns = 0;
    for (NSArray *values in samples) {
        NSUInteger length = MIN(count, values.count);
        columns = MAX(columns, length);
        [series addObject:[NSMutableData dataWithLength:length * sizeof(JHLineStackedValue)]];
    }
    BOOL percent = _areaStacking == JHLineChartAreaStackingPercent;
    for (NSUInteger column = 0; column < columns; column++) {
        double totals[2] = {0, 0}, maxima[2] = {0, 0};
        for (NSUInteger i = 0; i < series.count; i++) {
            if (column >= series[i].length / sizeof(JHLineStackedValue)) continue;
            JHLineStackedValue *values = series[i].mutableBytes;
            double amount = [_hiddenSeriesIndexes containsIndex:i] ? NAN : JHLineSampleValue(samples[i][column]);
            values[column].amount = isfinite(amount) ? amount : NAN;
            if (percent && isfinite(amount)) {
                NSUInteger side = amount < 0;
                double magnitude = fabs(amount);
                if (magnitude > maxima[side]) {
                    totals[side] = 1 + totals[side] * (maxima[side] / magnitude);
                    maxima[side] = magnitude;
                } else if (maxima[side] > 0) {
                    totals[side] += magnitude / maxima[side];
                }
            }
        }
        double base[2] = {0, 0};
        for (NSMutableData *data in series) {
            if (column >= data.length / sizeof(JHLineStackedValue)) continue;
            JHLineStackedValue *values = data.mutableBytes;
            double amount = values[column].amount;
            NSUInteger side = amount < 0;
            double contribution = percent && maxima[side] > 0 ? (amount / maxima[side]) / totals[side] * 100 : amount;
            double top = base[side] + contribution;
            values[column] = (JHLineStackedValue){base[0], base[1], top, contribution};
            if (isfinite(top)) base[side] = top;
        }
    }
    return series;
}

/// Build points matching the labels and retain both baselines for stacked band fills.
- (void)configValueDataArrayWithStack:(NSArray<NSData *> *)stackedValues {
    _perXLen = _xLabels.count > 1 ? MAX(0, _xLength - kXandYSpaceForSuperView) / (_xLabels.count - 1) : 0;
    BOOL hasNegativeY = [self hasNegativeY];
    BOOL hasRightAxis = [self hasRightAxis];
    NSArray *upper = [self ticksForSide:0];
    NSArray *other = (hasRightAxis || hasNegativeY) ? [self ticksForSide:1] : upper;
    double minimum = [self scaleMinimum];
    CGFloat upperSpacing = [self spacingForTicks:upper];
    CGFloat otherSpacing = (other == upper) ? upperSpacing : [self spacingForTicks:other];
    NSData *upperTicks = JHLineTickMagnitudes(upper, minimum);
    NSData *otherTicks = (other == upper) ? upperTicks : JHLineTickMagnitudes(other, minimum);
    NSRange viewport = [self viewportIndexesIncludingNeighbors:YES];
    _firstDataIndex = MAX(viewport.location, [self hasNegativeX] ? 0 : MAX(0, _drawPathFromXIndex));
    _viewportUpperTicks = upperTicks;
    _viewportOtherTicks = otherTicks;
    _viewportScaleMinimum = minimum;
    _viewportUpperSpacing = upperSpacing;
    _viewportOtherSpacing = otherSpacing;
    _sampledViewport = _enablesViewportInteraction && ![self hasNegativeX] && !stackedValues &&
        !_hasPoint && !_showPointDescription && !_showValueLeadingLine &&
        JHPathShouldSample(viewport.length, _xLength * 8, MAX(1, _renderedScale));
    if (_sampledViewport && !_viewportRawValues) [self prepareViewportExtrema];
    NSMutableArray<NSData *> *pointSeries = [NSMutableArray arrayWithCapacity:_displaySeries.count];
    NSMutableArray<NSData *> *stackedBases = stackedValues ? [NSMutableArray arrayWithCapacity:_displaySeries.count] : nil;
    CGPoint origin = self.chartOrigin;
    CGFloat originY = origin.y;
    BOOL uniformX = !_continuousCoordinates && !_enablesViewportInteraction && ![self hasNegativeX];
    const double *upperValues = upperTicks.bytes, *otherValues = otherTicks.bytes;
    NSUInteger upperCount = upperTicks.length / sizeof(double), otherCount = otherTicks.length / sizeof(double);
    for (NSUInteger m = 0; m < _displaySeries.count; m++) {
        NSArray *series = _displaySeries[m];
        NSUInteger limit = MIN(series.count, NSMaxRange(viewport));
        NSUInteger start = MIN(_firstDataIndex, limit);
        if (_sampledViewport) {
            [pointSeries addObject:[self sampledViewportPointsForSeries:m start:start end:limit]];
            continue;
        }
        NSMutableData *points = [NSMutableData dataWithLength:(limit - start) * sizeof(CGPoint)];
        CGPoint *coordinates = points.mutableBytes;
        const JHLineStackedValue *values = stackedValues[m].bytes;
        NSMutableData *bases = stackedValues ? [NSMutableData dataWithLength:(limit - start) * sizeof(JHLineStackedBase)] : nil;
        JHLineStackedBase *base = bases.mutableBytes;
        BOOL rightSeries = m >= _leftSeriesCount;
        // The immutable submitted series owns the objects throughout this pass. Fetch a batch at a time
        // to avoid an autoreleased Objective-C object lookup at every coordinate.
        __unsafe_unretained id batch[128];
        id missing = NSNull.null;
        for (NSUInteger i = start; i < limit; i++) {
            NSUInteger slot = (i - start) % 128;
            if (!slot && !values) [series getObjects:batch range:NSMakeRange(i, MIN(128u,limit-i))];
            double value = values ? values[i].top : (batch[slot] == missing ? NAN : [batch[slot] doubleValue]);
            BOOL secondAxis = rightSeries || (hasNegativeY && value < 0);
            CGFloat y = isfinite(value) ? originY - JHLineProjectedHeight(value, minimum,
                secondAxis ? otherSpacing : upperSpacing, secondAxis ? otherValues : upperValues,
                secondAxis ? otherCount : upperCount) : NAN;
            CGFloat x = uniformX ? origin.x + i * _perXLen : [self xForIndex:i];
            coordinates[i - start] = CGPointMake(x, y);
            if (base) {
                CGFloat above = originY - JHLineProjectedHeight(values[i].positiveBase, minimum, upperSpacing, upperValues, upperCount);
                CGFloat below = originY - JHLineProjectedHeight(values[i].negativeBase, minimum, otherSpacing, otherValues, otherCount);
                base[i - start] = (JHLineStackedBase){above, below, values[i].amount};
            }
        }
        [pointSeries addObject:points];
        if (bases) [stackedBases addObject:bases];
    }
    _pointSeries = pointSeries;
    _stackedBases = stackedBases;
}

/// Start rendering the submitted data, showing the final state immediately in static mode.
- (void)submitChartContent {
    [self clearXRangeSelection];
    [self submitLineDataWithDuration:[self effectiveAnimationDuration]];
}

/// Generate one consistent snapshot of positions, data, and ticks for updates and streaming batches.
- (void)submitLineDataWithDuration:(NSTimeInterval)duration {
    [self prepareContinuousAxis];
    _xLabels = _streamX && _continuousCoordinates ? _streamX : JHLineSnapshot([self currentXLabels]);
    _displayXOverrides = _continuousCoordinates && _hasExplicitXLabels && _xLineDataArr.count == _xLabels.count
        ? JHLineSnapshot(_xLineDataArr) : nil;
    _leftXCount = [self hasNegativeX] && _xLabels.count ? [_xLineDataArr[0] count] : 0;
    _submittedLeftSeries = _streamSeries ?: [self snapshotSeries:_valueArr];
    _submittedRightSeries = [self hasRightAxis] ? [self snapshotSeries:_valueBaseRightYLineArray] : @[];
    [self refreshSubmittedSeriesWithDuration:duration];
}

/// Freeze nested arrays and strings that the caller may still edit.
- (NSArray *)snapshotSeries:(NSArray *)input {
    NSMutableArray *series = [NSMutableArray arrayWithCapacity:input.count];
    for (NSArray *samples in input) [series addObject:JHLineSnapshot(samples)];
    return series;
}

/// Reproject the legend using submitted series without reading pending data.
- (void)refreshSubmittedSeriesWithDuration:(NSTimeInterval)duration {
    [self dismissTooltip];
    _leftSeriesCount = _submittedLeftSeries.count;
    NSArray *right = [self hasRightAxis] ? _submittedRightSeries : @[];
    NSMutableArray *visible = [NSMutableArray arrayWithCapacity:_leftSeriesCount + right.count];
    for (NSArray *series in _submittedLeftSeries) [visible addObject:[_hiddenSeriesIndexes containsIndex:visible.count] ? @[] : series];
    for (NSArray *series in right) [visible addObject:[_hiddenSeriesIndexes containsIndex:visible.count] ? @[] : series];
    _displaySeries = visible;
    _cachedViewportStacks = [self stackedAreaValuesForSeries:_submittedLeftSeries labelCount:_xLabels.count];
    [self refreshSubmittedYTicks];
    _accessibilitySampleIndex = -1;
    _viewportRawValues = nil;
    _viewportBlocks = nil;
    [self invalidateChartAccessibility];
    [self updateSeriesLegend];
    [self renderLineWithDuration:duration];
    [self reloadOverlays];
}

/// Refresh retained layers that resolve dynamic line and grid colors into CGColor values.
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (@available(iOS 13.0, *)) {
        if (_pointSeries && [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous]) {
            _viewportDirty = YES;
            [self setNeedsLayout];
        }
    }
}

/// Reproject submitted data on first layout and resize without restarting animations.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_pointSeries && (_viewportDirty || !CGRectEqualToRect(_renderedBounds, self.bounds) ||
                         _renderedScale != self.contentScaleFactor)) {
        [self renderLineWithDuration:0];
        // The manager repositions the custom view independently. Keep its native guide aligned too.
        NSDictionary *selection = [self activeTooltipDetails];
        if (selection) {
            NSUInteger index = [selection[@"index"] unsignedIntegerValue];
            NSUInteger series = [selection[@"secondaryIndex"] unsignedIntegerValue];
            CGPoint point = [self displayedPointAtIndex:index series:series];
            CGRect plot = [self selectionPlot];
            if (isfinite(point.y) && CGRectContainsPoint(CGRectInset(plot,-0.5,-0.5),point))
                [self showSelectionAtPoint:point plot:plot text:_selectionText.string];
        }
    }
}

/// Use the same layout pass for axes, data paths, and labels.
- (void)renderLineWithDuration:(NSTimeInterval)duration {
    _viewportDirty = NO;
    [self removePlottedSeries];
    _renderedBounds = self.bounds;
    _renderedScale = self.contentScaleFactor;
    _renderedMarkerRadius = _markerRadius > 0 && _markerRadius <= CGFLOAT_MAX / 2 ? _markerRadius : JHLineMarkerRadius;
    _renderedMarker = JHChartMarkerTemplate(_markerShape, _markerHoleRatio);
    [self configChartXAndYLength];
    [self configChartOrigin];
    NSArray<NSData *> *stackedValues = _cachedViewportStacks;
    if (_enablesViewportInteraction && ![self hasNegativeX]) {
        CGRect plot = CGRectMake(self.chartOrigin.x, CGRectGetMinY(self.bounds) + self.contentInsets.top, _xLength, _yLength);
        _plotLayer = [CALayer layer];
        _plotLayer.frame = plot;
        _plotLayer.bounds = plot;
        _plotLayer.masksToBounds = YES;
        [self.layer insertSublayer:_plotLayer atIndex:_gridLayer ? 1 : 0];
    }
    [self configValueDataArrayWithStack:stackedValues];
    [self drawSelectedRange];
    NSData *stackSelection = [self sharedStackedPathSelection];
    NSUInteger generation = _renderGeneration;
    [CATransaction begin];
    if (duration > 0) {
        __weak typeof(self) weakSelf = self;
        [CATransaction setCompletionBlock:^{
            if (weakSelf.renderGeneration == generation) [weakSelf drawPoint];
        }];
    }
    for (NSUInteger i = 0; i < _pointSeries.count; i++) {
        [self drawPathWithPoints:_pointSeries[i] index:i duration:duration stackSelection:stackSelection];
    }
    if (_showsAxes && (_showYLevelLine || _showXLevelLine) && !_showPointDescription && !_showValueLeadingLine &&
        !self.observesChartEvents && self.class == JHLineChart.class) {
        if (!_gridLayer) {
            _gridLayer = [JHLineGridLayer layer];
            _gridLayer.zPosition = -1;
            _gridLayer.masksToBounds = YES;
            _gridLayer.chart = self;
            [self.layer insertSublayer:_gridLayer atIndex:0];
        }
        _gridLayer.frame = self.bounds;
        _gridLayer.bounds = self.bounds;
        _gridLayer.contentsScale = self.contentScaleFactor;
    } else {
        [_gridLayer removeFromSuperlayer];
        _gridLayer = nil;
    }
    [CATransaction commit];
    if (duration <= 0) [self drawPoint];
    [self setNeedsDisplay];
}

/// Share X coordinates between adjacent stacked bands so independent simplification cannot leave seams.
- (NSData *)sharedStackedPathSelection {
    CGFloat scale = MAX(1, _renderedScale);
    NSUInteger count = 0;
    for (NSData *points in _pointSeries) count = MAX(count, JHLinePointCount(points));
    if (!_stackedBases || !JHPathShouldSample(count, _xLength, scale)) return nil;
    NSMutableData *selection = [NSMutableData dataWithLength:count];
    for (NSUInteger i = 0; i < _pointSeries.count; i++) {
        JHLineKeepPathPoints(_pointSeries[i], _stackedBases[i], scale, selection);
    }
    return selection;
}

/// Use the configured step direction for ordinary lines and separate bid and ask directions for depth charts.
- (JHLineChartStepMode)stepModeForSeries:(NSUInteger)series {
    return _stepMode;
}

/// Draw a stroke and fill for each continuous run of valid values, leaving missing values as gaps.
- (void)drawPathWithPoints:(NSData *)points index:(NSUInteger)index duration:(NSTimeInterval)duration
           stackSelection:(NSData *)stackSelection {
    UIBezierPath *path = [UIBezierPath bezierPath];
    UIBezierPath *area = _contentFill ? [UIBezierPath bezierPath] : nil;
    NSData *bases = _stackedBases[index];
    JHLineChartStepMode stepMode = [self stepModeForSeries:index];
    if (bases) {
        [self buildStackedPath:path area:area points:points bases:bases selection:stackSelection.bytes stepMode:stepMode];
    } else {
        NSUInteger count = JHLinePointCount(points);
        const CGPoint *coordinates = points.bytes;
        CGFloat scale = MAX(1, _renderedScale);
        NSMutableData *selection = nil;
        CGFloat span = count ? fabs(coordinates[count - 1].x - coordinates[0].x) : 0;
        BOOL limited = _maximumRenderedPoints && count > MAX(4u,_maximumRenderedPoints) && span > 0;
        if (limited || JHPathShouldSample(count, span, scale)) {
            // First, last, high and low retain each bucket's chronological shape.
            if (limited) scale = MIN(scale, nextafter(2.0 * MAX(1u,_maximumRenderedPoints / 4), 0) / span);
            selection = [NSMutableData dataWithLength:count];
            JHLineKeepPathPoints(points, nil, scale, selection);
        }
        [self buildLinePath:path area:area points:points selection:selection.bytes stepMode:stepMode];
    }
    [self addStroke:path area:area series:index duration:duration];
}

/// Extend a straight stroke while its slope stays within every skipped vertex's vertical error bound.
/// Preserve local extrema, gaps and repeated X coordinates. Hit tests keep the original points.
static NSUInteger JHLineStraightEnd(const CGPoint *points, NSUInteger start, NSUInteger count, CGFloat tolerance) {
    CGPoint origin = points[start];
    CGFloat low = -INFINITY, high = INFINITY;
    CGFloat direction = 0;
    NSUInteger last = start;
    for (NSUInteger i = start + 1; i < count; i++) {
        CGPoint next = points[i];
        if (!isfinite(next.y) || next.x <= points[last].x) break;
        CGFloat dy = next.y - points[last].y;
        if ((dy > 0 && direction < 0) || (dy < 0 && direction > 0)) break;
        CGFloat dx = next.x - origin.x;
        CGFloat slope = (next.y - origin.y) / dx;
        if (slope < low || slope > high) break;
        low = MAX(low, slope - tolerance / dx);
        high = MIN(high, slope + tolerance / dx);
        if (dy != 0) direction = dy;
        last = i;
    }
    return MAX(start + 1, last);
}

/// Draw ordinary lines and areas from the existing baseline, splitting segments at missing values.
- (void)buildLinePath:(UIBezierPath *)path area:(UIBezierPath *)area points:(NSData *)points
            selection:(const uint8_t *)keep stepMode:(JHLineChartStepMode)stepMode {
    CGFloat baseline = self.chartOrigin.y;
    CGFloat scale = MAX(1, self.contentScaleFactor);
    const CGPoint *coordinates = points.bytes;
    NSUInteger count = JHLinePointCount(points);
    BOOL simplify = !keep && !_pathCurve && stepMode == JHLineChartStepModeNone && count >= 512 &&
                    !_lineDashPatterns.count && fabs(coordinates[count - 1].x - coordinates[0].x) * scale <= 4 * count;
    NSUInteger i = 0;
    while (i < count) {
        CGPoint start = coordinates[i++];
        if (!isfinite(start.y)) continue;
        UIBezierPath *run = area ? [UIBezierPath bezierPath] : path;
        [run moveToPoint:start];
        CGPoint previous = start;
        for (; i < count; i++) {
            CGPoint point = coordinates[i];
            if (!isfinite(point.y)) break;
            if (keep && !keep[i]) continue;
            if (simplify) {
                i = JHLineStraightEnd(coordinates, i - 1, count, 0.25 / scale);
                point = coordinates[i];
            }
            [self appendSegment:run from:previous to:point scale:scale stepMode:stepMode];
            previous = point;
        }
        if (area) {
            [path appendPath:run];
            [run addLineToPoint:CGPointMake(previous.x, baseline)];
            [run addLineToPoint:CGPointMake(start.x, baseline)];
            [run closePath];
            [area appendPath:run];
        }
    }
}

/// Close continuous runs against their own cumulative baseline to keep positive and negative bands within their series.
- (void)buildStackedPath:(UIBezierPath *)path area:(UIBezierPath *)area points:(NSData *)points
                   bases:(NSData *)bases selection:(const uint8_t *)keep stepMode:(JHLineChartStepMode)stepMode {
    const CGPoint *coordinates = points.bytes;
    const JHLineStackedBase *baseline = bases.bytes;
    NSUInteger count = JHLinePointCount(points);
    CGFloat scale = MAX(1, self.contentScaleFactor);
    for (NSUInteger i = 0; i < count;) {
        if (!isfinite(coordinates[i].y)) {
            i++;
            continue;
        }
        NSUInteger start = i;
        BOOL negative = baseline[start].amount < 0;
        while (++i < count && isfinite(coordinates[i].y) && (baseline[i].amount < 0) == negative) {}
        NSUInteger end = i - 1;
        BOOL hasLeftCrossing = start > 0 && isfinite(coordinates[start - 1].y);
        BOOL hasRightCrossing = i < count && isfinite(coordinates[i].y);
        UIBezierPath *run = [UIBezierPath bezierPath];
        CGPoint previous = coordinates[start];
        if (hasLeftCrossing && stepMode != JHLineChartStepModeNone) {
            CGFloat x = JHLineStepX(coordinates[start - 1].x, previous.x, stepMode);
            CGFloat baseY = negative ? baseline[start].negativeY : baseline[start].positiveY;
            [run moveToPoint:CGPointMake(x, baseY)];
            [run addLineToPoint:CGPointMake(x, previous.y)];
            [run addLineToPoint:previous];
        } else if (hasLeftCrossing) {
            CGPoint crossing = JHLineStackedCrossing(coordinates, baseline, start - 1, negative);
            [run moveToPoint:crossing];
            [self appendSegment:run from:crossing to:previous scale:scale stepMode:stepMode];
        } else {
            [run moveToPoint:previous];
        }
        for (NSUInteger j = start + 1; j <= end; j++) {
            if (keep && !keep[j]) continue;
            [self appendSegment:run from:previous to:coordinates[j] scale:scale stepMode:stepMode];
            previous = coordinates[j];
        }
        if (hasRightCrossing && stepMode != JHLineChartStepModeNone) {
            CGFloat x = JHLineStepX(previous.x, coordinates[i].x, stepMode);
            CGFloat baseY = negative ? baseline[end].negativeY : baseline[end].positiveY;
            [run addLineToPoint:CGPointMake(x, previous.y)];
            [run addLineToPoint:CGPointMake(x, baseY)];
        } else if (hasRightCrossing) {
            [run addLineToPoint:JHLineStackedCrossing(coordinates, baseline, end, negative)];
        }
        [path appendPath:run];
        previous = CGPointMake(coordinates[end].x, negative ? baseline[end].negativeY : baseline[end].positiveY);
        [run addLineToPoint:previous];
        for (NSUInteger j = end; j > start; j--) {
            if (keep && !keep[j - 1]) continue;
            CGPoint point = CGPointMake(coordinates[j - 1].x, negative ? baseline[j - 1].negativeY : baseline[j - 1].positiveY);
            [self appendSegment:run from:previous to:point scale:scale stepMode:stepMode];
            previous = point;
        }
        [run closePath];
        [area appendPath:run];
    }
}

/// Color an existing shape with a gradient while retaining its stroke animation or area reveal as the mask.
- (void)mountShape:(CAShapeLayer *)shape gradients:(NSArray<NSArray<UIColor *> *> *)gradients
            index:(NSUInteger)index vertical:(BOOL)vertical {
    NSArray *colors = index < gradients.count ? gradients[index] : nil;
    CALayer *layer = shape;
    if (colors.count >= 2) {
        NSMutableArray *stops = [NSMutableArray arrayWithCapacity:colors.count];
        for (UIColor *color in colors) [stops addObject:(__bridge id)color.CGColor];
        CAGradientLayer *gradient = [CAGradientLayer layer];
        gradient.frame = self.bounds;
        gradient.colors = stops;
        if (!vertical) {
            gradient.startPoint = CGPointMake(0,0.5);
            gradient.endPoint = CGPointMake(1,0.5);
        }
        shape.bounds = self.bounds;
        shape.frame = gradient.bounds;
        if (vertical) shape.fillColor = UIColor.blackColor.CGColor;
        else shape.strokeColor = UIColor.blackColor.CGColor;
        gradient.mask = shape;
        layer = gradient;
    }
    [(_plotLayer ?: self.layer) addSublayer:layer];
    [_layerArr addObject:layer];
}

/// Apply colors and existing animations to the path and preserve the layer lifecycle across render modes.
- (void)addStroke:(UIBezierPath *)path area:(UIBezierPath *)area series:(NSUInteger)index duration:(NSTimeInterval)duration {
    if (path.empty) return;
    if (area) {
        CAShapeLayer *fill = [CAShapeLayer layer];
        fill.path = area.CGPath;
        UIColor *color = index < _contentFillColorArr.count ? _contentFillColorArr[index] : UIColor.lightGrayColor;
        fill.fillColor = color.CGColor;
        if (duration > 0) {
            CABasicAnimation *delay = [CABasicAnimation animationWithKeyPath:@"opacity"];
            delay.fromValue = @0;
            delay.toValue = @0;
            delay.duration = duration;
            [fill addAnimation:delay forKey:@"waitForStroke"];
        }
        [self mountShape:fill gradients:_areaGradientColors index:index vertical:YES];
    }
    CAShapeLayer *stroke = [CAShapeLayer layer];
    stroke.path = path.CGPath;
    // A stroke has no interior. Avoid closing and filling the path during bitmap composition.
    stroke.fillColor = nil;
    UIColor *color = [self colorForLineSeries:index];
    stroke.strokeColor = color.CGColor;
    stroke.lineWidth = _animationPathWidth > 0 ? _animationPathWidth : 2;
    if (index < _lineDashPatterns.count) {
        NSArray *pattern = _lineDashPatterns[index];
        for (NSNumber *length in pattern) {
            if (!(length.doubleValue > 0) || !isfinite(length.doubleValue)) {
                NSLog(@"JHLineChart: invalid dash length at series %lu", (unsigned long)index);
                pattern = nil;
                break;
            }
        }
        if (pattern.count) stroke.lineDashPattern = pattern;
    }
    if (duration > 0) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = duration;
        [stroke addAnimation:animation forKey:@"strokeEnd"];
    }
    [self mountShape:stroke gradients:_lineGradientColors index:index vertical:NO];
}

/// Place all point markers together when the current animation finishes.
- (void)drawPoint {
    _isEndAnimation = YES;
    if (!_hasPoint || ![self drawDenseMarkerLayer]) {
        _markerCache = nil;
        if (_hasPoint) [self drawVectorMarkers];
    }
    [self setNeedsDisplay];
}

/// Create a separate canvas whose layer coordinates match the chart's point coordinates.
- (void)addMarkerLayerInArea:(CGRect)area colors:(NSArray *)colors scale:(CGFloat)scale {
    JHLineMarkerLayer *layer = [JHLineMarkerLayer layer];
    layer.series = _pointSeries;
    layer.marker = _renderedMarker;
    layer.radius = _renderedMarkerRadius;
    layer.colors = colors;
    layer.markerCache = _markerCache;
    layer.frame = area;
    layer.bounds = area;
    layer.contentsScale = scale;
    [(_plotLayer ?: self.layer) addSublayer:layer];
    [_layerArr addObject:layer];
    [layer setNeedsDisplay];
}

/// Split large canvases along their longest edge and draw all intersecting dots in each tile so edge dots stay intact.
- (BOOL)addMarkerLayersInArea:(CGRect)area colors:(NSArray *)colors scale:(CGFloat)scale {
    if (area.size.width * area.size.height * scale * scale <= JHLineMarkerMaxTilePixels) {
        [self addMarkerLayerInArea:area colors:colors scale:scale];
        return YES;
    }
    BOOL horizontal = area.size.width >= area.size.height;
    CGFloat shortSide = horizontal ? area.size.height : area.size.width;
    CGFloat length = horizontal ? area.size.width : area.size.height;
    CGFloat tileLength = floor(JHLineMarkerMaxTilePixels / (shortSide * scale * scale));
    if (tileLength < 1) return NO;
    for (CGFloat offset = 0; offset < length; offset += tileLength) {
        CGFloat span = MIN(tileLength, length - offset);
        CGRect tile = horizontal ? CGRectMake(area.origin.x + offset, area.origin.y, span, area.size.height)
                                 : CGRectMake(area.origin.x, area.origin.y + offset, area.size.width, span);
        [self addMarkerLayerInArea:tile colors:colors scale:scale];
    }
    return YES;
}

/// Size the canvas to marker bounds and cap pixel counts for individual tiles and the whole chart.
- (BOOL)drawDenseMarkerLayer {
    NSUInteger count = 0;
    for (NSData *points in _pointSeries) count += JHLinePointCount(points);
    CGRect bounds = self.bounds;
    if (count < JHLineMarkerCanvasThreshold || CGRectIsEmpty(bounds)) return NO;

    CGRect area = CGRectNull;
    NSUInteger visibleCount = 0;
    BOOL clips = self.clipsToBounds;
    for (NSData *points in _pointSeries) {
        const CGPoint *coordinates = points.bytes;
        NSUInteger count = JHLinePointCount(points);
        for (NSUInteger i = 0; i < count; i++) {
            CGPoint point = coordinates[i];
            if (!isfinite(point.y)) continue;
            CGRect marker = JHLineMarkerRect(point, _renderedMarkerRadius);
            if (clips && !CGRectIntersectsRect(bounds, marker)) continue;
            visibleCount++;
            area = CGRectUnion(area, marker);
        }
    }
    if (visibleCount < JHLineMarkerCanvasThreshold) return NO;
    if (clips) area = CGRectIntersection(bounds, area);
    area = CGRectIntegral(area);
    CGFloat scale = MAX(1, self.contentScaleFactor);
    if (area.size.width * area.size.height * scale * scale > JHLineMarkerMaxTotalPixels) return NO;

    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:_pointSeries.count];
    for (NSUInteger i = 0; i < _pointSeries.count; i++) {
        UIColor *color = i < _pointColorArr.count ? _pointColorArr[i] : UIColor.orangeColor;
        [colors addObject:(__bridge id)color.CGColor];
    }
    if (!_renderedMarker && _renderedMarkerRadius == JHLineMarkerRadius &&
        visibleCount >= JHLineMarkerRasterThreshold && scale <= 3 && floor(scale) == scale) {
        if (_markerCache.scale != scale || ![_markerCache.colors isEqualToArray:colors]) {
            _markerCache = JHMarkerColorsSupportRaster(colors) ?
                [[JHLineMarkerCache alloc] initWithColors:colors scale:scale] : nil;
        }
    } else {
        _markerCache = nil;
    }
    return [self addMarkerLayersInArea:area colors:colors scale:scale];
}

/// Keep vector layers for sparse markers or very large ranges.
- (void)drawVectorMarkers {
    for (NSUInteger i = 0; i < _pointSeries.count; i++) {
        UIColor *color = i < _pointColorArr.count ? _pointColorArr[i] : UIColor.orangeColor;
        NSData *points = _pointSeries[i];
        const CGPoint *coordinates = points.bytes;
        NSUInteger count = JHLinePointCount(points);
        if (!_renderedMarker.usesEvenOddFillRule && count >= JHDenseLineMarkerCount &&
            CGColorGetAlpha(color.CGColor) == 1 && !CGColorGetPattern(color.CGColor)) {
            [self drawCombinedMarkers:points color:color];
            continue;
        }
        for (NSUInteger j = 0; j < count; j++) {
            CGPoint center = coordinates[j];
            if (!isfinite(center.y)) continue;
            CAShapeLayer *marker = [CAShapeLayer layer];
            marker.bounds = CGRectMake(0, 0, _renderedMarkerRadius * 2, _renderedMarkerRadius * 2);
            marker.position = center;
            JHChartSetMarker(marker, _renderedMarker, marker.bounds);
            marker.fillColor = color.CGColor;
            [(_plotLayer ?: self.layer) addSublayer:marker];
            [_layerArr addObject:marker];
        }
    }
}

/// Combine opaque markers in one path while preserving every sample's original coordinate.
- (void)drawCombinedMarkers:(NSData *)points color:(UIColor *)color {
    CGMutablePathRef path = CGPathCreateMutable();
    const CGPoint *coordinates = points.bytes;
    NSUInteger count = JHLinePointCount(points);
    for (NSUInteger i = 0; i < count; i++) {
        CGPoint point = coordinates[i];
        if (!isfinite(point.y)) continue;
        JHChartAppendMarker(path, _renderedMarker, JHLineMarkerRect(point, _renderedMarkerRadius));
    }
    if (CGPathIsEmpty(path)) {
        CGPathRelease(path);
        return;
    }
    CAShapeLayer *markers = [CAShapeLayer layer];
    markers.path = path;
    markers.fillColor = color.CGColor;
    CGPathRelease(path);
    [(_plotLayer ?: self.layer) addSublayer:markers];
    [_layerArr addObject:markers];
}

/// Try placing labels above and below points, giving earlier series priority for occupied space.
- (CGRect)labelRectForPoint:(CGPoint)point size:(CGSize)size occupied:(NSArray<NSValue *> *)occupied {
    CGRect rect = CGRectMake(point.x - size.width / 2, point.y - size.height - 3, size.width, size.height);
    for (NSUInteger attempt = 0; attempt < 2; attempt++) {
        BOOL intersects = NO;
        for (NSValue *value in occupied) {
            if (CGRectIntersectsRect(rect, value.CGRectValue)) {
                intersects = YES;
                break;
            }
        }
        if (!intersects) return rect;
        rect.origin.y = point.y + 3;
    }
    return CGRectNull;
}

/// Draw guide lines and data labels by source index and reuse the same snapshot on redraw.
- (void)drawPositionLineWithContext:(CGContextRef)context {
    if (!_showValueLeadingLine && !_showPointDescription) return;
    NSMutableArray *occupied = [NSMutableArray array];
    for (NSUInteger m = 0; m < _pointSeries.count; m++) {
        NSData *points = _pointSeries[m];
        const CGPoint *coordinates = points.bytes;
        NSUInteger count = JHLinePointCount(points);
        BOOL dense = count > 1 &&
            (coordinates[count - 1].x - coordinates[0].x) / (count - 1) < JHMinimumAnnotationSpacing;
        CGFloat nextAnnotationX = -CGFLOAT_MAX;
        for (NSUInteger i = 0; i < count; i++) {
            CGPoint p = coordinates[i];
            if (!isfinite(p.y)) continue;
            // Thin labels when adjacent points are too close for text and dashed guides, while keeping points and curves.
            if (dense && p.x < nextAnnotationX) continue;
            nextAnnotationX = p.x + JHMinimumAnnotationSpacing;
            if (_showValueLeadingLine) {
                UIColor *color = m < _positionLineColorArr.count ? _positionLineColorArr[m] : UIColor.orangeColor;
                [self drawLineWithContext:context andStarPoint:CGPointMake(self.chartOrigin.x, p.y) andEndPoint:p andIsDottedLine:YES andColor:color];
                [self drawLineWithContext:context andStarPoint:CGPointMake(p.x, self.chartOrigin.y) andEndPoint:p andIsDottedLine:YES andColor:color];
            }
            if (_showPointDescription) {
                NSUInteger index = _firstDataIndex + i;
                id value = _displaySeries[m][index];
                NSString *label = _pointLabelFormatter ? _pointLabelFormatter(m, index, [value doubleValue]) :
                    [NSString stringWithFormat:@"(%@,%@)", [self displayLabelAtIndex:index], value];
                if (!label.length) continue;
                CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(100, 25) textFont:_valueFontSize aimString:label];
                UIColor *color = m < _pointNumberColorArr.count ? _pointNumberColorArr[m] : UIColor.orangeColor;
                CGRect rect = [self labelRectForPoint:p size:size occupied:occupied];
                if (CGRectIsNull(rect)) continue;
                [occupied addObject:[NSValue valueWithCGRect:rect]];
                [self drawText:label andContext:context atPoint:rect.origin
                     WithColor:color andFontSize:_valueFontSize];
            }
        }
    }
}

/// Normalize domain coordinates once and reuse them during panning and zooming.
- (void)prepareContinuousAxis {
    _continuousCoordinates = nil;
    if ([self hasNegativeX] || !_xValues.count) return;
    NSMutableData *data = [NSMutableData dataWithLength:_xValues.count * sizeof(double)];
    double *values = data.mutableBytes;
    BOOL dates = [_xValues.firstObject isKindOfClass:NSDate.class];
    for (NSUInteger i = 0; i < _xValues.count; i++) {
        id input = _xValues[i];
        if (![input isKindOfClass:dates ? NSDate.class : NSNumber.class]) return;
        double value = dates ? [input timeIntervalSinceReferenceDate] : [input doubleValue];
        if (!isfinite(value) || (i && value < values[i - 1])) return;
        values[i] = value;
    }
    double first = values[0], span = values[_xValues.count - 1] - first;
    if (!isfinite(span)) {
        for (NSUInteger i = 0; i < _xValues.count; i++) values[i] *= 0.5;
        first = values[0];
        span = values[_xValues.count - 1] - first;
    }
    for (NSUInteger i = 0; i < _xValues.count; i++) values[i] = span > 0 ? (values[i] - first) / span : 0;
    _continuousCoordinates = data;
}

/// Keep category text and format dates only for visible ticks or selection readouts.
- (id)displayLabelAtIndex:(NSUInteger)index {
    id label = _xLabels[index];
    if (!_continuousCoordinates) return label;
    if (_displayXOverrides && _displayXOverrides[index] != NSNull.null) return _displayXOverrides[index];
    if (![label isKindOfClass:NSDate.class]) return label;
    return _xDateFormatter ? [_xDateFormatter stringFromDate:label] :
        [NSDateFormatter localizedStringFromDate:label dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
}

/// Read continuous coordinates or legacy category indexes.
- (double)axisFractionAtIndex:(NSUInteger)index {
    if (_continuousCoordinates) return ((const double *)_continuousCoordinates.bytes)[index];
    return _xLabels.count > 1 ? index / (double)(_xLabels.count - 1) : 0;
}

/// Find viewport endpoints with distinct left and right bounds for duplicate X values.
- (NSUInteger)axisIndexForFraction:(double)value upper:(BOOL)upper {
    NSUInteger first = 0, last = _xLabels.count;
    while (first < last) {
        NSUInteger middle = first + (last - first) / 2;
        double candidate = [self axisFractionAtIndex:middle];
        if (candidate < value || (upper && candidate == value)) first = middle + 1;
        else last = middle;
    }
    return first;
}

/// Include a neighboring sample at each end so lines remain continuous across viewport edges.
- (NSRange)viewportIndexesIncludingNeighbors:(BOOL)neighbors {
    if (!_enablesViewportInteraction || [self hasNegativeX]) return NSMakeRange(0, _xLabels.count);
    NSUInteger first = [self axisIndexForFraction:_viewportStart upper:NO];
    NSUInteger last = [self axisIndexForFraction:_viewportEnd upper:YES];
    if (neighbors && first) first--;
    if (neighbors && last < _xLabels.count) last++;
    return NSMakeRange(first, last - first);
}

/// Coalesce gesture events within a frame and preserve the global Y-axis scale.
- (BOOL)setViewportFromFraction:(double)start toFraction:(double)end {
    if (!isfinite(start) || !isfinite(end) || start < 0 || end > 1 || end - start < JHMinimumViewportSpan) return NO;
    if (_viewportStart != start || _viewportEnd != end) {
        _viewportStart = start;
        _viewportEnd = end;
        _viewportDirty = YES;
        [self setNeedsLayout];
        if (self.observesChartEvents) [self emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
            details:@{@"source":@"line", @"start":@(start), @"end":@(end)}];
    }
    return YES;
}

/// Install recognizers only when the caller opts into interaction.
- (void)setEnablesViewportInteraction:(BOOL)enabled {
    if (_enablesViewportInteraction == enabled) return;
    _enablesViewportInteraction = enabled;
    if (enabled) {
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleLinePan:)];
        pan.maximumNumberOfTouches = 1;
        pan.delegate = self;
        UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handleLinePinch:)];
        pinch.delegate = self;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(inspectLine:)];
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(inspectLine:)];
        [tap requireGestureRecognizerToFail:press];
        _lineGestures = @[pan, pinch, tap, press];
        for (UIGestureRecognizer *recognizer in _lineGestures) [self addGestureRecognizer:recognizer];
    } else {
        for (UIGestureRecognizer *recognizer in _lineGestures) [self removeGestureRecognizer:recognizer];
        _lineGestures = nil;
    }
    _viewportDirty = YES;
    [self setNeedsLayout];
}

/// Allow horizontal browsing without taking vertical gestures from the parent scroll view.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (![super gestureRecognizerShouldBegin:gesture]) return NO;
    BOOL pan = [gesture isKindOfClass:UIPanGestureRecognizer.class];
    if (![_lineGestures containsObject:gesture] || (!pan && ![gesture isKindOfClass:UIPinchGestureRecognizer.class])) {
        return YES;
    }
    if ([self hasNegativeX]) return NO;
    if (pan) {
        CGPoint velocity = [(UIPanGestureRecognizer *)gesture velocityInView:self];
        return fabs(velocity.x) > fabs(velocity.y);
    }
    return YES;
}

/// Map gesture movement to the current viewport's data domain.
- (void)handleLinePan:(UIPanGestureRecognizer *)gesture {
    if ([self hasNegativeX]) return;
    if (_enablesRangeSelection) {
        [self handleRangePan:gesture];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _gestureStart = _viewportStart;
        _gestureEnd = _viewportEnd;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        double span = _gestureEnd - _gestureStart;
        double start = _gestureStart - [gesture translationInView:self].x * span / MAX(1, _xLength - kXandYSpaceForSuperView);
        [self shiftViewportTo:start span:span];
    }
}

/// Keep the value at the center of the pinch stable while zooming.
- (void)handleLinePinch:(UIPinchGestureRecognizer *)gesture {
    if ([self hasNegativeX]) return;
    double anchor = ([gesture locationInView:self].x - self.chartOrigin.x) / MAX(1, _xLength - kXandYSpaceForSuperView);
    anchor = MAX(0, MIN(1, anchor));
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _gestureStart = _viewportStart;
        _gestureEnd = _viewportEnd;
        _pinchAnchor = _gestureStart + (_gestureEnd - _gestureStart) * anchor;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        double span = MAX(0.00001, MIN(1, (_gestureEnd - _gestureStart) / MAX(0.001, gesture.scale)));
        [self shiftViewportTo:_pinchAnchor - span * anchor span:span];
    }
}

/// Preserve the window width and clamp at either end.
- (void)shiftViewportTo:(double)start span:(double)span {
    start = MAX(0, MIN(1 - span, start));
    [self setViewportFromFraction:start toFraction:MIN(1, start + span)];
}

/// Inspect source data on a tap or while dragging after a long press.
- (void)inspectLine:(UIGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged ||
        ([gesture isKindOfClass:UITapGestureRecognizer.class] && gesture.state == UIGestureRecognizerStateEnded)) {
        [self selectSampleNearPoint:[gesture locationInView:self]];
    }
}

/// Binary-search nearby samples in each projected series and choose by screen distance.
- (BOOL)selectSampleNearPoint:(CGPoint)point {
    CGRect plot = CGRectMake(CGRectGetMinX(self.bounds) + self.contentInsets.left,
                             CGRectGetMinY(self.bounds) + self.contentInsets.top, _xLength, _yLength);
    if (!CGRectContainsPoint(plot, point)) { [self dismissTooltip]; return NO; }
    if (_sampledViewport) return [self selectOriginalViewportPoint:point plot:plot];
    NSUInteger series = NSNotFound, index = NSNotFound;
    CGPoint selected = CGPointZero;
    NSRange visible = [self viewportIndexesIncludingNeighbors:NO];
    double best = INFINITY;
    for (NSUInteger m = 0; m < _pointSeries.count; m++) {
        NSData *data = _pointSeries[m];
        const CGPoint *points = data.bytes;
        NSUInteger count = JHLinePointCount(data), low = 0, high = count;
        while (low < high) {
            NSUInteger middle = low + (high - low) / 2;
            if (points[middle].x < point.x) low = middle + 1;
            else high = middle;
        }
        for (NSUInteger side = 0; side < 2; side++) {
            NSUInteger cursor = low;
            while (side ? cursor < count : cursor > 0) {
                NSUInteger i = side ? cursor++ : --cursor;
                CGPoint sample = points[i];
                if (fabs(sample.x - point.x) >= best) break;
                if (!NSLocationInRange(_firstDataIndex + i, visible)) continue;
                if (!isfinite(sample.y) || !CGRectContainsPoint(CGRectInset(plot, -0.5, -0.5), sample)) continue;
                double distance = hypot(sample.x - point.x, sample.y - point.y);
                if (distance >= best) continue;
                best = distance;
                selected = sample;
                series = m;
                index = _firstDataIndex + i;
            }
        }
    }
    if (index == NSNotFound) {
        [self clearPointSelection];
        return NO;
    }
    double value = JHLineSampleValue(_displaySeries[series][index]);
    [self presentSelection:index series:series value:value point:selected plot:plot notify:YES];
    return YES;
}

/// Reuse two layers for the selection readout so dragging does not redraw the data series.
- (void)showSelectionAtPoint:(CGPoint)point plot:(CGRect)plot text:(id)text {
    if (!_selectionGuide) {
        _selectionGuide = [CAShapeLayer layer];
        _selectionGuide.zPosition = 2;
        _selectionGuide.strokeColor = UIColor.grayColor.CGColor;
        _selectionGuide.fillColor = nil;
        _selectionGuide.lineDashPattern = @[@3, @3];
        _selectionText = [CATextLayer layer];
        _selectionText.zPosition = 2;
        _selectionText.fontSize = 12;
        _selectionText.wrapped = YES;
        _selectionText.alignmentMode = kCAAlignmentCenter;
        _selectionText.backgroundColor = UIColor.darkGrayColor.CGColor;
        _selectionText.foregroundColor = UIColor.whiteColor.CGColor;
        _selectionText.cornerRadius = 4;
        _selectionText.truncationMode = kCATruncationEnd;
        [self.layer addSublayer:_selectionGuide];
        [self.layer addSublayer:_selectionText];
    }
    UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(point.x - 4, point.y - 4, 8, 8)];
    [path moveToPoint:CGPointMake(point.x, CGRectGetMinY(plot))];
    [path addLineToPoint:CGPointMake(point.x, CGRectGetMaxY(plot))];
    NSString *plain = [text isKindOfClass:NSAttributedString.class] ? [(NSAttributedString *)text string] : text;
    NSArray<NSString *> *lines = [plain componentsSeparatedByString:@"\n"];
    NSDictionary *font = @{NSFontAttributeName:[UIFont systemFontOfSize:12]};
    CGFloat width = 0;
    for (NSString *line in lines) width = MAX(width, ceil([line sizeWithAttributes:font].width));
    width = MIN(plot.size.width, width + 12);
    CGFloat height = MIN(plot.size.height, 4 + 15 * lines.count);
    CGFloat x = MAX(CGRectGetMinX(plot), MIN(CGRectGetMaxX(plot) - width, point.x - width / 2));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _selectionGuide.hidden = NO;
    _selectionText.hidden = self.tooltipViewProvider != nil;
    _selectionGuide.path = path.CGPath;
    _selectionText.contentsScale = self.contentScaleFactor;
    _selectionText.string = text;
    _selectionText.frame = CGRectMake(x, CGRectGetMinY(plot), width, height);
    [CATransaction commit];
}

/// For narrow cubic strokes sample t = 1/8, 3/8, 5/8, 7/8. At equal Y the maximum horizontal
/// error is below 0.045 times the segment width, or half a device pixel for widths up to eleven.
static void JHAppendNarrowCubic(UIBezierPath *path, CGPoint start, CGPoint end) {
    CGFloat dx = end.x - start.x, dy = end.y - start.y;
    [path addLineToPoint:CGPointMake(start.x + dx * (85.0/512), start.y + dy * (11.0/256))];
    [path addLineToPoint:CGPointMake(start.x + dx * (207.0/512), start.y + dy * (81.0/256))];
    [path addLineToPoint:CGPointMake(end.x - dx * (207.0/512), end.y - dy * (81.0/256))];
    [path addLineToPoint:CGPointMake(end.x - dx * (85.0/512), end.y - dy * (11.0/256))];
    [path addLineToPoint:end];
}

/// Place the step transition at the left edge, midpoint, or right edge.
- (void)appendSegment:(UIBezierPath *)path from:(CGPoint)start to:(CGPoint)end
                scale:(CGFloat)scale stepMode:(JHLineChartStepMode)stepMode {
    if (stepMode == JHLineChartStepModeNone) {
        CGFloat width = fabs(end.x - start.x) * scale;
        if (_pathCurve && width > 5.8 && width <= 11) {
            JHAppendNarrowCubic(path, start, end);
        } else {
            JHPathAppendSegment(path, start, end, _pathCurve, scale);
        }
        return;
    }
    CGFloat x = JHLineStepX(start.x, end.x, stepMode);
    [path addLineToPoint:CGPointMake(x, start.y)];
    [path addLineToPoint:CGPointMake(x, end.y)];
    [path addLineToPoint:end];
}

/// Expose original values and actual date or numeric coordinates to VoiceOver.
- (AXChartDescriptor *)makeChartAccessibilityDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0)) {
    NSArray *axis = _xLabels;
    if (!_continuousCoordinates && [axis.firstObject isKindOfClass:NSNumber.class]) {
        NSMutableArray *labels = [NSMutableArray arrayWithCapacity:axis.count];
        for (id value in axis) [labels addObject:[value description]];
        axis = labels;
    }
    return [self descriptorWithXValues:axis direction:AXChartContentDirectionLeftToRight
                           seriesCount:_displaySeries.count continuous:YES xLabels:^NSString *(NSUInteger index) {
        return [[self displayLabelAtIndex:index] description];
    } values:^double(NSUInteger series, NSUInteger index) {
        NSArray *values = self.displaySeries[series];
        return index < values.count ? JHLineSampleValue(values[index]) : NAN;
    }];
}

/// Cache extrema and gaps per block, reprojecting only visible blocks during zooming.
- (void)prepareViewportExtrema {
    NSMutableArray *allValues = [NSMutableArray arrayWithCapacity:_displaySeries.count];
    NSMutableArray *allBlocks = [NSMutableArray arrayWithCapacity:_displaySeries.count];
    for (NSArray *series in _displaySeries) {
        NSUInteger count = MIN(series.count, _xLabels.count);
        NSMutableData *values = [NSMutableData dataWithLength:count * sizeof(double)];
        NSMutableData *blocks = [NSMutableData dataWithLength:((count + JHLineViewportBlockSize - 1) /
            JHLineViewportBlockSize) * sizeof(JHLineViewportBlock)];
        double *raw = values.mutableBytes;
        JHLineViewportBlock *extrema = blocks.mutableBytes;
        for (NSUInteger start = 0; start < count; start += JHLineViewportBlockSize) {
            JHLineViewportBlock *block = extrema + start / JHLineViewportBlockSize;
            double minimum = INFINITY, maximum = -INFINITY;
            for (NSUInteger i = start; i < MIN(count, start + JHLineViewportBlockSize); i++) {
                double value = raw[i] = JHLineSampleValue(series[i]);
                if (!isfinite(value)) {
                    block->hasGap = YES;
                    continue;
                }
                if (value < minimum) { minimum = value; block->lowest = i; }
                if (value > maximum) { maximum = value; block->highest = i; }
            }
        }
        [allValues addObject:values];
        [allBlocks addObject:blocks];
    }
    _viewportRawValues = allValues;
    _viewportBlocks = allBlocks;
}

/// Project original samples with the standard line chart axes.
- (CGPoint)viewportPointForSeries:(NSUInteger)series index:(NSUInteger)index {
    const double *values = _viewportRawValues[series].bytes;
    double value = values[index];
    BOOL second = series >= _leftSeriesCount || ([self hasNegativeY] && value < 0);
    CGFloat y = isfinite(value) ? self.chartOrigin.y - JHLineHeightForValue(value, _viewportScaleMinimum,
        second ? _viewportOtherSpacing : _viewportUpperSpacing, second ? _viewportOtherTicks : _viewportUpperTicks) : NAN;
    return CGPointMake([self xForIndex:index], y);
}

/// For blocks within one device-pixel column, keep endpoints and extrema. Process each point in blocks that cross columns or include gaps.
- (NSData *)sampledViewportPointsForSeries:(NSUInteger)series start:(NSUInteger)start end:(NSUInteger)end {
    const JHLineViewportBlock *blocks = _viewportBlocks[series].bytes;
    CGFloat scale = MAX(1, _renderedScale);
    NSMutableData *data = [NSMutableData dataWithCapacity:MIN(end - start, (NSUInteger)MAX(1, _xLength * scale * 6)) * sizeof(CGPoint)];
    for (NSUInteger i = start; i < end;) {
        NSUInteger blockEnd = i + JHLineViewportBlockSize;
        if (i % JHLineViewportBlockSize == 0 && blockEnd <= end && !blocks[i / JHLineViewportBlockSize].hasGap &&
            floor([self xForIndex:i] * scale / 2) == floor([self xForIndex:blockEnd - 1] * scale / 2)) {
            JHLineViewportBlock block = blocks[i / JHLineViewportBlockSize];
            NSUInteger indexes[] = {i, MIN(block.lowest, block.highest), MAX(block.lowest, block.highest), blockEnd - 1};
            for (NSUInteger j = 0; j < 4; j++) {
                if (j && indexes[j] == indexes[j - 1]) continue;
                CGPoint point = [self viewportPointForSeries:series index:indexes[j]];
                [data appendBytes:&point length:sizeof(point)];
            }
            i = blockEnd;
        } else {
            CGPoint point = [self viewportPointForSeries:series index:i++];
            [data appendBytes:&point length:sizeof(point)];
        }
    }
    return data;
}

/// When paths are sampled, binary-search source data so each series still selects the original point.
- (BOOL)selectOriginalViewportPoint:(CGPoint)point plot:(CGRect)plot {
    double fraction = _viewportStart + (point.x - self.chartOrigin.x) /
        MAX(1, _xLength - kXandYSpaceForSuperView) * (_viewportEnd - _viewportStart);
    NSUInteger middle = [self axisIndexForFraction:fraction upper:NO];
    NSRange range = [self viewportIndexesIncludingNeighbors:NO];
    NSUInteger series = NSNotFound, index = NSNotFound;
    CGPoint selected = CGPointZero;
    double best = INFINITY;
    for (NSUInteger m = 0; m < _viewportRawValues.count; m++) {
        NSUInteger end = MIN(NSMaxRange(range), _viewportRawValues[m].length / sizeof(double));
        if (end <= range.location) continue;
        NSUInteger start = MAX(_firstDataIndex, range.location);
        if (end <= start) continue;
        NSUInteger split = MAX(start, MIN(middle, end));
        for (NSUInteger side = 0; side < 2; side++) {
            NSUInteger cursor = split;
            while (side ? cursor < end : cursor > start) {
                NSUInteger i = side ? cursor++ : --cursor;
                CGPoint sample = [self viewportPointForSeries:m index:i];
                if (fabs(sample.x - point.x) >= best) break;
                if (!isfinite(sample.y) || !CGRectContainsPoint(CGRectInset(plot, -0.5, -0.5), sample)) continue;
                double distance = hypot(sample.x - point.x, sample.y - point.y);
                if (distance < best) {
                    best = distance;
                    selected = sample;
                    series = m;
                    index = i;
                }
            }
        }
    }
    if (index == NSNotFound) {
        [self clearPointSelection];
        return NO;
    }
    double value = ((const double *)_viewportRawValues[series].bytes)[index];
    [self presentSelection:index series:series value:value point:selected plot:plot notify:YES];
    return YES;
}

/// Let VoiceOver read every original sample even when the audio graph is downsampled.
- (void)accessibilityIncrement {
    [self moveAccessibilitySampleBy:1];
}

/// Browse the same original series in reverse.
- (void)accessibilityDecrement {
    [self moveAccessibilitySampleBy:-1];
}

/// Report valid series values by original index.
- (void)moveAccessibilitySampleBy:(NSInteger)delta {
    if (!_displaySeries.count || !_xLabels.count) return;
    NSInteger position = MAX(0, MIN((NSInteger)_xLabels.count - 1, _accessibilitySampleIndex + delta));
    _accessibilitySampleIndex = position;
    NSMutableArray *parts = [NSMutableArray arrayWithObject:[[self displayLabelAtIndex:position] description]];
    for (NSUInteger i = 0; i < _displaySeries.count; i++) {
        NSArray *values = _displaySeries[i];
        double value = (NSUInteger)position < values.count ? JHLineSampleValue(values[position]) : NAN;
        if (!isfinite(value)) continue;
        NSString *name = [self accessibilityNameForSeries:i];
        NSString *number = [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
        [parts addObject:[NSString stringWithFormat:@"%@ %@", name, number]];
    }
    self.accessibilityValue = [parts componentsJoinedByString:@", "];
}

/// Validate coordinate count and type, rejecting mixed dates and numbers.
static double JHLineDomainValue(id value, BOOL dates) {
    if (dates) return [value isKindOfClass:NSDate.class] ? [value timeIntervalSinceReferenceDate] : NAN;
    return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : NAN;
}

/// Map a domain coordinate into the submitted data range.
- (double)fractionForDomainValue:(id)value {
    if (!_continuousCoordinates) return NAN;
    BOOL dates = [_xLabels.firstObject isKindOfClass:NSDate.class];
    double first = JHLineDomainValue(_xLabels.firstObject, dates);
    double last = JHLineDomainValue(_xLabels.lastObject, dates);
    double x = JHLineDomainValue(value, dates);
    if (!isfinite(x)) return NAN;
    if (last == first) return x == first ? 0 : x < first ? -1 : 2;
    if (x < first) return -1;
    if (x > last) return 2;
    if (!isfinite(last - first)) return (x * 0.5 - first * 0.5) / (last * 0.5 - first * 0.5);
    return (x - first) / (last - first);
}

/// Find the sample nearest a screen X coordinate, optionally restricting the search to the viewport.
- (NSUInteger)nearestIndexForFraction:(double)fraction range:(NSRange)range {
    if (!range.length || !isfinite(fraction)) return NSNotFound;
    NSUInteger next = [self axisIndexForFraction:fraction upper:NO];
    if (next <= range.location) return range.location;
    if (next >= NSMaxRange(range)) return NSMaxRange(range) - 1;
    return [self axisFractionAtIndex:next] - fraction < fraction - [self axisFractionAtIndex:next - 1] ? next : next - 1;
}

/// Keep original indexes for displayed series and skip missing or hidden entries.
- (NSDictionary<NSNumber *, NSNumber *> *)visibleValuesAtIndex:(NSUInteger)index {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSUInteger series = 0; series < _displaySeries.count; series++) {
        NSArray *samples = _displaySeries[series];
        if (index >= samples.count) continue;
        double value = JHLineSampleValue(samples[index]);
        if (isfinite(value)) values[@(series)] = @(value);
    }
    return values;
}

/// Prefer public series names, falling back to spoken and default names.
- (NSString *)nameForSeries:(NSUInteger)series {
    if (series < _seriesNames.count) return _seriesNames[series];
    if (series < self.chartAccessibilitySeriesNames.count) return self.chartAccessibilitySeriesNames[series];
    return [NSString stringWithFormat:NSLocalizedString(@"Series %lu", nil), (unsigned long)series + 1];
}

/// Allow a separate spoken name. Otherwise, use the legend name.
- (NSString *)accessibilityNameForSeries:(NSUInteger)series {
    if (series < self.chartAccessibilitySeriesNames.count) return self.chartAccessibilitySeriesNames[series];
    return [self nameForSeries:series];
}

/// Reuse stroke colors in the legend and selection readout.
- (UIColor *)colorForLineSeries:(NSUInteger)series {
    return series < _valueLineColorArr.count ? _valueLineColorArr[series] : UIColor.orangeColor;
}

/// Notify both the legacy tap callback and the domain-aligned callback on user selection.
- (void)presentSelection:(NSUInteger)index series:(NSUInteger)series value:(double)value
                   point:(CGPoint)point plot:(CGRect)plot notify:(BOOL)notify {
    NSDictionary *values = (_showsAllSeriesInSelection || _domainSelectionHandler) ? [self visibleValuesAtIndex:index] : nil;
    id text = [NSString stringWithFormat:@"%@  %.8g", [self displayLabelAtIndex:index], value];
    if (_showsAllSeriesInSelection) {
        NSDictionary *style = @{NSForegroundColorAttributeName:UIColor.whiteColor};
        NSMutableAttributedString *callout = [[NSMutableAttributedString alloc]
            initWithString:[[self displayLabelAtIndex:index] description] attributes:style];
        for (NSNumber *key in [[values allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
            NSUInteger i = key.unsignedIntegerValue;
            NSString *row = [NSString stringWithFormat:@"\n● %@  %.8g", [self nameForSeries:i], [values[key] doubleValue]];
            NSUInteger start = callout.length;
            [callout appendAttributedString:[[NSAttributedString alloc] initWithString:row attributes:style]];
            [callout addAttribute:NSForegroundColorAttributeName value:[self colorForLineSeries:i] range:NSMakeRange(start + 1, 1)];
        }
        [callout addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:12] range:NSMakeRange(0, callout.length)];
        text = callout;
    }
    [self showSelectionAtPoint:point plot:plot text:text];
    id domain = _xLabels[index];
    if (notify && _selectionHandler) _selectionHandler(self, series, index, value);
    if (notify && _domainSelectionHandler) _domainSelectionHandler(self, domain, values);
    if (!self.observesChartEvents) return;
    NSDictionary *details = @{@"source":@"point", @"index":@(index), @"secondaryIndex":@(series), @"x":domain, @"value":@(value)};
    if (notify) [self emitChartEvent:JHChartEventSelection details:details];
    else [self restoreTooltipIfNeeded:details];
}

/// Clear the readout so a linked chart without a corresponding sample does not show a stale selection.
- (void)clearPointSelection {
    [self dismissTooltip];
    _selectionGuide.hidden = YES;
    _selectionText.hidden = YES;
}

/// Look up the actual displayed sample, excluding neighbors kept solely for drawing continuity.
- (CGPoint)displayedPointAtIndex:(NSUInteger)index series:(NSUInteger)series {
    if (series >= _displaySeries.count || series >= _pointSeries.count || index >= [_displaySeries[series] count] ||
        index < _firstDataIndex || !NSLocationInRange(index,[self viewportIndexesIncludingNeighbors:NO]))
        return CGPointMake(NAN,NAN);
    if (_sampledViewport) return [self viewportPointForSeries:series index:index];
    NSData *points = _pointSeries[series];
    NSUInteger offset = index - _firstDataIndex;
    return offset < JHLinePointCount(points) ? ((const CGPoint *)points.bytes)[offset] : CGPointMake(NAN,NAN);
}

/// Synchronize by domain coordinate without re-emitting programmatic selections.
- (BOOL)selectXValue:(id)xValue {
    [self layoutIfNeeded];
    [self clearPointSelection];
    double fraction = [self fractionForDomainValue:xValue];
    if (!isfinite(fraction)) return NO;
    double start = _enablesViewportInteraction ? _viewportStart : 0;
    double end = _enablesViewportInteraction ? _viewportEnd : 1;
    if (fraction < start || fraction > end) return NO;
    NSUInteger index = [self nearestIndexForFraction:fraction range:[self viewportIndexesIncludingNeighbors:NO]];
    if (index == NSNotFound || index < _firstDataIndex) return NO;
    NSDictionary *values = [self visibleValuesAtIndex:index];
    NSNumber *key = [[values.allKeys sortedArrayUsingSelector:@selector(compare:)] firstObject];
    if (!key) return NO;
    NSUInteger series = key.unsignedIntegerValue;
    CGPoint point = [self displayedPointAtIndex:index series:series];
    if (!isfinite(point.y)) return NO;
    [self presentSelection:index series:series value:[values[key] doubleValue] point:point
                      plot:[self selectionPlot] notify:NO];
    return YES;
}

/// Use the viewport's plot rectangle for the selection layer.
- (CGRect)selectionPlot {
    return CGRectMake(CGRectGetMinX(self.bounds) + self.contentInsets.left,
                      CGRectGetMinY(self.bounds) + self.contentInsets.top, _xLength, _yLength);
}

/// Synchronize selected ranges using original X endpoints across differing sample rates.
- (BOOL)selectXRangeFrom:(id)lower to:(id)upper {
    [self layoutIfNeeded];
    double first = [self fractionForDomainValue:lower], last = [self fractionForDomainValue:upper];
    double visibleStart = _enablesViewportInteraction ? _viewportStart : 0;
    double visibleEnd = _enablesViewportInteraction ? _viewportEnd : 1;
    if (!isfinite(first) || !isfinite(last) || first > last || last < visibleStart || first > visibleEnd) {
        [self clearXRangeSelection];
        return NO;
    }
    NSUInteger start = [self axisIndexForFraction:first upper:NO];
    NSUInteger end = [self axisIndexForFraction:last upper:YES];
    _highlightedRange = NSMakeRange(start, end - start);
    _highlightStart = MAX(0, first);
    _highlightEnd = MIN(1, last);
    [self drawSelectedRange];
    return YES;
}

/// Clear the explicit range selection.
- (void)clearXRangeSelection {
    _highlightedRange = NSMakeRange(0, 0);
    _highlightStart = NAN;
    _highlightEnd = NAN;
    [_rangeLayer removeFromSuperlayer];
    _rangeLayer = nil;
    _rangeAnchor = NSNotFound;
}

/// Reproject the selected range on zoom and clip it to the active data window.
- (void)drawSelectedRange {
    if (!isfinite(_highlightStart) || !_xLabels.count || [self hasNegativeX]) {
        _rangeLayer.hidden = YES;
        return;
    }
    CGRect plot = [self selectionPlot];
    double start = _enablesViewportInteraction ? _viewportStart : 0;
    double end = _enablesViewportInteraction ? _viewportEnd : 1;
    CGFloat width = MAX(0, plot.size.width - kXandYSpaceForSuperView);
    CGFloat left = CGRectGetMinX(plot) + width * ((MAX(start, _highlightStart) - start) / (end - start));
    CGFloat right = CGRectGetMinX(plot) + width * ((MIN(end, _highlightEnd) - start) / (end - start));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!_rangeLayer) {
        _rangeLayer = [CALayer layer];
        _rangeLayer.backgroundColor = [UIColor colorWithRed:0.17 green:0.42 blue:0.79 alpha:0.16].CGColor;
        _rangeLayer.zPosition = 1;
        [self.layer addSublayer:_rangeLayer];
    }
    _rangeLayer.hidden = left > right || CGRectIsEmpty(plot);
    _rangeLayer.frame = CGRectMake(left, plot.origin.y, MAX(1, right - left), plot.size.height);
    [CATransaction commit];
}

/// In range mode, drag with one finger and report both ends of the closed interval when the gesture ends.
- (void)handleRangePan:(UIPanGestureRecognizer *)gesture {
    CGPoint point = [gesture locationInView:self];
    CGRect plot = [self selectionPlot];
    double fraction = _viewportStart + (point.x - CGRectGetMinX(plot)) /
        MAX(1, _xLength - kXandYSpaceForSuperView) * (_viewportEnd - _viewportStart);
    NSUInteger current = [self nearestIndexForFraction:fraction range:[self viewportIndexesIncludingNeighbors:NO]];
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _rangeAnchor = CGRectContainsPoint(plot, point) ? current : NSNotFound;
    }
    if (gesture.state == UIGestureRecognizerStateCancelled || gesture.state == UIGestureRecognizerStateFailed) {
        BOOL active = _rangeAnchor != NSNotFound;
        [self clearXRangeSelection];
        if (active) [self emitChartEvent:JHChartEventRange phase:UIGestureRecognizerStateCancelled details:nil];
        return;
    }
    if (_rangeAnchor == NSNotFound || current == NSNotFound || _rangeAnchor >= _xLabels.count) return;
    NSUInteger start = MIN(_rangeAnchor, current), end = MAX(_rangeAnchor, current);
    _highlightedRange = NSMakeRange(start, end - start + 1);
    _highlightStart = [self axisFractionAtIndex:start];
    _highlightEnd = [self axisFractionAtIndex:end];
    [self drawSelectedRange];
    id lower = _xLabels[start], upper = _xLabels[end];
    if (gesture.state == UIGestureRecognizerStateEnded) {
        _rangeAnchor = NSNotFound;
        if (_rangeSelectionHandler) _rangeSelectionHandler(self, lower, upper);
    }
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventRange phase:gesture.state
        details:@{@"source":@"line", @"start":@(start), @"end":@(end), @"lower":lower, @"upper":upper}];
}

/// Provide separate legend buttons that support both touch and VoiceOver.
- (UIScrollView *)seriesLegendView {
    if (!_legendScroll) {
        _legendScroll = [[JHChartSeriesLegend alloc] initWithChart:self];
        [self updateSeriesLegend];
    }
    return _legendScroll;
}

/// Update the legend with current visibility and series names.
- (void)updateSeriesLegend {
    if (!_legendScroll) return;
    NSMutableArray *style = [NSMutableArray arrayWithCapacity:_displaySeries.count];
    for (NSUInteger i = 0; i < _displaySeries.count; i++) [style addObject:@[[self nameForSeries:i], [self colorForLineSeries:i]]];
    [_legendScroll updateItems:style];
}

/// Reproject visible series and update automatic axes and stack totals when the legend changes.
- (void)setHiddenSeriesIndexes:(NSIndexSet *)indexes {
    if (_hiddenSeriesIndexes == indexes || [_hiddenSeriesIndexes isEqual:indexes]) return;
    _hiddenSeriesIndexes = [indexes copy];
    if (_displaySeries) [self refreshSubmittedSeriesWithDuration:0];
}

/// Synchronize series names with the legend and VoiceOver immediately.
- (void)setSeriesNames:(NSArray<NSString *> *)names {
    _seriesNames = [names copy];
    [self updateSeriesLegend];
    [self invalidateChartAccessibility];
}

/// End the current stream when the caller replaces X values. Use the new data source for subsequent appends.
- (void)setXValues:(NSArray *)xValues {
    _streamX = nil;
    _streamSeries = nil;
    _xValues = [xValues copy];
}

/// Give public arrays value semantics so callers never observe a partial streaming write.
- (NSArray *)xValues { return [_xValues copy]; }

/// Keep streaming data internal and return stable snapshots on read.
- (NSArray *)valueArr { return _streamSeries ? [self snapshotSeries:_streamSeries] : _valueArr; }

/// Convert batch values to finite numbers or missing entries before mutating chart data.
static NSArray *JHLineStreamBatch(NSArray *batch) {
    NSMutableArray *samples = [NSMutableArray arrayWithCapacity:batch.count];
    for (id value in batch) {
        if (value == NSNull.null) {
            [samples addObject:value];
        } else {
            if (![value respondsToSelector:@selector(doubleValue)]) return nil;
            double number = [value doubleValue];
            if (!isfinite(number)) return nil;
            [samples addObject:@(number)];
        }
    }
    return samples;
}

/// Keep labels attached to their samples when appending. New labels default to their domain coordinates.
- (void)appendStreamLabels:(NSUInteger)count afterSamples:(NSUInteger)previousCount dropping:(NSUInteger)expiredCount {
    if (!_hasExplicitXLabels || !_xLineDataArr.count) return;
    NSMutableArray *labels = [_xLineDataArr mutableCopy];
    if (previousCount && labels.count == previousCount) {
        for (NSUInteger index = 0; index < count; index++) [labels addObject:NSNull.null];
    } else if (previousCount || labels.count != count) {
        _xLineDataArr = @[];
        return;
    }
    if (expiredCount) [labels removeObjectsInRange:NSMakeRange(0, expiredCount)];
    _xLineDataArr = [labels copy];
}

/// Reuse the original X value at a sample boundary to avoid round-off across successive appends.
- (double)streamValueAtFraction:(double)fraction dates:(BOOL)dates {
    if (fraction == 0) return JHLineDomainValue(_streamX.firstObject, dates);
    if (fraction == 1) return JHLineDomainValue(_streamX.lastObject, dates);
    if (_continuousCoordinates && [_xLabels isEqualToArray:_streamX]) {
        NSUInteger index = [self axisIndexForFraction:fraction upper:NO];
        if (index < _streamX.count && [self axisFractionAtIndex:index] == fraction) {
            return JHLineDomainValue(_streamX[index], dates);
        }
    }
    double first = JHLineDomainValue(_streamX.firstObject, dates);
    double last = JHLineDomainValue(_streamX.lastObject, dates);
    return first * (1 - fraction) + last * fraction;
}

/// Write only the new batch and drop the oldest samples together when capacity is exceeded.
- (BOOL)appendXValues:(NSArray *)xValues seriesValues:(NSArray<NSArray *> *)seriesValues {
    if (!xValues.count || !seriesValues.count || [self hasNegativeX] || [self hasRightAxis]) return NO;
    if (_valueArr.count && _valueArr.count != seriesValues.count) return NO;
    NSArray *oldX = _xValues;
    NSUInteger oldCount = oldX.count;
    NSArray *newX = [xValues copy];
    BOOL dates = [(oldX.firstObject ?: newX.firstObject) isKindOfClass:NSDate.class];
    double previous = oldX.count ? JHLineDomainValue(oldX.lastObject, dates) : -INFINITY;
    if (isnan(previous)) return NO;
    for (id x in newX) {
        double current = JHLineDomainValue(x, dates);
        if (!isfinite(current) || current <= previous) return NO;
        previous = current;
    }
    NSMutableArray<NSArray *> *newSeries = [NSMutableArray arrayWithCapacity:seriesValues.count];
    for (NSUInteger i = 0; i < seriesValues.count; i++) {
        NSArray *batch = seriesValues[i];
        if (batch.count != newX.count || (_valueArr.count && [_valueArr[i] count] != oldCount)) return NO;
        NSArray *samples = JHLineStreamBatch(batch);
        if (!samples) return NO;
        [newSeries addObject:samples];
    }
    if (oldX.count && !_valueArr.count) return NO;
    if (!_streamX) {
        previous = -INFINITY;
        for (id x in oldX) {
            double current = JHLineDomainValue(x, dates);
            if (!isfinite(current) || current < previous) return NO;
            previous = current;
        }
        _streamX = [oldX mutableCopy] ?: [NSMutableArray array];
        NSMutableArray *series = [NSMutableArray arrayWithCapacity:seriesValues.count];
        for (NSUInteger i = 0; i < seriesValues.count; i++) {
            NSArray *existing = _valueArr.count ? _valueArr[i] : @[];
            [series addObject:[[[NSArray alloc] initWithArray:existing copyItems:YES] mutableCopy]];
        }
        _streamSeries = series;
        _valueArr = series;
        _xValues = _streamX;
    }
    BOOL following = _followsLatestSamples && _viewportEnd == 1;
    double visibleStart = [self streamValueAtFraction:_viewportStart dates:dates];
    double visibleEnd = [self streamValueAtFraction:_viewportEnd dates:dates];
    [_streamX addObjectsFromArray:newX];
    for (NSUInteger i = 0; i < _streamSeries.count; i++) [_streamSeries[i] addObjectsFromArray:newSeries[i]];
    NSUInteger expiredCount = 0;
    if (_streamCapacity && _streamX.count > _streamCapacity) {
        expiredCount = _streamX.count - _streamCapacity;
        NSRange expired = NSMakeRange(0, expiredCount);
        [_streamX removeObjectsInRange:expired];
        for (NSMutableArray *series in _streamSeries) [series removeObjectsInRange:expired];
    }
    [self appendStreamLabels:newX.count afterSamples:oldCount dropping:expiredCount];
    double first = JHLineDomainValue(_streamX.firstObject, dates);
    double domain = JHLineDomainValue(_streamX.lastObject, dates) - first;
    if (domain == 0) {
        _viewportStart = 0;
        _viewportEnd = 1;
    } else if (isfinite(visibleStart) && isfinite(visibleEnd) && isfinite(domain) && (_viewportStart > 0 || !following)) {
        double width = visibleEnd - visibleStart;
        if (following) {
            _viewportStart = MAX(0, MIN(1 - JHMinimumViewportSpan, (domain - width) / domain));
            _viewportEnd = 1;
        } else if (visibleStart < first) {
            _viewportStart = 0;
            _viewportEnd = MAX(JHMinimumViewportSpan, MIN(1, width / domain));
        } else {
            // Project each endpoint independently to preserve the inclusive right edge.
            _viewportStart = MIN(1 - JHMinimumViewportSpan, (visibleStart - first) / domain);
            _viewportEnd = MAX(_viewportStart + JHMinimumViewportSpan, (visibleEnd - first) / domain);
        }
    }
    [self clearXRangeSelection];
    [self submitLineDataWithDuration:0];
    return YES;
}

/// Update the last point, taking an internal copy on the first revision.
- (BOOL)replaceLatestSampleValues:(NSArray *)values {
    if (!_xValues.count || !values.count || values.count != _valueArr.count || [self hasNegativeX] || [self hasRightAxis]) return NO;
    NSArray *latest = JHLineStreamBatch(values);
    if (!latest) return NO;
    for (NSArray *series in _valueArr) if (series.count != _xValues.count) return NO;
    if (!_streamSeries) {
        BOOL dates = [_xValues.firstObject isKindOfClass:NSDate.class];
        double previous = -INFINITY;
        for (id x in _xValues) {
            double current = JHLineDomainValue(x, dates);
            if (!isfinite(current) || current < previous) return NO;
            previous = current;
        }
    }
    if (!_streamSeries) {
        NSMutableArray *series = [NSMutableArray arrayWithCapacity:values.count];
        for (NSArray *samples in _valueArr) [series addObject:[[[NSArray alloc] initWithArray:samples copyItems:YES] mutableCopy]];
        _streamSeries = series;
        _streamX = [_xValues mutableCopy];
        _xValues = _streamX;
        _valueArr = series;
    }
    for (NSUInteger i = 0; i < latest.count; i++) {
        _streamSeries[i][_streamX.count - 1] = latest[i];
    }
    [self submitLineDataWithDuration:0];
    return YES;
}

/// Retain the source series number when the legend hides other series.
- (JHChartOverlay *)addOverlayView:(UIView *)view series:(NSUInteger)series index:(NSUInteger)index {
    return [self addOverlayView:view atIndex:index secondaryIndex:series];
}

/// Use the same points as nearest-sample selection, including the dense path projection.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    if (!_displaySeries.count) return;
    NSRange visible = [self viewportIndexesIncludingNeighbors:NO];
    CGRect plot = CGRectInset([self selectionPlot],-0.5,-0.5);
    for (NSUInteger series = 0; series < _displaySeries.count; series++) {
        NSArray *values = _displaySeries[series];
        NSUInteger end = MIN(NSMaxRange(visible),values.count);
        NSUInteger start = MAX(visible.location,_firstDataIndex);
        if (end <= start) continue;
        NSData *data = series < _pointSeries.count ? _pointSeries[series] : nil;
        [layout enumerateRange:NSMakeRange(start,end-start) usingBlock:^(NSUInteger i) {
            CGPoint point;
            if (self->_sampledViewport) {
                point = [self viewportPointForSeries:series index:i];
            } else {
                NSUInteger offset = i - self->_firstDataIndex;
                if (offset >= JHLinePointCount(data)) return;
                point = ((const CGPoint *)data.bytes)[offset];
            }
            if (CGRectContainsPoint(plot,point))
                [layout addIndex:i secondary:series point:point value:JHLineSampleValue(values[i])];
        }];
    }
}
@end
