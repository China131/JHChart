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
#import "JHPieItemsView.h"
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

@interface JHPieChart () <JHPieChartDelegate>
@property (nonatomic, strong) JHPieForeBGView *pieForeView;
@property (nonatomic, strong) JHShowInfoView *showInfoView;
@property (nonatomic, strong) NSMutableArray<JHPieItemsView *> *layersArr;
@property (nonatomic, copy) NSDictionary<NSNumber *, CAShapeLayer *> *staticSlices;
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
@property (nonatomic, weak) JHPieItemsView *animatingSlice;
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
    _layersArr = [NSMutableArray array];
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
    for (CAShapeLayer *slice in _staticSlices.objectEnumerator) [slice removeFromSuperlayer];
    _staticSlices = nil;
    for (JHPieItemsView *slice in _layersArr) {
        slice.delegate = nil;
        [slice removeFromSuperview];
    }
    [_layersArr removeAllObjects];
    [_pieForeView removeFromSuperview];
    _pieForeView = nil;
    _showInfoView = nil;
    _saveIndex = NSNotFound;
    _legendRowCount = 0;
    _animatingSlice = nil;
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

/// 只推进仍属于这一轮绘制的扇区动画。
- (void)pieChart:(JHPieItemsView *)slice animationDidEnd:(BOOL)finished {
    if (!finished || slice != _animatingSlice) return;
    [self animateSliceAfterIndex:slice.tag + 1];
}

/// 启动下一个有可见面积的扇区。全部完成后解除点击限制。
- (void)animateSliceAfterIndex:(NSUInteger)index {
    _animatingSlice = nil;
    for (NSUInteger i = index; i < _layersArr.count; i++) {
        double start = i ? _endAngles[i - 1].doubleValue : 0;
        if (_endAngles[i].doubleValue <= start) continue;
        _animatingSlice = _layersArr[i];
        [_animatingSlice showAnimation];
        break;
    }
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
    NSMutableArray *angles = [NSMutableArray array];
    double sum = 0, start = 0;
    BOOL ordered = _animationType == JHPieChartAnimationByOrder && duration > 0;
    NSMutableDictionary<NSNumber *, CAShapeLayer *> *staticSlices = duration <= 0 && _displayValues.count >= 64 ?
        [NSMutableDictionary dictionaryWithCapacity:_displayValues.count] : nil;
    for (NSUInteger i = 0; i < _displayValues.count; i++) {
        sum += [_displayValues[i] doubleValue] / _valueUnit;
        double end = sum / _allValueCount * (2 * M_PI);
        [angles addObject:@(end)];
        if (staticSlices) {
            if (end > start) {
                CAShapeLayer *slice = [CAShapeLayer layer];
                slice.fillColor = UIColor.clearColor.CGColor;
                slice.strokeColor = [self colorAtIndex:i].CGColor;
                [self setStaticSlice:slice start:start end:end selected:NO];
                [self.layer addSublayer:slice];
                staticSlices[@(i)] = slice;
            }
            start = end;
            continue;
        }
        JHPieItemsView *slice = [[JHPieItemsView alloc] initWithFrame:CGRectMake(0, 0, _chartArcLength, _chartArcLength)
                andBeginAngle:start andEndAngle:end andFillColor:[self colorAtIndex:i]];
        slice.tag = i;
        if (ordered) slice.delegate = self;
        slice.center = self.chartOrigin;
        slice.animationDuration = ordered ? (end - start) / (2 * M_PI) * duration : duration;
        [_layersArr addObject:slice];
        [self addSubview:slice];
        start = end;
    }
    _endAngles = angles;
    _staticSlices = staticSlices;
    if (ordered) {
        [self animateSliceAfterIndex:0];
    } else {
        for (NSUInteger i = 0; i < _layersArr.count; i++) {
            double startAngle = i ? _endAngles[i - 1].doubleValue : 0;
            if (_endAngles[i].doubleValue > startAngle) [_layersArr[i] showAnimation];
        }
    }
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

/// 密集静态饼图直接描边，选中时仍按原扇区中心和半径更新。
- (void)setStaticSlice:(CAShapeLayer *)slice start:(CGFloat)start end:(CGFloat)end selected:(BOOL)selected {
    CGPoint center = self.chartOrigin;
    CGFloat radius = _chartArcLength / 2;
    if (selected && _didClickType == JHPieChartDidClickTranslateToBig) {
        radius = MAX(0, radius + self.positionChangeLengthWhenClick);
    } else if (selected) {
        CGFloat middle = (start + end) / 2;
        center.x += cos(middle) * self.positionChangeLengthWhenClick;
        center.y += sin(middle) * self.positionChangeLengthWhenClick;
    }
    slice.path = [UIBezierPath bezierPathWithArcCenter:center radius:radius startAngle:start endAngle:end clockwise:YES].CGPath;
    slice.lineWidth = radius * 2;
}

/// 保留原始数据索引，零值扇区没有图层且不会被命中。
- (void)setStaticSliceAtIndex:(NSUInteger)index selected:(BOOL)selected {
    if (index == NSNotFound) return;
    CAShapeLayer *slice = _staticSlices[@(index)];
    if (!slice) return;
    CGFloat start = index ? _endAngles[index - 1].doubleValue : 0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self setStaticSlice:slice start:start end:_endAngles[index].doubleValue selected:selected];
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
    if (_animatingSlice && i >= (NSUInteger)_animatingSlice.tag) return;
    BOOL deselect = _saveIndex == i;
    if (_staticSlices) {
        [self setStaticSliceAtIndex:_saveIndex selected:NO];
        if (!deselect) [self setStaticSliceAtIndex:i selected:YES];
    } else if (_didClickType == JHPieChartDidClickTranslateToBig) {
        if (_saveIndex != NSNotFound) [_layersArr[_saveIndex] itemDidClickWithRediusChange:self.positionChangeLengthWhenClick];
        if (!deselect) [_layersArr[i] itemDidClickWithRediusChange:self.positionChangeLengthWhenClick];
    } else {
        if (_saveIndex != NSNotFound) _layersArr[_saveIndex].center = self.chartOrigin;
        if (!deselect) {
            CGFloat start = i ? _endAngles[i - 1].doubleValue : 0;
            CGFloat middle = (start + _endAngles[i].doubleValue) / 2;
            _layersArr[i].center = CGPointMake(self.chartOrigin.x + cos(middle) * self.positionChangeLengthWhenClick,
                                               self.chartOrigin.y + sin(middle) * self.positionChangeLengthWhenClick);
        }
    }
    _saveIndex = deselect ? NSNotFound : (NSInteger)i;
    _spokenIndex = deselect ? -1 : (NSInteger)i;
    self.accessibilityValue = deselect ? self.chartAccessibilitySummary : [self descriptionAtIndex:i];
    _showInfoView.hidden = deselect;
    if (!deselect) [_showInfoView updateFrameTo:(CGRect){point, _showInfoView.bounds.size}
                                     andBGColor:[self colorAtIndex:i] andShowContentString:[self descriptionAtIndex:i]];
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
