//
//  JHRingChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/7/5.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHRingChart.h"
#import "JHChartRenderingInternal.h"

/// 缓存固定调色板，避免每个扇区重复创建颜色对象。
static NSArray<UIColor *> *JHRingPalette(void) {
    static NSArray<UIColor *> *colors;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        colors = @[
            [UIColor colorWithRed:1.000 green:0.783 blue:0.371 alpha:1.000],
            [UIColor colorWithRed:1.000 green:0.562 blue:0.968 alpha:1.000],
            [UIColor colorWithRed:0.313 green:1.000 blue:0.983 alpha:1.000],
            [UIColor colorWithRed:0.560 green:1.000 blue:0.276 alpha:1.000],
            [UIColor colorWithRed:0.239 green:0.651 blue:0.170 alpha:1.000]
        ];
    });
    return colors;
}

typedef struct {
    CGFloat start;
    CGFloat end;
} JHRingArc;

@interface JHRingSegmentLayer : CALayer
@property (nonatomic, copy) NSData *arcs;
@property (nonatomic, copy) NSArray<UIColor *> *colors;
@property (nonatomic) CGPoint center;
@property (nonatomic) CGFloat radius;
@property (nonatomic) CGFloat ringWidth;
@property (nonatomic) BOOL joinsSegments;
@end

@implementation JHRingSegmentLayer

/// 静态密集圆环在同一块画布中按原顺序绘制，各段仍保留自己的颜色和间距。
- (void)drawInContext:(CGContextRef)context {
    const JHRingArc *arcs = _arcs.bytes;
    if (_joinsSegments) {
        CGContextSaveGState(context);
        CGContextBeginTransparencyLayer(context, NULL);
        CGContextSetBlendMode(context, kCGBlendModePlusLighter);
    }
    CGContextSetLineWidth(context, _ringWidth);
    for (NSUInteger i = 0; i < _colors.count; i++) {
        UIColor *color = _colors[i];
        CGFloat start = arcs[i].start, end = arcs[i].end;
        // 同色连续弧只描边一次，整圈闭合时也保留相同的透明度。
        while (_joinsSegments && i + 1 < _colors.count && CGColorEqualToColor(color.CGColor, _colors[i + 1].CGColor))
            end = arcs[++i].end;
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        if (end - start >= 2 * M_PI - 1e-12) {
            CGContextStrokeEllipseInRect(context, CGRectMake(_center.x - _radius, _center.y - _radius,
                                                            _radius * 2, _radius * 2));
            continue;
        }
        CGContextAddArc(context, _center.x, _center.y, _radius, start, end, NO);
        CGContextStrokePath(context);
    }
    if (_joinsSegments) {
        CGContextEndTransparencyLayer(context);
        CGContextRestoreGState(context);
    }
}

@end

@interface JHRingChart ()
@property (nonatomic) CGFloat itemsSpace;
@property (nonatomic) double total;
@property (nonatomic) CGFloat radius;
@property (nonatomic) CGRect renderedBounds;
@property (nonatomic) BOOL customOrigin;
@property (nonatomic) CGPoint renderedOrigin;
@property (nonatomic) CGFloat renderedRingWidth;
@property (nonatomic, copy) NSArray<NSNumber *> *renderedValues;
@property (nonatomic, copy) NSArray<NSNumber *> *rawSegmentValues;
@property (nonatomic, copy) NSArray<UIColor *> *renderedColors;
@property (nonatomic, copy) NSArray<NSString *> *renderedTitles;
@property (nonatomic) JHRingChartLabelPosition renderedLabelPosition;
@property (nonatomic) NSUInteger visibleSegmentCount;
@property (nonatomic, strong) CALayer *segmentsLayer;
@property (nonatomic, copy) NSArray<NSNumber *> *outsideAngles;
@property (nonatomic, copy) NSArray<NSNumber *> *leftLabels;
@property (nonatomic, copy) NSArray<NSNumber *> *rightLabels;
@property (nonatomic, copy) NSArray *staticRenderingInputs;
@end

@implementation JHRingChart

/// 设定程序创建时的环宽和初始中心。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureRingDefaults];
    return self;
}

/// 归档加载时也设置环宽和中心。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureRingDefaults];
    return self;
}

/// 使用 bounds 而非 frame 的坐标定位环图。
- (void)configureRingDefaults {
    _ringWidth = 40;
    _segmentSpacingDegrees = 10;
    [super setChartOrigin:CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds))];
}

/// 保留调用方显式指定的环中心，默认中心随容器变化。
- (void)setChartOrigin:(CGPoint)chartOrigin {
    [super setChartOrigin:chartOrigin];
    _customOrigin = YES;
}

/// 共用画布沿用已有弧段，仅按新的显示倍率重画位图。
- (void)setContentScaleFactor:(CGFloat)contentScaleFactor {
    [super setContentScaleFactor:contentScaleFactor];
    CALayer *canvas = _segmentsLayer.sublayers.firstObject;
    if ([canvas isKindOfClass:JHRingSegmentLayer.class] && canvas.contentsScale != self.contentScaleFactor) {
        canvas.contentsScale = self.contentScaleFactor;
        [canvas setNeedsDisplay];
    }
}

/// 移除上一轮渲染的环和标注。
- (void)clear {
    [super clear];
    _staticRenderingInputs = nil;
    [_segmentsLayer removeFromSuperlayer];
    _segmentsLayer = nil;
    _renderedValues = nil;
    _rawSegmentValues = nil;
    _renderedColors = nil;
    _renderedTitles = nil;
    _outsideAngles = nil;
    _leftLabels = nil;
    _rightLabels = nil;
    _total = 0;
    [self setNeedsDisplay];
}

/// 绘图和标注共用本轮颜色。
- (UIColor *)colorForSegment:(NSUInteger)index {
    if (index < _renderedColors.count) return _renderedColors[index];
    NSArray<UIColor *> *colors = JHRingPalette();
    return colors[index % colors.count];
}

/// 从本轮总量换算扇段的弧度。
- (CGFloat)angleForValue:(double)value {
    return value / _total * (2 * M_PI - _itemsSpace * _visibleSegmentCount);
}

/// 更新扇段和标注所用的同一份数据快照。
- (void)showAnimation {
    BOOL animated = [self effectiveAnimationDuration] > 0;
    NSArray *inputs = animated ? nil : [self staticRingInputs];
    if (inputs && [_staticRenderingInputs isEqualToArray:inputs]) return;

    NSMutableArray<NSNumber *> *values = [NSMutableArray array];
    double total = 0, maximum = 0;
    NSUInteger visibleCount = 0;
    for (id value in _valueDataArr) {
        double number = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0;
        number = isfinite(number) ? MAX(number, 0) : 0;
        if (number > 0) visibleCount++;
        maximum = MAX(maximum, number);
        total += number;
        [values addObject:@(number)];
    }
    NSArray<NSNumber *> *raw = [values copy];
    if (!isfinite(total)) {
        total = 0;
        for (NSUInteger i = 0; i < values.count; i++) {
            double weight = values[i].doubleValue / maximum;
            values[i] = @(weight);
            total += weight;
        }
    }
    if (total <= 0) {
        [self clear];
        return;
    }
    [self clearDataSelection];
    _renderedValues = [values copy];
    _rawSegmentValues = raw;
    _renderedColors = [_fillColorArray copy];
    _total = total;
    _renderedTitles = _segmentTitles ? [[NSArray alloc] initWithArray:_segmentTitles copyItems:YES] : nil;
    _renderedLabelPosition = _labelPosition;
    _visibleSegmentCount = visibleCount;
    CGFloat degrees = isfinite(_segmentSpacingDegrees) ? MIN(359, MAX(0, _segmentSpacingDegrees)) : 10;
    _itemsSpace = degrees * M_PI / 180 / visibleCount;
    [self rebuildSegmentsWithAnimation:animated];
    _staticRenderingInputs = _segmentsLayer ? inputs : nil;
}

/// 保留未变化的静态圆环，弧段、标题或样式改变时生成新快照。
- (NSArray *)staticRingInputs {
    return @[[NSValue valueWithCGRect:self.bounds], @(_ringWidth), @(_segmentSpacingDegrees), @(_labelPosition),
             [NSValue valueWithCGPoint:_customOrigin ? self.chartOrigin : CGPointZero], @(_customOrigin),
             _centerText ?: @"", self.xAndYLineColor ?: NSNull.null, self.traitCollection,
             _valueDataArr ? [[NSArray alloc] initWithArray:_valueDataArr copyItems:YES] : @[],
             _segmentTitles ? [[NSArray alloc] initWithArray:_segmentTitles copyItems:YES] : @[],
             [_fillColorArray copy] ?: @[]];
}

/// Auto Layout 确定或改变尺寸时，用已显示的数据重新排版。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_renderedValues.count && !CGRectEqualToRect(self.bounds, _renderedBounds)) {
        [self rebuildSegmentsWithAnimation:NO];
    }
}

/// 从已显示的数据生成扇段，标注也沿用这里计算的几何范围。
- (void)rebuildSegmentsWithAnimation:(BOOL)animated {
    _staticRenderingInputs = nil;
    [_segmentsLayer removeFromSuperlayer];
    _segmentsLayer = nil;
    _renderedBounds = self.bounds;
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    CGFloat plotHeight = height;
    if (_renderedLabelPosition == JHRingChartLabelPositionBelow) {
        CGFloat needed = ceil(_visibleSegmentCount / 2.0) * [self legendRowHeight] + 4;
        plotHeight -= MIN(needed, height * 0.35);
    }
    if (!_customOrigin) {
        [super setChartOrigin:CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMinY(self.bounds) + plotHeight / 2)];
    }
    _renderedOrigin = self.chartOrigin;
    CGRect plot = (CGRect){self.bounds.origin, {width, plotHeight}};
    CGFloat available = MIN(MIN(_renderedOrigin.x - CGRectGetMinX(plot), CGRectGetMaxX(plot) - _renderedOrigin.x),
                            MIN(_renderedOrigin.y - CGRectGetMinY(plot), CGRectGetMaxY(plot) - _renderedOrigin.y));
    _radius = MAX(0, MIN(MIN(width, plotHeight - 60 * k_Width_Scale) / 4, available * 0.75));
    // 描边沿圆弧两侧扩张，紧凑画布要同时保住内缘和外缘。
    CGFloat maximumWidth = 2 * MIN(_radius, available - _radius);
    _renderedRingWidth = isfinite(_ringWidth) ? MAX(0, MIN(_ringWidth, maximumWidth)) : 0;
    [self setNeedsDisplay];
    if (_radius <= 0 || _renderedRingWidth <= 0) return;

    _segmentsLayer = [CALayer layer];
    [self.layer addSublayer:_segmentsLayer];
    CGFloat outerRadius = _radius + _renderedRingWidth / 2;
    BOOL joinsSegments = _itemsSpace == 0;
    BOOL collectsArcs = joinsSegments || (!animated && _visibleSegmentCount >= 64);
    NSMutableData *arcs = collectsArcs ? [NSMutableData dataWithCapacity:_visibleSegmentCount * sizeof(JHRingArc)] : nil;
    NSMutableArray<UIColor *> *colors = collectsArcs ? [NSMutableArray arrayWithCapacity:_visibleSegmentCount] : nil;
    BOOL replacesAnimation = animated && joinsSegments;
    if (replacesAnimation) {
        [CATransaction begin];
        __weak JHRingChart *weakSelf = self;
        CALayer *currentSegments = _segmentsLayer;
        [CATransaction setCompletionBlock:^{
            JHRingChart *chart = weakSelf;
            if (!chart || chart.segmentsLayer != currentSegments) return;
            currentSegments.sublayers = nil;
            [chart addSegmentCanvas:arcs colors:colors outerRadius:outerRadius joinsSegments:YES];
        }];
    }
    BOOL outside = _renderedLabelPosition == JHRingChartLabelPositionOutside;
    NSMutableArray<NSNumber *> *angles = outside ? [NSMutableArray arrayWithCapacity:_renderedValues.count] : nil;
    NSMutableArray<NSNumber *> *left = outside ? [NSMutableArray array] : nil;
    NSMutableArray<NSNumber *> *right = outside ? [NSMutableArray array] : nil;
    CGFloat start = -M_PI_2;
    for (NSUInteger i = 0; i < _renderedValues.count; i++) {
        CGFloat angle = [self angleForValue:_renderedValues[i].doubleValue];
        if (outside) {
            CGFloat middle = start + M_PI_2 + angle / 2;
            [angles addObject:@(middle)];
            if (angle > 0) [(middle < M_PI ? right : left) addObject:@(i)];
        }
        if (angle > 0) {
            UIColor *color = [self colorForSegment:i];
            if (collectsArcs) {
                JHRingArc arc = {start, start + angle};
                [arcs appendBytes:&arc length:sizeof(arc)];
                [colors addObject:color];
            }
            if (animated || !collectsArcs) [self addSegmentFrom:start to:start + angle color:color animated:animated];
            start += angle + _itemsSpace;
        }
    }
    _outsideAngles = angles;
    _leftLabels = left;
    _rightLabels = right;
    if (replacesAnimation) {
        [CATransaction commit];
    } else if (arcs.length) {
        [self addSegmentCanvas:arcs colors:colors outerRadius:outerRadius joinsSegments:joinsSegments];
    }
}

/// 少量或带动画的扇段沿用独立描边图层。
- (void)addSegmentFrom:(CGFloat)start to:(CGFloat)end color:(UIColor *)color animated:(BOOL)animated {
    CAShapeLayer *segment = [CAShapeLayer layer];
    segment.path = [UIBezierPath bezierPathWithArcCenter:_renderedOrigin radius:_radius
                            startAngle:start endAngle:end clockwise:YES].CGPath;
    segment.fillColor = UIColor.clearColor.CGColor;
    segment.strokeColor = color.CGColor;
    segment.lineWidth = _renderedRingWidth;
    [_segmentsLayer addSublayer:segment];
    if (animated) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = [self effectiveAnimationDuration];
        [segment addAnimation:animation forKey:@"strokeEnd"];
    }
}

/// 位图只覆盖圆环外沿，圆心仍可由调用方指定。
- (void)addSegmentCanvas:(NSData *)arcs colors:(NSArray<UIColor *> *)colors outerRadius:(CGFloat)outerRadius
            joinsSegments:(BOOL)joinsSegments {
    CGRect frame = CGRectIntegral(CGRectInset((CGRect){_renderedOrigin, CGSizeZero}, -outerRadius - 1, -outerRadius - 1));
    JHRingSegmentLayer *canvas = [JHRingSegmentLayer layer];
    canvas.frame = frame;
    canvas.contentsScale = self.contentScaleFactor;
    canvas.center = CGPointMake(_renderedOrigin.x - CGRectGetMinX(frame), _renderedOrigin.y - CGRectGetMinY(frame));
    canvas.radius = _radius;
    canvas.ringWidth = _renderedRingWidth;
    canvas.arcs = arcs;
    canvas.colors = colors;
    canvas.joinsSegments = joinsSegments;
    [_segmentsLayer addSublayer:canvas];
    [canvas setNeedsDisplay];
}

/// 分两列放置标注。空间不足时均匀选取可显示的标注，扇段仍完整绘制。
- (void)drawLabelsForIndices:(NSArray<NSNumber *> *)indices angles:(NSArray<NSNumber *> *)angles
                       right:(BOOL)right context:(CGContextRef)context {
    CGFloat fontSize = MAX(1, 10 * k_Width_Scale);
    UIFont *font = [UIFont systemFontOfSize:fontSize];
    NSDictionary *attributes = @{NSFontAttributeName:font};
    CGFloat spacing = ceil(font.lineHeight) + 2;
    CGFloat height = CGRectGetHeight(self.bounds);
    NSUInteger count = MIN(indices.count, (NSUInteger)floor(height / spacing));
    CGFloat lastY = CGRectGetMinY(self.bounds) - spacing / 2;
    CGFloat length = _radius + 30 * k_Width_Scale;
    CGFloat maxWidth = MAX(0, CGRectGetWidth(self.bounds) / 2 - 8);
    for (NSUInteger n = 0; n < count; n++) {
        NSUInteger rank = count > 1 ? n * (indices.count - 1) / (count - 1) : 0;
        NSUInteger i = indices[right ? rank : indices.count - 1 - rank].unsignedIntegerValue;
        CGFloat angle = angles[i].doubleValue;
        CGFloat xFactor = sin(angle), yFactor = -cos(angle);
        CGPoint begin = CGPointMake(_renderedOrigin.x + xFactor * _radius, _renderedOrigin.y + yFactor * _radius);
        CGFloat y = _renderedOrigin.y + yFactor * length;
        y = MAX(lastY + spacing, MIN(y, CGRectGetMaxY(self.bounds) - spacing / 2 - (count - 1 - n) * spacing));
        lastY = y;
        NSString *text = [self textForSegment:i];
        CGSize size = [text sizeWithAttributes:attributes];
        if (size.width > maxWidth) {
            text = [NSString stringWithFormat:@"%.02f%%", _renderedValues[i].doubleValue / _total * 100];
            size = [text sizeWithAttributes:attributes];
        }
        CGFloat x = _renderedOrigin.x + xFactor * length;
        CGFloat tipX = right ? MIN(x + 20 * k_Width_Scale, CGRectGetMaxX(self.bounds) - size.width - 3)
                             : MAX(x - 20 * k_Width_Scale, CGRectGetMinX(self.bounds) + size.width + 3);
        CGPoint bend = CGPointMake(x, y), tip = CGPointMake(tipX, y);
        UIColor *color = [self colorForSegment:i];
        [self drawLineWithContext:context andStarPoint:begin andEndPoint:bend andIsDottedLine:NO andColor:color];
        [self drawLineWithContext:context andStarPoint:bend andEndPoint:tip andIsDottedLine:NO andColor:color];
        [self drawPointWithRedius:3 * k_Width_Scale andColor:color andPoint:tip andContext:context];
        [self drawText:text andContext:context atPoint:CGPointMake(right ? tipX + 3 : tipX - size.width - 3, y - size.height / 2)
             WithColor:color andFontSize:fontSize];
    }
}

/// 为图例和引线生成相同的名称及占比。
- (NSString *)textForSegment:(NSUInteger)index {
    NSString *percent = [NSString stringWithFormat:@"%.02f%%", _renderedValues[index].doubleValue / _total * 100];
    NSString *title = index < _renderedTitles.count ? _renderedTitles[index] : nil;
    return title.length ? [NSString stringWithFormat:@"%@ %@", title, percent] : percent;
}

/// 图例使用可读的字号。
- (UIFont *)legendFont {
    return [UIFont systemFontOfSize:MAX(10, 10 * k_Width_Scale)];
}

/// 计算下方图例的行距，防止标签相互遮挡。
- (CGFloat)legendRowHeight {
    return ceil([self legendFont].lineHeight) + 6;
}

/// 下方图例使用两列截断文本，保留完整的扇段。
- (void)drawBottomLegendWithContext:(CGContextRef)context {
    CGFloat rowHeight = [self legendRowHeight];
    CGFloat plotBottom = _renderedOrigin.y + _radius + _renderedRingWidth / 2 + 4;
    CGFloat width = CGRectGetWidth(self.bounds) / 2;
    UIFont *font = [self legendFont];
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
    NSUInteger slot = 0;
    for (NSUInteger i = 0; i < _renderedValues.count; i++) {
        if (_renderedValues[i].doubleValue <= 0) continue;
        CGFloat y = plotBottom + (slot / 2) * rowHeight;
        if (y + rowHeight > CGRectGetMaxY(self.bounds)) break;
        CGFloat x = CGRectGetMinX(self.bounds) + (slot % 2) * width + 4;
        UIColor *color = [self colorForSegment:i];
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextFillRect(context, CGRectMake(x, y + 2, 6, 6));
        [[self textForSegment:i] drawWithRect:CGRectMake(x + 9, y, MAX(0, width - 17), font.lineHeight)
                                    options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine
                                 attributes:@{NSFontAttributeName:font, NSForegroundColorAttributeName:self.xAndYLineColor,
                                              NSParagraphStyleAttributeName:paragraph} context:nil];
        slot++;
    }
}

/// 在孔径范围内居中绘制可选的中心文字。
- (void)drawCenterTextWithContext:(CGContextRef)context {
    CGFloat width = _radius * 2 - _renderedRingWidth - 4;
    if (!_centerText.length || width <= 0) return;
    CGFloat fontSize = MIN(20, width / 4);
    CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(width, width) textFont:fontSize aimString:_centerText];
    size = CGSizeMake(ceil(size.width), ceil(size.height));
    CGRect frame = CGRectMake(_renderedOrigin.x - size.width / 2, _renderedOrigin.y - size.height / 2,
                              size.width, size.height);
    [self drawText:_centerText context:context atPoint:frame WithColor:self.xAndYLineColor
             font:[UIFont systemFontOfSize:fontSize]];
}

/// 将同侧的引线按角度排序后统一排版。
- (void)drawRect:(CGRect)rect {
    if (!_segmentsLayer) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    [self drawCenterTextWithContext:context];
    if (_renderedLabelPosition == JHRingChartLabelPositionHidden) return;
    if (_renderedLabelPosition == JHRingChartLabelPositionBelow) {
        [self drawBottomLegendWithContext:context];
        return;
    }
    [self drawLabelsForIndices:_leftLabels angles:_outsideAngles right:NO context:context];
    [self drawLabelsForIndices:_rightLabels angles:_outsideAngles right:YES context:context];
}
/// 以中线半径和扇区角度命中，圆心和段间留白返回空结果。
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    if (_radius <= 0 || !_segmentsLayer || _renderedRingWidth <= 0) return nil;
    double dx = point.x - _renderedOrigin.x, dy = point.y - _renderedOrigin.y;
    double radius = hypot(dx, dy);
    if (radius <= 0 || fabs(radius - _radius) > _renderedRingWidth / 2) return nil;
    double angle = atan2(dy, dx), start = -M_PI_2;
    if (angle < start) angle += 2 * M_PI;
    for (NSUInteger index = 0; index < _renderedValues.count; index++) {
        double value = _renderedValues[index].doubleValue;
        if (value <= 0) continue;
        double span = [self angleForValue:value];
        if (angle >= start && angle < start + span) {
            NSString *title = index < _renderedTitles.count ? _renderedTitles[index] : [@(index + 1) stringValue];
            NSMutableDictionary *readings = [@{@"Share %":@(100 * (value / _total))} mutableCopy];
            if (index < _rawSegmentValues.count) readings[@"Value"] = _rawSegmentValues[index];
            return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound title:title readings:readings];
        }
        start += span + _itemsSpace;
    }
    return nil;
}

@end
