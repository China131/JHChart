//
//  JHChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/4/10.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHChartAccessibilityInternal.h"
#import "JHChartRenderingInternal.h"

typedef struct {
    NSUInteger indexPlusOne;
    CGFloat x;
} JHHorizontalTick;

/// 优先居中显示刻度文字，在视图边缘调整起点以免末字符被裁切。
static CGFloat JHAxisLabelLeft(CGFloat center, CGFloat width, CGRect bounds) {
    return MAX(CGRectGetMinX(bounds), MIN(center - width / 2, CGRectGetMaxX(bounds) - width));
}

static NSString * const JHChartAppearanceAnimation = @"JHChart.appearance";

@implementation JHChartDataSelection

/// 保存业务索引及原始读数，外部回调可长期持有结果。
- (instancetype)initWithIndex:(NSUInteger)index secondaryIndex:(NSUInteger)secondaryIndex
                         title:(NSString *)title readings:(NSDictionary<NSString *,NSNumber *> *)readings {
    if ((self = [super init])) {
        _index = index;
        _secondaryIndex = secondaryIndex;
        _title = [title copy];
        _readings = [readings copy];
    }
    return self;
}
@end

@interface JHChart() <AXChart>
@property (nonatomic, strong) AXChartDescriptor *generatedChartDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0));
@property (nonatomic, strong) UITapGestureRecognizer *inspectionTap;
@property (nonatomic, strong) UILongPressGestureRecognizer *inspectionPress;
@property (nonatomic, strong) JHChartDataSelection *selectedData;
@property (nonatomic, strong) UILabel *inspectionLabel;
@property (nonatomic) CGRect inspectionBounds;
@property (nonatomic) BOOL presentationPending;



@end
@implementation JHChart

@synthesize accessibilityChartDescriptor = _accessibilityChartDescriptor;

/// 为程序创建的图表设置共同的绘图默认值。
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self configureChartDefaults];
    return self;
}

/// 解档后的图表同样具备字体、颜色与边距。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureChartDefaults];
    return self;
}

/// 两种初始化入口共用的绘图配置。
- (void)configureChartDefaults {
    _xDescTextFontSize = _yDescTextFontSize = 8;
    _xAndYLineColor = UIColor.darkGrayColor;
    _contentInsets = UIEdgeInsetsMake(10, 20, 10, 10);
    _chartOrigin = CGPointMake(CGRectGetMinX(self.bounds) + _contentInsets.left, CGRectGetMaxY(self.bounds) - _contentInsets.bottom);
    _animationDuration = 2;
}

/// 按 X 坐标筛选刻线，再为标签分配不重叠的空间。
- (void)drawHorizontalTicks:(NSArray *)ticks
                     origin:(CGPoint)origin
                      width:(CGFloat)width
                 labelOffset:(CGFloat)labelOffset
                   position:(CGFloat (^)(NSUInteger index))position
                    context:(CGContextRef)context {
    if (!ticks.count || !position || !isfinite(width) || !isfinite(origin.x)) return;
    CGFloat spacing = MAX(2, width / 4096);
    NSUInteger count = (NSUInteger)floor(MAX(0, width) / spacing) + 1;
    __attribute__((objc_precise_lifetime)) NSMutableData *slotsData =
        [NSMutableData dataWithLength:count * sizeof(JHHorizontalTick)];
    JHHorizontalTick *slots = slotsData.mutableBytes;
    NSUInteger first = NSNotFound, last = 0;
    JHHorizontalTick rightmost = {0};
    for (NSUInteger i = 0; i < ticks.count; i++) {
        CGFloat x = position(i);
        if (!isfinite(x)) continue;
        NSUInteger slot = (NSUInteger)MIN(count - 1, MAX(0, floor((x - origin.x) / spacing)));
        if (!slots[slot].indexPlusOne || x < slots[slot].x) slots[slot] = (JHHorizontalTick){i + 1, x};
        first = MIN(first, slot);
        if (!rightmost.indexPlusOne || x > rightmost.x) {
            rightmost = (JHHorizontalTick){i + 1, x};
            last = slot;
        }
    }
    if (first == NSNotFound) return;

    CGFloat fontSize = self.xDescTextFontSize;
    CGRect bounds = self.bounds;
    CGFloat lineHeight = ceil([UIFont systemFontOfSize:fontSize].lineHeight);
    CGFloat labelY = MAX(origin.y, MIN(origin.y + labelOffset, CGRectGetMaxY(bounds) - lineHeight));
    CGFloat lastLabelLeft = CGFLOAT_MAX;
    if (first != last) {
        NSString *lastLabel = [ticks[rightmost.indexPlusOne - 1] description];
        CGFloat lastLabelWidth = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:fontSize aimString:lastLabel].width;
        lastLabelLeft = JHAxisLabelLeft(rightmost.x, lastLabelWidth, bounds);
        slots[last] = rightmost;
    }

    UIColor *color = self.xAndYLineColor;
    CGFloat lastTick = -CGFLOAT_MAX, labelEnd = -CGFLOAT_MAX;
    for (NSUInteger i = first; i <= last; i++) {
        JHHorizontalTick tick = slots[i];
        if (!tick.indexPlusOne) continue;
        BOOL endpoint = i == first || i == last;
        NSString *label = nil;
        CGFloat labelLeft = 0, labelRight = 0;
        if (tick.x >= labelEnd && (endpoint || tick.x < lastLabelLeft)) {
            label = [ticks[tick.indexPlusOne - 1] description];
            CGFloat labelWidth = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:fontSize aimString:label].width;
            labelLeft = JHAxisLabelLeft(tick.x, labelWidth, bounds);
            labelRight = labelLeft + labelWidth;
            if (labelLeft < labelEnd || (!endpoint && labelRight + 2 > lastLabelLeft)) label = nil;
        }
        if (endpoint || label || (tick.x - lastTick >= 2 && rightmost.x - tick.x >= 2)) {
            [self drawLineWithContext:context andStarPoint:CGPointMake(tick.x, origin.y)
                          andEndPoint:CGPointMake(tick.x, origin.y - 3) andIsDottedLine:NO andColor:color];
            lastTick = tick.x;
        }
        if (label) {
            [self drawText:label andContext:context atPoint:CGPointMake(labelLeft, labelY)
                 WithColor:color andFontSize:fontSize];
            labelEnd = labelRight + 2;
        }
    }
}

/// 子类提交自己的绘制内容。
- (void)showAnimation {}

/// 取消框架自有的动画和读数，保留调用方的图层与动画。
- (void)clear {
    _presentationPending = NO;
    [self cancelChartAppearanceOnLayer:self.layer];
    [self clearDataSelection];
}

/// 统一尊重 UIKit 的「减弱动态效果」和禁用动画事务。
- (NSTimeInterval)effectiveAnimationDuration {
    return isfinite(_animationDuration) && _animationDuration > 0 && !UIAccessibilityIsReduceMotionEnabled() &&
        UIView.areAnimationsEnabled ? _animationDuration : 0;
}

/// 绘制内容已提交，清空旧命中结果后开始入场。
- (void)presentChartContent:(BOOL)hasContent {
    [self clearDataSelection];
    _presentationPending = hasContent && CGRectIsEmpty(self.bounds) && [self effectiveAnimationDuration] > 0;
    if (hasContent && !_presentationPending) [self animateChartLayer:self.layer];
    else [self cancelChartAppearanceOnLayer:self.layer];
}

/// Auto Layout 在提交数据后才给出尺寸时，保留一次入场动画。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_selectedData && !CGRectEqualToRect(_inspectionBounds, self.bounds)) [self clearDataSelection];
    if (_presentationPending && !CGRectIsEmpty(self.bounds)) {
        _presentationPending = NO;
        [self animateChartLayer:self.layer];
    }
}

/// 只改变表现层的透明度，模型状态和命中坐标保持不变。
- (void)animateChartLayer:(CALayer *)layer {
    NSTimeInterval duration = [self effectiveAnimationDuration];
    [self cancelChartAppearanceOnLayer:layer];
    if (duration <= 0) return;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
    animation.fromValue = @(0.2 * layer.opacity);
    animation.toValue = @(layer.opacity);
    animation.duration = duration;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [layer addAnimation:animation forKey:JHChartAppearanceAnimation];
}

/// 只取消指定图层的框架淡入动画。
- (void)cancelChartAppearanceOnLayer:(CALayer *)layer {
    [layer removeAnimationForKey:JHChartAppearanceAnimation];
}

/// 识别器只在调用方启用通用读数时安装。
- (void)setDataInspectionEnabled:(BOOL)enabled {
    if (enabled == _dataInspectionEnabled) return;
    _dataInspectionEnabled = enabled;
    if (enabled) {
        _inspectionTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(inspectChartData:)];
        _inspectionPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(inspectChartData:)];
        _inspectionTap.cancelsTouchesInView = NO;
        _inspectionPress.cancelsTouchesInView = NO;
        [_inspectionTap requireGestureRecognizerToFail:_inspectionPress];
        [self addGestureRecognizer:_inspectionTap];
        [self addGestureRecognizer:_inspectionPress];
    } else {
        [self removeGestureRecognizer:_inspectionTap];
        [self removeGestureRecognizer:_inspectionPress];
        _inspectionTap = nil;
        _inspectionPress = nil;
        [self clearDataSelection];
    }
}

/// 长按开始或移动时读取数据，普通点击在手势结束后读取。
- (void)inspectChartData:(UIGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateCancelled) {
        [self clearDataSelection];
    } else if (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged ||
               ([gesture isKindOfClass:UITapGestureRecognizer.class] && gesture.state == UIGestureRecognizerStateEnded)) {
        [self selectDataAtPoint:[gesture locationInView:self]];
    }
}

/// 无通用读数的子类可继续提供自己的选择协议。
- (JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point { return nil; }

/// 命中查询和手势共享同一个高亮读数入口。
- (BOOL)selectDataAtPoint:(CGPoint)point {
    JHChartDataSelection *selection = [self dataSelectionAtPoint:point];
    if (!selection) {
        [self clearDataSelection];
        return NO;
    }
    BOOL changed = !_selectedData || _selectedData.index != selection.index ||
        _selectedData.secondaryIndex != selection.secondaryIndex || ![_selectedData.readings isEqualToDictionary:selection.readings];
    _selectedData = selection;
    [self displayDataSelection:selection nearPoint:point];
    if (changed && _dataSelectionHandler) _dataSelectionHandler(self, selection);
    return YES;
}

/// 将祖先视图的裁剪范围映射到图表坐标，包含滚动和缩放后的可见区域。
- (CGRect)visibleReadoutBounds {
    CGRect bounds = self.bounds;
    for (UIView *view = self.superview; view && !CGRectIsEmpty(bounds); view = view.superview) {
        if (view.clipsToBounds) bounds = CGRectIntersection(bounds, [self convertRect:view.bounds fromView:view]);
    }
    return bounds;
}

/// 优先在触点上方展示读数，并把整个读数限制在可见区域内。
- (void)displayDataSelection:(JHChartDataSelection *)selection nearPoint:(CGPoint)point {
    if (!_inspectionLabel) {
        _inspectionLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _inspectionLabel.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.94];
        _inspectionLabel.textColor = UIColor.whiteColor;
        _inspectionLabel.font = [UIFont systemFontOfSize:12];
        _inspectionLabel.textAlignment = NSTextAlignmentCenter;
        _inspectionLabel.numberOfLines = 0;
        _inspectionLabel.userInteractionEnabled = NO;
        _inspectionLabel.accessibilityIdentifier = @"chart-data-readout";
        _inspectionLabel.layer.cornerRadius = 5;
        _inspectionLabel.clipsToBounds = YES;
        [self addSubview:_inspectionLabel];
    }
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    if (selection.title.length) [lines addObject:selection.title];
    for (NSString *key in [selection.readings.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSString *value = [NSString localizedStringWithFormat:@"%.8g", selection.readings[key].doubleValue];
        [lines addObject:[NSString stringWithFormat:@"%@  %@", NSLocalizedString(key, nil), value]];
    }
    _inspectionLabel.text = [lines componentsJoinedByString:@"\n"];
    CGRect visibleBounds = [self visibleReadoutBounds];
    if (CGRectIsEmpty(visibleBounds) || visibleBounds.size.width <= 8 || visibleBounds.size.height <= 8) {
        _inspectionLabel.hidden = YES;
        return;
    }
    CGRect area = CGRectInset(visibleBounds, 4, 4);
    CGSize fitted = [_inspectionLabel sizeThatFits:area.size];
    CGSize size = CGSizeMake(MIN(area.size.width, fitted.width + 16), MIN(area.size.height, fitted.height + 8));
    CGFloat x = MAX(CGRectGetMinX(area), MIN(CGRectGetMaxX(area) - size.width, point.x - size.width / 2));
    CGFloat y = point.y - size.height - 14;
    if (y < CGRectGetMinY(area)) y = point.y + 14;
    y = MAX(CGRectGetMinY(area), MIN(CGRectGetMaxY(area) - size.height, y));
    _inspectionBounds = self.bounds;
    _inspectionLabel.frame = (CGRect){CGPointMake(x, y), size};
    _inspectionLabel.hidden = NO;
}

/// 清除读数，不影响原始数据。
- (void)clearDataSelection {
    _selectedData = nil;
    _inspectionLabel.hidden = YES;
}

/// 通用辅助线的默认线宽，折线图可在绘制坐标轴时提供单独设置。
- (CGFloat)chartStrokeWidth {
    return 0.3;
}

/**
 *  绘制线段
 *
 *  @param context  图形绘制上下文
 *  @param start    起点
 *  @param end      终点
 *  @param isDotted 是否是虚线
 *  @param color    线段颜色
 */
- (void)drawLineWithContext:(CGContextRef )context andStarPoint:(CGPoint )start andEndPoint:(CGPoint)end andIsDottedLine:(BOOL)isDotted andColor:(UIColor *)color{
    
    
    CGContextSaveGState(context);
    CGContextSetLineDash(context, 0, NULL, 0);
    //    移动到点
    CGContextMoveToPoint(context, start.x, start.y);
    //    连接到
    CGContextAddLineToPoint(context, end.x, end.y);
    
    
    CGContextSetLineWidth(context, [self chartStrokeWidth]);
    
    
    [color setStroke];
    
    if (isDotted) {
        CGFloat ss[] = {1.5,2};
        
        CGContextSetLineDash(context, 0, ss, 2);
    }
    CGContextMoveToPoint(context, end.x, end.y);
    
    CGContextDrawPath(context, kCGPathFillStroke);
    CGContextRestoreGState(context);
}


/**
 *  绘制文字
 *
 *  @param text    文字内容
 *  @param context 图形绘制上下文
 *  @param rect    绘制点
 *  @param color   绘制颜色
 */
- (void)drawText:(NSString *)text andContext:(CGContextRef )context atPoint:(CGPoint )rect WithColor:(UIColor *)color andFontSize:(CGFloat)fontSize{


    [[NSString stringWithFormat:@"%@",text] drawAtPoint:rect withAttributes:@{NSFontAttributeName:[UIFont systemFontOfSize:fontSize],NSForegroundColorAttributeName:color}];

    [color setFill];

    CGContextDrawPath(context, kCGPathFill);

}


- (void)drawText:(NSString *)text context:(CGContextRef )context atPoint:(CGRect )rect WithColor:(UIColor *)color font:(UIFont*)font{
    
    
//    [[NSString stringWithFormat:@"%@",text] drawAtPoint:rect withAttributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:color}];
    
    [[NSString stringWithFormat:@"%@",text] drawInRect:rect withAttributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:color}];
    
    [color setFill];

    
    CGContextDrawPath(context, kCGPathFill);
    
}
/**
 *  判断文本宽度
 *
 *  @param text 文本内容
 *
 *  @return 文本宽度
 */
- (CGFloat)getTextWithWhenDrawWithText:(NSString *)text{
    
    CGSize size = [[NSString stringWithFormat:@"%@",text] boundingRectWithSize:CGSizeMake(100, 15) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:7]} context:nil].size;
    
    return size.width;
}


/**
 *  绘制长方形
 *
 *  @param color  填充颜色
 *  @param p      开始点
 *  @param contex 图形上下文
 */
- (void)drawQuartWithColor:(UIColor *)color andBeginPoint:(CGPoint)p andContext:(CGContextRef)contex{
    
    CGContextAddRect(contex, CGRectMake(p.x, p.y, 10, 10));
    [color setFill];
    [color setStroke];
    CGContextDrawPath(contex, kCGPathFillStroke);
    
    
}


- (void)drawPointWithRedius:(CGFloat)redius andColor:(UIColor *)color andPoint:(CGPoint)p andContext:(CGContextRef)contex{
    
    CGContextAddArc(contex, p.x, p.y, redius, 0, M_PI * 2, YES);
    [color setFill];
    CGContextDrawPath(contex, kCGPathFill);
    
}

/**
 *  返回字符串的占用尺寸
 *
 *  @param maxSize   最大尺寸
 *  @param fontSize  字号大小
 *  @param aimString 目标字符串
 *
 *  @return 占用尺寸
 */
- (CGSize)sizeOfStringWithMaxSize:(CGSize)maxSize textFont:(CGFloat)fontSize aimString:(NSString *)aimString{
    
    
    return [[NSString stringWithFormat:@"%@",aimString] boundingRectWithSize:maxSize options:NSStringDrawingUsesFontLeading|NSStringDrawingUsesLineFragmentOrigin|NSStringDrawingTruncatesLastVisibleLine attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:fontSize]} context:nil].size;
    
}

-(void)dealloc{
#if DEBUG
    NSLog(@"%@ has dealloc",NSStringFromClass([self class]));
#endif
}


/// 标题或数据变化后，在无障碍系统下次查询时重建描述。
- (void)invalidateGeneratedDescriptor {
    if (@available(iOS 15.0, macCatalyst 15.0, *)) _generatedChartDescriptor = nil;
}

/// 提交新数据或摘要后将逐项朗读的位置复位到摘要。
- (void)invalidateChartAccessibility {
    [self invalidateGeneratedDescriptor];
    if (self.isAccessibilityElement) self.accessibilityValue = _chartAccessibilitySummary;
}

/// 更新图表标题后使自动生成的音频描述同步刷新。
- (void)setChartTitle:(NSString *)title {
    _chartTitle = [title copy];
    [self invalidateGeneratedDescriptor];
}

/// 新摘要同时供标准朗读和音频图表使用。
- (void)setChartAccessibilitySummary:(NSString *)summary {
    _chartAccessibilitySummary = [summary copy];
    [self invalidateChartAccessibility];
}

/// 替换横轴标题时重新生成轴描述。
- (void)setChartAccessibilityXTitle:(NSString *)title {
    _chartAccessibilityXTitle = [title copy];
    [self invalidateGeneratedDescriptor];
}

/// 替换纵轴标题时重新生成轴描述。
- (void)setChartAccessibilityYTitle:(NSString *)title {
    _chartAccessibilityYTitle = [title copy];
    [self invalidateGeneratedDescriptor];
}

/// 保存系列名字，使后续朗读与图表描述使用同一套名称。
- (void)setChartAccessibilitySeriesNames:(NSArray<NSString *> *)names {
    _chartAccessibilitySeriesNames = [names copy];
    [self invalidateGeneratedDescriptor];
}

/// 优先返回调用方设置的描述。
- (AXChartDescriptor *)accessibilityChartDescriptor {
    if (_accessibilityChartDescriptor) return _accessibilityChartDescriptor;
    if (!_generatedChartDescriptor) _generatedChartDescriptor = [self makeChartAccessibilityDescriptor];
    _generatedChartDescriptor.contentFrame = [self convertRect:UIEdgeInsetsInsetRect(self.bounds, self.contentInsets) toView:self.superview];
    return _generatedChartDescriptor;
}

/// 没有默认数据表示的图表仍可提供自定义描述。
- (AXChartDescriptor *)makeChartAccessibilityDescriptor {
    return nil;
}

/// 优先使用调用方提供的语音系列名。
- (NSString *)accessibilityNameForSeries:(NSUInteger)series {
    return series < _chartAccessibilitySeriesNames.count ? _chartAccessibilitySeriesNames[series] :
        [NSString localizedStringWithFormat:NSLocalizedString(@"Series %lu", nil), (unsigned long)series + 1];
}

/// 为音频图表逐桶保留有序极值，限制大数据集的无障碍对象数。
- (AXChartDescriptor *)descriptorWithXValues:(NSArray *)xValues
                                   direction:(AXChartDescriptorContentDirection)direction
                                 seriesCount:(NSUInteger)seriesCount continuous:(BOOL)continuous
                                     xLabels:(NSString *(^)(NSUInteger index))xLabels
                                      values:(double (^)(NSUInteger series, NSUInteger index))values {
    if (!xValues.count || !seriesCount) return nil;
    id first = xValues.firstObject;
    BOOL dates = [first isKindOfClass:NSDate.class];
    BOOL numeric = dates || [first isKindOfClass:NSNumber.class];
    NSMutableArray<AXDataSeriesDescriptor *> *series = [NSMutableArray array];
    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    double minimum = INFINITY, maximum = -INFINITY;
    NSUInteger bucketSize = MAX((NSUInteger)1, (xValues.count + 255) / 256);
    for (NSUInteger m = 0; m < seriesCount; m++) {
        NSMutableArray<AXDataPoint *> *points = [NSMutableArray array];
        BOOL inGap = NO, hasValue = NO;
        NSUInteger cursor = 0;
        while (cursor < xValues.count) {
            NSUInteger end = MIN(cursor - cursor % bucketSize + bucketSize, xValues.count);
            NSUInteger low = NSNotFound, high = NSNotFound;
            double lowValue = INFINITY, highValue = -INFINITY;
            for (; cursor < end; cursor++) {
                double value = values(m, cursor);
                if (!isfinite(value)) {
                    if (!continuous) continue;
                    // 先输出缺口前的极值，再在下一轮记录断点，避免跨缺口合并。
                    if (low != NSNotFound) break;
                    if (!inGap) {
                        AXDataPointValue *x = [self accessibilityXValue:xValues[cursor] numeric:numeric dates:dates index:cursor];
                        [points addObject:[[AXDataPoint alloc] initWithX:x y:nil]];
                        [used addIndex:cursor];
                    }
                    inGap = YES;
                    continue;
                }
                inGap = NO;
                hasValue = YES;
                if (value < lowValue) { lowValue = value; low = cursor; }
                if (value > highValue) { highValue = value; high = cursor; }
            }
            if (low == NSNotFound) continue;
            minimum = MIN(minimum, lowValue);
            maximum = MAX(maximum, highValue);
            NSUInteger indexes[] = {MIN(low, high), MAX(low, high)};
            for (NSUInteger j = 0; j < (low == high ? 1 : 2); j++) {
                NSUInteger i = indexes[j];
                AXDataPointValue *xValue = [self accessibilityXValue:xValues[i] numeric:numeric dates:dates index:i];
                AXDataPointValue *yValue = [AXDataPointValue valueWithNumber:values(m, i)];
                [points addObject:[[AXDataPoint alloc] initWithX:xValue y:yValue additionalValues:nil label:xLabels(i)]];
                [used addIndex:i];
            }
        }
        if (hasValue) {
            NSString *name = [self accessibilityNameForSeries:m];
            [series addObject:[[AXDataSeriesDescriptor alloc] initWithName:name isContinuous:continuous dataPoints:points]];
        }
    }
    if (!series.count || !isfinite(minimum)) return nil;
    NSString *xTitle = _chartAccessibilityXTitle ?: NSLocalizedString(@"X axis", nil);
    id<AXDataAxisDescriptor> xAxis;
    if (numeric) {
        double a = [self accessibilityXValue:first numeric:YES dates:dates index:0].number;
        double b = [self accessibilityXValue:xValues.lastObject numeric:YES dates:dates index:xValues.count - 1].number;
        xAxis = [[AXNumericDataAxisDescriptor alloc] initWithTitle:xTitle lowerBound:MIN(a,b) upperBound:MAX(a,b)
                                                 gridlinePositions:nil valueDescriptionProvider:^NSString *(double value) {
            if (dates) return [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:value]
                                                              dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
            return [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
        }];
    } else {
        NSMutableOrderedSet *labels = [NSMutableOrderedSet orderedSet];
        [used enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
            [labels addObject:[xValues[index] description]];
        }];
        xAxis = [[AXCategoricalDataAxisDescriptor alloc] initWithTitle:xTitle categoryOrder:labels.array];
    }
    AXNumericDataAxisDescriptor *yAxis = [[AXNumericDataAxisDescriptor alloc]
        initWithTitle:_chartAccessibilityYTitle ?: NSLocalizedString(@"Values", nil)
        lowerBound:minimum upperBound:maximum gridlinePositions:nil valueDescriptionProvider:^NSString *(double value) {
            return [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
        }];
    AXChartDescriptor *descriptor = [[AXChartDescriptor alloc] initWithTitle:self.chartTitle ?: self.accessibilityLabel
        summary:_chartAccessibilitySummary xAxisDescriptor:xAxis yAxisDescriptor:yAxis series:series];
    descriptor.contentDirection = direction;
    return descriptor;
}

/// 按坐标轴类型转换单个无障碍采样坐标。
- (AXDataPointValue *)accessibilityXValue:(id)value numeric:(BOOL)numeric dates:(BOOL)dates index:(NSUInteger)index
    API_AVAILABLE(ios(15.0), macCatalyst(15.0)) {
    if (!numeric) return [AXDataPointValue valueWithCategory:[value description]];
    double coordinate = dates ? [value timeIntervalSinceReferenceDate] : [value doubleValue];
    return [AXDataPointValue valueWithNumber:isfinite(coordinate) ? coordinate : index];
}
@end
