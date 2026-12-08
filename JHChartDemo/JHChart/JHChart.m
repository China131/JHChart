//
//  JHChart.m
//  JHChartDemo
//
//  Created by 简豪 on 16/4/10.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHChart.h"

typedef struct {
    NSUInteger indexPlusOne;
    CGFloat x;
} JHHorizontalTick;

/// 优先居中显示刻度文字，在视图边缘调整起点以免末字符被裁切。
static CGFloat JHAxisLabelLeft(CGFloat center, CGFloat width, CGRect bounds) {
    return MAX(CGRectGetMinX(bounds), MIN(center - width / 2, CGRectGetMaxX(bounds) - width));
}

@interface JHChart()



@end
@implementation JHChart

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

-(void)showAnimation{
    
}


-(void)clear{
    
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

@end
