#import "JHFunnelChart.h"
#import "JHChartRenderingInternal.h"

/// 没有指定阶段配色时复用默认的可区分配色。
static NSArray<UIColor *> *JHFunnelPalette(void) {
    static NSArray<UIColor *> *colors;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        colors = @[[UIColor colorWithRed:0.14 green:0.43 blue:0.69 alpha:1],
                   [UIColor colorWithRed:0.07 green:0.52 blue:0.53 alpha:1],
                   [UIColor colorWithRed:0.34 green:0.57 blue:0.28 alpha:1],
                   [UIColor colorWithRed:0.72 green:0.43 blue:0.17 alpha:1],
                   [UIColor colorWithRed:0.50 green:0.35 blue:0.65 alpha:1]];
    });
    return colors;
}

@interface JHFunnelChart ()
@property (nonatomic, copy) NSData *renderedValues;
@property (nonatomic, copy) NSArray<NSString *> *renderedLabels;
@property (nonatomic, copy) NSArray *renderedAppearance;
@property (nonatomic) double maximum;
@end

@implementation JHFunnelChart

/// 初始化通过代码创建的漏斗图。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureFunnel];
    return self;
}

/// 归档后的漏斗图具有相同的默认样式。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureFunnel];
    return self;
}

/// 默认显示阶段名称和从起始阶段计算的转化率。
- (void)configureFunnel {
    self.backgroundColor = UIColor.whiteColor;
    self.contentMode = UIViewContentModeRedraw;
    self.contentInsets = UIEdgeInsetsMake(10, 10, 10, 10);
    self.xDescTextFontSize = 11;
    _showsLabels = YES;
    _showsConversion = YES;
}

/// 仅替换显示快照。缺测和负数不会影响其他阶段的宽度。
- (void)showAnimation {
    NSMutableData *prepared = [NSMutableData dataWithLength:_values.count * sizeof(double)];
    double *values = prepared.mutableBytes;
    double maximum = 0;
    for (NSUInteger i = 0; i < _values.count; i++) {
        id item = _values[i];
        double value = [item isKindOfClass:NSNumber.class] ? [item doubleValue] : NAN;
        values[i] = isfinite(value) && value >= 0 ? value : NAN;
        if (isfinite(values[i])) maximum = fmax(maximum, values[i]);
    }
    NSArray *labels = _stageLabels ? [[NSArray alloc] initWithArray:_stageLabels copyItems:YES] : @[];
    NSArray *appearance = [self currentFunnelAppearance];
    if (self.class == JHFunnelChart.class && [_renderedValues isEqualToData:prepared] &&
        [_renderedLabels isEqualToArray:labels] && [_renderedAppearance isEqualToArray:appearance]) {
        [self presentChartContent:_maximum > 0];
        return;
    }
    _renderedValues = prepared;
    _renderedLabels = labels;
    _maximum = maximum;
    [self setNeedsDisplay];
    [self presentChartContent:_maximum > 0];
}

/// 只有阶段和影响显示的属性都相同时才复用现有画面。
- (NSArray *)currentFunnelAppearance {
    return @[[NSValue valueWithCGRect:self.bounds], [NSValue valueWithUIEdgeInsets:self.contentInsets],
             @(self.contentScaleFactor), self.traitCollection, @(_showsLabels), @(_showsConversion),
             @(self.xDescTextFontSize), self.xAndYLineColor ?: NSNull.null, _stageColors ?: @[]];
}

/// 清除已显示的图形和阶段说明。
- (void)clear {
    [super clear];
    _renderedValues = nil;
    _renderedLabels = nil;
    _renderedAppearance = nil;
    _maximum = 0;
    [self setNeedsDisplay];
}

/// 在同一绘图区绘制连续梯形。后续阶段增长时相应拓宽，保留真实流程顺序。
- (void)drawRect:(CGRect)rect {
    CGRect plot = JHChartInsetPlot(self.bounds, self.contentInsets);
    NSUInteger count = _renderedValues.length / sizeof(double);
    if (!count || plot.size.width <= 0 || plot.size.height <= 0) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat stageHeight = plot.size.height / count;
    CGFloat funnelWidth = _showsLabels ? plot.size.width * 0.63 : plot.size.width;
    CGFloat labelWidth = MAX(0, plot.size.width - funnelWidth - 7);
    UIFont *font = _showsLabels && labelWidth > 0 ? [UIFont systemFontOfSize:self.xDescTextFontSize] : nil;
    BOOL drawLabels = font && stageHeight >= font.lineHeight;
    CGFloat center = plot.origin.x + funnelWidth / 2;
    self.chartOrigin = CGPointMake(center, plot.origin.y);
    const double *values = _renderedValues.bytes;
    NSArray<UIColor *> *palette = JHFunnelPalette();
    // 相邻梯形的边缘先累加覆盖率，再把整组图形与背景合成。
    CGContextSaveGState(context);
    CGContextBeginTransparencyLayer(context, NULL);
    CGContextSetBlendMode(context, kCGBlendModePlusLighter);
    for (NSUInteger i = 0; i < count; i++) {
        double value = values[i];
        if (!(value > 0)) continue;
        CGFloat top = plot.origin.y + i * stageHeight;
        CGFloat bottom = plot.origin.y + (i + 1) * stageHeight;
        double next = i + 1 < count ? values[i + 1] : value;
        CGFloat topWidth = value / _maximum * funnelWidth;
        CGFloat bottomWidth = fmax(0, next) / _maximum * funnelWidth;
        UIColor *color = i < _stageColors.count ? _stageColors[i] : palette[i % palette.count];
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextMoveToPoint(context, center - topWidth / 2, top);
        CGContextAddLineToPoint(context, center + topWidth / 2, top);
        CGContextAddLineToPoint(context, center + bottomWidth / 2, bottom);
        CGContextAddLineToPoint(context, center - bottomWidth / 2, bottom);
        CGContextClosePath(context);
        CGContextFillPath(context);
    }
    CGContextEndTransparencyLayer(context);
    CGContextRestoreGState(context);
    if (drawLabels) {
        for (NSUInteger i = 0; i < count; i++) {
            CGFloat top = plot.origin.y + i * stageHeight;
            CGRect label = CGRectMake(plot.origin.x + funnelWidth + 7, top, labelWidth, stageHeight);
            [self drawStage:i value:values[i] firstValue:values[0] inRect:label font:font context:context];
        }
    }
    _renderedAppearance = [self currentFunnelAppearance];
}

/// 按阶段显示原始值，第一阶段没有有效分母时省略百分比。
- (void)drawStage:(NSUInteger)index value:(double)value firstValue:(double)first inRect:(CGRect)rect
             font:(UIFont *)font context:(CGContextRef)context {
    NSString *label = index < _renderedLabels.count ? _renderedLabels[index] : [@(index + 1) stringValue];
    NSString *number = isfinite(value) ? [NSString stringWithFormat:@"%.5g", value] : @"—";
    double percent = first > 0 ? value / first * 100 : NAN;
    if (_showsConversion && isfinite(percent)) number = [number stringByAppendingFormat:@" · %.3g%%", percent];
    CGFloat height = ceil(font.lineHeight);
    if (rect.size.height >= 2 * height) {
        CGFloat y = CGRectGetMidY(rect) - height;
        [self drawText:label context:context atPoint:CGRectMake(rect.origin.x, y, rect.size.width, height)
             WithColor:self.xAndYLineColor font:font];
        [self drawText:number context:context atPoint:CGRectMake(rect.origin.x, y + height, rect.size.width, height)
             WithColor:self.xAndYLineColor font:font];
    } else {
        NSString *text = [NSString stringWithFormat:@"%@ %@", label, number];
        [self drawText:text context:context atPoint:CGRectMake(rect.origin.x, CGRectGetMidY(rect) - height / 2, rect.size.width, height)
             WithColor:self.xAndYLineColor font:font];
    }
}

/// 阶段行与画布共享划分，读数沿用本次提交的值和名称。
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point {
    NSUInteger index = JHChartSlotAtPoint(point, JHChartInsetPlot(self.bounds, self.contentInsets),
                                          _renderedValues.length / sizeof(double), YES);
    const double *values = _renderedValues.bytes;
    if (index == NSNotFound || !isfinite(values[index])) return nil;
    NSMutableDictionary *readings = [@{@"Value":@(values[index])} mutableCopy];
    double conversion = values[0] > 0 ? (values[index] / values[0]) * 100 : NAN;
    if (isfinite(conversion)) readings[@"Conversion %"] = @(conversion);
    NSString *title = index < _renderedLabels.count ? _renderedLabels[index] : [@(index + 1) stringValue];
    return [[JHChartDataSelection alloc] initWithIndex:index secondaryIndex:NSNotFound title:title readings:readings];
}

@end
