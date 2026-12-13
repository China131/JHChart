//
//  JHRadarChart.m
//  JHChartDemo
//
//  Created by Jian Hao on 16/9/9.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHRadarChart.h"
#import "JHChartRenderingInternal.h"

/// Exclude dimensions with missing values from polygons and tap readouts.
static double JHRadarValue(id value) {
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : NAN;
}

@interface JHRadarAxisElement : UIAccessibilityElement
@property (nonatomic) CGRect labelFrame;
@end

@implementation JHRadarAxisElement

/// Cache the label's canvas position and convert it to screen coordinates as the container scrolls.
- (CGRect)accessibilityFrame {
    UIView *canvas = self.accessibilityContainer;
    UIScreen *screen = canvas.window.screen;
    return screen ? [canvas convertRect:_labelFrame toCoordinateSpace:screen.coordinateSpace] : CGRectZero;
}

/// Share geometry between accessibility container coordinates and axis labels.
- (CGRect)accessibilityFrameInContainerSpace {
    return _labelFrame;
}

@end

@interface JHRadarLabelCanvas : UIView
@property (nonatomic, copy) NSArray<NSString *> *titles;
@property (nonatomic, copy) NSData *positions;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *textColor;
@property (nonatomic, copy) NSArray<UIAccessibilityElement *> *axisAccessibilityElements;
@end

@implementation JHRadarLabelCanvas

/// Batch dense labels when axis taps are disabled, preserving overlap and truncation in axis order.
- (void)drawRect:(CGRect)rect {
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.alignment = NSTextAlignmentNatural;
    paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary *attributes = @{NSFontAttributeName:_font, NSForegroundColorAttributeName:_textColor ?: UIColor.blackColor,
                                 NSParagraphStyleAttributeName:paragraph};
    const CGRect *positions = _positions.bytes;
    for (NSUInteger i = 0; i < _titles.count; i++) {
        CGRect frame = positions[i];
        if (CGRectIsEmpty(frame)) continue;
        frame = CGRectInset(frame, 0, MAX(0, (frame.size.height - _font.lineHeight) / 2));
        [_titles[i] drawInRect:frame withAttributes:attributes];
    }
}

/// Keep individual axis names available to VoiceOver and create accessibility elements on demand.
- (NSArray *)accessibilityElements {
    if (!_axisAccessibilityElements) {
        NSMutableArray *elements = [NSMutableArray arrayWithCapacity:_titles.count];
        const CGRect *positions = _positions.bytes;
        for (NSUInteger i = 0; i < _titles.count; i++) {
            if (!_titles[i].length || CGRectIsEmpty(positions[i])) continue;
            JHRadarAxisElement *element = [[JHRadarAxisElement alloc] initWithAccessibilityContainer:self];
            element.accessibilityLabel = _titles[i];
            element.accessibilityTraits = UIAccessibilityTraitStaticText;
            element.labelFrame = positions[i];
            [elements addObject:element];
        }
        _axisAccessibilityElements = elements;
    }
    return _axisAccessibilityElements;
}

/// Redraw the text canvas when UIKit resolves dynamic colors for a new appearance.
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsDisplay];
}

@end

@interface JHRadarChart ()

@property (nonatomic,assign)CGFloat chartRadius;
@property (nonatomic, strong) NSMutableArray<CAShapeLayer *> *gridLayers;
@property (nonatomic, strong) NSMutableArray<CAShapeLayer *> *seriesLayers;
@property (nonatomic, copy) NSArray *gridConfiguration;
@property (nonatomic, strong) NSData *axisDirections;
@property (nonatomic,strong)NSMutableArray *axisLabels;
@property (nonatomic, strong) JHRadarLabelCanvas *axisLabelCanvas;
@property (nonatomic, copy) NSArray<NSArray *> *displayedValues;
@property (nonatomic, strong) UILabel *axisValueLabel;
@property (nonatomic) BOOL customOrigin;
@property (nonatomic) CGRect renderedBounds;
@end


@implementation JHRadarChart


-(void)setLayerCount:(NSInteger)layerCount{
    
    if (layerCount<=0) {
        return;
    }
    
    _layerCount = layerCount;
    
}

/// Initialize a programmatically created radar chart.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureRadarDefaults];
    return self;
}

/// Restore tick, color, and layer caches when decoding.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureRadarDefaults];
    return self;
}

/// Set rendering defaults from the current chart size.
- (void)configureRadarDefaults {
    _gridLayers = [NSMutableArray array];
    _seriesLayers = [NSMutableArray array];
    _axisLabels = [NSMutableArray array];
    self.layerCount = 3;
    _labelMargin = 50;
    [self updateRadarGeometry];
    self.layerFillColor = [UIColor colorWithWhite:0.5 alpha:0.3];
    self.layerBoardColor = [UIColor colorWithWhite:0.5 alpha:0.3];
    self.speraLineColor = UIColor.whiteColor;
    self.perfectNumber = 100;
    self.descTextFont = [UIFont systemFontOfSize:14];
    self.descTextColor = UIColor.darkGrayColor;
}

/// Preserve the center specified by the caller.
- (void)setChartOrigin:(CGPoint)chartOrigin {
    [super setChartOrigin:chartOrigin];
    _customOrigin = YES;
}

/// Keep an invalid margin out of the geometry and its cache key.
- (void)setLabelMargin:(CGFloat)labelMargin {
    _labelMargin = isfinite(labelMargin) ? MAX(0, labelMargin) : 50;
}

/// Derive the radius from the shorter dimension and reserve tappable space for axis names.
- (void)updateRadarGeometry {
    if (!_customOrigin) {
        [super setChartOrigin:CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds))];
    }
    CGPoint origin = self.chartOrigin;
    CGFloat available = MIN(MIN(origin.x - CGRectGetMinX(self.bounds), CGRectGetMaxX(self.bounds) - origin.x),
                            MIN(origin.y - CGRectGetMinY(self.bounds), CGRectGetMaxY(self.bounds) - origin.y));
    CGFloat margin = _labelStyle == JHRadarChartLabelStyleHidden ? 2 : MIN(_labelMargin, available / 2);
    _chartRadius = MAX(0, available - margin);
}

/// Rebuild shapes and labels on resize so taps use the new positions.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_axisDirections.length && !CGRectEqualToRect(_renderedBounds, self.bounds)) [self renderRadar];
}

/// Separate grid and label changes from data-only refreshes.
- (NSArray *)currentGridConfiguration {
    id empty = NSNull.null;
    return @[[NSValue valueWithCGRect:self.bounds], [NSValue valueWithCGPoint:self.chartOrigin],
             @(_layerCount), @(_labelStyle), @(_chartRadius), @(_showsAxisValuesOnTap), [[NSArray alloc] initWithArray:_valueDescArray copyItems:YES],
             _descTextFont ?: empty, _descTextColor ?: empty, _layerFillColor ?: empty,
             _layerBoardColor ?: empty, _speraLineColor ?: empty];
}

/// Draw the shared grid and precompute axis directions so data refreshes can reuse the layout.
- (void)drawRadarGrid {
    NSUInteger count = _valueDescArray.count;
    NSMutableData *directions = [NSMutableData dataWithLength:count * sizeof(CGPoint)];
    CGPoint *axes = directions.mutableBytes;
    BOOL denseLabels = _labelStyle == JHRadarChartLabelStyleHorizontal && count >= 24 && !_showsAxisValuesOnTap;
    NSMutableData *positions = denseLabels ? [NSMutableData dataWithLength:count * sizeof(CGRect)] : nil;
    CGRect *frames = positions.mutableBytes;
    UIFont *font = self.descTextFont ?: [UIFont systemFontOfSize:14];
    NSDictionary *attributes = @{NSFontAttributeName:font};
    CGFloat angle = 2 * M_PI / count;
    for (NSUInteger i = 0; i < count; i++) {
        axes[i] = CGPointMake(sin(i * angle), -cos(i * angle));
        if (_labelStyle == JHRadarChartLabelStyleHidden) continue;
        CGSize size = [_valueDescArray[i] sizeWithAttributes:attributes];
        CGRect frame = [self axisLabelFrameForSize:size font:font direction:axes[i]];
        if (denseLabels) frames[i] = frame;
        else [self addLabelForAxis:i frame:frame font:font direction:axes[i]];
    }
    if (denseLabels) [self drawDenseAxisLabels:positions font:font];

    _axisDirections = directions;
    CGPoint origin = self.chartOrigin;
    for (NSInteger ring = self.layerCount; ring > 0; ring--) {
        CGFloat radius = _chartRadius * ring / self.layerCount;
        CGMutablePathRef path = CGPathCreateMutable();
        CGPathMoveToPoint(path, NULL, origin.x + axes[0].x * radius, origin.y + axes[0].y * radius);
        for (NSUInteger i = 1; i < count; i++) {
            CGPathAddLineToPoint(path, NULL, origin.x + axes[i].x * radius, origin.y + axes[i].y * radius);
        }
        CGPathCloseSubpath(path);
        [_gridLayers addObject:[self addRadarPath:path fill:self.layerFillColor stroke:self.layerBoardColor]];
        CGPathRelease(path);
    }

    CGMutablePathRef spokes = CGPathCreateMutable();
    for (NSUInteger i = 0; i < count; i++) {
        CGPathMoveToPoint(spokes, NULL, origin.x, origin.y);
        CGPathAddLineToPoint(spokes, NULL, origin.x + axes[i].x * _chartRadius, origin.y + axes[i].y * _chartRadius);
    }
    [_gridLayers addObject:[self addRadarPath:spokes fill:nil stroke:self.speraLineColor]];
    CGPathRelease(spokes);
}

/// Replace data polygons while preserving a grid with unchanged geometry and styling.
- (void)drawRadarSeries {
    const CGPoint *axes = _axisDirections.bytes;
    NSUInteger count = _axisDirections.length / sizeof(CGPoint);
    CGPoint origin = self.chartOrigin;
    for (NSUInteger series = 0; series < _valueDataArray.count; series++) {
        NSArray *values = _valueDataArray[series];
        if (!values.count) continue;
        CGMutablePathRef path = CGPathCreateMutable();
        for (NSUInteger i = 0; i < MIN(count, values.count); i++) {
            double value = JHRadarValue(values[i]);
            if (!isfinite(value)) continue;
            CGFloat fraction = MAX(0, MIN(value, self.perfectNumber)) / self.perfectNumber;
            CGPoint direction = axes[i];
            CGFloat x = origin.x + direction.x * _chartRadius * fraction;
            CGFloat y = origin.y + direction.y * _chartRadius * fraction;
            if (!isfinite(x) || !isfinite(y)) continue;
            if (CGPathIsEmpty(path)) CGPathMoveToPoint(path, NULL, x, y);
            else CGPathAddLineToPoint(path, NULL, x, y);
        }
        if (CGPathIsEmpty(path)) {
            CGPathRelease(path);
            continue;
        }
        CGPathCloseSubpath(path);
        UIColor *fill = series < _valueDrawFillColorArray.count ? _valueDrawFillColorArray[series] : UIColor.clearColor;
        UIColor *stroke = series < _valueBoardColorArray.count ? _valueBoardColorArray[series] : UIColor.clearColor;
        [_seriesLayers addObject:[self addRadarPath:path fill:fill stroke:stroke]];
        CGPathRelease(path);
    }
}

/// Create a grid or data layer with shared styling.
- (CAShapeLayer *)addRadarPath:(CGPathRef)path fill:(UIColor *)fill stroke:(UIColor *)stroke {
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.path = path;
    layer.fillColor = fill.CGColor;
    layer.strokeColor = stroke.CGColor;
    [self.layer addSublayer:layer];
    return layer;
}

/// Use the same positions, bounds, and font size for ordinary and batched labels.
- (CGRect)axisLabelFrameForSize:(CGSize)textSize font:(UIFont *)font direction:(CGPoint)direction {
    CGFloat widthLimit = MIN(100, CGRectGetWidth(self.bounds));
    CGFloat width = MIN(widthLimit, ceil(textSize.width));
    CGFloat height = MIN(MAX(20, ceil(font.lineHeight)), CGRectGetHeight(self.bounds));
    CGFloat x = self.chartOrigin.x + (_chartRadius + width / 2 + 5) * direction.x;
    CGFloat y = self.chartOrigin.y + (_chartRadius + height / 2 + 5) * direction.y;
    x = MIN(CGRectGetMaxX(self.bounds) - width / 2, MAX(CGRectGetMinX(self.bounds) + width / 2, x));
    y = MIN(CGRectGetMaxY(self.bounds) - height / 2, MAX(CGRectGetMinY(self.bounds) + height / 2, y));
    return CGRectMake(x - width / 2, y - height / 2, width, height);
}

/// Give tappable axes separate hit regions and original indexes.
- (void)addLabelForAxis:(NSUInteger)index frame:(CGRect)frame font:(UIFont *)font direction:(CGPoint)direction {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.font = font;
    label.text = _valueDescArray[index];
    label.textColor = self.descTextColor;
    label.tag = index;
    if (_labelStyle == JHRadarChartLabelStyleTangent) {
        CGFloat angle = atan2(direction.x, -direction.y);
        if (angle > M_PI_2) angle -= M_PI;
        if (angle < -M_PI_2) angle += M_PI;
        CGFloat distance = _chartRadius + 5 + frame.size.height / 2;
        label.center = CGPointMake(self.chartOrigin.x + distance * direction.x, self.chartOrigin.y + distance * direction.y);
        label.transform = CGAffineTransformMakeRotation(angle);
        CGRect visible = JHChartFrameInsideBounds(label.frame, self.bounds);
        label.center = CGPointMake(CGRectGetMidX(visible), CGRectGetMidY(visible));
    }
    if (_showsAxisValuesOnTap) {
        label.userInteractionEnabled = YES;
        [label addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleAxisTap:)]];
    }
    [_axisLabels addObject:label];
    [self addSubview:label];
}

/// Use one transparent canvas for dense labels and preserve the stacking order of later grid and series layers.
- (void)drawDenseAxisLabels:(NSData *)positions font:(UIFont *)font {
    JHRadarLabelCanvas *canvas = [[JHRadarLabelCanvas alloc] initWithFrame:self.bounds];
    canvas.bounds = self.bounds;
    canvas.opaque = NO;
    canvas.backgroundColor = UIColor.clearColor;
    canvas.userInteractionEnabled = NO;
    canvas.positions = positions;
    canvas.font = font;
    canvas.textColor = _descTextColor;
    canvas.titles = [[NSArray alloc] initWithArray:_valueDescArray copyItems:YES];
    _axisLabelCanvas = canvas;
    [self addSubview:canvas];
    [canvas setNeedsDisplay];
}

/// Clear the grid and labels while retaining views added by callers.
- (void)clearRadarGrid {
    for (CALayer *layer in _gridLayers) [layer removeFromSuperlayer];
    for (UIView *label in _axisLabels) [label removeFromSuperview];
    [_gridLayers removeAllObjects];
    [_axisLabels removeAllObjects];
    [_axisLabelCanvas removeFromSuperview];
    _axisLabelCanvas = nil;
    _axisDirections = nil;
    _gridConfiguration = nil;
}

/// Clear previously displayed series and readouts.
- (void)clearRadarSeries {
    for (CALayer *layer in _seriesLayers) [layer removeFromSuperlayer];
    [_seriesLayers removeAllObjects];
    [_axisValueLabel removeFromSuperview];
    _axisValueLabel = nil;
    _displayedValues = nil;
}

/// Remove the views and layers owned by the chart.
- (void)clearChartContent {
    [super clearChartContent];
    [self clearRadarSeries];
    [self clearRadarGrid];
}

/// Rebuild the grid when settings require it and always update polygons and tap snapshots with new data.
- (void)submitChartContent {
    [self renderRadar];
    [self presentChartContent:_axisDirections.length > 0 && _valueDataArray.count > 0];
}

/// Update the projection on resize without replaying the entrance animation.
- (void)renderRadar {
    [self performChartRender:@"radar" drawing:^{ [self rebuildRadarLayers]; }];
}

/// Build the radar content for the current viewport.
- (void)rebuildRadarLayers {
    if (!_valueDescArray.count || !isfinite(self.perfectNumber) || self.perfectNumber <= 0) {
        [self clearChartContent];
        return;
    }
    _renderedBounds = self.bounds;
    [self updateRadarGeometry];
    NSArray *configuration = [self currentGridConfiguration];
    [self clearRadarSeries];
    if (![_gridConfiguration isEqual:configuration]) {
        [self clearRadarGrid];
        _gridConfiguration = configuration;
        [self drawRadarGrid];
    }
    if (_showsAxisValuesOnTap) {
        NSMutableArray *rows = [NSMutableArray arrayWithCapacity:_valueDataArray.count];
        for (NSArray *row in _valueDataArray) [rows addObject:[[NSArray alloc] initWithArray:row copyItems:YES]];
        _displayedValues = rows;
    }
    [self drawRadarSeries];
}

/// Show every series value for the tapped dimension.
- (void)handleAxisTap:(UITapGestureRecognizer *)tap {
    if (tap.view.superview != self) return;
    [self showValuesForAxis:(NSUInteger)tap.view.tag];
}

/// Use the rendered data and keep the readout inside the radar chart.
- (void)showValuesForAxis:(NSUInteger)index {
    if (!_showsAxisValuesOnTap || index >= _axisLabels.count) return;
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    for (NSArray *row in _displayedValues) {
        if (index < row.count && isfinite(JHRadarValue(row[index]))) [values addObject:[row[index] description]];
    }
    if (!values.count) {
        [_axisValueLabel removeFromSuperview];
        _axisValueLabel = nil;
        return;
    }
    CGRect inset = CGRectInset(self.bounds, 4, 4);
    if (CGRectIsEmpty(inset)) return;
    UILabel *axis = _axisLabels[index];
    if (!_axisValueLabel) {
        _axisValueLabel = [UILabel new];
        _axisValueLabel.font = [UIFont systemFontOfSize:12];
        _axisValueLabel.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.9];
        _axisValueLabel.textColor = UIColor.whiteColor;
        _axisValueLabel.textAlignment = NSTextAlignmentCenter;
        _axisValueLabel.numberOfLines = 0;
        _axisValueLabel.layer.cornerRadius = 4;
        _axisValueLabel.clipsToBounds = YES;
        [self addSubview:_axisValueLabel];
    }
    _axisValueLabel.text = [NSString stringWithFormat:@"%@  %@", axis.text, [values componentsJoinedByString:@" / "]];
    CGFloat widthLimit = CGRectGetWidth(inset);
    CGFloat heightLimit = CGRectGetHeight(inset);
    CGSize size = [_axisValueLabel sizeThatFits:CGSizeMake(widthLimit, heightLimit)];
    CGFloat width = MIN(widthLimit, ceil(size.width) + 12), height = MIN(heightLimit, ceil(size.height) + 8);
    CGFloat x = MIN(CGRectGetMaxX(inset) - width, MAX(CGRectGetMinX(inset), axis.center.x - width / 2));
    CGFloat y = CGRectGetMaxY(axis.frame) + 4;
    if (y + height > CGRectGetMaxY(inset)) y = CGRectGetMinY(axis.frame) - height - 4;
    y = MIN(CGRectGetMaxY(inset) - height, MAX(CGRectGetMinY(inset), y));
    _axisValueLabel.frame = CGRectMake(x, y, width, height);
    _axisValueLabel.hidden = self.tooltipViewProvider != nil;
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection
        details:@{@"source":@"axis", @"index":@(index), @"values":[values copy]}];
}

/// Use projected axis directions, including when labels are drawn on the dense canvas.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    const CGPoint *axes = _axisDirections.bytes;
    [layout enumerateRange:NSMakeRange(0,_axisDirections.length/sizeof(CGPoint)) usingBlock:^(NSUInteger i) {
        CGPoint p = CGPointMake(self.chartOrigin.x + self->_chartRadius*axes[i].x,
                                self.chartOrigin.y + self->_chartRadius*axes[i].y);
        [layout addIndex:i point:p value:NAN];
    }];
}
@end
