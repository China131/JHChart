//
//  JHColumnChart.m
//  JHChartDemo
//
//  Created by Jian Hao on 16/5/10.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHColumnChart.h"
#import "JHChartRenderingInternal.h"
#import "JHChartAccessibilityInternal.h"
#import "JHIndexPath.h"
#import "JHColumnItem.h"

static const NSUInteger JHColumnViewportThreshold = 64;
static const NSUInteger JHColumnsPerTile = 16;
static const NSUInteger JHColumnDetachedLayerBudget = 192;

/// Count explicit line breaks in category names and skip text layout for single-line labels.
static NSUInteger JHColumnCategoryLineCount(NSString *text) {
    NSUInteger count = 0, end = 0;
    while (end < text.length) {
        [text getLineStart:NULL end:&end contentsEnd:NULL forRange:NSMakeRange(end, 0)];
        count++;
    }
    return count;
}

/// Freeze submitted values and reuse unchanged immutable arrays so newly visible columns use the same data.
static NSArray *JHColumnValues(NSArray *values, double unit, double missing, double *largest) {
    NSMutableArray *changed = nil;
    NSUInteger count = values.count;
    for (NSUInteger i = 0; i < count; i++) {
        id value = values[i], result = value;
        BOOL numeric = [value isKindOfClass:NSNumber.class];
        if (!numeric && [value isKindOfClass:NSArray.class]) {
            result = JHColumnValues(value, unit, missing, largest);
        } else {
            double n = (numeric || [value respondsToSelector:@selector(doubleValue)]) ? [value doubleValue] : NAN;
            if (isfinite(n)) {
                if (largest) *largest = MAX(*largest, fabs(n));
                if (unit != 1 || !numeric) result = @(n / unit);
            } else {
                result = @(missing);
            }
        }
        if (result != value) {
            if (!changed) changed = [values mutableCopy];
            changed[i] = result;
        }
    }
    return [(changed ?: values) copy];
}

/// Use scaled units for coordinates and original units for labels. Show totals beyond the double range in scientific notation.
static NSString *JHColumnLabel(double scaled, double unit, BOOL fixedDecimals) {
    double value = scaled * unit;
    if (!isfinite(value)) {
        int exponent = (int)floor(log10(fabs(scaled)));
        double mantissa = scaled / pow(10, exponent);
        return [NSString stringWithFormat:@"%.5ge%+d", mantissa, exponent + (int)lrint(log10(unit))];
    }
    BOOL compact = fabs(value) >= 1e10 || (value != 0 && fabs(value) < 0.01);
    return [NSString stringWithFormat:fixedDecimals && !compact ? @"%.2f" : @"%g", value];
}

typedef void (^JHColumnTileRenderer)(JHColumnChart *, UIView *, NSRange, BOOL);

@interface JHColumnTile : NSObject
@property (nonatomic) CGFloat start;
@property (nonatomic) CGFloat end;
@property (nonatomic) NSRange range;
@property (nonatomic, copy) JHColumnTileRenderer render;
@property (nonatomic) BOOL renderedWithAnimation;
@end

@implementation JHColumnTile
@end

@interface JHColumnOverlayLayer : CALayer
@property (nonatomic, copy) NSArray<NSValue *> *points;
@property (nonatomic) BOOL horizontal;
@property (nonatomic, strong) UIColor *lineColor;
@property (nonatomic, strong) UIColor *pointColor;
- (void)updateVisiblePaths;
@end

@implementation JHColumnOverlayLayer

/// Group coordinates increase along the scroll direction, so use binary search to find points near the viewport.
- (NSUInteger)indexAtOrAfter:(CGFloat)position {
    NSUInteger first = 0, end = _points.count;
    while (first < end) {
        NSUInteger middle = first + (end - first) / 2;
        CGPoint point = _points[middle].CGPointValue;
        if ((_horizontal ? point.y : point.x) < position) first = middle + 1;
        else end = middle;
    }
    return first;
}

/// Build paths for the visible line and neighboring segments, keeping translucent point markers in their original order.
- (void)updateVisiblePaths {
    CGRect frame = self.frame;
    CGFloat minimum = _horizontal ? CGRectGetMinY(frame) : CGRectGetMinX(frame);
    CGFloat maximum = _horizontal ? CGRectGetMaxY(frame) : CGRectGetMaxX(frame);
    CGAffineTransform offset = CGAffineTransformMakeTranslation(-CGRectGetMinX(frame), -CGRectGetMinY(frame));
    NSUInteger first = [self indexAtOrAfter:minimum - 13];
    NSUInteger end = [self indexAtOrAfter:maximum + 13];
    NSUInteger start = first ? first - 1 : 0;
    NSMutableArray<CALayer *> *layers = [NSMutableArray array];
    if (_lineColor && start < _points.count) {
        CGMutablePathRef path = CGPathCreateMutable();
        CGPoint point = _points[start].CGPointValue;
        CGPathMoveToPoint(path, &offset, point.x, point.y);
        for (NSUInteger i = start + 1; i < MIN(_points.count, end + 1); i++) {
            point = _points[i].CGPointValue;
            CGPathAddLineToPoint(path, &offset, point.x, point.y);
        }
        CAShapeLayer *line = [CAShapeLayer layer];
        line.path = path;
        line.fillColor = nil;
        line.strokeColor = _lineColor.CGColor;
        line.lineWidth = 2.5;
        [layers addObject:line];
        CGPathRelease(path);
    }
    CGColorRef pointColor = _pointColor.CGColor;
    if (pointColor && first < end) {
        BOOL opaque = CGColorGetAlpha(pointColor) == 1;
        CGMutablePathRef markers = opaque ? CGPathCreateMutable() : NULL;
        for (NSUInteger i = first; i < end; i++) {
            CGPoint point = _points[i].CGPointValue;
            CGRect dot = CGRectMake(point.x - 4.5, point.y - 4.5, 9, 9);
            if (opaque) {
                CGPathAddEllipseInRect(markers, &offset, dot);
            } else {
                CAShapeLayer *marker = [CAShapeLayer layer];
                marker.path = [UIBezierPath bezierPathWithOvalInRect:CGRectApplyAffineTransform(dot, offset)].CGPath;
                marker.fillColor = pointColor;
                [layers addObject:marker];
            }
        }
        if (markers) {
            CAShapeLayer *marker = [CAShapeLayer layer];
            marker.path = markers;
            marker.fillColor = pointColor;
            [layers addObject:marker];
            CGPathRelease(markers);
        }
    }
    self.sublayers = layers;
}

@end

@interface JHColumnItem (HorizontalLayout)
- (instancetype)initWithHorizontalFrame:(CGRect)frame originX:(CGFloat)originX scale:(CGFloat)scale
                                  values:(id)values colors:(id)colors;
@end

@interface JHColumnChart ()<JHColumnItemActionDelegate, UIScrollViewDelegate, UIGestureRecognizerDelegate>

//Background view.
@property (nonatomic,strong)UIScrollView *BGScrollView;

//Peak value.
@property (nonatomic,assign) CGFloat maxHeight;

//Maximum horizontal value.
@property (nonatomic,assign) CGFloat maxWidth;

//Data for the Y-axis grid lines.
@property (nonatomic,strong)NSMutableArray * yLineDataArr;

//All layers.
@property (nonatomic,strong)NSMutableArray * layerArr;

//All column views.
@property (nonatomic,strong)NSMutableArray * showViewArr;

@property (nonatomic,assign) CGFloat perHeight;

@property (nonatomic , strong) NSMutableArray * drawLineValue;
@property (nonatomic, copy) NSArray<NSArray *> *displayGroups;
@property (nonatomic, copy) NSArray<NSNumber *> *displayLineValues;
@property (nonatomic, copy) NSArray<NSNumber *> *originalLineValues;
@property (nonatomic, copy) NSArray *displayCategoryLabels;
@property (nonatomic) double valueUnit;
@property (nonatomic) BOOL hasRendered;
@property (nonatomic) BOOL renderedHorizontally;
@property (nonatomic, strong) NSMutableArray<JHColumnTile *> *tiles;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, UIView *> *visibleTiles;
@property (nonatomic, strong) NSCache<NSNumber *, UIView *> *detachedTiles;
@property (nonatomic, strong) JHColumnOverlayLayer *overlayViewport;
@property (nonatomic, weak) CAShapeLayer *animatedOverlayLine;
@property (nonatomic) NSRange mountedRange;
@property (nonatomic) CGFloat categoryScale;
@property (nonatomic) CGFloat pinchStartScale;
@property (nonatomic) CGFloat renderedCategoryScale;
@property (nonatomic) CGFloat categoryOrigin;
@property (nonatomic) CGFloat tileOrigin;
@property (nonatomic) CGFloat tileLayoutScale;
@property (nonatomic) NSInteger accessibilityCategoryIndex;
@property (nonatomic) double zoomAnchorInContent;
@property (nonatomic) CGFloat zoomAnchorInView;
@property (nonatomic, strong) UIPinchGestureRecognizer *categoryPinch;
@property (nonatomic, strong) UIView *zoomPreview;
@property (nonatomic) CGPoint zoomPreviewCenter;
@property (nonatomic, strong) UITapGestureRecognizer *lineTap;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *lineGroups;
@property (nonatomic, strong) CALayer *pinnedAxis;
@property (nonatomic, strong) CAShapeLayer *lineSelection;

@end

@implementation JHColumnChart

@synthesize categoryScale = _categoryScale;

-(NSMutableArray *)drawLineValue{
    if (!_drawLineValue) {
        _drawLineValue = [NSMutableArray array];
    }
    return _drawLineValue;
}

-(NSMutableArray *)showViewArr{
    
    
    if (!_showViewArr) {
        _showViewArr = [NSMutableArray array];
    }
    
    return _showViewArr;
    
}

-(NSMutableArray *)layerArr{
    
    
    if (!_layerArr) {
        _layerArr = [NSMutableArray array];
    }
    
    return _layerArr;
}


-(UIScrollView *)BGScrollView{
    
    
    if (!_BGScrollView) {

        _BGScrollView = [[UIScrollView alloc] initWithFrame:self.bounds];
        _BGScrollView.delegate = self;
        _BGScrollView.showsHorizontalScrollIndicator = NO;
        _BGScrollView.backgroundColor = _bgVewBackgoundColor;
        [self addSubview:_BGScrollView];
        
    }
    
    return _BGScrollView;
    
    
}


-(void)setBgVewBackgoundColor:(UIColor *)bgVewBackgoundColor{
    
    _bgVewBackgoundColor = bgVewBackgoundColor;
    self.BGScrollView.backgroundColor = _bgVewBackgoundColor;
    
}


-(NSMutableArray *)yLineDataArr{
    
    
    if (!_yLineDataArr) {
        _yLineDataArr = [NSMutableArray array];
    }
    return _yLineDataArr;
    
}


/// Configure default axes and line styling for programmatically created column charts.
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureColumnDefaults];
    return self;
}

/// Restore the same styling when decoding.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureColumnDefaults];
    return self;
}

/// Initialize colors for the axes and the overlaid line.
- (void)configureColumnDefaults {
    _accessibilityCategoryIndex = -1;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits |= UIAccessibilityTraitAdjustable;
    self.accessibilityLabel = NSLocalizedString(@"Bar chart", nil);
    _needXandYLine = YES;
    _gridLineCount = 5;
    _isShowYLine = YES;
    _lineChartPathColor = UIColor.blueColor;
    _lineChartValuePointColor = UIColor.yellowColor;
}

/// Use the value of a plain column and the sum of segments for a stacked column.
- (CGFloat)totalForColumn:(id)column {
    if (![column isKindOfClass:NSArray.class]) return [column doubleValue];
    CGFloat sum = 0;
    for (id value in column) sum += [value doubleValue];
    return sum;
}

/// Single-column groups can use per-group colors. Multi-column groups reuse colors by position.
- (id)colorsForBar:(id)value row:(NSUInteger)row group:(NSUInteger)group singleColumnGroups:(BOOL)singleColumnGroups {
    NSUInteger index = singleColumnGroups && _columnBGcolorsArr.count == _displayGroups.count ? group : row;
    id colors = index < _columnBGcolorsArr.count ? _columnBGcolorsArr[index] : nil;
    if (![value isKindOfClass:NSArray.class] && [colors isKindOfClass:NSArray.class]) colors = [colors firstObject];
    return colors ?: UIColor.greenColor;
}

/// Reset scrolling to the new origin when orientation changes.
- (void)setOrientation:(JHColumnChartOrientation)orientation {
    if (_orientation == orientation) return;
    _orientation = orientation;
    _BGScrollView.contentOffset = CGPointZero;
}

/// Derive the scale from the current insets, columns, and line so setter order cannot affect column heights.
- (void)updateScaleWithBottomMargin:(CGFloat)bottomMargin {
    CGFloat maximum = 0;
    for (NSArray *group in _displayGroups) {
        for (id column in group) {
            if (_valueUnit > 1) {
                // Opposite extremes can cancel to a zero column height, but every segment still needs a representable coordinate.
                CGPoint range = [self signedRangeForColumn:column];
                maximum = MAX(maximum, MAX(-range.x, range.y));
            } else {
                maximum = MAX(maximum, [self totalForColumn:column]);
            }
        }
    }
    if (_isShowLineChart) {
        for (NSNumber *value in _displayLineValues) {
            double amount = value.doubleValue;
            if (isfinite(amount)) maximum = MAX(maximum, _valueUnit > 1 ? fabs(amount) : amount);
        }
    }
    _maxHeight = maximum < 5 / _valueUnit ? 9 / _valueUnit : MAX(10 / _valueUnit, maximum) + 4 / _valueUnit;
    CGFloat labelSpace = MAX(30, ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight) + 5);
    _perHeight = MAX(0, CGRectGetHeight(self.bounds) - labelSpace - bottomMargin - self.contentInsets.top) / _maxHeight;
}

/// Normalize extreme values by a common unit to keep the signed range, stack totals, and pixel scale representable.
- (void)prepareColumnValues {
    double largest = 0;
    _displayGroups = JHColumnValues(_valueArr, 1, 0, &largest);
    _originalLineValues = _isShowLineChart ? JHColumnValues(_lineValueArray, 1, NAN, &largest) : nil;
    _displayLineValues = _originalLineValues;
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:_xShowInfoText.count];
    for (id label in _xShowInfoText) [labels addObject:[[label description] copy]];
    _displayCategoryLabels = labels;
    _valueUnit = 1;
    if (largest > 1e250) _valueUnit = 1e100;
    else if (_orientation == JHColumnChartOrientationHorizontal && largest > 0 && largest < 1e-250) _valueUnit = 1e-100;
    if (_valueUnit != 1) {
        _displayGroups = JHColumnValues(_displayGroups, _valueUnit, 0, NULL);
        _displayLineValues = JHColumnValues(_displayLineValues, _valueUnit, NAN, NULL);
    }
}

/// Render the submitted data. An empty result clears the previous columns, labels, and line.
- (void)submitChartContent {
    [self renderChartAnimated:[self effectiveAnimationDuration] > 0 reuseData:NO];
}

/// Reproject columns once Auto Layout supplies the size. For a height-only change in horizontal mode, update the viewport.
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_hasRendered) return;
    if (_renderedCategoryScale != self.categoryScale) {
        [self renderChartAnimated:NO reuseData:YES];
        CGPoint offset = _BGScrollView.contentOffset;
        CGFloat origin = _categoryOrigin;
        CGFloat position = origin + _zoomAnchorInContent * self.categoryScale - _zoomAnchorInView;
        if (_renderedHorizontally) {
            offset.y = MIN(MAX(0, _BGScrollView.contentSize.height - _BGScrollView.bounds.size.height), MAX(0, position));
        } else {
            offset.x = MIN(MAX(0, _BGScrollView.contentSize.width - _BGScrollView.bounds.size.width), MAX(0, position));
        }
        [_BGScrollView setContentOffset:offset animated:NO];
        return;
    }
    if (CGRectEqualToRect(_BGScrollView.frame, self.bounds)) return;
    if (_renderedHorizontally != (_orientation == JHColumnChartOrientationHorizontal)) return;
    if (_renderedHorizontally && CGRectGetWidth(_BGScrollView.frame) == CGRectGetWidth(self.bounds)) {
        _BGScrollView.frame = self.bounds;
        [self updateVisibleTilesAnimated:NO];
    } else {
        [self renderChartAnimated:NO reuseData:YES];
    }
}

/// Prepare the render snapshot and reusable tiles before drawing in the selected orientation.
- (void)renderChartAnimated:(BOOL)animated reuseData:(BOOL)reuseData {
    [self performChartRender:@"columns" drawing:^{ [self buildColumnsAnimated:animated reuseData:reuseData]; }];
}

/// Build the column layers for the current viewport.
- (void)buildColumnsAnimated:(BOOL)animated reuseData:(BOOL)reuseData {
    NSArray *groups = reuseData ? _displayGroups : nil;
    NSArray *overlay = reuseData ? _displayLineValues : nil;
    NSArray *original = reuseData ? _originalLineValues : nil;
    NSArray *categories = reuseData ? _displayCategoryLabels : nil;
    BOOL canReuseTiles = reuseData && _tiles.count && CGRectEqualToRect(_BGScrollView.frame, self.bounds) &&
        _renderedHorizontally == (_orientation == JHColumnChartOrientationHorizontal);
    NSMutableArray<JHColumnTile *> *tiles = canReuseTiles ? _tiles : nil;
    NSArray<NSValue *> *oldLine = canReuseTiles ? [_drawLineValue copy] : nil;
    NSMutableArray<NSNumber *> *lineGroups = canReuseTiles ? _lineGroups : nil;
    CGFloat oldScale = _renderedCategoryScale, oldOrigin = _categoryOrigin;
    double unit = _valueUnit;
    [self clearChartContent];
    if (reuseData) {
        _displayGroups = groups;
        _displayLineValues = overlay;
        _originalLineValues = original;
        _displayCategoryLabels = categories;
        _valueUnit = unit;
    } else {
        [self prepareColumnValues];
    }
    _renderedCategoryScale = self.categoryScale;
    _lineGroups = lineGroups ?: [NSMutableArray array];
    NSUInteger count = 0;
    BOOL singleColumnGroups = YES;
    for (NSArray *group in _displayGroups) {
        count += group.count;
        if (group.count != 1) singleColumnGroups = NO;
    }
    self.BGScrollView.frame = self.bounds;
    _hasRendered = YES;
    _renderedHorizontally = _orientation == JHColumnChartOrientationHorizontal;
    if (count == 0) {
        self.BGScrollView.contentSize = CGSizeZero;
        return;
    }
    _columnWidth = _columnWidth <= 0 ? 30 : _columnWidth;
    _typeSpace = _typeSpace <= 0 ? 15 : _typeSpace;
    self.BGScrollView.backgroundColor = _bgVewBackgoundColor;
    if (count >= JHColumnViewportThreshold) {
        _tiles = tiles ?: [NSMutableArray array];
        if (!tiles) _tileLayoutScale = self.categoryScale;
        _visibleTiles = [NSMutableDictionary dictionary];
        _detachedTiles = [NSCache new];
        _detachedTiles.countLimit = 48;
        _detachedTiles.totalCostLimit = JHColumnDetachedLayerBudget;
    }
    if (_renderedHorizontally) {
        [self drawHorizontalBarsWithCount:count singleColumnGroups:singleColumnGroups animated:animated
                            reusableTiles:canReuseTiles oldLine:oldLine origin:oldOrigin scale:oldScale];
    } else {
        [self drawVerticalBarsWithCount:count singleColumnGroups:singleColumnGroups animated:animated
                          reusableTiles:canReuseTiles oldLine:oldLine origin:oldOrigin scale:oldScale];
    }
}

/// Compute vertical chart insets and coordinates for the axes, tiles, and overlaid line.
- (void)drawVerticalBarsWithCount:(NSUInteger)count singleColumnGroups:(BOOL)singleColumnGroups animated:(BOOL)animated
                   reusableTiles:(BOOL)canReuseTiles oldLine:(NSArray<NSValue *> *)oldLine
                          origin:(CGFloat)oldOrigin scale:(CGFloat)oldScale {
    UIFont *categoryFont = [UIFont systemFontOfSize:self.xDescTextFontSize];
    UIFont *tickFont = [UIFont systemFontOfSize:self.yDescTextFontSize];
    NSDictionary *tickAttributes = @{NSFontAttributeName:tickFont};
    BOOL showsCategories = _displayCategoryLabels.count == _displayGroups.count;
    CGFloat categoryLineHeight = ceil(categoryFont.lineHeight);
    CGFloat bottom = _originSize.y;
    if (bottom == 0 && showsCategories) {
        NSUInteger lines = 1;
        for (id value in _displayCategoryLabels) lines = MAX(lines, JHColumnCategoryLineCount([value description]));
        bottom = MIN(CGRectGetHeight(self.bounds), lines * categoryLineHeight + 6);
    }
    [self updateScaleWithBottomMargin:bottom];
    NSUInteger gridCount = _needXandYLine ? MIN(_gridLineCount, 100) : 0;
    CGFloat tickStep = gridCount ? floor(_maxHeight / gridCount) : 0;
    if (gridCount && tickStep == 0) tickStep = _maxHeight / gridCount;
    CGFloat left = _originSize.x;
    if (left == 0) {
        for (NSUInteger i = 1; i <= gridCount; i++) {
            NSString *tick = JHColumnLabel(i * tickStep, _valueUnit, NO);
            left = MAX(left, ceil([tick sizeWithAttributes:tickAttributes].width) + 3);
        }
    }
    CGFloat axisY = CGRectGetHeight(self.bounds) - bottom;
    _categoryOrigin = left + _drawFromOriginX;
    if (!canReuseTiles) _tileOrigin = _categoryOrigin;
    CGFloat columnWidth = _columnWidth * self.categoryScale;
    CGFloat groupSpacing = _typeSpace * self.categoryScale;
    _maxWidth = _categoryOrigin + count * columnWidth + (_displayGroups.count + 1) * groupSpacing;
    self.BGScrollView.contentSize = CGSizeMake(_maxWidth, 0);

    if (_needXandYLine) {
        [self drawVerticalAxesAtX:left baseline:axisY tickCount:gridCount tickStep:tickStep
                         tickFont:tickFont animated:animated];
    }
    if (canReuseTiles) {
        [self mountRescaledTilesWithOldLine:oldLine origin:oldOrigin scale:oldScale];
        return;
    }
    CGFloat groupX = _categoryOrigin + groupSpacing;
    CGFloat baseline = axisY - 1;
    CGFloat scale = _perHeight;
    CGFloat builtOrigin = _categoryOrigin, builtScale = self.categoryScale;
    for (NSUInteger i = 0; i < _displayGroups.count; i++) {
        NSArray *group = _displayGroups[i];
        CGFloat groupWidth = group.count * columnWidth;
        NSString *title = showsCategories ? [[_displayCategoryLabels[i] description] copy] : nil;
        NSArray *colors = [self displayColorsForGroup:group index:i singleColumnGroups:singleColumnGroups];
        if (_isShowLineChart && i < _displayLineValues.count && group.count && isfinite([_displayLineValues[i] doubleValue])) {
            CGPoint point = CGPointMake(groupX + groupWidth / 2, baseline - [_displayLineValues[i] doubleValue] * scale);
            [self.drawLineValue addObject:[NSValue valueWithCGPoint:point]];
            [_lineGroups addObject:@(i)];
        }
        [self addTilesFrom:groupX count:group.count animated:animated render:^(JHColumnChart *chart, UIView *host, NSRange range, BOOL animate) {
            CGFloat ratio = chart.categoryScale / builtScale;
            CGFloat groupStart = chart.categoryOrigin + (groupX - builtOrigin) * ratio;
            CGFloat barWidth = columnWidth * ratio;
            if (title && NSLocationInRange(group.count / 2, range)) {
                CGFloat height = JHColumnCategoryLineCount(title) * categoryLineHeight + 1;
                CATextLayer *label = [chart textLayerWithText:title fontSize:categoryFont.pointSize
                                                       frame:CGRectMake(groupStart, baseline + 6, groupWidth * ratio, height)
                                                   alignment:kCAAlignmentCenter];
                label.font = (__bridge CFTypeRef)categoryFont;
                label.truncationMode = kCATruncationNone;
                [chart addLayer:label toHost:host];
            }
            for (NSUInteger j = range.location; j < NSMaxRange(range); j++) {
                CGFloat value = [chart totalForColumn:group[j]];
                CGFloat height = value * scale;
                CGFloat x = groupStart + j * barWidth;
                CGRect frame = CGRectMake(x, baseline - height, barWidth, height);
                JHColumnItem *bar = [[JHColumnItem alloc] initWithFrame:frame perHeight:scale
                                                            valueArray:group[j] colors:colors[j]];
                [chart addBar:bar toHost:host group:i index:j];
                if (!animate) {
                    [chart addValueLabel:value aboveColumn:bar font:tickFont host:host];
                } else {
                    bar.frame = CGRectMake(x, baseline, barWidth, 0);
                    [UIView animateWithDuration:[chart effectiveAnimationDuration] animations:^{ bar.frame = frame; } completion:^(BOOL finished) {
                        if (finished && bar.superview == host && (host == chart.BGScrollView || host.superview == chart.BGScrollView)) {
                            [chart addValueLabel:value aboveColumn:bar font:tickFont host:host];
                        }
                    }];
                }
            }
        }];
        groupX += groupWidth + groupSpacing;
    }
    [self updateVisibleTilesAnimated:animated];
    if (_drawLineValue.count) [self drawOverlayLineAnimated:animated];
}

/// Draw axes, ticks, and grid lines, and pin the left value axis when requested.
- (void)drawVerticalAxesAtX:(CGFloat)axisX baseline:(CGFloat)baseline tickCount:(NSUInteger)tickCount
                  tickStep:(CGFloat)tickStep tickFont:(UIFont *)tickFont animated:(BOOL)animated {
    UIColor *axisColor = _colorForXYLine ?: UIColor.blackColor;
    CGPoint axisOrigin = CGPointMake(axisX, baseline);
    UIBezierPath *axes = [UIBezierPath bezierPath];
    if (_pinsValueAxis) {
        CALayer *pinnedAxis = [CALayer layer];
        pinnedAxis.frame = CGRectMake(0, 0, axisX + 1, CGRectGetHeight(self.bounds));
        pinnedAxis.backgroundColor = (_bgVewBackgoundColor ?: self.backgroundColor ?: UIColor.whiteColor).CGColor;
        pinnedAxis.zPosition = 3;
        [self.layer addSublayer:pinnedAxis];
        _pinnedAxis = pinnedAxis;
    }
    if (self.isShowYLine) {
        UIBezierPath *valueAxis = _pinsValueAxis ? [UIBezierPath bezierPath] : axes;
        [valueAxis moveToPoint:axisOrigin];
        [valueAxis addLineToPoint:CGPointMake(axisX, 20)];
        if (_pinsValueAxis) {
            CAShapeLayer *rule = [CAShapeLayer layer];
            rule.path = valueAxis.CGPath;
            rule.strokeColor = axisColor.CGColor;
            [_pinnedAxis addSublayer:rule];
        }
    }
    [axes moveToPoint:axisOrigin];
    [axes addLineToPoint:CGPointMake(_maxWidth, baseline)];
    CAShapeLayer *axisLayer = [CAShapeLayer layer];
    axisLayer.path = axes.CGPath;
    axisLayer.strokeColor = axisColor.CGColor;
    if (animated) [self animateVerticalRule:axisLayer fraction:self.isShowYLine ? 0.75 : 0.375];
    [self addLayer:axisLayer toHost:_BGScrollView];

    UIBezierPath *grid = [UIBezierPath bezierPath];
    CGFloat labelHeight = ceil(tickFont.lineHeight);
    NSDictionary *attributes = @{NSFontAttributeName:tickFont};
    for (NSUInteger tick = 1; tick <= tickCount; tick++) {
        CGFloat tickY = baseline - _perHeight * tick * tickStep;
        [grid moveToPoint:CGPointMake(axisX, tickY)];
        [grid addLineToPoint:CGPointMake(_maxWidth, tickY)];

        NSString *text = JHColumnLabel(tick * tickStep, _valueUnit, NO);
        CGFloat width = ceil([text sizeWithAttributes:attributes].width);
        CATextLayer *label = [CATextLayer layer];
        label.frame = CGRectMake(axisX - width - 3, tickY - labelHeight / 2, width, labelHeight);
        label.contentsScale = UIScreen.mainScreen.scale;
        label.font = (__bridge CFTypeRef)tickFont;
        label.fontSize = tickFont.pointSize;
        label.string = text;
        label.foregroundColor = (_drawTextColorForX_Y ?: UIColor.blackColor).CGColor;
        [(_pinnedAxis ?: _BGScrollView.layer) addSublayer:label];
        [self.layerArr addObject:label];
    }
    CAShapeLayer *gridLayer = [CAShapeLayer layer];
    gridLayer.path = grid.CGPath;
    gridLayer.strokeColor = (_dashColor ?: UIColor.darkGrayColor).CGColor;
    gridLayer.lineWidth = 0.5;
    gridLayer.lineDashPattern = @[@3, @3];
    if (animated) [self animateVerticalRule:gridLayer fraction:0.75];
    [self addLayer:gridLayer toHost:_BGScrollView];
}

/// Animate axes and grid lines with the same stroke animation at different durations.
- (void)animateVerticalRule:(CAShapeLayer *)rule fraction:(CGFloat)fraction {
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    animation.duration = [self effectiveAnimationDuration] * fraction;
    animation.fromValue = @0;
    animation.toValue = @1;
    animation.fillMode = kCAFillModeForwards;
    [rule addAnimation:animation forKey:nil];
}

/// Reuse the tile plan during category zoom and reproject only visible columns and the line.
- (void)mountRescaledTilesWithOldLine:(NSArray<NSValue *> *)oldLine origin:(CGFloat)origin scale:(CGFloat)scale {
    CGFloat ratio = self.categoryScale / scale;
    for (NSValue *value in oldLine) {
        CGPoint point = value.CGPointValue;
        if (_renderedHorizontally) point.y = _categoryOrigin + (point.y - origin) * ratio;
        else point.x = _categoryOrigin + (point.x - origin) * ratio;
        [self.drawLineValue addObject:[NSValue valueWithCGPoint:point]];
    }
    [self updateVisibleTilesAnimated:NO];
    if (_drawLineValue.count) [self drawOverlayLineAnimated:NO];
}

/// Resolve colors on submission and keep them attached to the original group indexes during scrolling.
- (NSArray *)displayColorsForGroup:(NSArray *)group index:(NSUInteger)index singleColumnGroups:(BOOL)singleColumnGroups {
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:group.count];
    for (NSUInteger i = 0; i < group.count; i++) {
        id itemColor = [self colorsForBar:group[i] row:i group:index singleColumnGroups:singleColumnGroups];
        [colors addObject:_tiles ? [itemColor copy] : itemColor];
    }
    return colors;
}

/// Use the original data indexes for column hit testing in the scroll view.
- (void)addBar:(JHColumnItem *)bar toHost:(UIView *)host group:(NSUInteger)group index:(NSUInteger)index {
    bar.delegate = self;
    bar.index = [NSIndexPath indexPathForRow:index inSection:group];
    bar.indexPath = [JHIndexPath indexPathWithSection:(int)group row:(int)index index:0];
    bar.clipsToBounds = YES;
    [host addSubview:bar];
    if (host == _BGScrollView) [self.showViewArr addObject:bar];
}

/// Draw small datasets directly and group render work by contiguous positions for large datasets.
- (void)addTilesFrom:(CGFloat)start count:(NSUInteger)count animated:(BOOL)animated render:(JHColumnTileRenderer)render {
    if (!count) return;
    if (!_tiles) {
        render(self, _BGScrollView, NSMakeRange(0, count), animated);
        return;
    }
    for (NSUInteger i = 0; i < count; i += JHColumnsPerTile) {
        JHColumnTile *tile = [JHColumnTile new];
        tile.range = NSMakeRange(i, MIN(JHColumnsPerTile, count - i));
        tile.start = start + i * _columnWidth * self.categoryScale;
        tile.end = tile.start + tile.range.length * _columnWidth * self.categoryScale;
        tile.render = render;
        [_tiles addObject:tile];
    }
}

/// Cache laid-out offscreen tiles within a budget based on the layer counts of columns, segments, and labels.
- (void)detachTileForKey:(NSNumber *)key {
    UIView *host = _visibleTiles[key];
    [host removeFromSuperview];
    [_visibleTiles removeObjectForKey:key];
    if (_tiles[key.unsignedIntegerValue].renderedWithAnimation) return;
    NSUInteger cost = 1 + host.layer.sublayers.count;
    for (UIView *bar in host.subviews) cost += bar.layer.sublayers.count;
    if (cost <= JHColumnDetachedLayerBudget) [_detachedTiles setObject:host forKey:key cost:cost];
}

/// Find tiles to mount with binary search and reuse complete columns and annotations when scrolling back.
- (void)updateVisibleTilesAnimated:(BOOL)animated {
    if (!_tiles.count) return;
    [self updateOverlayViewport];
    CGRect viewport = _BGScrollView.bounds;
    BOOL horizontal = _renderedHorizontally;
    CGFloat length = horizontal ? CGRectGetHeight(viewport) : CGRectGetWidth(viewport);
    if (length <= 0) return;
    CGFloat offset = horizontal ? CGRectGetMinY(viewport) : CGRectGetMinX(viewport);
    CGFloat ratio = self.categoryScale / _tileLayoutScale;
    CGFloat firstPosition = _tileOrigin + (offset - length / 2 - _categoryOrigin) / ratio;
    CGFloat lastPosition = _tileOrigin + (offset + length * 1.5 - _categoryOrigin) / ratio;
    NSUInteger first = 0, upper = _tiles.count;
    while (first < upper) {
        NSUInteger middle = first + (upper - first) / 2;
        if (_tiles[middle].end <= firstPosition) first = middle + 1;
        else upper = middle;
    }
    NSUInteger last = first;
    while (last < _tiles.count && _tiles[last].start < lastPosition) last++;
    NSRange visible = NSMakeRange(first, last - first);
    if (NSEqualRanges(visible, _mountedRange)) return;
    _mountedRange = visible;
    for (NSNumber *key in _visibleTiles.allKeys) {
        if (!NSLocationInRange(key.unsignedIntegerValue, visible)) {
            [self detachTileForKey:key];
        }
    }
    for (NSUInteger index = first; index < last; index++) {
        NSNumber *key = @(index);
        if (_visibleTiles[key]) continue;
        UIView *cached = [_detachedTiles objectForKey:key];
        if (cached) {
            [_detachedTiles removeObjectForKey:key];
            _visibleTiles[key] = cached;
            [_BGScrollView addSubview:cached];
            continue;
        }
        JHColumnTile *tile = _tiles[index];
        CGFloat tileLength = (tile.end - tile.start) * ratio;
        CGFloat position = _categoryOrigin + (tile.start - _tileOrigin) * ratio;
        CGRect frame = horizontal ? CGRectMake(0, position, CGRectGetWidth(viewport), tileLength)
                                  : CGRectMake(position, 0, tileLength, CGRectGetHeight(viewport));
        UIView *host = [[UIView alloc] initWithFrame:frame];
        host.bounds = frame;
        [_BGScrollView addSubview:host];
        _visibleTiles[key] = host;
        tile.renderedWithAnimation = animated;
        tile.render(self, host, tile.range, animated);
    }
    if (_overlayViewport) [self placeOverlayAboveTiles];
}

/// Preserve stacking order on screen and in snapshots by mounting new columns behind the line.
- (void)placeOverlayAboveTiles {
    CALayer *parent = _BGScrollView.layer;
    CALayer *last = parent.sublayers.lastObject;
    if (last == _overlayViewport) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (_animatedOverlayLine && _animatedOverlayLine != last) {
        [parent insertSublayer:_animatedOverlayLine above:last];
        last = _animatedOverlayLine;
    }
    [parent insertSublayer:_overlayViewport above:last];
    [CATransaction commit];
}

/// Extend the line and markers by half a viewport so small scrolls can reuse the path.
- (void)updateOverlayViewport {
    if (!_overlayViewport) return;
    CGRect viewport = _BGScrollView.bounds;
    CGRect content = CGRectMake(0, 0, MAX(viewport.size.width, _BGScrollView.contentSize.width),
                                  MAX(viewport.size.height, _BGScrollView.contentSize.height));
    CGRect visible = CGRectIntersection(viewport, content);
    if (CGRectIsEmpty(visible) || CGRectContainsRect(_overlayViewport.frame, visible)) return;
    CGRect padded = _renderedHorizontally ? CGRectInset(visible, 0, -viewport.size.height / 2) :
                                           CGRectInset(visible, -viewport.size.width / 2, 0);
    CGRect bounds = CGRectIntersection(CGRectIntegral(padded), content);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _overlayViewport.frame = bounds;
    [_overlayViewport updateVisiblePaths];
    [CATransaction commit];
}

/// Mount newly visible content when the scroll view moves.
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self invalidateOverlayPositions];
    [self updateVisibleTilesAnimated:NO];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
        details:@{@"source":@"columns", @"offset":[NSValue valueWithCGPoint:scrollView.contentOffset], @"scale":@(self.categoryScale)}];
}

/// Sum positive and negative segments separately and return the range on both sides of zero.
- (CGPoint)signedRangeForColumn:(id)value {
    if (![value isKindOfClass:NSArray.class]) {
        double amount = [value doubleValue];
        return CGPointMake(MIN(0, amount), MAX(0, amount));
    }
    CGPoint range = CGPointZero;
    for (NSNumber *segment in value) {
        double amount = segment.doubleValue;
        if (amount < 0) range.x += amount;
        else range.y += amount;
    }
    return range;
}

/// Draw grouped horizontal bars from the shared data and show both sides when the range crosses zero.
- (void)drawHorizontalBarsWithCount:(NSUInteger)count singleColumnGroups:(BOOL)singleColumnGroups animated:(BOOL)animated
                       reusableTiles:(BOOL)reusableTiles oldLine:(NSArray<NSValue *> *)oldLine origin:(CGFloat)oldOrigin
                               scale:(CGFloat)oldScale {
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0) {
        self.BGScrollView.contentSize = CGSizeZero;
        return;
    }
    UIFont *categoryFont = [UIFont systemFontOfSize:self.xDescTextFontSize];
    UIFont *numberFont = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGFloat categoryHeight = ceil(categoryFont.lineHeight);
    CGFloat numberHeight = ceil(numberFont.lineHeight);
    CGFloat top = 8 + numberHeight;
    _categoryOrigin = top;
    if (!reusableTiles) _tileOrigin = top;
    CGFloat barHeight = _columnWidth * self.categoryScale;
    CGFloat groupSpacing = _typeSpace * self.categoryScale;
    CGFloat contentHeight = top + count * barHeight + (_displayGroups.count + 1) * groupSpacing + MAX(0, _originSize.y);
    self.BGScrollView.contentSize = CGSizeMake(width, contentHeight);

    CGFloat minimum = 0, maximum = 0;
    for (NSArray *group in _displayGroups) {
        for (id value in group) {
            CGPoint range = [self signedRangeForColumn:value];
            minimum = MIN(minimum, range.x);
            maximum = MAX(maximum, range.y);
        }
    }
    if (_isShowLineChart) {
        for (id value in _displayLineValues) {
            double amount = [value doubleValue];
            if (!isfinite(amount)) continue;
            minimum = MIN(minimum, amount);
            maximum = MAX(maximum, amount);
        }
    }
    if (minimum == maximum) maximum = 1;
    CGFloat categoryWidth = MIN(88, width * 0.28);
    CGFloat signMargin = minimum < 0 ? [self horizontalValueLabelWidth:minimum font:numberFont] + 6 : 0;
    CGFloat left = MAX(MIN(_originSize.x, width * 0.45), categoryWidth + MIN(width * 0.18, signMargin));
    CGFloat right = width - MIN(width * 0.18, [self horizontalValueLabelWidth:maximum font:numberFont] + 6);
    CGFloat scale = (right - left) / (maximum - minimum);
    CGFloat zero = left - minimum * scale;
    if (_needXandYLine) [self drawHorizontalAxesFrom:left to:right top:top height:contentHeight
                                              minValue:minimum maxValue:maximum zeroX:zero];

    if (reusableTiles) {
        [self mountRescaledTilesWithOldLine:oldLine origin:oldOrigin scale:oldScale];
        return;
    }
    CGFloat y = top + groupSpacing;
    CGFloat builtScale = self.categoryScale;
    for (NSUInteger i = 0; i < _displayGroups.count; i++) {
        NSArray *group = _displayGroups[i];
        CGFloat groupHeight = group.count * barHeight;
        NSString *title = i < _displayCategoryLabels.count ? [[_displayCategoryLabels[i] description] copy] : nil;
        NSArray *colors = [self displayColorsForGroup:group index:i singleColumnGroups:singleColumnGroups];
        if (_isShowLineChart && i < _displayLineValues.count && group.count && isfinite([_displayLineValues[i] doubleValue])) {
            CGPoint point = CGPointMake(zero + [_displayLineValues[i] doubleValue] * scale, y + groupHeight / 2);
            [self.drawLineValue addObject:[NSValue valueWithCGPoint:point]];
            [_lineGroups addObject:@(i)];
        }
        [self addTilesFrom:y count:group.count animated:animated render:^(JHColumnChart *chart, UIView *host, NSRange range, BOOL animate) {
            CGFloat ratio = chart.categoryScale / builtScale;
            CGFloat groupStart = chart.categoryOrigin + (y - top) * ratio;
            CGFloat itemHeight = barHeight * ratio;
            if (title && NSLocationInRange(group.count / 2, range)) {
                CGRect labelFrame = CGRectMake(2, groupStart + (groupHeight * ratio - categoryHeight) / 2, MAX(0, categoryWidth - 4), categoryHeight);
                CATextLayer *label = [chart textLayerWithText:title fontSize:categoryFont.pointSize
                                                       frame:labelFrame alignment:kCAAlignmentRight];
                [chart addLayer:label toHost:host];
            }
            for (NSUInteger j = range.location; j < NSMaxRange(range); j++) {
                id value = group[j];
                CGPoint endpoints = [chart signedRangeForColumn:value];
                CGRect frame = CGRectMake(zero + endpoints.x * scale, groupStart + j * itemHeight,
                                          (endpoints.y - endpoints.x) * scale, itemHeight);
                JHColumnItem *bar = [[JHColumnItem alloc] initWithHorizontalFrame:frame originX:zero - frame.origin.x
                                                                          scale:scale values:value colors:colors[j]];
                [chart addBar:bar toHost:host group:i index:j];
                if (endpoints.x < 0) {
                    [chart addHorizontalValue:endpoints.x forBar:frame font:numberFont leftLimit:categoryWidth host:host];
                }
                if (endpoints.y > 0 || endpoints.x == 0) {
                    [chart addHorizontalValue:endpoints.y forBar:frame font:numberFont leftLimit:categoryWidth host:host];
                }
                if (animate) {
                    bar.frame = CGRectMake(zero, frame.origin.y, 0, frame.size.height);
                    [UIView animateWithDuration:[chart effectiveAnimationDuration] animations:^{ bar.frame = frame; }];
                }
            }
        }];
        y += groupHeight + groupSpacing;
    }
    [self updateVisibleTilesAnimated:animated];
    if (_drawLineValue.count) [self drawOverlayLineAnimated:animated];
}

/// Measure two-decimal values and use side margins to separate them from category titles.
- (CGFloat)horizontalValueLabelWidth:(CGFloat)value font:(UIFont *)font {
    NSString *text = JHColumnLabel(value, _valueUnit, YES);
    return ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width);
}

/// Label the totals at each end of a signed stack.
- (void)addHorizontalValue:(CGFloat)value forBar:(CGRect)bar font:(UIFont *)font
                 leftLimit:(CGFloat)leftLimit host:(UIView *)host {
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = ceil(font.lineHeight);
    NSString *text = JHColumnLabel(value, _valueUnit, YES);
    CGFloat labelWidth = MIN(width * 0.18, ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width));
    CGFloat x = value < 0 ? CGRectGetMinX(bar) - labelWidth - 3 : CGRectGetMaxX(bar) + 3;
    x = MAX(leftLimit, MIN(x, width - labelWidth));
    CATextLayer *label = [self textLayerWithText:text fontSize:font.pointSize
                                         frame:CGRectMake(x, CGRectGetMidY(bar) - height / 2, labelWidth, height)
                                     alignment:kCAAlignmentCenter];
    [self addLayer:label toHost:host];
}

/// Draw horizontal value ticks and the zero axis independently of vertical category labels.
- (void)drawHorizontalAxesFrom:(CGFloat)left to:(CGFloat)right top:(CGFloat)top height:(CGFloat)height
                      minValue:(CGFloat)minimum maxValue:(CGFloat)maximum zeroX:(CGFloat)zero {
    UIBezierPath *axes = [UIBezierPath bezierPath];
    [axes moveToPoint:CGPointMake(left, top)];
    [axes addLineToPoint:CGPointMake(right, top)];
    if (self.isShowYLine) {
        [axes moveToPoint:CGPointMake(zero, top)];
        [axes addLineToPoint:CGPointMake(zero, height)];
    }
    CAShapeLayer *axis = [CAShapeLayer layer];
    axis.path = axes.CGPath;
    axis.strokeColor = (_colorForXYLine ?: UIColor.blackColor).CGColor;
    axis.fillColor = UIColor.clearColor.CGColor;
    [self.layerArr addObject:axis];
    [self.BGScrollView.layer addSublayer:axis];

    NSUInteger count = MIN(_gridLineCount, 100);
    if (!count) return;
    UIBezierPath *grid = [UIBezierPath bezierPath];
    UIFont *font = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGFloat chartWidth = CGRectGetWidth(self.bounds);
    CGFloat nextLabelX = 0;
    for (NSUInteger i = 0; i <= count; i++) {
        CGFloat ratio = i / (CGFloat)count;
        CGFloat x = left + (right - left) * ratio;
        if (i > 0 && (fabs(x - zero) >= 0.5 || !self.isShowYLine)) {
            [grid moveToPoint:CGPointMake(x, top)];
            [grid addLineToPoint:CGPointMake(x, height)];
        }
        NSString *text = JHColumnLabel(minimum * (1 - ratio) + maximum * ratio, _valueUnit, NO);
        CGFloat width = MIN(chartWidth, ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width));
        CGFloat labelX = MAX(0, MIN(x - width / 2, chartWidth - width));
        if (labelX < nextLabelX) continue;
        CATextLayer *label = [self textLayerWithText:text fontSize:font.pointSize
                                             frame:CGRectMake(labelX, 0, width, ceil(font.lineHeight)) alignment:kCAAlignmentCenter];
        [self addLayer:label toHost:_BGScrollView];
        nextLabelX = labelX + width + 3;
    }
    CAShapeLayer *guides = [CAShapeLayer layer];
    guides.path = grid.CGPath;
    guides.strokeColor = (_dashColor ?: UIColor.darkGrayColor).CGColor;
    guides.lineWidth = 0.5;
    guides.lineDashPattern = @[@3,@3];
    [self.layerArr addObject:guides];
    [self.BGScrollView.layer addSublayer:guides];
}

/// Create labels positioned in data coordinates.
- (CATextLayer *)textLayerWithText:(NSString *)text fontSize:(CGFloat)fontSize frame:(CGRect)frame alignment:(NSString *)alignment {
    CATextLayer *label = [CATextLayer layer];
    label.frame = frame;
    label.string = text;
    label.fontSize = fontSize;
    label.contentsScale = UIScreen.mainScreen.scale;
    label.alignmentMode = alignment;
    label.truncationMode = kCATruncationEnd;
    label.foregroundColor = (_drawTextColorForX_Y ?: UIColor.blackColor).CGColor;
    return label;
}

/// Keep only fixed layers in the global cache, allowing offscreen tiles to release their own content.
- (void)addLayer:(CALayer *)layer toHost:(UIView *)host {
    [host.layer addSublayer:layer];
    if (host == _BGScrollView) [self.layerArr addObject:layer];
}

/// Measure and draw top labels at the same font size, adding them immediately for static charts.
- (void)addValueLabel:(CGFloat)value aboveColumn:(JHColumnItem *)column font:(UIFont *)font host:(UIView *)host {
    NSString *text = JHColumnLabel(value, _valueUnit, YES);
    CGSize size = [text sizeWithAttributes:@{NSFontAttributeName:font}];
    CATextLayer *label = [CATextLayer layer];
    label.frame = CGRectMake(CGRectGetMidX(column.frame) - ceil(size.width) / 2,
                             CGRectGetMinY(column.frame) - ceil(size.height) - 5, ceil(size.width), ceil(size.height));
    label.string = text;
    label.fontSize = font.pointSize;
    label.contentsScale = UIScreen.mainScreen.scale;
    label.alignmentMode = kCAAlignmentCenter;
    label.foregroundColor = (column.backgroundColor ?: self.drawTextColorForX_Y ?: UIColor.blackColor).CGColor;
    [self addLayer:label toHost:host];
}

/// Position the line and its markers with the same values at each group's center.
- (void)drawOverlayLineAnimated:(BOOL)animated {
    if (_tiles) {
        JHColumnOverlayLayer *viewport = [JHColumnOverlayLayer layer];
        viewport.zPosition = 2;
        viewport.points = _drawLineValue;
        viewport.horizontal = _renderedHorizontally;
        viewport.lineColor = animated ? nil : _lineChartPathColor;
        viewport.pointColor = _lineChartValuePointColor;
        _overlayViewport = viewport;
        [self.layerArr addObject:viewport];
        [_BGScrollView.layer addSublayer:viewport];
        [self updateOverlayViewport];
        if (!animated) return;
    }
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:[_drawLineValue.firstObject CGPointValue]];
    for (NSUInteger i = 1; i < _drawLineValue.count; i++) {
        [path addLineToPoint:[_drawLineValue[i] CGPointValue]];
    }
    CAShapeLayer *line = [CAShapeLayer layer];
    line.path = path.CGPath;
    line.fillColor = UIColor.clearColor.CGColor;
    line.strokeColor = _lineChartPathColor.CGColor;
    line.lineWidth = 2.5;
    if (_tiles) {
        line.zPosition = 1;
        _animatedOverlayLine = line;
    }
    [self.layerArr addObject:line];
    [self.BGScrollView.layer addSublayer:line];
    if (animated) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = [self effectiveAnimationDuration];
        [line addAnimation:animation forKey:@"strokeEnd"];
    }
    if (_tiles) {
        [self placeOverlayAboveTiles];
        return;
    }
    if (_drawLineValue.count >= 64 && _lineChartValuePointColor && CGColorGetAlpha(_lineChartValuePointColor.CGColor) == 1) {
        CGMutablePathRef markersPath = CGPathCreateMutable();
        for (NSValue *value in _drawLineValue) {
            CGPoint p = value.CGPointValue;
            CGPathAddEllipseInRect(markersPath, NULL, CGRectMake(p.x - 4.5, p.y - 4.5, 9, 9));
        }
        CAShapeLayer *markers = [CAShapeLayer layer];
        markers.path = markersPath;
        markers.fillColor = _lineChartValuePointColor.CGColor;
        CGPathRelease(markersPath);
        [self.layerArr addObject:markers];
        [self.BGScrollView.layer addSublayer:markers];
        return;
    }
    for (NSValue *value in _drawLineValue) {
        CGPoint p = value.CGPointValue;
        CAShapeLayer *marker = [CAShapeLayer layer];
        marker.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(p.x - 4.5, p.y - 4.5, 9, 9)].CGPath;
        marker.fillColor = _lineChartValuePointColor.CGColor;
        [self.layerArr addObject:marker];
        [self.BGScrollView.layer addSublayer:marker];
    }
}

/// Remove chart-owned content and release its caches so canceled animations cannot restore stale labels.
- (void)clearChartContent {
    [super clearChartContent];
    [self invalidateChartAccessibility];
    _accessibilityCategoryIndex = -1;
    _hasRendered = NO;
    [_pinnedAxis removeFromSuperlayer];
    _pinnedAxis = nil;
    [_lineSelection removeFromSuperlayer];
    _lineSelection = nil;
    _lineGroups = nil;
    _renderedHorizontally = NO;
    _tiles = nil;
    _displayGroups = nil;
    _displayLineValues = nil;
    _originalLineValues = nil;
    _displayCategoryLabels = nil;
    _mountedRange = NSMakeRange(0, 0);
    for (UIView *tile in _visibleTiles.allValues) [tile removeFromSuperview];
    _visibleTiles = nil;
    _detachedTiles = nil;
    _overlayViewport = nil;
    _animatedOverlayLine = nil;
    for (UIView *view in _showViewArr) {
        [view removeFromSuperview];
        [view.layer removeAllAnimations];
    }
    for (CALayer *layer in _layerArr) {
        [layer removeAllAnimations];
        [layer removeFromSuperlayer];
    }
    [_showViewArr removeAllObjects];
    [_layerArr removeAllObjects];
    [_drawLineValue removeAllObjects];
}

/// Support both tap callback versions.
-(void)columnItem:(JHColumnItem *)item didClickAtIndexPath:(JHIndexPath *)indexPath{
    if (_lineTap.state == UIGestureRecognizerStateRecognized) return;
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection
        details:@{@"source":@"bar", @"index":@(indexPath.section), @"secondaryIndex":@(indexPath.row), @"segment":@(indexPath.index)}];
    if (_delegate) {
        if ([_delegate respondsToSelector:@selector(columnChart:columnItem:didClickAtIndexPath:)]) {
            [_delegate columnChart:self columnItem:item didClickAtIndexPath:indexPath];
        }
        
        if ([_delegate respondsToSelector:@selector(columnChart:columnItem:didClickAtIndexRow:)]) {
            [_delegate columnChart:self columnItem:item didClickAtIndexRow:item.index];
        }
    }
}







/// Enable point selection on the line overlay while retaining legacy column delegate callbacks.
- (void)setDelegate:(id<JHColumnChartDelegate>)delegate {
    _delegate = delegate;
    [self chartEventObservationDidChange];
}

/// Preserve marker priority while letting event handlers opt in without a delegate.
- (void)chartEventObservationDidChange {
    BOOL enabled = self.observesChartEvents || [_delegate respondsToSelector:@selector(columnChart:didSelectLineValue:atGroup:)];
    if (!_lineTap && enabled) {
        _lineTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(selectOverlayPoint:)];
        _lineTap.delegate = self;
        [self addGestureRecognizer:_lineTap];
    } else if (_lineTap && !enabled) {
        [self removeGestureRecognizer:_lineTap];
        _lineTap = nil;
    }
}

/// Send touches to the line recognizer only near a line marker.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return recognizer != _lineTap || [self lineGroupAtPoint:[touch locationInView:self]] != NSNotFound;
}

/// When a marker and column overlap, wait for the line recognizer to fail before handling the column tap.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer
        shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return recognizer == _lineTap && [other isKindOfClass:UITapGestureRecognizer.class] &&
        [other.view isDescendantOfView:_BGScrollView];
}

/// The pinned axis is a layer. Keep scrolling possible without activating bars hidden behind it.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (_pinnedAxis && CGRectContainsPoint(_pinnedAxis.frame,point) && [hit isDescendantOfView:_BGScrollView])
        return _BGScrollView;
    return hit;
}

/// Find the hit radius's left edge by binary search, then check screen distance to nearby markers.
- (NSUInteger)linePointIndexAtPoint:(CGPoint)point {
    if (![self isColumnPointVisible:point]) return NSNotFound;
    CGPoint content = [self convertPoint:point toView:_BGScrollView];
    CGFloat position = _renderedHorizontally ? content.y : content.x;
    CGFloat radius = 14;
    NSUInteger low = 0, high = _drawLineValue.count;
    while (low < high) {
        NSUInteger middle = low + (high - low) / 2;
        CGPoint candidate = [_drawLineValue[middle] CGPointValue];
        if ((_renderedHorizontally ? candidate.y : candidate.x) < position - radius) low = middle + 1;
        else high = middle;
    }
    NSUInteger result = NSNotFound;
    CGFloat distance = radius;
    for (NSUInteger i = low; i < _drawLineValue.count; i++) {
        CGPoint candidate = [_drawLineValue[i] CGPointValue];
        if ((_renderedHorizontally ? candidate.y : candidate.x) > position + radius) break;
        CGFloat next = hypot(candidate.x - content.x, candidate.y - content.y);
        if (next < distance) {
            result = i;
            distance = next;
        }
    }
    return result;
}

/// Return the original data group for the filtered line point.
- (NSUInteger)lineGroupAtPoint:(CGPoint)point {
    NSUInteger index = [self linePointIndexAtPoint:point];
    return index == NSNotFound ? NSNotFound : _lineGroups[index].unsignedIntegerValue;
}

/// Move the marker with the scroll layer, reuse its highlight layer, and report the original value.
- (void)selectOverlayPoint:(UITapGestureRecognizer *)tap {
    id<JHColumnChartDelegate> delegate = self.delegate;
    NSUInteger index = [self linePointIndexAtPoint:[tap locationInView:self]];
    if (index == NSNotFound) return;
    NSUInteger group = _lineGroups[index].unsignedIntegerValue;
    CGPoint point = [_drawLineValue[index] CGPointValue];
    if (!_lineSelection) {
        _lineSelection = [CAShapeLayer layer];
        _lineSelection.zPosition = 3;
        _lineSelection.strokeColor = (_lineChartPathColor ?: UIColor.blackColor).CGColor;
        _lineSelection.fillColor = UIColor.clearColor.CGColor;
        _lineSelection.lineWidth = 2;
        [_BGScrollView.layer addSublayer:_lineSelection];
    }
    _lineSelection.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(point.x - 7, point.y - 7, 14, 14)].CGPath;
    double value = _originalLineValues[group].doubleValue;
    if ([delegate respondsToSelector:@selector(columnChart:didSelectLineValue:atGroup:)])
        [delegate columnChart:self didSelectLineValue:value atGroup:group];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventSelection
        details:@{@"source":@"overlay", @"index":@(group), @"value":@(value)}];
}

/// Require opt-in zoom so existing nested scrolling gestures keep their behavior.
- (void)setEnablesCategoryZoom:(BOOL)enabled {
    _enablesCategoryZoom = enabled;
    if (enabled && !_categoryPinch) {
        _categoryPinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinchCategories:)];
        [self addGestureRecognizer:_categoryPinch];
    }
    _categoryPinch.enabled = enabled;
    if (!enabled) [self removeZoomPreview];
}

/// Start the category axis at a scale of one.
- (CGFloat)categoryScale {
    return _categoryScale > 0 ? _categoryScale : 1;
}

/// Save the anchor before scrolling and restore it at the new scale during layout.
- (void)setCategoryScale:(CGFloat)scale anchoredAtPoint:(CGPoint)point {
    if (!isfinite(scale) || scale <= 0) return;
    scale = MAX(0.25, MIN(4, scale));
    if (scale == self.categoryScale) return;
    if (_hasRendered) {
        CGPoint offset = _BGScrollView.contentOffset;
        BOOL horizontal = _renderedHorizontally;
        _zoomAnchorInView = horizontal ? point.y : point.x;
        CGFloat along = horizontal ? offset.y : offset.x;
        _zoomAnchorInContent = (along + _zoomAnchorInView - _categoryOrigin) / _renderedCategoryScale;
    }
    _categoryScale = scale;
    [self setNeedsLayout];
    if (self.observesChartEvents) [self emitChartEvent:JHChartEventViewport phase:UIGestureRecognizerStateChanged
        details:@{@"source":@"categories", @"scale":@(scale)}];
}

/// Reuse the current viewport for a low-latency preview and lay out dense data once when the gesture ends.
- (void)pinchCategories:(UIPinchGestureRecognizer *)pinch {
    CGPoint location = [pinch locationInView:self];
    if (pinch.state == UIGestureRecognizerStateBegan) {
        _pinchStartScale = self.categoryScale;
        if (_tiles.count >= 512) {
            UIView *snapshot = [_BGScrollView snapshotViewAfterScreenUpdates:NO];
            if (!snapshot) return;
            UIView *preview = [[UIView alloc] initWithFrame:self.bounds];
            preview.clipsToBounds = YES;
            preview.userInteractionEnabled = NO;
            preview.backgroundColor = _BGScrollView.backgroundColor;
            snapshot.frame = preview.bounds;
            [preview addSubview:snapshot];
            [self insertSubview:preview aboveSubview:_BGScrollView];
            _zoomPreview = preview;
            _zoomPreviewCenter = location;
        }
    }
    if (pinch.state == UIGestureRecognizerStateChanged) {
        CGFloat scale = MAX(0.25, MIN(4, _pinchStartScale * pinch.scale));
        if (_zoomPreview) {
            CGFloat ratio = scale / _pinchStartScale;
            CGFloat shiftX = _renderedHorizontally ? 0 : (location.x - _zoomPreviewCenter.x * ratio);
            CGFloat shiftY = _renderedHorizontally ? (location.y - _zoomPreviewCenter.y * ratio) : 0;
            UIView *snapshot = _zoomPreview.subviews.firstObject;
            CGPoint middle = CGPointMake(CGRectGetMidX(_zoomPreview.bounds), CGRectGetMidY(_zoomPreview.bounds));
            snapshot.transform = _renderedHorizontally ? CGAffineTransformMakeScale(1, ratio) : CGAffineTransformMakeScale(ratio, 1);
            snapshot.center = CGPointMake((_renderedHorizontally ? middle.x : middle.x * ratio) + shiftX,
                                           (_renderedHorizontally ? middle.y * ratio : middle.y) + shiftY);
        } else {
            [self setCategoryScale:scale anchoredAtPoint:location];
        }
    }
    if (pinch.state == UIGestureRecognizerStateEnded && _zoomPreview) {
        [self setCategoryScale:_pinchStartScale * pinch.scale anchoredAtPoint:_zoomPreviewCenter];
        CGFloat shift = _renderedHorizontally ? location.y - _zoomPreviewCenter.y : location.x - _zoomPreviewCenter.x;
        _zoomAnchorInView += shift;
        [self layoutIfNeeded];
    }
    if (pinch.state == UIGestureRecognizerStateEnded || pinch.state == UIGestureRecognizerStateCancelled ||
        pinch.state == UIGestureRecognizerStateFailed) [self removeZoomPreview];
}

/// Release the preview after gesture cancellation or reprojection.
- (void)removeZoomPreview {
    [_zoomPreview removeFromSuperview];
    _zoomPreview = nil;
}

/// Expose columns and the line overlay as separate series in the VoiceOver chart descriptor.
- (AXChartDescriptor *)makeChartAccessibilityDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0)) {
    if (!_displayGroups.count) return nil;
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:_displayGroups.count];
    NSUInteger columns = 0;
    for (NSUInteger i = 0; i < _displayGroups.count; i++) {
        columns = MAX(columns, _displayGroups[i].count);
        [labels addObject:i < _displayCategoryLabels.count ? [_displayCategoryLabels[i] description] : [@(i + 1) stringValue]];
    }
    return [self descriptorWithXValues:labels direction:_renderedHorizontally ? AXChartContentDirectionTopToBottom :
        AXChartContentDirectionLeftToRight seriesCount:columns + (_displayLineValues.count > 0)
        continuous:NO xLabels:^NSString *(NSUInteger index) {
            return labels[index];
        } values:^double(NSUInteger series, NSUInteger index) {
            if (series == columns) {
                return index < self.displayLineValues.count ? self.originalLineValues[index].doubleValue : NAN;
            }
            NSArray *group = self.displayGroups[index];
            return series < group.count ? [self totalForColumn:group[series]] * self.valueUnit : NAN;
        }];
}

/// Let VoiceOver read the original segments and overlaid line values by group.
- (void)accessibilityIncrement {
    [self moveAccessibilityCategoryBy:1];
}

/// Move backward along the category axis.
- (void)accessibilityDecrement {
    [self moveAccessibilityCategoryBy:-1];
}

/// Report the source column values for the current category.
- (void)moveAccessibilityCategoryBy:(NSInteger)delta {
    if (!_displayGroups.count) return;
    NSUInteger index = (NSUInteger)MAX(0, MIN((NSInteger)_displayGroups.count - 1, _accessibilityCategoryIndex + delta));
    _accessibilityCategoryIndex = index;
    NSString *label = index < _displayCategoryLabels.count ? [_displayCategoryLabels[index] description] : [@(index + 1) stringValue];
    NSMutableArray *parts = [NSMutableArray arrayWithObject:label];
    NSArray *group = _displayGroups[index];
    for (NSUInteger i = 0; i < group.count; i++) {
        NSString *name = i < self.chartAccessibilitySeriesNames.count ? self.chartAccessibilitySeriesNames[i] :
            [NSString stringWithFormat:NSLocalizedString(@"Bar %lu", nil), (unsigned long)i + 1];
        NSArray *values = [group[i] isKindOfClass:NSArray.class] ? group[i] : @[group[i]];
        NSMutableArray *segments = [NSMutableArray arrayWithCapacity:values.count];
        for (NSNumber *value in values) [segments addObject:JHColumnLabel(value.doubleValue, _valueUnit, NO)];
        [parts addObject:[NSString stringWithFormat:@"%@ %@", name, [segments componentsJoinedByString:@", "]]];
    }
    if (index < _originalLineValues.count && isfinite(_originalLineValues[index].doubleValue)) {
        NSString *value = JHColumnLabel(_originalLineValues[index].doubleValue, 1, NO);
        [parts addObject:[NSString stringWithFormat:@"%@ %@", NSLocalizedString(@"Line", nil), value]];
    }
    self.accessibilityValue = [parts componentsJoinedByString:@", "];
}

/// Align to the bar's rendered frame in either orientation.
- (JHChartOverlay *)addOverlayView:(UIView *)view group:(NSUInteger)group row:(NSUInteger)row position:(JHChartPosition)position {
    JHChartOverlay *item = [self addOverlayView:view atIndex:group secondaryIndex:row];
    item.alignment = position;
    return item;
}

/// Shared by line markers and bars that may scroll underneath the fixed value axis.
- (BOOL)isColumnPointVisible:(CGPoint)point {
    return CGRectContainsPoint(self.bounds,point) && !(_pinnedAxis && CGRectContainsPoint(_pinnedAxis.frame,point));
}

/// Anchor the mixed chart's line tooltip to its own point as the scroll view moves.
- (BOOL)resolveTooltip:(NSDictionary *)details frame:(CGRect *)frame {
    if (![details[@"source"] isEqual:@"overlay"]) return NO;
    NSUInteger index = [_lineGroups indexOfObject:details[@"index"] inSortedRange:NSMakeRange(0,_lineGroups.count)
        options:0 usingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [a compare:b]; }];
    if (index < _drawLineValue.count) {
        CGPoint point = [self convertPoint:[_drawLineValue[index] CGPointValue] fromView:_BGScrollView];
        if ([self isColumnPointVisible:point]) *frame = (CGRect){point,CGSizeZero};
    }
    return YES;
}

/// Visit mounted bars only. Offscreen tiles never request new views.
- (void)collectOverlayElements:(JHOverlayLayout *)layout {
    if (!_BGScrollView) return;
    NSArray *hosts = _tiles ? _visibleTiles.allValues : @[_BGScrollView];
    for (UIView *host in hosts) for (UIView *view in host.subviews) {
        if (![view isKindOfClass:JHColumnItem.class]) continue;
        JHColumnItem *bar = (id)view;
        NSUInteger group = bar.index.section, row = bar.index.row;
        if (![layout wantsIndex:group] || group >= _displayGroups.count || row >= _displayGroups[group].count) continue;
        CGRect frame = [bar convertRect:bar.bounds toView:self];
        if (![self isColumnPointVisible:JHOverlayCenter(frame)]) continue;
        double value = [self totalForColumn:_displayGroups[group][row]] * _valueUnit;
        [layout addIndex:group secondary:row point:JHOverlayCenter(frame) frame:frame value:value];
    }
}
@end
