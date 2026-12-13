#import "JHPlotInternal.h"

/// A retained shape or caption, optionally associated with a selection.
@interface JHPlotMark : NSObject
@property (nonatomic, strong) UIBezierPath *path;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, strong) JHChartDataSelection *selection;
@property (nonatomic) CGFloat strokeWidth;
@property (nonatomic) CGPoint anchor;
@property (nonatomic) BOOL hasAnchor;
@property (nonatomic, strong) NSAttributedString *text;
@property (nonatomic) CGRect textFrame;
@end
@implementation JHPlotMark
@end

/// Paint many different shapes in input order on a single standard Core Animation surface.
@interface JHPlotShapeLayer : CALayer
@property (nonatomic, copy) NSArray<JHPlotMark *> *marks;
@end

@implementation JHPlotShapeLayer
/// Preserve overlapping, translucent and hollow marks while skipping pure hit paths.
- (void)drawInContext:(CGContextRef)context {
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    UIColor *previous = nil;
    for (JHPlotMark *mark in _marks) {
        if (!mark.color) continue;
        if (mark.color != previous) {
            previous = mark.color;
            CGColorRef color = previous.CGColor;
            CGContextSetFillColorWithColor(context, color);
            CGContextSetStrokeColorWithColor(context, color);
            BOOL opaque = CGColorGetAlpha(color) == 1 && !CGColorGetPattern(color);
            CGContextSetBlendMode(context, opaque ? kCGBlendModeCopy : kCGBlendModeNormal);
        }
        CGPathRef path = mark.path.CGPath;
        if (mark.strokeWidth > 0) {
            CGContextAddPath(context, path);
            CGContextSetLineWidth(context, mark.strokeWidth);
            CGContextStrokePath(context);
        } else {
            CGRect bar;
            if (CGPathIsRect(path, &bar)) {
                CGContextFillRect(context, bar);
            } else {
                CGContextAddPath(context, path);
                CGContextDrawPath(context, mark.path.usesEvenOddFillRule ? kCGPathEOFill : kCGPathFill);
            }
        }
    }
}
@end

@interface JHPlotChart ()
@property (nonatomic, strong) JHPlotShapeLayer *shapeLayer;
@property (nonatomic, copy) NSArray<NSArray *> *submittedRows;
@property (nonatomic, copy) NSArray<UIColor *> *submittedPalette;
@property (nonatomic, strong) NSMutableArray<JHPlotMark *> *marks;
@property (nonatomic) CGRect projectedArea;
@end

@implementation JHPlotChart
@synthesize submittedRows = _submittedRows;

/// Swift callers can inspect or export the table before the first submission.
- (NSArray<NSArray *> *)submittedRows { return _submittedRows ?: @[]; }

/// Data-specific subclasses supply a frozen table with headings.
- (NSArray *)snapshotRows { return @[]; }

/// Concrete plots project that table into shapes, labels and touch regions.
- (void)buildPlot:(CGRect)area {}

/// Submit caller-owned data once and let later bounds changes reproject the same values.
- (void)submitChartContent {
    _submittedRows = [[self snapshotRows] copy];
    _submittedPalette = [_palette copy];
    _marks = [NSMutableArray array];
    _projectedArea = CGRectNull;
    [self projectIfNeeded];
    [self presentChartContent:_submittedRows.count > 1];
}

/// Discard submitted geometry while keeping source data reusable.
- (void)clearChartContent {
    [super clearChartContent];
    [self resetShapeLayer];
    _marks = nil;
    _submittedRows = @[];
    _submittedPalette = nil;
    self.accessibilityElements = nil;
    [self setNeedsDisplay];
}

/// Let UIKit reproject when the caller changes the drawing margins.
- (void)setContentInsets:(UIEdgeInsets)contentInsets {
    [super setContentInsets:contentInsets];
    [self setNeedsLayout];
}

/// Preserve the submitted data across rotation and deferred Auto Layout.
- (void)layoutSubviews {
    [super layoutSubviews];
    [self projectIfNeeded];
    if (_shapeLayer && _shapeLayer.contentsScale != self.contentScaleFactor) {
        _shapeLayer.contentsScale = self.contentScaleFactor;
        [_shapeLayer setNeedsDisplay];
    }
}

/// Reproject the current submission after a filter change.
- (void)invalidatePlot {
    _projectedArea = CGRectNull;
    [self projectIfNeeded];
    [self reloadOverlays];
}

/// Reuse geometry until the plot rectangle changes, including on views first submitted at zero size.
- (void)projectIfNeeded {
    CGRect area = JHChartInsetPlot(self.bounds, self.contentInsets);
    if (!_marks || CGRectEqualToRect(area, _projectedArea)) return;
    _projectedArea = area;
    [self resetShapeLayer];
    [_marks removeAllObjects];
    [self clearDataSelection];
    if (area.size.width >= 2 && area.size.height >= 2 && _submittedRows.count > 1) [self buildPlot:area];
    self.accessibilityElements = nil;
    [self setNeedsDisplay];
}

/// Discard the old surface when the data, layout or rendering mode changes.
- (void)resetShapeLayer {
    [_shapeLayer removeFromSuperlayer];
    _shapeLayer = nil;
}

/// Keep the same projected paths available for hit testing, accessibility and display.
- (void)cachePlotShapes {
    if (![self.layer isKindOfClass:JHChartCanvasLayer.class] || !_marks.count) return;
    _shapeLayer = [JHPlotShapeLayer layer];
    _shapeLayer.contentsScale = self.contentScaleFactor;
    _shapeLayer.bounds = self.bounds;
    _shapeLayer.frame = self.bounds;
    _shapeLayer.marks = _marks;
    [self.layer insertSublayer:_shapeLayer atIndex:0];
    [_shapeLayer setNeedsDisplay];
}

/// Avoid an extra bitmap behind the retained shapes.
- (BOOL)needsChartCanvas { return !_shapeLayer; }

/// Update dynamic colors with the system appearance.
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous])
            [_shapeLayer setNeedsDisplay];
    }
}

/// Generate spoken readings on demand, keeping repeated shapes from creating redundant elements.
- (NSArray *)accessibilityElements {
    NSArray *cached = [super accessibilityElements];
    if (cached || !_marks.count || !UIAccessibilityIsVoiceOverRunning()) return cached;
    NSMutableArray *elements = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (JHPlotMark *mark in _marks) {
        JHChartDataSelection *hit = mark.selection;
        if (!hit || [seen containsObject:hit]) continue;
        [seen addObject:hit];
        UIAccessibilityElement *item = [[UIAccessibilityElement alloc] initWithAccessibilityContainer:self];
        item.accessibilityLabel = hit.title;
        NSMutableArray *parts = [NSMutableArray array];
        for (NSString *key in [hit.readings.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            [parts addObject:[NSString stringWithFormat:@"%@ %.5g", key, hit.readings[key].doubleValue]];
        }
        item.accessibilityValue = [parts componentsJoinedByString:@", "];
        if (@available(iOS 11.0, *)) item.accessibilityFrameInContainerSpace = mark.path.bounds;
        else item.accessibilityFrame = UIAccessibilityConvertFrameToScreenCoordinates(mark.path.bounds, self);
        [elements addObject:item];
    }
    self.accessibilityElements = elements;
    return [super accessibilityElements];
}

/// Cycle through the caller palette or a colorblind-conscious high-contrast default set.
- (UIColor *)colorAt:(NSUInteger)index {
    NSArray *colors = _submittedPalette.count ? _submittedPalette : JHChartPalette.categoricalColors;
    return colors[index % colors.count];
}

/// Store a filled shape with its hit target.
- (void)fill:(UIBezierPath *)path color:(UIColor *)color selection:(JHChartDataSelection *)selection {
    JHPlotMark *mark = [JHPlotMark new];
    mark.path = path;
    mark.color = color;
    mark.selection = selection;
    [_marks addObject:mark];
}

/// Stroke a rounded path without changing its underlying sample positions.
- (void)stroke:(UIBezierPath *)path color:(UIColor *)color width:(CGFloat)width selection:(JHChartDataSelection *)selection {
    [self fill:path color:color selection:selection];
    _marks.lastObject.strokeWidth = width;
    path.lineWidth = width;
    path.lineCapStyle = kCGLineCapRound;
    path.lineJoinStyle = kCGLineJoinRound;
}

/// Supply an independent touch target for small shapes and text.
- (void)hitPath:(UIBezierPath *)path selection:(JHChartDataSelection *)selection {
    [self fill:path color:nil selection:selection];
}

/// Center a single readable line within a bounded label slot.
- (void)caption:(NSString *)text center:(CGPoint)center width:(CGFloat)width size:(CGFloat)size color:(UIColor *)color {
    if (!text.length || width < 4 || size < 5) return;
    UIFont *font = [UIFont systemFontOfSize:size];
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.alignment = NSTextAlignmentCenter;
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    JHPlotMark *mark = [JHPlotMark new];
    mark.text = [[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName:font,
        NSForegroundColorAttributeName:color ?: UIColor.darkGrayColor, NSParagraphStyleAttributeName:style}];
    CGFloat h = ceil(font.lineHeight) + 1;
    mark.textFrame = JHChartFrameInsideBounds(CGRectMake(center.x-width/2, center.y-h/2, width, h), self.bounds);
    [_marks addObject:mark];
}

/// Observe actual drawing, including redraws independent of data submission.
- (void)drawRect:(CGRect)rect {
    [self performChartRender:@"draw" drawing:^{ [self drawChartContentInRect:rect]; }];
}

/// Paint from the same cache used for hit testing.
- (void)drawChartContentInRect:(CGRect)rect {
    [self projectIfNeeded];
    if (_shapeLayer) return;
    for (JHPlotMark *mark in _marks) {
        if (mark.text) [mark.text drawInRect:mark.textFrame];
        else if (mark.color && mark.strokeWidth > 0) { [mark.color setStroke]; [mark.path stroke]; }
        else if (mark.color) { [mark.color setFill]; [mark.path fill]; }
    }
}

/// Resolve the topmost visible mark and allow a modest touch tolerance around thin paths.
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    if (!CGRectContainsPoint(self.bounds, point)) return nil;
    [self projectIfNeeded];
    for (JHPlotMark *mark in _marks.reverseObjectEnumerator) {
        if (!mark.selection) continue;
        if (mark.strokeWidth > 0) {
            if (!CGRectContainsPoint(CGRectInset(mark.path.bounds, -7, -7), point)) continue;
            CGPathRef outline = CGPathCreateCopyByStrokingPath(mark.path.CGPath, NULL, MAX(12, mark.strokeWidth),
                                                             kCGLineCapRound, kCGLineJoinRound, 1);
            BOOL contains = CGPathContainsPoint(outline, NULL, point, false);
            CGPathRelease(outline);
            if (contains) return mark.selection;
        } else if ([mark.path containsPoint:point]) return mark.selection;
    }
    return nil;
}

/// Associate complex geometry with an actual point on the mark rather than its bounding box.
- (void)anchorLastMarkAt:(CGPoint)point {
    _marks.lastObject.anchor = point;
    _marks.lastObject.hasAnchor = YES;
}

/// Resolve overlays from the same retained paths used for data inspection.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    [self projectIfNeeded];
    for (JHPlotMark *mark in _marks) {
        JHChartDataSelection *hit = mark.selection;
        if (!hit || ![layout wantsIndex:hit.index]) continue;
        CGRect frame = mark.path.bounds;
        CGPoint p = mark.hasAnchor ? mark.anchor : JHOverlayCenter(frame);
        NSNumber *value = hit.readings[@"Value"] ?: hit.readings[@"Close"] ?: hit.readings[@"Flow"] ?: hit.readings[@"Intersection"]
            ?: hit.readings[@"Height"];
        [layout addIndex:hit.index secondary:hit.secondaryIndex point:p frame:frame value:value ? value.doubleValue : NAN];
    }
}
@end

/// Freeze finite numbers and represent missing samples as blank cells.
static id JHPlotNumber(id value) {
    return [value isKindOfClass:NSNumber.class] && isfinite([value doubleValue]) ? value : NSNull.null;
}

/// Copy caller-owned text so later mutations cannot change a submitted chart.
static NSString *JHPlotName(NSArray *labels, NSUInteger index) {
    id text = index < labels.count ? labels[index] : nil;
    return [text isKindOfClass:NSString.class] ? [text copy] : @(index + 1).stringValue;
}

@implementation JHValuePlot

/// Store one labeled sample per row.
- (NSArray *)snapshotRows {
    NSMutableArray *table = [NSMutableArray arrayWithObject:@[@"Category", @"Value"]];
    for (NSUInteger i = 0; i < _values.count; i++) {
        [table addObject:@[JHPlotName(_labels, i), JHPlotNumber(_values[i])]];
    }
    return table;
}

/// Exclude the heading from data indexes.
- (NSUInteger)valueCount { return self.submittedRows.count ? self.submittedRows.count - 1 : 0; }

/// Keep missing values distinct from zero.
- (double)valueAt:(NSUInteger)index {
    id value = self.submittedRows[index + 1][1];
    return value == NSNull.null ? NAN : [value doubleValue];
}

/// Return the submitted category name.
- (NSString *)labelAt:(NSUInteger)index { return self.submittedRows[index + 1][0]; }

/// Preserve numerical precision and original index for shared inspection.
- (JHChartDataSelection *)selectionAt:(NSUInteger)index {
    return JHPlotSelection(index, NSNotFound, [self labelAt:index], @{@"Value":@([self valueAt:index])});
}
@end

@implementation JHMatrixPlot

/// Pad ragged rows with missing values and keep their original positions.
- (NSArray *)snapshotRows {
    NSUInteger count = 0;
    for (NSArray *row in _rows) if ([row isKindOfClass:NSArray.class]) count = MAX(count, row.count);
    NSMutableArray *headings = [NSMutableArray arrayWithObject:@"Name"];
    for (NSUInteger i = 0; i < count; i++) [headings addObject:JHPlotName(_columnTitles, i)];
    NSMutableArray *table = [NSMutableArray arrayWithObject:[headings copy]];
    for (NSUInteger i = 0; i < _rows.count; i++) {
        NSArray *row = [_rows[i] isKindOfClass:NSArray.class] ? _rows[i] : @[];
        NSMutableArray *cells = [NSMutableArray arrayWithObject:JHPlotName(_rowTitles, i)];
        for (NSUInteger j = 0; j < count; j++) [cells addObject:j < row.count ? JHPlotNumber(row[j]) : NSNull.null];
        [table addObject:[cells copy]];
    }
    return table;
}

/// Exclude the header from the observation count.
- (NSUInteger)rowCount { return self.submittedRows.count ? self.submittedRows.count - 1 : 0; }

/// Exclude the name field from the dimension count.
- (NSUInteger)columnCount { return self.submittedRows.firstObject.count ? self.submittedRows.firstObject.count - 1 : 0; }

/// Read a numeric cell from the immutable data snapshot.
- (double)valueAtRow:(NSUInteger)row column:(NSUInteger)column {
    id value = self.submittedRows[row + 1][column + 1];
    return value == NSNull.null ? NAN : [value doubleValue];
}

/// Return the submitted row heading.
- (NSString *)rowTitle:(NSUInteger)index { return self.submittedRows[index + 1][0]; }

/// Return the submitted dimension heading.
- (NSString *)columnTitle:(NSUInteger)index { return self.submittedRows[0][index + 1]; }
@end
