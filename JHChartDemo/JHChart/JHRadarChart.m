//
//  JHRadarChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/9/9.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHRadarChart.h"
#import "JHChartRenderingInternal.h"

/// 无读数的维度不参与数据多边形或点击提示。
static double JHRadarValue(id value) {
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : NAN;
}

@interface JHRadarAxisElement : UIAccessibilityElement
@property (nonatomic) CGRect labelFrame;
@end

@implementation JHRadarAxisElement

/// 缓存标签在画布中的位置，滚动时按当前容器位置换算屏幕坐标。
- (CGRect)accessibilityFrame {
    UIView *canvas = self.accessibilityContainer;
    UIScreen *screen = canvas.window.screen;
    return screen ? [canvas convertRect:_labelFrame toCoordinateSpace:screen.coordinateSpace] : CGRectZero;
}

/// 容器坐标与轴标签使用同一份几何数据。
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

/// 密集且无轴点击时一次绘制所有名称，按原轴顺序保留叠放和截断。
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

/// 保留每一个独立的轴名称供 VoiceOver 读取，只在辅助功能请求时创建元素。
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

/// 颜色由 UIKit 特征动态解析，外观切换后刷新文字画布。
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

/// 初始化程序创建的雷达图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureRadarDefaults];
    return self;
}

/// 解档后也需要刻度、颜色和图层缓存。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureRadarDefaults];
    return self;
}

/// 使用当前尺寸设置雷达图的默认绘制属性。
- (void)configureRadarDefaults {
    _gridLayers = [NSMutableArray array];
    _seriesLayers = [NSMutableArray array];
    _axisLabels = [NSMutableArray array];
    self.layerCount = 3;
    [self updateRadarGeometry];
    self.layerFillColor = [UIColor colorWithWhite:0.5 alpha:0.3];
    self.layerBoardColor = [UIColor colorWithWhite:0.5 alpha:0.3];
    self.speraLineColor = UIColor.whiteColor;
    self.perfectNumber = 100;
    self.descTextFont = [UIFont systemFontOfSize:14];
    self.descTextColor = UIColor.darkGrayColor;
}

/// 保留调用方显式设置的中心点。
- (void)setChartOrigin:(CGPoint)chartOrigin {
    [super setChartOrigin:chartOrigin];
    _customOrigin = YES;
}

/// 根据短边确定半径，为雷达维度名称保留可点击空间。
- (void)updateRadarGeometry {
    if (!_customOrigin) {
        [super setChartOrigin:CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds))];
    }
    CGPoint origin = self.chartOrigin;
    CGFloat available = MIN(MIN(origin.x - CGRectGetMinX(self.bounds), CGRectGetMaxX(self.bounds) - origin.x),
                            MIN(origin.y - CGRectGetMinY(self.bounds), CGRectGetMaxY(self.bounds) - origin.y));
    CGFloat margin = MIN(50, available / 2);
    _chartRadius = MAX(0, available - margin);
}

/// 尺寸变化时重建当前图形和标签，避免继续点击旧位置。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_axisDirections.length && !CGRectEqualToRect(_renderedBounds, self.bounds)) [self renderRadar];
}

/// 将会改变网格或标签的配置和纯数据刷新区分开。
- (NSArray *)currentGridConfiguration {
    id empty = NSNull.null;
    return @[[NSValue valueWithCGRect:self.bounds], [NSValue valueWithCGPoint:self.chartOrigin],
             @(_layerCount), @(_showsAxisValuesOnTap), [[NSArray alloc] initWithArray:_valueDescArray copyItems:YES],
             _descTextFont ?: empty, _descTextColor ?: empty, _layerFillColor ?: empty,
             _layerBoardColor ?: empty, _speraLineColor ?: empty];
}

/// 绘制共享网格并预计算各轴方向，数值刷新沿用静态的布局。
- (void)drawRadarGrid {
    NSUInteger count = _valueDescArray.count;
    NSMutableData *directions = [NSMutableData dataWithLength:count * sizeof(CGPoint)];
    CGPoint *axes = directions.mutableBytes;
    BOOL denseLabels = count >= 48 && !_showsAxisValuesOnTap;
    NSMutableData *positions = denseLabels ? [NSMutableData dataWithLength:count * sizeof(CGRect)] : nil;
    CGRect *frames = positions.mutableBytes;
    UIFont *font = self.descTextFont ?: [UIFont systemFontOfSize:14];
    NSDictionary *attributes = @{NSFontAttributeName:font};
    CGFloat angle = 2 * M_PI / count;
    for (NSUInteger i = 0; i < count; i++) {
        axes[i] = CGPointMake(sin(i * angle), -cos(i * angle));
        CGSize size = [_valueDescArray[i] sizeWithAttributes:attributes];
        CGRect frame = [self axisLabelFrameForSize:size font:font direction:axes[i]];
        if (denseLabels) frames[i] = frame;
        else [self addLabelForAxis:i frame:frame font:font];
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
    [_gridLayers addObject:[self addRadarPath:spokes fill:UIColor.clearColor stroke:self.speraLineColor]];
    CGPathRelease(spokes);
}

/// 只替换数据多边形，几何和配色不变的网格留在原处。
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

/// 创建统一样式的网格或数据图层。
- (CAShapeLayer *)addRadarPath:(CGPathRef)path fill:(UIColor *)fill stroke:(UIColor *)stroke {
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.path = path;
    layer.fillColor = fill.CGColor;
    layer.strokeColor = stroke.CGColor;
    [self.layer addSublayer:layer];
    return layer;
}

/// 普通标签和密集画布共用相同的定位、边界和字号。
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

/// 可点击的轴保留独立命中区域和原始索引。
- (void)addLabelForAxis:(NSUInteger)index frame:(CGRect)frame font:(UIFont *)font {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.font = font;
    label.text = _valueDescArray[index];
    label.textColor = self.descTextColor;
    label.tag = index;
    if (_showsAxisValuesOnTap) {
        label.userInteractionEnabled = YES;
        [label addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleAxisTap:)]];
    }
    [_axisLabels addObject:label];
    [self addSubview:label];
}

/// 只为密集标签建立一个透明画布，随后添加的网格与系列仍保持原来的层级。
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

/// 清理网格与标签，保留调用方添加的其他视图。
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

/// 清理上轮数据显示和提示。
- (void)clearRadarSeries {
    for (CALayer *layer in _seriesLayers) [layer removeFromSuperlayer];
    [_seriesLayers removeAllObjects];
    [_axisValueLabel removeFromSuperview];
    _axisValueLabel = nil;
    _displayedValues = nil;
}

/// 移除图表持有的所有视图和图层。
- (void)clear {
    [super clear];
    [self clearRadarSeries];
    [self clearRadarGrid];
}

/// 根据配置决定是否重建网格，数据更新始终刷新曲面和点击快照。
- (void)showAnimation {
    [self renderRadar];
    [self presentChartContent:_axisDirections.length > 0 && _valueDataArray.count > 0];
}

/// 尺寸调整更新投影时不重放入场动画。
- (void)renderRadar {
    if (!_valueDescArray.count || !isfinite(self.perfectNumber) || self.perfectNumber <= 0) {
        [self clear];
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

/// 显示点击的维度对应的所有系列数值。
- (void)handleAxisTap:(UITapGestureRecognizer *)tap {
    if (tap.view.superview != self) return;
    [self showValuesForAxis:(NSUInteger)tap.view.tag];
}

/// 取本轮绘制的数据，并把提示限制在雷达图的边界内。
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
}
@end
