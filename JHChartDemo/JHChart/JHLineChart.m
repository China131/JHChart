//
//  JHLineChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/4/10.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHLineChart.h"
#define kXandYSpaceForSuperView 20.0

@interface JHLineChart ()

@property (assign, nonatomic)   CGFloat  xLength;
@property (assign , nonatomic)  CGFloat  yLength;
@property (assign , nonatomic)  CGFloat  perXLen ;
@property (nonatomic,strong)    NSMutableArray * drawDataArr;
@property (nonatomic, copy) NSArray *xLabels;
@property (nonatomic, copy) NSArray *displaySeries;
@property (nonatomic) NSUInteger firstDataIndex;
@property (nonatomic) NSUInteger leftXCount;
@property (nonatomic) NSUInteger renderGeneration;
@property (nonatomic) BOOL customYScale;
@property (assign , nonatomic) BOOL  isEndAnimation ;
@property (nonatomic,strong) NSMutableArray * layerArr;
@end

@implementation JHLineChart



/// 默认构造入口与 Demo 的构造方法使用相同的绘制设置。
- (instancetype)initWithFrame:(CGRect)frame {
    return [self initWithFrame:frame andLineChartType:JHChartLineEveryValueForEveryX];
}

/// 设置指定折线类型和初始绘图状态。
- (instancetype)initWithFrame:(CGRect)frame andLineChartType:(JHLineChartType)lineChartType {
    if ((self = [super initWithFrame:frame])) {
        [self configureLineDefaults];
        _lineType = lineChartType;
    }
    return self;
}

/// 从 Storyboard 或归档加载时也初始化颜色、刻度和图层缓存。
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self configureLineDefaults];
    return self;
}

/// 为折线图设置默认刻度、颜色和绘制选项。
- (void)configureLineDefaults {
    self.backgroundColor = UIColor.whiteColor;
    _lineWidth = 0.5;
    _yLineDataArr = @[@"1",@"2",@"3",@"4",@"5",@"6",@"7"];
    _xLineDataArr = @[@"0",@"1",@"2",@"3",@"4",@"5",@"6",@"7"];
    _xDescriptionAngle = M_PI_2 / 15;
    _xDescMaxWidth = 20;
    _pointNumberColorArr = @[UIColor.redColor];
    _positionLineColorArr = @[UIColor.darkGrayColor];
    _pointColorArr = @[UIColor.orangeColor];
    _xAndYNumberColor = UIColor.darkGrayColor;
    _valueLineColorArr = @[UIColor.redColor];
    _layerArr = [NSMutableArray array];
    _hasPoint = YES;
    _showYLine = YES;
    _yGridLinesDashed = YES;
    _referenceLineColor = UIColor.redColor;
    _showValueLeadingLine = YES;
    _valueFontSize = 8;
    _showPointDescription = YES;
    [self configChartXAndYLength];
    [self configChartOrigin];
}

/**
 *  清除图标内容
 */
- (void)clear {
    _valueArr = nil;
    _valueBaseRightYLineArray = nil;
    [self removePlottedSeries];
}

/// 使旧动画完成回调失效，仅移除本组件创建的图层。
- (void)removePlottedSeries {
    _renderGeneration++;
    _isEndAnimation = NO;
    for (CALayer *layer in _layerArr) {
        [layer removeAllAnimations];
        [layer removeFromSuperlayer];
    }
    [_layerArr removeAllObjects];
    _drawDataArr = nil;
    _displaySeries = nil;
    [self setNeedsDisplay];
}

/// 判断 X 轴是否横跨原点。
- (BOOL)hasNegativeX {
    return _lineChartQuadrantType == JHLineChartQuadrantTypeFirstAndSecondQuardrant ||
           _lineChartQuadrantType == JHLineChartQuadrantTypeAllQuardrant;
}

/// 判断 Y 轴是否包含负刻度。
- (BOOL)hasNegativeY {
    return _lineChartQuadrantType == JHLineChartQuadrantTypeFirstAndFouthQuardrant ||
           _lineChartQuadrantType == JHLineChartQuadrantTypeAllQuardrant;
}

/// 双 Y 轴目前仅用于第一象限。
- (BOOL)hasRightAxis {
    return _showDoubleYLevelLine && _lineChartQuadrantType == JHLineChartQuadrantTypeFirstQuardrant;
}

/// 单点落在原点，跨原点时左右分别按对应刻度数均分。
- (CGFloat)xForIndex:(NSUInteger)index {
    if (![self hasNegativeX]) return self.chartOrigin.x + index * _perXLen;
    CGFloat span = MAX(0, _xLength / 2 - kXandYSpaceForSuperView);
    if (index < _leftXCount) {
        return self.chartOrigin.x - span * (_leftXCount - index) / _leftXCount;
    }
    NSUInteger rightCount = _xLabels.count - _leftXCount;
    return self.chartOrigin.x + (rightCount > 1 ? span * (index - _leftXCount) / (rightCount - 1) : 0);
}

/// 切换象限后重算原点和自动刻度。
-(void)setLineChartQuadrantType:(JHLineChartQuadrantType)lineChartQuadrantType{
    
    _lineChartQuadrantType = lineChartQuadrantType;
    [self updateYScale];
    [self configChartOrigin];
    
}



/**
 *  获取X与Y轴的长度
 */
- (void)configChartXAndYLength{
    _xLength = CGRectGetWidth(self.frame)-self.contentInsets.left-self.contentInsets.right;
    _yLength = CGRectGetHeight(self.frame)-self.contentInsets.top-self.contentInsets.bottom;
}


/**
 *  重写ValueArr的setter方法 赋值时改变Y轴刻度大小
 *
 */
-(void)setValueArr:(NSArray *)valueArr{
    
    _valueArr = valueArr;
    
    [self updateYScale];
    
    
}


/// 自动刻度单正向轴可以使用非零起点，手动刻度与双轴沿用既有规则。
- (double)scaleMinimum {
    return !_customYScale && ![self hasNegativeY] && ![self hasRightAxis] && isfinite(_minimumYValue)
        ? MAX(0, _minimumYValue) : 0;
}

/**
 *  更新Y轴的刻度大小
 */
- (void)updateYScale {
    if (_customYScale) return;
    BOOL signedAxis = [self hasNegativeY];
    double minimum = [self scaleMinimum];
    double maximum = minimum;
    double reference = _referenceLineValue.doubleValue;
    if (_referenceLineValue && isfinite(reference)) maximum = MAX(maximum, signedAxis ? fabs(reference) : reference);
    for (NSArray *series in _valueArr) {
        for (id value in series) {
            double number = [value doubleValue];
            if (isfinite(number)) maximum = MAX(maximum, signedAxis ? fabs(number) : number);
        }
    }
    double rounded = ceil(maximum / 5) * 5;
    double step = 1;
    NSUInteger count = 5;
    if (rounded > 100) {
        step = floor(rounded / 10);
        count = 11;
    } else if (rounded > 10) {
        step = (signedAxis || rounded <= 50) ? 5 : 10;
        count = (NSUInteger)ceil(rounded / step);
        if (!signedAxis && rounded <= 50) count++;
    } else if (rounded > 5) {
        step = 2;
    }
    if (_yGridLineCount > 0 || minimum > 0) {
        count = _yGridLineCount > 0 ? MIN(100, _yGridLineCount) : 5;
        double required = (maximum - minimum) / count;
        step = required > 0 && required < 1 ? required : MAX(1, ceil(required));
    }
    NSMutableArray *upper = [NSMutableArray array];
    if (minimum > 0) [upper addObject:[@(minimum) stringValue]];
    NSMutableArray *lower = [NSMutableArray array];
    for (NSUInteger i = 1; i <= count; i++) {
        [upper addObject:[@(minimum + step * i) stringValue]];
        if (signedAxis) [lower addObject:[@(-step * i) stringValue]];
    }
    if (signedAxis) {
        _yLineDataArr = @[upper, lower];
    } else if ([self hasRightAxis]) {
        double rightMaximum = 0;
        for (NSArray *series in _valueBaseRightYLineArray) {
            for (id value in series) rightMaximum = MAX(rightMaximum, [value doubleValue]);
        }
        double rightStep = MAX(1, ceil(rightMaximum / count));
        for (NSUInteger i = 1; i <= count; i++) [lower addObject:[@(rightStep * i) stringValue]];
        _yLineDataArr = @[upper, lower];
    } else {
        _yLineDataArr = upper;
    }
    [self setNeedsDisplay];
}

/// 显式刻度在数据刷新后仍然有效；传空恢复自动计算。
- (void)setYLineDataArr:(NSArray *)ticks {
    _yLineDataArr = [ticks copy];
    _customYScale = ticks.count > 0;
    if (!_customYScale) [self updateYScale];
    [self setNeedsDisplay];
}

-(void)setContentInsets:(UIEdgeInsets)contentInsets{
    [super setContentInsets:contentInsets];
    [self configChartOrigin];
}

/**
 *  构建折线图原点
 */
- (void)configChartOrigin{
    
    switch (_lineChartQuadrantType) {
        case JHLineChartQuadrantTypeFirstQuardrant:
        {
            self.chartOrigin = CGPointMake(self.contentInsets.left, self.frame.size.height-self.contentInsets.bottom);
        }
            break;
        case JHLineChartQuadrantTypeFirstAndSecondQuardrant:
        {
            self.chartOrigin = CGPointMake(self.contentInsets.left+_xLength/2, CGRectGetHeight(self.frame)-self.contentInsets.bottom);
        }
            break;
        case JHLineChartQuadrantTypeFirstAndFouthQuardrant:
        {
            self.chartOrigin = CGPointMake(self.contentInsets.left, self.contentInsets.top+_yLength/2);
        }
            break;
        case JHLineChartQuadrantTypeAllQuardrant:
        {
             self.chartOrigin = CGPointMake(self.contentInsets.left+_xLength/2, self.contentInsets.top+_yLength/2);
        }
            break;
            
        default:
            break;
    }
    
}




/// 显式零刻度放在原点，正负侧和右轴各自均分可用空间。
- (CGFloat)spacingForTicks:(NSArray *)ticks {
    if (!ticks.count) return 0;
    NSUInteger intervals = ticks.count - ([ticks.firstObject doubleValue] == [self scaleMinimum] ? 1 : 0);
    CGFloat length = [self hasNegativeY] ? _yLength / 2 : _yLength;
    return intervals ? MAX(0, length - kXandYSpaceForSuperView) / intervals : 0;
}

/// 绘制一侧的纵轴刻度。双轴即使没有网格也保留右侧短刻线。
- (void)drawYTicks:(NSArray *)ticks right:(BOOL)right descending:(BOOL)descending context:(CGContextRef)context {
    CGFloat x = right ? self.contentInsets.left + _xLength : self.chartOrigin.x;
    CGFloat spacing = [self spacingForTicks:ticks];
    CGFloat offset = [ticks.firstObject doubleValue] == [self scaleMinimum] ? 0 : 1;
    for (NSUInteger i = 0; i < ticks.count; i++) {
        CGFloat y = self.chartOrigin.y + (descending ? 1 : -1) * (i + offset) * spacing;
        CGPoint point = CGPointMake(x, y);
        if (_showYLevelLine && !right) {
            if (i + offset > 0) {
                [self drawLineWithContext:context andStarPoint:CGPointMake(self.contentInsets.left, y)
                     andEndPoint:CGPointMake(self.contentInsets.left + _xLength, y) andIsDottedLine:_yGridLinesDashed andColor:self.xAndYLineColor];
            }
        } else {
            [self drawLineWithContext:context andStarPoint:point andEndPoint:CGPointMake(x + (right ? -3 : 3), y)
                     andIsDottedLine:NO andColor:self.xAndYLineColor];
        }
        NSString *text = [ticks[i] description];
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.yDescTextFontSize aimString:text];
        [self drawText:text andContext:context atPoint:CGPointMake(right ? x + 3 : x - size.width - 3, y - size.height / 2)
             WithColor:_xAndYNumberColor andFontSize:self.yDescTextFontSize];
    }
}

/// 获取一侧的刻度；不完整的双轴配置留空，等待调用方补齐。
- (NSArray *)ticksForSide:(NSUInteger)side {
    if (![self hasRightAxis] && ![self hasNegativeY]) {
        return [_yLineDataArr.firstObject isKindOfClass:NSArray.class] ? _yLineDataArr.firstObject : _yLineDataArr;
    }
    if (_yLineDataArr.count != 2 || ![_yLineDataArr[side] isKindOfClass:NSArray.class]) return @[];
    return _yLineDataArr[side];
}

/// 直接在绘图上下文绘制旋转文字，重复刷新不会创建额外的 UILabel。
- (CGFloat)drawXLabel:(NSString *)text atPoint:(CGPoint)point afterX:(CGFloat)previousEnd context:(CGContextRef)context {
    if (_showXDescVertical) {
        CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(_xDescMaxWidth, CGFLOAT_MAX)
                                           textFont:self.xDescTextFontSize aimString:text];
        CGFloat halfWidth = (fabs(cos(_xDescriptionAngle)) * size.width + fabs(sin(_xDescriptionAngle)) * size.height) / 2;
        if (point.x - halfWidth < previousEnd) return previousEnd;
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, point.x, point.y + 2 + size.height / 2);
        CGContextRotateCTM(context, _xDescriptionAngle);
        [self drawText:text context:context atPoint:CGRectMake(-size.width / 2, -size.height / 2, ceil(size.width), ceil(size.height))
             WithColor:_xAndYNumberColor font:[UIFont systemFontOfSize:self.xDescTextFontSize]];
        CGContextRestoreGState(context);
        return point.x + halfWidth + 2;
    } else {
        CGSize size = [self sizeOfStringWithMaxSize:XORYLINEMAXSIZE textFont:self.xDescTextFontSize aimString:text];
        [self drawLineWithContext:context andStarPoint:point andEndPoint:CGPointMake(point.x, point.y - 3)
                 andIsDottedLine:NO andColor:self.xAndYLineColor];
        if (point.x - size.width / 2 < previousEnd) return previousEnd;
        [self drawText:text andContext:context atPoint:CGPointMake(point.x - size.width / 2, point.y + 2)
             WithColor:_xAndYNumberColor andFontSize:self.xDescTextFontSize];
        return point.x + size.width / 2 + 2;
    }
}

/// 绘制坐标轴、刻度及当前绘制轮次的点说明。
- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat left = self.contentInsets.left, top = self.contentInsets.top, right = left + _xLength;
    [self drawLineWithContext:context andStarPoint:CGPointMake(left, self.chartOrigin.y) andEndPoint:CGPointMake(right, self.chartOrigin.y)
             andIsDottedLine:NO andColor:self.xAndYLineColor];
    if (_showYLine) {
        [self drawLineWithContext:context andStarPoint:CGPointMake(self.chartOrigin.x, top + _yLength)
             andEndPoint:CGPointMake(self.chartOrigin.x, top) andIsDottedLine:NO andColor:self.xAndYLineColor];
    }
    if ([self hasRightAxis]) {
        [self drawLineWithContext:context andStarPoint:CGPointMake(right, self.chartOrigin.y)
             andEndPoint:CGPointMake(right, top) andIsDottedLine:NO andColor:self.xAndYLineColor];
    }
    CGFloat labelEnd = -CGFLOAT_MAX;
    for (NSUInteger i = 0; i < _xLabels.count; i++) {
        labelEnd = [self drawXLabel:[_xLabels[i] description] atPoint:CGPointMake([self xForIndex:i], self.chartOrigin.y) afterX:labelEnd context:context];
    }
    [self drawYTicks:[self ticksForSide:0] right:NO descending:NO context:context];
    if ([self hasRightAxis] || [self hasNegativeY]) {
        [self drawYTicks:[self ticksForSide:1] right:[self hasRightAxis] descending:[self hasNegativeY] context:context];
    }
    [self drawReferenceLineInContext:context];
    if (_topDescription.length && top > 0) {
        [self drawText:_topDescription context:context atPoint:CGRectMake(left, 0, MAX(0, _xLength), top)
             WithColor:_xAndYNumberColor font:[UIFont systemFontOfSize:self.xDescTextFontSize]];
    }
    if (_isEndAnimation) [self drawPositionLineWithContext:context];
}

/// 参考线与数据点使用同一个坐标变换，超出显式刻度范围时不绘制。
- (void)drawReferenceLineInContext:(CGContextRef)context {
    double value = _referenceLineValue.doubleValue;
    if (!_referenceLineValue || !isfinite(value) || (value < [self scaleMinimum] && ![self hasNegativeY])) return;
    BOOL negative = [self hasNegativeY] && value < 0;
    if (value < 0 && !negative) return;
    NSArray *ticks = [self ticksForSide:negative ? 1 : 0];
    if (!ticks.count || fabs(value) > fabs([ticks.lastObject doubleValue])) return;
    CGFloat y = self.chartOrigin.y - [self heightForValue:value ticks:ticks];
    CGFloat left = self.contentInsets.left, right = left + _xLength;
    UIColor *color = _referenceLineColor ?: UIColor.redColor;
    [self drawLineWithContext:context andStarPoint:CGPointMake(left, y)
                  andEndPoint:CGPointMake(right, y) andIsDottedLine:YES andColor:color];
    if (_referenceLineTitle.length) {
        CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(MAX(0, _xLength), 30)
                                       textFont:_valueFontSize aimString:_referenceLineTitle];
        [self drawText:_referenceLineTitle andContext:context atPoint:CGPointMake(right - ceil(size.width), MAX(0, y - size.height - 2))
             WithColor:color andFontSize:_valueFontSize];
    }
}

/// 在相邻刻度间插值，同时支持自定义的非等差刻度。
- (CGFloat)heightForValue:(double)value ticks:(NSArray *)ticks {
    double minimum = [self scaleMinimum];
    double magnitude = minimum > 0 ? MAX(minimum, value) : fabs(value);
    double previous = minimum;
    NSUInteger first = [ticks.firstObject doubleValue] == minimum ? 1 : 0;
    CGFloat spacing = [self spacingForTicks:ticks];
    for (NSUInteger i = first; i < ticks.count; i++) {
        double next = fabs([ticks[i] doubleValue]);
        if (next <= previous) return 0;
        if (magnitude <= next || i + 1 == ticks.count) {
            CGFloat height = (i - first + (magnitude - previous) / (next - previous)) * spacing;
            return value < 0 ? -height : height;
        }
        previous = next;
    }
    return 0;
}

/// 用本次数据生成与标签一一对应的点，兼容部分月份尚无数据的情况。
- (void)configValueDataArray {
    _leftXCount = 0;
    if ([self hasNegativeX]) {
        if (_xLineDataArr.count == 2 && [_xLineDataArr[0] isKindOfClass:NSArray.class] &&
            [_xLineDataArr[1] isKindOfClass:NSArray.class]) {
            _leftXCount = [_xLineDataArr[0] count];
            _xLabels = [_xLineDataArr[0] arrayByAddingObjectsFromArray:_xLineDataArr[1]];
        } else {
            _xLabels = @[];
        }
    } else {
        _xLabels = [_xLineDataArr copy];
    }
    _perXLen = _xLabels.count > 1 ? MAX(0, _xLength - kXandYSpaceForSuperView) / (_xLabels.count - 1) : 0;
    NSArray *upper = [self ticksForSide:0];
    NSArray *other = ([self hasRightAxis] || [self hasNegativeY]) ? [self ticksForSide:1] : upper;
    _firstDataIndex = [self hasNegativeX] ? 0 : MAX(0, _drawPathFromXIndex);
    NSMutableArray *seriesSnapshot = [NSMutableArray array];
    for (NSArray *series in _valueArr) [seriesSnapshot addObject:[series copy]];
    if ([self hasRightAxis]) {
        for (NSArray *series in _valueBaseRightYLineArray) [seriesSnapshot addObject:[series copy]];
    }
    _displaySeries = seriesSnapshot;
    _drawDataArr = [NSMutableArray array];
    for (NSUInteger m = 0; m < _displaySeries.count; m++) {
        NSArray *series = _displaySeries[m];
        NSMutableArray *points = [NSMutableArray array];
        for (NSUInteger i = _firstDataIndex; i < MIN(series.count, _xLabels.count); i++) {
            double value = [series[i] doubleValue];
            NSArray *ticks = (m >= _valueArr.count || ([self hasNegativeY] && value < 0)) ? other : upper;
            CGPoint p = CGPointMake([self xForIndex:i], self.chartOrigin.y - [self heightForValue:value ticks:ticks]);
            [points addObject:[NSValue valueWithCGPoint:p]];
        }
        [_drawDataArr addObject:points];
    }
}

/// 启动本轮绘制，静态模式立即展示最终结果。
- (void)showAnimation {
    [self removePlottedSeries];
    [self configChartXAndYLength];
    [self configChartOrigin];
    if (!_customYScale) [self updateYScale];
    [self configValueDataArray];
    NSUInteger generation = _renderGeneration;
    [CATransaction begin];
    if (self.animationDuration > 0) {
        __weak typeof(self) weakSelf = self;
        [CATransaction setCompletionBlock:^{
            if (weakSelf.renderGeneration == generation) [weakSelf drawPoint];
        }];
    }
    for (NSUInteger i = 0; i < _drawDataArr.count; i++) [self drawPathWithDataArr:_drawDataArr[i] andIndex:i];
    [CATransaction commit];
    if (self.animationDuration <= 0) [self drawPoint];
    [self setNeedsDisplay];
}

/// 从同一条折线路径生成描边和封闭填充，避免两条路径的点发生偏差。
- (void)drawPathWithDataArr:(NSArray<NSValue *> *)points andIndex:(NSUInteger)index {
    if (points.count == 0) return;
    CGPoint previous = points.firstObject.CGPointValue;
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:previous];
    for (NSUInteger i = 1; i < points.count; i++) {
        CGPoint p = points[i].CGPointValue;
        if (_pathCurve) {
            CGFloat x = (p.x + previous.x) / 2;
            [path addCurveToPoint:p controlPoint1:CGPointMake(x, previous.y) controlPoint2:CGPointMake(x, p.y)];
        } else {
            [path addLineToPoint:p];
        }
        previous = p;
    }
    if (_contentFill) {
        UIBezierPath *area = [path copy];
        [area addLineToPoint:CGPointMake(previous.x, self.chartOrigin.y)];
        [area addLineToPoint:CGPointMake(points.firstObject.CGPointValue.x, self.chartOrigin.y)];
        [area closePath];
        CAShapeLayer *fill = [CAShapeLayer layer];
        fill.path = area.CGPath;
        UIColor *color = index < _contentFillColorArr.count ? _contentFillColorArr[index] : UIColor.lightGrayColor;
        fill.fillColor = color.CGColor;
        if (self.animationDuration > 0) {
            CABasicAnimation *delay = [CABasicAnimation animationWithKeyPath:@"opacity"];
            delay.fromValue = @0;
            delay.toValue = @0;
            delay.duration = self.animationDuration;
            [fill addAnimation:delay forKey:@"waitForStroke"];
        }
        [self.layer addSublayer:fill];
        [_layerArr addObject:fill];
    }
    CAShapeLayer *stroke = [CAShapeLayer layer];
    stroke.path = path.CGPath;
    stroke.fillColor = UIColor.clearColor.CGColor;
    UIColor *color = index < _valueLineColorArr.count ? _valueLineColorArr[index] : UIColor.orangeColor;
    stroke.strokeColor = color.CGColor;
    stroke.lineWidth = _animationPathWidth > 0 ? _animationPathWidth : 2;
    if (self.animationDuration > 0) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = self.animationDuration;
        [stroke addAnimation:animation forKey:@"strokeEnd"];
    }
    [self.layer addSublayer:stroke];
    [_layerArr addObject:stroke];
}

/// 本轮动画完成时一次性放置全部顶点。
- (void)drawPoint {
    _isEndAnimation = YES;
    for (NSUInteger i = 0; _hasPoint && i < _drawDataArr.count; i++) {
        UIColor *color = i < _pointColorArr.count ? _pointColorArr[i] : UIColor.orangeColor;
        for (NSValue *value in _drawDataArr[i]) {
            CAShapeLayer *marker = [CAShapeLayer layer];
            marker.bounds = CGRectMake(0, 0, 5, 5);
            marker.position = value.CGPointValue;
            marker.path = [UIBezierPath bezierPathWithOvalInRect:marker.bounds].CGPath;
            marker.fillColor = color.CGColor;
            [self.layer addSublayer:marker];
            [_layerArr addObject:marker];
        }
    }
    [self setNeedsDisplay];
}

/// 尝试在点的上下两侧放置说明。已经占用的位置留给先绘制的数据系列。
- (CGRect)labelRectForPoint:(CGPoint)point size:(CGSize)size occupied:(NSArray<NSValue *> *)occupied {
    CGRect rect = CGRectMake(point.x - size.width / 2, point.y - size.height - 3, size.width, size.height);
    for (NSUInteger attempt = 0; attempt < 2; attempt++) {
        BOOL intersects = NO;
        for (NSValue *value in occupied) {
            if (CGRectIntersectsRect(rect, value.CGRectValue)) {
                intersects = YES;
                break;
            }
        }
        if (!intersects) return rect;
        rect.origin.y = point.y + 3;
    }
    return CGRectNull;
}

/// 按原始下标绘制引导线及数据说明；后续重绘沿用同一轮数据。
- (void)drawPositionLineWithContext:(CGContextRef)context {
    NSMutableArray *occupied = [NSMutableArray array];
    for (NSUInteger m = 0; m < _drawDataArr.count; m++) {
        NSArray *points = _drawDataArr[m];
        for (NSUInteger i = 0; i < points.count; i++) {
            CGPoint p = [points[i] CGPointValue];
            if (_showValueLeadingLine) {
                UIColor *color = m < _positionLineColorArr.count ? _positionLineColorArr[m] : UIColor.orangeColor;
                [self drawLineWithContext:context andStarPoint:CGPointMake(self.chartOrigin.x, p.y) andEndPoint:p andIsDottedLine:YES andColor:color];
                [self drawLineWithContext:context andStarPoint:CGPointMake(p.x, self.chartOrigin.y) andEndPoint:p andIsDottedLine:YES andColor:color];
            }
            if (_showPointDescription) {
                NSUInteger index = _firstDataIndex + i;
                NSString *label = [NSString stringWithFormat:@"(%@,%@)", _xLabels[index], _displaySeries[m][index]];
                CGSize size = [self sizeOfStringWithMaxSize:CGSizeMake(100, 25) textFont:_valueFontSize aimString:label];
                UIColor *color = m < _pointNumberColorArr.count ? _pointNumberColorArr[m] : UIColor.orangeColor;
                CGRect rect = [self labelRectForPoint:p size:size occupied:occupied];
                if (CGRectIsNull(rect)) continue;
                [occupied addObject:[NSValue valueWithCGRect:rect]];
                [self drawText:label andContext:context atPoint:rect.origin
                     WithColor:color andFontSize:_valueFontSize];
            }
        }
    }
}
@end
