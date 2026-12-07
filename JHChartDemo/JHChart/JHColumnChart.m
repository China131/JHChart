//
//  JHColumnChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/5/10.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHColumnChart.h"
#import "JHIndexPath.h"
#import "JHColumnItem.h"

static const NSUInteger JHColumnViewportThreshold = 64;
static const NSUInteger JHColumnsPerTile = 16;

typedef void (^JHColumnTileRenderer)(JHColumnChart *, UIView *, NSRange, BOOL);

@interface JHColumnTile : NSObject
@property (nonatomic) CGFloat start;
@property (nonatomic) CGFloat end;
@property (nonatomic) NSRange range;
@property (nonatomic, copy) JHColumnTileRenderer render;
@end

@implementation JHColumnTile
@end

@interface JHColumnItem (HorizontalLayout)
- (instancetype)initWithHorizontalFrame:(CGRect)frame originX:(CGFloat)originX scale:(CGFloat)scale
                                  values:(id)values colors:(id)colors;
@end

@interface JHColumnChart ()<JHColumnItemActionDelegate, UIScrollViewDelegate>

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
@property (nonatomic) BOOL hasRendered;
@property (nonatomic) BOOL renderedHorizontally;
@property (nonatomic, strong) NSMutableArray<JHColumnTile *> *tiles;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, UIView *> *visibleTiles;
@property (nonatomic) NSRange mountedRange;
@end

@implementation JHColumnChart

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
    NSUInteger index = singleColumnGroups && _columnBGcolorsArr.count == _valueArr.count ? group : row;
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
- (void)updateScale {
    CGFloat maximum = 0;
    for (NSArray *group in _valueArr) {
        for (id column in group) maximum = MAX(maximum, [self totalForColumn:column]);
    }
    if (_isShowLineChart) {
        for (id value in _lineValueArray) maximum = MAX(maximum, [value doubleValue]);
    }
    _maxHeight = (maximum < 5 ? 5 : MAX(10, maximum)) + 4;
    CGFloat labelSpace = MAX(30, ceil([UIFont systemFontOfSize:self.yDescTextFontSize].lineHeight) + 5);
    _perHeight = MAX(0, CGRectGetHeight(self.bounds) - labelSpace - _originSize.y - self.contentInsets.top) / _maxHeight;
}

/// 绘制本次数据，空结果清除上一轮所有柱、标签和折线。
- (void)showAnimation {
    [self renderChartAnimated:self.animationDuration > 0];
}

/// 在 Auto Layout 确定尺寸后重新投影柱体。横条单独改变高度时只需调整视口。
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_hasRendered || CGRectEqualToRect(_BGScrollView.frame, self.bounds)) return;
    if (_renderedHorizontally != (_orientation == JHColumnChartOrientationHorizontal)) return;
    if (_renderedHorizontally && CGRectGetWidth(_BGScrollView.frame) == CGRectGetWidth(self.bounds)) {
        _BGScrollView.frame = self.bounds;
        [self updateVisibleTilesAnimated:NO];
    } else {
        [self renderChartAnimated:NO];
    }
}

/// 首次展示可以带动画，尺寸变化时立即应用新的坐标。
- (void)renderChartAnimated:(BOOL)animated {
    [self clear];
    NSUInteger count = 0;
    BOOL singleColumnGroups = YES;
    for (NSArray *group in _valueArr) {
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
        _tiles = [NSMutableArray array];
        _visibleTiles = [NSMutableDictionary dictionary];
    }
    if (_renderedHorizontally) {
        [self drawHorizontalBarsWithCount:count singleColumnGroups:singleColumnGroups animated:animated];
        return;
    }
    [self updateScale];
    _maxWidth = _originSize.x + _drawFromOriginX + count * _columnWidth + (_valueArr.count + 1) * _typeSpace;
    self.BGScrollView.contentSize = CGSizeMake(_maxWidth, 0);

    if (_needXandYLine) {
        
        CAShapeLayer *layer = [CAShapeLayer layer];
        
        [self.layerArr addObject:layer];
        
        UIBezierPath *bezier = [UIBezierPath bezierPath];
        
        if (self.isShowYLine) {
            [bezier moveToPoint:CGPointMake(self.originSize.x, CGRectGetHeight(self.frame) - self.originSize.y)];
             [bezier addLineToPoint:P_M(self.originSize.x, 20)];
        }
        
        [bezier moveToPoint:CGPointMake(self.originSize.x, CGRectGetHeight(self.frame) - self.originSize.y)];
    
        [bezier addLineToPoint:P_M(_maxWidth , CGRectGetHeight(self.frame) - self.originSize.y)];
        
        
        layer.path = bezier.CGPath;
        
        layer.strokeColor = (_colorForXYLine==nil?([UIColor blackColor].CGColor):_colorForXYLine.CGColor);
        
        
        CABasicAnimation *basic = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        
        
        basic.duration = self.isShowYLine?1.5:0.75;
        
        basic.fromValue = @(0);
        
        basic.toValue = @(1);
        
        basic.autoreverses = NO;
        
        basic.fillMode = kCAFillModeForwards;
        
        
        if (animated) [layer addAnimation:basic forKey:nil];
        
        [self.BGScrollView.layer addSublayer:layer];
        
//        _maxHeight += 4;
        
        /*        设置虚线辅助线         */
        UIBezierPath *second = [UIBezierPath bezierPath];
        NSUInteger gridCount = MIN(_gridLineCount, 100);
        CGFloat pace = gridCount ? floor(_maxHeight / gridCount) : 0;
        if (gridCount && pace == 0) pace = _maxHeight / gridCount;
        UIFont *tickFont = [UIFont systemFontOfSize:self.yDescTextFontSize];
        NSDictionary *tickAttributes = @{NSFontAttributeName:tickFont};
        CGFloat labelHeight = ceil(tickFont.lineHeight);
        CGFontRef tickFontRef = gridCount ? CGFontCreateWithFontName((__bridge CFStringRef)tickFont.fontName) : NULL;
        for (NSUInteger i = 0; i < gridCount; i++) {
            CGFloat height = _perHeight * (i+1)*pace;
            [second moveToPoint:P_M(_originSize.x, CGRectGetHeight(self.frame) - _originSize.y -height)];
            [second addLineToPoint:P_M(_maxWidth, CGRectGetHeight(self.frame) - _originSize.y - height)];
            
            
            
            CATextLayer *textLayer = [CATextLayer layer];
            
            textLayer.contentsScale = [UIScreen mainScreen].scale;
            NSString *text = [NSString stringWithFormat:@"%g", (i + 1) * pace];
            CGFloat width = ceil([text sizeWithAttributes:tickAttributes].width);
            CGFloat tickY = CGRectGetHeight(self.bounds) - _originSize.y - height;
            textLayer.frame = CGRectMake(_originSize.x - width - 3, tickY - labelHeight / 2, width, labelHeight);
            textLayer.font = tickFontRef;
            textLayer.fontSize = tickFont.pointSize;
            
            textLayer.string = text;
            
            textLayer.foregroundColor = (_drawTextColorForX_Y==nil?[UIColor blackColor].CGColor:_drawTextColorForX_Y.CGColor);
            [_BGScrollView.layer addSublayer:textLayer];
            [self.layerArr addObject:textLayer];

        }
        if (tickFontRef) CGFontRelease(tickFontRef);
        
        CAShapeLayer *shapeLayer = [CAShapeLayer layer];
        
        shapeLayer.path = second.CGPath;
        
        shapeLayer.strokeColor = (_dashColor==nil?([UIColor darkGrayColor].CGColor):_dashColor.CGColor);
        
        shapeLayer.lineWidth = 0.5;
        
        [shapeLayer setLineDashPattern:@[@(3),@(3)]];
        
        CABasicAnimation *basic2 = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        
        
        basic2.duration = 1.5;
        
        basic2.fromValue = @(0);
        
        basic2.toValue = @(1);
        
        basic2.autoreverses = NO;
        
        
        
        basic2.fillMode = kCAFillModeForwards;
        
        if (animated) [shapeLayer addAnimation:basic2 forKey:nil];
        
        [self.BGScrollView.layer addSublayer:shapeLayer];
        [self.layerArr addObject:shapeLayer];
        
    }
    
    
    

    CGFloat groupX = _originSize.x + _drawFromOriginX + _typeSpace;
    CGFloat baseline = CGRectGetHeight(self.bounds) - _originSize.y - 1;
    UIFont *categoryFont = [UIFont systemFontOfSize:self.xDescTextFontSize];
    UIFont *numberFont = [UIFont systemFontOfSize:self.yDescTextFontSize];
    CGFloat scale = _perHeight, columnWidth = _columnWidth;
    for (NSUInteger i = 0; i < _valueArr.count; i++) {
        NSArray *group = [self groupForDisplay:_valueArr[i]];
        CGFloat groupWidth = group.count * columnWidth;
        NSString *title = _xShowInfoText.count == _valueArr.count ? [[_xShowInfoText[i] description] copy] : nil;
        NSArray *colors = [self displayColorsForGroup:group index:i singleColumnGroups:singleColumnGroups];
        if (_isShowLineChart && i < _lineValueArray.count && group.count) {
            CGPoint point = CGPointMake(groupX + groupWidth / 2, baseline - [_lineValueArray[i] doubleValue] * scale);
            [self.drawLineValue addObject:[NSValue valueWithCGPoint:point]];
        }
        [self addTilesFrom:groupX count:group.count animated:animated render:^(JHColumnChart *chart, UIView *host, NSRange range, BOOL animate) {
            if (title && NSLocationInRange(group.count / 2, range)) {
                CGSize size = [title boundingRectWithSize:CGSizeMake(groupWidth, CGFLOAT_MAX)
                                                  options:NSStringDrawingUsesLineFragmentOrigin
                                               attributes:@{NSFontAttributeName:categoryFont} context:nil].size;
                CATextLayer *label = [chart textLayerWithText:title fontSize:categoryFont.pointSize
                                                       frame:CGRectMake(groupX, baseline + 6, groupWidth, ceil(size.height))
                                                   alignment:kCAAlignmentCenter];
                label.truncationMode = kCATruncationNone;
                [chart addLayer:label toHost:host];
            }
            for (NSUInteger j = range.location; j < NSMaxRange(range); j++) {
                CGFloat value = [chart totalForColumn:group[j]];
                CGFloat height = value * scale;
                CGFloat x = groupX + j * columnWidth;
                CGRect frame = CGRectMake(x, baseline - height, columnWidth, height);
                JHColumnItem *bar = [[JHColumnItem alloc] initWithFrame:frame perHeight:scale
                                                            valueArray:group[j] colors:colors[j]];
                [chart addBar:bar toHost:host group:i index:j];
                if (!animate) {
                    [chart addValueLabel:value aboveColumn:bar font:numberFont host:host];
                } else {
                    bar.frame = CGRectMake(x, baseline, columnWidth, 0);
                    [UIView animateWithDuration:1 animations:^{ bar.frame = frame; } completion:^(BOOL finished) {
                        if (finished && bar.superview == host && (host == chart.BGScrollView || host.superview == chart.BGScrollView)) {
                            [chart addValueLabel:value aboveColumn:bar font:numberFont host:host];
                        }
                    }];
                }
            }
        }];
        groupX += groupWidth + _typeSpace;
    }
    [self updateVisibleTilesAnimated:animated];
    if (_drawLineValue.count) [self drawOverlayLineAnimated:animated];
}

/// 保留已提交的堆叠数据，调用方之后改动数组时不会影响新滚入的条目。
- (NSArray *)groupForDisplay:(NSArray *)group {
    if (!_tiles) return group;
    return [[NSArray alloc] initWithArray:group copyItems:YES];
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
        tile.start = start + i * _columnWidth;
        tile.end = tile.start + tile.range.length * _columnWidth;
        tile.render = render;
        [_tiles addObject:tile];
    }
}

/// 用二分查找找出预绘制区间的第一项，只保留视口附近的柱图视图。
- (void)updateVisibleTilesAnimated:(BOOL)animated {
    if (!_tiles.count) return;
    CGRect viewport = _BGScrollView.bounds;
    BOOL horizontal = _renderedHorizontally;
    CGFloat length = horizontal ? CGRectGetHeight(viewport) : CGRectGetWidth(viewport);
    if (length <= 0) return;
    CGFloat offset = horizontal ? CGRectGetMinY(viewport) : CGRectGetMinX(viewport);
    CGFloat firstPosition = offset - length / 2;
    CGFloat lastPosition = offset + length * 1.5;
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
            [_visibleTiles[key] removeFromSuperview];
            [_visibleTiles removeObjectForKey:key];
        }
    }
    for (NSUInteger index = first; index < last; index++) {
        NSNumber *key = @(index);
        if (_visibleTiles[key]) continue;
        JHColumnTile *tile = _tiles[index];
        CGFloat tileLength = tile.end - tile.start;
        CGRect frame = horizontal ? CGRectMake(0, tile.start, CGRectGetWidth(viewport), tileLength)
                                  : CGRectMake(tile.start, 0, tileLength, CGRectGetHeight(viewport));
        UIView *host = [[UIView alloc] initWithFrame:frame];
        host.bounds = frame;
        [_BGScrollView addSubview:host];
        _visibleTiles[key] = host;
        tile.render(self, host, tile.range, animated);
    }
}

/// UIScrollView 每次移动时补齐刚进入视口的内容。
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self updateVisibleTilesAnimated:NO];
}

/// 返回同一根横条正负分段各自累加后的两端范围。
- (CGPoint)rangeForHorizontalBar:(id)value {
    NSArray *segments = [value isKindOfClass:NSArray.class] ? value : @[value];
    CGPoint range = CGPointZero;
    for (id segment in segments) {
        double amount = [segment doubleValue];
        if (!isfinite(amount)) continue;
        if (amount < 0) range.x += amount;
        else range.y += amount;
    }
    return range;
}

/// 依据共享数据源绘制横向分组条形图，数值范围跨零时可同时比较两侧。
- (void)drawHorizontalBarsWithCount:(NSUInteger)count singleColumnGroups:(BOOL)singleColumnGroups animated:(BOOL)animated {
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
    CGFloat contentHeight = top + count * _columnWidth + (_valueArr.count + 1) * _typeSpace + MAX(0, _originSize.y);
    self.BGScrollView.contentSize = CGSizeMake(width, contentHeight);

    CGFloat minimum = 0, maximum = 0;
    for (NSArray *group in _valueArr) {
        for (id value in group) {
            CGPoint range = [self rangeForHorizontalBar:value];
            minimum = MIN(minimum, range.x);
            maximum = MAX(maximum, range.y);
        }
    }
    if (_isShowLineChart) {
        for (id value in _lineValueArray) {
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

    CGFloat y = top + _typeSpace;
    CGFloat barHeight = _columnWidth;
    for (NSUInteger i = 0; i < _valueArr.count; i++) {
        NSArray *group = [self groupForDisplay:_valueArr[i]];
        CGFloat groupHeight = group.count * barHeight;
        NSString *title = i < _xShowInfoText.count ? [[_xShowInfoText[i] description] copy] : nil;
        NSArray *colors = [self displayColorsForGroup:group index:i singleColumnGroups:singleColumnGroups];
        if (_isShowLineChart && i < _lineValueArray.count && group.count && isfinite([_lineValueArray[i] doubleValue])) {
            CGPoint point = CGPointMake(zero + [_lineValueArray[i] doubleValue] * scale, y + groupHeight / 2);
            [self.drawLineValue addObject:[NSValue valueWithCGPoint:point]];
        }
        [self addTilesFrom:y count:group.count animated:animated render:^(JHColumnChart *chart, UIView *host, NSRange range, BOOL animate) {
            if (title && NSLocationInRange(group.count / 2, range)) {
                CGRect labelFrame = CGRectMake(2, y + (groupHeight - categoryHeight) / 2, MAX(0, categoryWidth - 4), categoryHeight);
                CATextLayer *label = [chart textLayerWithText:title fontSize:categoryFont.pointSize
                                                       frame:labelFrame alignment:kCAAlignmentRight];
                [chart addLayer:label toHost:host];
            }
            for (NSUInteger j = range.location; j < NSMaxRange(range); j++) {
                id value = group[j];
                CGPoint endpoints = [chart rangeForHorizontalBar:value];
                CGRect frame = CGRectMake(zero + endpoints.x * scale, y + j * barHeight,
                                          (endpoints.y - endpoints.x) * scale, barHeight);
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
                    [UIView animateWithDuration:chart.animationDuration animations:^{ bar.frame = frame; }];
                }
            }
        }];
        y += groupHeight + _typeSpace;
    }
    [self updateVisibleTilesAnimated:animated];
    if (_drawLineValue.count) [self drawOverlayLineAnimated:animated];
}

/// 测量两位小数的数值标签，用左右留白将它们和分类名分开。
- (CGFloat)horizontalValueLabelWidth:(CGFloat)value font:(UIFont *)font {
    NSString *text = [NSString stringWithFormat:@"%.2f", value];
    return ceil([text sizeWithAttributes:@{NSFontAttributeName:font}].width);
}

/// 正负堆叠分别标注两端累计值。
- (void)addHorizontalValue:(CGFloat)value forBar:(CGRect)bar font:(UIFont *)font
                 leftLimit:(CGFloat)leftLimit host:(UIView *)host {
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = ceil(font.lineHeight);
    CGFloat labelWidth = MIN(width * 0.18, [self horizontalValueLabelWidth:value font:font]);
    CGFloat x = value < 0 ? CGRectGetMinX(bar) - labelWidth - 3 : CGRectGetMaxX(bar) + 3;
    x = MAX(leftLimit, MIN(x, width - labelWidth));
    CATextLayer *label = [self textLayerWithText:[NSString stringWithFormat:@"%.2f", value] fontSize:font.pointSize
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
        NSString *text = [NSString stringWithFormat:@"%g", minimum + (maximum - minimum) * ratio];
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
    NSString *text = [NSString stringWithFormat:@"%.2f", value];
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
    if (_tiles) line.zPosition = 1;
    [self.layerArr addObject:line];
    [self.BGScrollView.layer addSublayer:line];
    if (animated) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = 1;
        [line addAnimation:animation forKey:@"strokeEnd"];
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
        if (_tiles) markers.zPosition = 1;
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
        if (_tiles) marker.zPosition = 1;
        [self.layerArr addObject:marker];
        [self.BGScrollView.layer addSublayer:marker];
    }
}

/// 移除图表自有内容并释放缓存，取消中的柱动画不能回写旧标签。
- (void)clear {
    _hasRendered = NO;
    _renderedHorizontally = NO;
    _tiles = nil;
    _mountedRange = NSMakeRange(0, 0);
    for (UIView *tile in _visibleTiles.allValues) [tile removeFromSuperview];
    _visibleTiles = nil;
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
        if ([_delegate respondsToSelector:@selector(columnChart:columnItem:didClickAtIndexPath:)]) {
            [_delegate columnChart:self columnItem:item didClickAtIndexPath:indexPath];
        }
        
        if ([_delegate respondsToSelector:@selector(columnChart:columnItem:didClickAtIndexRow:)]) {
            [_delegate columnChart:self columnItem:item didClickAtIndexRow:item.index];
        }
    }
}






@end
