//
//  JHPieChart.m
//  JHCALayer
//
//  Created by 简豪 on 16/5/3.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHPieChart.h"
#import "JHChartRenderingInternal.h"
#import "JHChartAccessibilityInternal.h"
#import "JHPieForeBGView.h"
#import "JHShowInfoView.h"

/// 缓存固定调色板，避免每个扇区重复创建颜色对象。
static NSArray<UIColor *> *JHPiePalette(void) {
    static NSArray<UIColor *> *colors;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        colors = @[
            [UIColor colorWithRed:244/255.0 green:161/255.0 blue:100/255.0 alpha:1],
            [UIColor colorWithRed:87/255.0 green:255/255.0 blue:191/255.0 alpha:1],
            [UIColor colorWithRed:254/255.0 green:224/255.0 blue:90/255.0 alpha:1],
            [UIColor colorWithRed:240/255.0 green:58/255.0 blue:63/255.0 alpha:1],
            [UIColor colorWithRed:147/255.0 green:111/255.0 blue:255/255.0 alpha:1],
            [UIColor colorWithRed:255/255.0 green:255/255.0 blue:199/255.0 alpha:1],
            [UIColor colorWithRed:90/255.0 green:159/255.0 blue:229/255.0 alpha:1],
            [UIColor colorWithRed:100/255.0 green:230/255.0 blue:95/255.0 alpha:1],
            [UIColor colorWithRed:33/255.0 green:255/255.0 blue:255/255.0 alpha:1],
            [UIColor colorWithRed:249/255.0 green:110/255.0 blue:176/255.0 alpha:1],
            [UIColor colorWithRed:192/255.0 green:168/255.0 blue:250/255.0 alpha:1],
            [UIColor colorWithRed:166/255.0 green:134/255.0 blue:54/255.0 alpha:1],
            [UIColor colorWithRed:217/255.0 green:221/255.0 blue:228/255.0 alpha:1],
            [UIColor colorWithRed:99/255.0 green:106/255.0 blue:192/255.0 alpha:1]
        ];
    });
    return colors;
}

/// 各扇区共用透明画布，径向边界上的像素按覆盖面积相加，然后与背景合成一次。
@interface JHPieSectorsLayer : CALayer
@property (nonatomic, copy) NSArray<NSNumber *> *ends;
@property (nonatomic, copy) NSArray *colors;
@property (nonatomic) CGPoint origin;
@property (nonatomic) CGFloat radius;
@property (nonatomic) NSUInteger selectedIndex;
@property (nonatomic) CGPoint selectedOffset;
@property (nonatomic) CGFloat selectedExpansion;
@property (nonatomic) BOOL selectionOverlaps;
@property (nonatomic) BOOL ordered;
- (void)animateRevealWithDuration:(CFTimeInterval)duration;
- (void)layoutRevealMask;
- (BOOL)canSelectSector:(NSUInteger)index;
@end

@implementation JHPieSectorsLayer
/// 更新图形与动画遮罩时，使用相同的扇区中心和半径。
- (void)getCenter:(CGPoint *)center radius:(CGFloat *)radius forSector:(NSUInteger)index {
    *center = _origin;
    *radius = _radius;
    if (index == _selectedIndex && index != NSNotFound) {
        center->x += _selectedOffset.x;
        center->y += _selectedOffset.y;
        *radius = MAX(0, _radius + _selectedExpansion);
    }
}

/// 同一组内的扇区互不遮挡，累加覆盖率可保留半透明色与圆周抗锯齿。
- (void)drawSectorsFrom:(NSUInteger)first to:(NSUInteger)limit inContext:(CGContextRef)context {
    if (first == limit) return;
    CGContextSaveGState(context);
    CGContextBeginTransparencyLayer(context, NULL);
    CGContextSetBlendMode(context, kCGBlendModePlusLighter);
    CGFloat start = first ? _ends[first - 1].doubleValue : 0;
    BOOL changedGeometry = _selectedExpansion != 0 || !CGPointEqualToPoint(_selectedOffset, CGPointZero);
    NSUInteger separate = changedGeometry ? _selectedIndex : NSNotFound;
    for (NSUInteger i = first; i < limit; i++) {
        CGFloat end = _ends[i].doubleValue;
        if (end <= start) continue;
        CGPoint center;
        CGFloat radius;
        [self getCenter:&center radius:&radius forSector:i];
        CGColorRef color = (__bridge CGColorRef)_colors[i];
        // 合并相邻同色且同心的扇区，避免在极细扇区聚集的圆心反复量化覆盖率。
        while (i != separate && i + 1 < limit && i + 1 != separate &&
               CGColorEqualToColor(color, (__bridge CGColorRef)_colors[i + 1])) {
            end = _ends[++i].doubleValue;
        }
        if (radius > 0) {
            CGContextSetFillColorWithColor(context, color);
            if (start == 0 && end >= 2 * M_PI) {
                CGContextFillEllipseInRect(context, CGRectMake(center.x - radius, center.y - radius, 2 * radius, 2 * radius));
            } else {
                CGContextMoveToPoint(context, center.x, center.y);
                CGContextAddArc(context, center.x, center.y, radius, start, end, 0);
                CGContextClosePath(context);
                CGContextFillPath(context);
            }
        }
        start = end;
    }
    CGContextEndTransparencyLayer(context);
    CGContextRestoreGState(context);
}

/// 向内平移可能遮挡其他扇区，此时按数据顺序合成选中扇区及其前后两组。
- (void)drawInContext:(CGContextRef)context {
    if (_selectionOverlaps) {
        [self drawSectorsFrom:0 to:_selectedIndex inContext:context];
        [self drawSectorsFrom:_selectedIndex to:_selectedIndex + 1 inContext:context];
        [self drawSectorsFrom:_selectedIndex + 1 to:_ends.count inContext:context];
    } else {
        [self drawSectorsFrom:0 to:_ends.count inContext:context];
    }
}

/// 遮罩只控制已经显露的角度；外沿比彩色圆盘略大，圆周抗锯齿只合成一次。
- (void)layoutRevealMask {
    CALayer *mask = self.mask;
    if (!mask) return;
    mask.bounds = self.bounds;
    mask.position = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    CGFloat start = 0;
    NSUInteger index = 0;
    for (CAShapeLayer *arc in mask.sublayers) {
        CGPoint center;
        CGFloat radius;
        [self getCenter:&center radius:&radius forSector:_ordered ? NSNotFound : index];
        if (_ordered) radius += MAX(0, _selectedExpansion) + hypot(_selectedOffset.x, _selectedOffset.y);
        radius += 1 / self.contentsScale;
        CGFloat end = _ordered ? 2 * M_PI : _ends[index].doubleValue;
        arc.path = end > start ? [UIBezierPath bezierPathWithArcCenter:center radius:radius / 2
                                                            startAngle:start endAngle:end clockwise:YES].CGPath : nil;
        arc.lineWidth = radius;
        start = end;
        index++;
    }
}

/// 顺序动画共用一次圆周扫过，同时动画按各自角度扫过，均由 Core Animation 合成。
- (void)animateRevealWithDuration:(CFTimeInterval)duration {
    CALayer *mask = [CALayer layer];
    self.mask = mask;
    NSUInteger count = _ordered ? 1 : _ends.count;
    CABasicAnimation *reveal = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    reveal.duration = duration;
    reveal.fromValue = @0;
    reveal.toValue = @1;
    reveal.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    __weak JHPieSectorsLayer *weakSelf = self;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [CATransaction setCompletionBlock:^{
        if (weakSelf.mask == mask) weakSelf.mask = nil;
    }];
    for (NSUInteger i = 0; i < count; i++) {
        CAShapeLayer *arc = [CAShapeLayer layer];
        arc.strokeColor = UIColor.blackColor.CGColor;
        arc.fillColor = nil;
        [mask addSublayer:arc];
        [arc addAnimation:reveal forKey:@"strokeEnd"];
    }
    [self layoutRevealMask];
    [CATransaction commit];
}

/// 顺序显示时只允许点选当前扫过的完整扇区。
- (BOOL)canSelectSector:(NSUInteger)index {
    if (!_ordered || !self.mask) return YES;
    CAShapeLayer *arc = (CAShapeLayer *)self.mask.sublayers.firstObject;
    CAShapeLayer *presentation = arc.presentationLayer;
    CGFloat progress = presentation ? presentation.strokeEnd : ([arc animationForKey:@"strokeEnd"] ? 0 : 1);
    return _ends[index].doubleValue <= progress * (2 * M_PI);
}

@end

@interface JHPieChart ()
@property (nonatomic, strong) JHPieForeBGView *pieForeView;
@property (nonatomic, strong) JHShowInfoView *showInfoView;
@property (nonatomic, strong) JHPieSectorsLayer *sectorsLayer;
@property (nonatomic, strong) NSArray<NSNumber *> *endAngles;
@property (nonatomic, copy) NSArray *displayValues;
@property (nonatomic, copy) NSArray *displayTitles;
@property (nonatomic, copy) NSArray *displayColors;
@property (nonatomic) BOOL displaysLegend;
@property (nonatomic) double allValueCount;
@property (nonatomic) double valueUnit;
@property (nonatomic) NSInteger saveIndex;
@property (nonatomic) NSInteger spokenIndex;
@property (nonatomic) CGFloat chartArcLength;
@property (nonatomic) NSUInteger legendRowCount;
@property (nonatomic) CGRect renderedBounds;
@property (nonatomic, copy) NSArray *staticRenderingInputs;
@end

@implementation JHPieChart

/// 为代码或归档创建的饼图设置同样的初始状态。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configurePieDefaults];
    return self;
}

/// 恢复图例和扇区缓存默认值。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configurePieDefaults];
    return self;
}

/// 初始化图例和点击状态。
- (void)configurePieDefaults {
    _showDescripotion = YES;
    _spokenIndex = -1;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = NSLocalizedString(@"Pie chart", nil);
    self.accessibilityTraits |= UIAccessibilityTraitAdjustable;
    _saveIndex = NSNotFound;
}

/// 返回扇区和图例共用的颜色。
- (UIColor *)colorAtIndex:(NSUInteger)index {
    NSArray *colors = _displayColors.count == _displayValues.count ? _displayColors : JHPiePalette();
    return colors[index % colors.count];
}

/// 保留原始数量的精度，使用绘制时的总量生成提示。
- (NSString *)descriptionAtIndex:(NSUInteger)index {
    id value = _displayValues[index];
    NSString *name = index < _displayTitles.count ? _displayTitles[index] : @"";
    if (!name.length) name = [NSString localizedStringWithFormat:NSLocalizedString(@"Category %lu", nil), (unsigned long)index + 1];
    return [NSString localizedStringWithFormat:NSLocalizedString(@"%@, value %@, share %.1f%%", nil), name, value,
            _allValueCount ? ([value doubleValue] / _valueUnit) / _allValueCount * 100 : 0];
}

/// 绘制与当前扇区对应的图例。
- (void)drawRect:(CGRect)rect {
    if (!_legendRowCount) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIFont *font = [UIFont fontWithName:@"CourierNewPSMT" size:8] ?: [UIFont systemFontOfSize:8];
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary *attributes = @{NSFontAttributeName:font, NSForegroundColorAttributeName:UIColor.blackColor,
                                 NSParagraphStyleAttributeName:paragraph};
    NSUInteger slots = _legendRowCount * 2;
    NSUInteger count = _displayValues.count > slots ? slots - 1 : _displayValues.count;
    CGFloat columnWidth = CGRectGetWidth(self.bounds) / 2;
    for (NSUInteger i = 0; i <= count && i < _displayValues.count; i++) {
        CGFloat x = CGRectGetMinX(self.bounds) + 10 + columnWidth * (i % 2);
        CGFloat y = CGRectGetMinY(self.bounds) + 16 + _chartArcLength * 2 + 20 * (i / 2);
        CGRect textRect = CGRectMake(x, y, MAX(0, columnWidth - 14), ceil(font.lineHeight));
        NSString *text;
        if (i == count) {
            text = [NSString localizedStringWithFormat:NSLocalizedString(@"+%lu more", nil), (unsigned long)(_displayValues.count - count)];
        } else {
            [self drawQuartWithColor:[self colorAtIndex:i] andBeginPoint:CGPointMake(x, y) andContext:context];
            textRect.origin.x += 14;
            textRect.size.width = MAX(0, textRect.size.width - 14);
            text = [self descriptionAtIndex:i];
        }
        [text drawInRect:textRect withAttributes:attributes];
    }
}

/// 取消上一轮选中和动画，布局变化时仍可使用已提交的数据。
- (void)removePieViews {
    _staticRenderingInputs = nil;
    [_sectorsLayer removeAllAnimations];
    [_sectorsLayer removeFromSuperlayer];
    _sectorsLayer = nil;
    [_pieForeView removeFromSuperview];
    _pieForeView = nil;
    _showInfoView = nil;
    _saveIndex = NSNotFound;
    _legendRowCount = 0;
    _endAngles = nil;
    [self setNeedsDisplay];
}

/// 清空已显示的快照，下一次布局不会恢复旧扇区。
- (void)clear {
    [super clear];
    [self removePieViews];
    _displayValues = nil;
    _displayTitles = nil;
    _displayColors = nil;
    _allValueCount = 0;
    _spokenIndex = -1;
    [self invalidateChartAccessibility];
}

/// 按数值的累计占比建立扇区，直径同时受可用宽高限制。
- (void)showAnimation {
    NSTimeInterval duration = [self effectiveAnimationDuration];
    NSArray *values = _valueArr ? [[NSArray alloc] initWithArray:_valueArr copyItems:YES] : @[];
    NSArray *titles = _descArr ? [[NSArray alloc] initWithArray:_descArr copyItems:YES] : @[];
    NSArray *colors = [_colorArr copy] ?: @[];
    NSArray *inputs = duration <= 0 ? @[[NSValue valueWithCGRect:self.bounds], @(_showDescripotion),
                                        self.traitCollection, values, titles, colors] : nil;
    if (inputs && _saveIndex == NSNotFound && [_staticRenderingInputs isEqualToArray:inputs] &&
        CGPointEqualToPoint(self.chartOrigin, _pieForeView.center)) return;

    _displayValues = values;
    _displayTitles = titles;
    _displayColors = colors;
    _displaysLegend = _showDescripotion;
    _allValueCount = 0;
    _valueUnit = 1;
    double maximum = 0;
    for (id value in values) {
        double amount = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : NAN;
        if (!isfinite(amount) || amount < 0) {
            NSLog(@"JHPieChart: invalid slice value %@", value);
            [self clear];
            return;
        }
        maximum = MAX(maximum, amount);
        _allValueCount += amount;
    }
    if (!isfinite(_allValueCount)) {
        _valueUnit = maximum;
        _allValueCount = 0;
        for (id value in values) _allValueCount += [value doubleValue] / _valueUnit;
    }
    _spokenIndex = -1;
    [self invalidateChartAccessibility];
    [self renderPieWithDuration:duration];
    if (_pieForeView) _staticRenderingInputs = inputs;
}

/// 调整尺寸时沿用已提交的快照，重建扇区和点击区域。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_allValueCount > 0 && !CGRectEqualToRect(_renderedBounds, self.bounds)) [self renderPieWithDuration:0];
    if (_sectorsLayer && _sectorsLayer.contentsScale != self.contentScaleFactor) {
        _sectorsLayer.contentsScale = self.contentScaleFactor;
        [_sectorsLayer layoutRevealMask];
        [_sectorsLayer setNeedsDisplay];
    }
}

/// 使用同一份已提交的值、名称和颜色绘制扇区和图例。
- (void)renderPieWithDuration:(NSTimeInterval)duration {
    [self removePieViews];
    _renderedBounds = self.bounds;
    if (_allValueCount <= 0 || !isfinite(_allValueCount)) return;

    NSUInteger rows = _displaysLegend && _displayTitles.count == _displayValues.count ? (_displayTitles.count + 1) / 2 : 0;
    CGFloat maxDiameter = MIN(CGRectGetWidth(self.bounds) - 20, CGRectGetHeight(self.bounds) - 20);
    if (maxDiameter <= 0) return;
    CGFloat minimumDiameter = MIN(maxDiameter, 64);
    CGFloat legendRoom = CGRectGetHeight(self.bounds) - 20 - minimumDiameter;
    _legendRowCount = MIN(rows, (NSUInteger)floor(MAX(0, legendRoom) / 20));
    CGFloat diameter = MIN(maxDiameter, CGRectGetHeight(self.bounds) - 20 - _legendRowCount * 20);
    _chartArcLength = diameter / 2;
    self.chartOrigin = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMinY(self.bounds) + 10 + _chartArcLength);
    NSMutableArray *angles = [NSMutableArray arrayWithCapacity:_displayValues.count];
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:_displayValues.count];
    double sum = 0;
    for (NSUInteger i = 0; i < _displayValues.count; i++) {
        sum += [_displayValues[i] doubleValue] / _valueUnit;
        [angles addObject:@(sum / _allValueCount * (2 * M_PI))];
        [colors addObject:(__bridge id)[self colorAtIndex:i].CGColor];
    }
    _endAngles = [angles copy];
    _sectorsLayer = [JHPieSectorsLayer layer];
    _sectorsLayer.contentsScale = self.contentScaleFactor;
    _sectorsLayer.ends = _endAngles;
    _sectorsLayer.colors = colors;
    _sectorsLayer.radius = _chartArcLength;
    _sectorsLayer.origin = self.chartOrigin;
    _sectorsLayer.ordered = _animationType == JHPieChartAnimationByOrder;
    [self updateSectorsForSelection:NSNotFound];
    [self.layer addSublayer:_sectorsLayer];
    if (duration > 0) [_sectorsLayer animateRevealWithDuration:duration];
    _pieForeView = [[JHPieForeBGView alloc] initWithFrame:CGRectMake(0, 0, diameter, diameter)];
    _pieForeView.center = self.chartOrigin;
    _pieForeView.backgroundColor = UIColor.clearColor;
    _showInfoView = [[JHShowInfoView alloc] init];
    _showInfoView.hidden = YES;
    _showInfoView.userInteractionEnabled = NO;
    [_pieForeView addSubview:_showInfoView];
    __weak typeof(self) weakSelf = self;
    _pieForeView.select = ^(CGFloat angle, CGPoint point) {
        [weakSelf judgeWhitchOneIsNowAngle:angle andShowPoint:point];
    };
    [self addSubview:_pieForeView];
}

/// 更新选中扇区的几何；向外平移或放大时，画布也容纳超出原圆周的部分。
- (void)updateSectorsForSelection:(NSUInteger)index {
    CGPoint offset = CGPointZero;
    CGFloat expansion = 0;
    CGRect circle = CGRectMake(_sectorsLayer.origin.x - _chartArcLength, _sectorsLayer.origin.y - _chartArcLength,
                               2 * _chartArcLength, 2 * _chartArcLength);
    CGRect area = circle;
    if (index != NSNotFound) {
        CGFloat requested = self.positionChangeLengthWhenClick;
        CGFloat limit = MAX(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
        CGFloat length = isfinite(requested) ? MAX(-limit, MIN(limit, requested)) : 0;
        if (_didClickType == JHPieChartDidClickTranslateToBig) {
            expansion = 2 * length;
            if (expansion > 0) area = CGRectInset(circle, -expansion, -expansion);
        } else {
            CGFloat start = index ? _endAngles[index - 1].doubleValue : 0;
            CGFloat middle = (start + _endAngles[index].doubleValue) / 2;
            offset = CGPointMake(cos(middle) * length, sin(middle) * length);
            area = CGRectUnion(area, CGRectOffset(circle, offset.x, offset.y));
        }
    }
    area = CGRectIntersection(CGRectIntegral(area), self.bounds);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _sectorsLayer.bounds = area;
    _sectorsLayer.position = CGPointMake(CGRectGetMidX(area), CGRectGetMidY(area));
    _sectorsLayer.selectedIndex = index;
    _sectorsLayer.selectedExpansion = expansion;
    _sectorsLayer.selectedOffset = offset;
    _sectorsLayer.selectionOverlaps = index != NSNotFound && _didClickType != JHPieChartDidClickTranslateToBig &&
                                     self.positionChangeLengthWhenClick < 0;
    [_sectorsLayer layoutRevealMask];
    [_sectorsLayer setNeedsDisplay];
    [CATransaction commit];
}

/// 按累计角度二分定位扇区，重复边界自然跳过零值扇区。
- (NSUInteger)sliceIndexAtAngle:(CGFloat)angle {
    NSUInteger start = 0, end = _endAngles.count;
    while (start < end) {
        NSUInteger middle = start + (end - start) / 2;
        if (angle < _endAngles[middle].doubleValue) end = middle;
        else start = middle + 1;
    }
    return start < _endAngles.count ? start : NSNotFound;
}

/// 根据角度切换提示；重复点击同一扇区时收起。
- (void)judgeWhitchOneIsNowAngle:(CGFloat)angle andShowPoint:(CGPoint)point {
    NSUInteger i = [self sliceIndexAtAngle:angle];
    if (i == NSNotFound) return;
    if (![_sectorsLayer canSelectSector:i]) return;
    BOOL deselect = _saveIndex == i;
    [self updateSectorsForSelection:deselect ? NSNotFound : i];
    _saveIndex = deselect ? NSNotFound : (NSInteger)i;
    _spokenIndex = deselect ? -1 : (NSInteger)i;
    self.accessibilityValue = deselect ? self.chartAccessibilitySummary : [self descriptionAtIndex:i];
    _showInfoView.hidden = deselect;
    if (!deselect) [self showTooltipForSector:i atPoint:point];
}

/// 提示框以触点为中心，在靠近圆周时移入图表内，保留完整的文本区域。
- (void)showTooltipForSector:(NSUInteger)index atPoint:(CGPoint)point {
    _showInfoView.showContentString = [self descriptionAtIndex:index];
    CGRect bounds = [_pieForeView convertRect:self.bounds fromView:self];
    if (_showInfoView.bounds.size.width > bounds.size.width || _showInfoView.bounds.size.height > bounds.size.height) {
        _showInfoView.hidden = YES;
        return;
    }
    CGRect desired = CGRectMake(point.x - _showInfoView.bounds.size.width / 2,
                                point.y - _showInfoView.bounds.size.height / 2,
                                _showInfoView.bounds.size.width, _showInfoView.bounds.size.height);
    CGRect frame = JHChartFrameInsideBounds(desired, bounds);
    _showInfoView.layer.borderColor = [self colorAtIndex:index].CGColor;
    [UIView animateWithDuration:0.5 animations:^{ self.showInfoView.frame = frame; }];
}

/// 逐个读取饼图类别和占比。
- (void)accessibilityIncrement { [self moveSpokenSlice:1]; }

/// 反方向浏览相同顺序的扇区。
- (void)accessibilityDecrement { [self moveSpokenSlice:-1]; }

/// 随当前快照读取，下标与视觉图例一致。
- (void)moveSpokenSlice:(NSInteger)delta {
    if (!_displayValues.count) return;
    _spokenIndex = MAX(0, MIN((NSInteger)_displayValues.count - 1, _spokenIndex + delta));
    self.accessibilityValue = [self descriptionAtIndex:(NSUInteger)_spokenIndex];
}

/// 饼图按类别公开原始量，逐项朗读同时提供占比。
- (AXChartDescriptor *)makeChartAccessibilityDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0)) {
    if (_allValueCount <= 0) return nil;
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:_displayValues.count];
    for (NSUInteger i = 0; i < _displayValues.count; i++) {
        NSString *title = i < _displayTitles.count ? [_displayTitles[i] description] : nil;
        [labels addObject:title.length ? title : [NSString localizedStringWithFormat:NSLocalizedString(@"Category %lu", nil), (unsigned long)i + 1]];
    }
    return [self descriptorWithXValues:labels direction:AXChartContentDirectionRadialClockwise
                           seriesCount:1 continuous:NO xLabels:^NSString *(NSUInteger index) {
        return [self descriptionAtIndex:index];
    } values:^double(NSUInteger series, NSUInteger index) {
        return [self.displayValues[index] doubleValue];
    }];
}

@end
