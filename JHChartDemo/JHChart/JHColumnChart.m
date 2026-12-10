//
//  JHColumnChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/5/10.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHColumnChart.h"
#import "JHChartRenderingInternal.h"
#import "JHChartAccessibilityInternal.h"
#import "JHIndexPath.h"
#import "JHColumnItem.h"

static const NSUInteger JHColumnViewportThreshold = 64;
static const NSUInteger JHColumnsPerTile = 16;
static const NSUInteger JHColumnDetachedLayerBudget = 192;

/// 统计分类名的显式换行，普通单行标签无需做文字排版。
static NSUInteger JHColumnCategoryLineCount(NSString *text) {
    NSUInteger count = 0, end = 0;
    while (end < text.length) {
        [text getLineStart:NULL end:&end contentsEnd:NULL forRange:NSMakeRange(end, 0)];
        count++;
    }
    return count;
}

/// 冻结已提交的数值，复用未变化的不可变数组，滚入新柱时仍使用相同的数据。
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

/// 坐标使用缩放单位，标签还原原始量级；超出 double 上限的堆叠总量按科学计数法显示。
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

/// 分组坐标按滚动方向递增，二分查找视口附近的折点。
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

/// 只为可见曲线及相邻线段生成矢量路径，半透明折点仍按原顺序叠加。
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

//背景图
@property (nonatomic,strong)UIScrollView *BGScrollView;

//峰值
@property (nonatomic,assign) CGFloat maxHeight;

//横向最大值
@property (nonatomic,assign) CGFloat maxWidth;

//Y轴辅助线数据源
@property (nonatomic,strong)NSMutableArray * yLineDataArr;

//所有的图层数组
@property (nonatomic,strong)NSMutableArray * layerArr;

//所有的柱状图数组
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


/// 为代码创建的柱状图配置默认坐标轴和折线样式。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureColumnDefaults];
    return self;
}

/// 解档时恢复相同的默认样式。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureColumnDefaults];
    return self;
}

/// 初始化坐标轴和混合折线的颜色。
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

/// 普通柱取自身数值，堆叠柱取各段之和。
- (CGFloat)totalForColumn:(id)column {
    if (![column isKindOfClass:NSArray.class]) return [column doubleValue];
    CGFloat sum = 0;
    for (id value in column) sum += [value doubleValue];
    return sum;
}

/// 单柱组允许逐组配色，多柱组按组内位置复用颜色。
- (id)colorsForBar:(id)value row:(NSUInteger)row group:(NSUInteger)group singleColumnGroups:(BOOL)singleColumnGroups {
    NSUInteger index = singleColumnGroups && _columnBGcolorsArr.count == _displayGroups.count ? group : row;
    id colors = index < _columnBGcolorsArr.count ? _columnBGcolorsArr[index] : nil;
    if (![value isKindOfClass:NSArray.class] && [colors isKindOfClass:NSArray.class]) colors = [colors firstObject];
    return colors ?: UIColor.greenColor;
}

/// 切换方向时把滚动位置重置到新坐标的起点。
- (void)setOrientation:(JHColumnChartOrientation)orientation {
    if (_orientation == orientation) return;
    _orientation = orientation;
    _BGScrollView.contentOffset = CGPointZero;
}

/// 按当前边距、柱和折线共同计算比例，避免 setter 调用顺序影响高度。
- (void)updateScaleWithBottomMargin:(CGFloat)bottomMargin {
    CGFloat maximum = 0;
    for (NSArray *group in _displayGroups) {
        for (id column in group) {
            if (_valueUnit > 1) {
                // 极值异号相抵时，柱高可能为零，但每个分段的坐标仍须可表示。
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

/// 极大或极小的数据先用共同单位换算，避免正负跨度、堆叠总量或像素比例溢出。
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

/// 绘制本次数据，空结果清除上一轮所有柱、标签和折线。
- (void)showAnimation {
    [self renderChartAnimated:[self effectiveAnimationDuration] > 0 reuseData:NO];
}

/// 在 Auto Layout 确定尺寸后重新投影柱体。横条单独改变高度时只需调整视口。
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

/// 首次展示可以带动画，尺寸变化时立即应用新的坐标。
- (void)renderChartAnimated:(BOOL)animated reuseData:(BOOL)reuseData {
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
    [self clear];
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
    _columnWidth = (_columnWidth <= 0 ? 30 : _columnWidth);
    _typeSpace = (_typeSpace <= 0 ? 15 : _typeSpace);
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
        [self drawHorizontalBarsWithCount:count singleColumnGroups:singleColumnGroups animated:animated reusableTiles:canReuseTiles
                                 oldLine:oldLine origin:oldOrigin scale:oldScale];
        return;
    }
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
    CGFloat pace = gridCount ? floor(_maxHeight / gridCount) : 0;
    if (gridCount && pace == 0) pace = _maxHeight / gridCount;
    CGFloat left = _originSize.x;
    if (left == 0) {
        for (NSUInteger i = 1; i <= gridCount; i++) {
            NSString *tick = JHColumnLabel(i * pace, _valueUnit, NO);
            left = MAX(left, ceil([tick sizeWithAttributes:tickAttributes].width) + 3);
        }
    }
    CGFloat axisY = CGRectGetHeight(self.bounds) - bottom;
    _categoryOrigin = left + _drawFromOriginX;
    if (!tiles) _tileOrigin = _categoryOrigin;
    CGFloat columnWidth = _columnWidth * self.categoryScale;
    CGFloat groupSpacing = _typeSpace * self.categoryScale;
    _maxWidth = _categoryOrigin + count * columnWidth + (_displayGroups.count + 1) * groupSpacing;
    self.BGScrollView.contentSize = CGSizeMake(_maxWidth, 0);

    if (_needXandYLine) {
        if (_pinsValueAxis) {
            CALayer *axis = [CALayer layer];
            axis.frame = CGRectMake(0, 0, left + 1, CGRectGetHeight(self.bounds));
            axis.backgroundColor = (_bgVewBackgoundColor ?: self.backgroundColor ?: UIColor.whiteColor).CGColor;
            axis.zPosition = 3;
            [self.layer addSublayer:axis];
            _pinnedAxis = axis;
            if (self.isShowYLine) {
                CAShapeLayer *rule = [CAShapeLayer layer];
                UIBezierPath *line = [UIBezierPath bezierPath];
                [line moveToPoint:CGPointMake(left, axisY)];
                [line addLineToPoint:CGPointMake(left, 20)];
                rule.path = line.CGPath;
                rule.strokeColor = (_colorForXYLine ?: UIColor.blackColor).CGColor;
                [axis addSublayer:rule];
            }
        }
        
        CAShapeLayer *layer = [CAShapeLayer layer];
        
        [self.layerArr addObject:layer];
        
        UIBezierPath *bezier = [UIBezierPath bezierPath];
        
        if (self.isShowYLine && !_pinsValueAxis) {
            [bezier moveToPoint:P_M(left, axisY)];
            [bezier addLineToPoint:P_M(left, 20)];
        }
        
        [bezier moveToPoint:P_M(left, axisY)];
    
        [bezier addLineToPoint:P_M(_maxWidth, axisY)];
        
        
        layer.path = bezier.CGPath;
        
        layer.strokeColor = (_colorForXYLine==nil?([UIColor blackColor].CGColor):_colorForXYLine.CGColor);
        
        
        CABasicAnimation *basic = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        
        
        basic.duration = [self effectiveAnimationDuration] * (self.isShowYLine ? 0.75 : 0.375);
        
        basic.fromValue = @(0);
        
        basic.toValue = @(1);
        
        basic.autoreverses = NO;
        
        basic.fillMode = kCAFillModeForwards;
        
        
        if (animated) [layer addAnimation:basic forKey:nil];
        
        [self.BGScrollView.layer addSublayer:layer];
        
//        _maxHeight += 4;
        
        /*        设置虚线辅助线         */
        UIBezierPath *second = [UIBezierPath bezierPath];
        CGFloat labelHeight = ceil(tickFont.lineHeight);
        for (NSUInteger i = 0; i < gridCount; i++) {
            CGFloat height = _perHeight * (i+1)*pace;
            CGFloat tickY = axisY - height;
            [second moveToPoint:P_M(left, tickY)];
            [second addLineToPoint:P_M(_maxWidth, tickY)];
            
            
            
            CATextLayer *textLayer = [CATextLayer layer];
            
            textLayer.contentsScale = [UIScreen mainScreen].scale;
            NSString *text = JHColumnLabel((i + 1) * pace, _valueUnit, NO);
            CGFloat width = ceil([text sizeWithAttributes:tickAttributes].width);
            textLayer.frame = CGRectMake(left - width - 3, tickY - labelHeight / 2, width, labelHeight);
            textLayer.font = (__bridge CFTypeRef)tickFont;
            textLayer.fontSize = tickFont.pointSize;
            
            textLayer.string = text;
            
            textLayer.foregroundColor = (_drawTextColorForX_Y==nil?[UIColor blackColor].CGColor:_drawTextColorForX_Y.CGColor);
            [(_pinnedAxis ?: _BGScrollView.layer) addSublayer:textLayer];
            [self.layerArr addObject:textLayer];

        }
        
        CAShapeLayer *shapeLayer = [CAShapeLayer layer];
        
        shapeLayer.path = second.CGPath;
        
        shapeLayer.strokeColor = (_dashColor==nil?([UIColor darkGrayColor].CGColor):_dashColor.CGColor);
        
        shapeLayer.lineWidth = 0.5;
        
        [shapeLayer setLineDashPattern:@[@(3),@(3)]];
        
        CABasicAnimation *basic2 = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        
        
        basic2.duration = [self effectiveAnimationDuration] * 0.75;
        
        basic2.fromValue = @(0);
        
        basic2.toValue = @(1);
        
        basic2.autoreverses = NO;
        
        
        
        basic2.fillMode = kCAFillModeForwards;
        
        if (animated) [shapeLayer addAnimation:basic2 forKey:nil];
        
        [self.BGScrollView.layer addSublayer:shapeLayer];
        [self.layerArr addObject:shapeLayer];
        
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

/// 分类缩放复用分块计划，仅重建可见柱和折线的投影坐标。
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

/// 在本轮提交数据时完成颜色解析，滚动时沿用原组索引的颜色。
- (NSArray *)displayColorsForGroup:(NSArray *)group index:(NSUInteger)index singleColumnGroups:(BOOL)singleColumnGroups {
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:group.count];
    for (NSUInteger i = 0; i < group.count; i++) {
        id itemColor = [self colorsForBar:group[i] row:i group:index singleColumnGroups:singleColumnGroups];
        [colors addObject:_tiles ? [itemColor copy] : itemColor];
    }
    return colors;
}

/// 柱子与滚动窗口共用原数据的点击坐标。
- (void)addBar:(JHColumnItem *)bar toHost:(UIView *)host group:(NSUInteger)group index:(NSUInteger)index {
    bar.delegate = self;
    bar.index = [NSIndexPath indexPathForRow:index inSection:group];
    bar.indexPath = [JHIndexPath indexPathWithSection:(int)group row:(int)index index:0];
    bar.clipsToBounds = YES;
    [host addSubview:bar];
    if (host == _BGScrollView) [self.showViewArr addObject:bar];
}

/// 小数据直接绘制，大数据按连续的位置存储渲染任务。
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

/// 缓存已经完成布局的离屏分块，按其柱、分段和标签的图层数限制占用。
- (void)detachTileForKey:(NSNumber *)key {
    UIView *host = _visibleTiles[key];
    [host removeFromSuperview];
    [_visibleTiles removeObjectForKey:key];
    if (_tiles[key.unsignedIntegerValue].renderedWithAnimation) return;
    NSUInteger cost = 1 + host.layer.sublayers.count;
    for (UIView *bar in host.subviews) cost += bar.layer.sublayers.count;
    if (cost <= JHColumnDetachedLayerBudget) [_detachedTiles setObject:host forKey:key cost:cost];
}

/// 用二分查找找出预绘制区间，滚回已见分块时复用完整的柱体和标注。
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

/// 同时保持屏幕和图层快照的叠放顺序，滚动挂载的新柱体留在折线之后。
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

/// 折线和圆点多预留半个视口，轻微滚动直接复用路径。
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

/// UIScrollView 每次移动时补齐刚进入视口的内容。
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self updateVisibleTilesAnimated:NO];
}

/// 分别累计同一根柱的正负分段，返回零点两侧的范围。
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

/// 依据共享数据源绘制横向分组条形图，数值范围跨零时可同时比较两侧。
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

/// 测量两位小数的数值标签，用左右留白将它们和分类名分开。
- (CGFloat)horizontalValueLabelWidth:(CGFloat)value font:(UIFont *)font {
    NSString *text = JHColumnLabel(value, _valueUnit, YES);
    return ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width);
}

/// 正负堆叠分别标注两端累计值。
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

/// 绘制横条的数值刻度和零值轴，避免和竖向柱图的分类标签混用。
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

/// 统一创建按照数据坐标定位的标签。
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

/// 仅将固定图层加入全局缓存，瓦片移出视口时自然回收其内容。
- (void)addLayer:(CALayer *)layer toHost:(UIView *)host {
    [host.layer addSublayer:layer];
    if (host == _BGScrollView) [self.layerArr addObject:layer];
}

/// 柱顶文字按相同字号测量与绘制，在静态展示时同步添加。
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

/// 仅使用当前分组中心的坐标，折线与折点使用同一组值。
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

/// 移除图表自有内容并释放缓存，取消中的柱动画不能回写旧标签。
- (void)clear {
    [super clear];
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

/// 同时兼容两版点击回调。
-(void)columnItem:(JHColumnItem *)item didClickAtIndexPath:(JHIndexPath *)indexPath{
    if (_delegate) {
        if (_lineTap.state == UIGestureRecognizerStateRecognized) return;
        if ([_delegate respondsToSelector:@selector(columnChart:columnItem:didClickAtIndexPath:)]) {
            [_delegate columnChart:self columnItem:item didClickAtIndexPath:indexPath];
        }
        
        if ([_delegate respondsToSelector:@selector(columnChart:columnItem:didClickAtIndexRow:)]) {
            [_delegate columnChart:self columnItem:item didClickAtIndexRow:item.index];
        }
    }
}







/// 激活柱图叠加折线选点，旧 delegate 继续接收柱体事件。
- (void)setDelegate:(id<JHColumnChartDelegate>)delegate {
    _delegate = delegate;
    if (!_lineTap && [delegate respondsToSelector:@selector(columnChart:didSelectLineValue:atGroup:)]) {
        _lineTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(selectOverlayPoint:)];
        _lineTap.delegate = self;
        [self addGestureRecognizer:_lineTap];
    }
    _lineTap.enabled = [delegate respondsToSelector:@selector(columnChart:didSelectLineValue:atGroup:)];
}

/// 仅折线标记附近的触点交给折线识别器。
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return recognizer != _lineTap || [self lineGroupAtPoint:[touch locationInView:self]] != NSNotFound;
}

/// 标记和柱体重叠时，柱体要等折线识别器失败后才接收此次点击。
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer
        shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return recognizer == _lineTap && [other isKindOfClass:UITapGestureRecognizer.class] &&
        [other.view isDescendantOfView:_BGScrollView];
}

/// 沿分类轴二分到半径左边界，再判断附近标记的屏幕距离。
- (NSUInteger)linePointIndexAtPoint:(CGPoint)point {
    if (!CGRectContainsPoint(self.bounds, point) ||
        (_pinnedAxis && CGRectContainsPoint(_pinnedAxis.frame, point))) return NSNotFound;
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

/// 返回与过滤后的折线点对应的原始数据组。
- (NSUInteger)lineGroupAtPoint:(CGPoint)point {
    NSUInteger index = [self linePointIndexAtPoint:point];
    return index == NSNotFound ? NSNotFound : _lineGroups[index].unsignedIntegerValue;
}

/// 标记跟随滚动层，复用高亮图层并传回原始数值。
- (void)selectOverlayPoint:(UITapGestureRecognizer *)tap {
    id<JHColumnChartDelegate> delegate = self.delegate;
    NSUInteger index = [self linePointIndexAtPoint:[tap locationInView:self]];
    if (index == NSNotFound || ![delegate respondsToSelector:@selector(columnChart:didSelectLineValue:atGroup:)]) return;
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
    [delegate columnChart:self didSelectLineValue:_originalLineValues[group].doubleValue atGroup:group];
}

/// 显式启用缩放，避免改变已有滚动嵌套的手势行为。
- (void)setEnablesCategoryZoom:(BOOL)enabled {
    _enablesCategoryZoom = enabled;
    if (enabled && !_categoryPinch) {
        _categoryPinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinchCategories:)];
        [self addGestureRecognizer:_categoryPinch];
    }
    _categoryPinch.enabled = enabled;
    if (!enabled) [self removeZoomPreview];
}

/// 分类轴初始倍率为一。
- (CGFloat)categoryScale {
    return _categoryScale > 0 ? _categoryScale : 1;
}

/// 保存滚动前的锚点，本帧布局时按新倍率恢复。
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
}

/// 低延迟预览复用当前视口，密集数据只在手势结束时重排一次。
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

/// 取消手势或完成投影后释放预览。
- (void)removeZoomPreview {
    [_zoomPreview removeFromSuperview];
    _zoomPreview = nil;
}

/// 柱型系列与叠加折线分别进入 VoiceOver 图表描述。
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

/// VoiceOver 可逐组读取所有原始分段和叠加折线。
- (void)accessibilityIncrement {
    [self moveAccessibilityCategoryBy:1];
}

/// 反向浏览分类轴。
- (void)accessibilityDecrement {
    [self moveAccessibilityCategoryBy:-1];
}

/// 以当前类别为单位报告柱图原始值。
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
@end
