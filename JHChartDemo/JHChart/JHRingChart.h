//
//  JHRingChart.h
//  JHChartDemo
//
//  Created by 简豪 on 16/7/5.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHChart.h"

typedef NS_ENUM(NSInteger, JHRingChartLabelPosition) {
    JHRingChartLabelPositionOutside,
    JHRingChartLabelPositionBelow,
    JHRingChartLabelPositionHidden
};

@interface JHRingChart : JHChart
#define k_Width_Scale  (self.frame.size.width / [UIScreen mainScreen].bounds.size.width)

/**
 *  Data source. Call showAnimation to apply updated values and colors together.
 */
@property (nonatomic, strong) NSArray * valueDataArr;


/**
 *  An array of colors in the loop graph
 */
@property (nonatomic, strong) NSArray * fillColorArray;


/**
 *  Ring Chart width
 */
@property (nonatomic, assign) CGFloat ringWidth;

/// 各扇段的名称，可省略部分或全部名称。名称与百分比一起显示。
@property (nonatomic, copy) NSArray<NSString *> *segmentTitles;

/// 默认在环外显示引线，也可使用下方图例或隐藏标注。
@property (nonatomic, assign) JHRingChartLabelPosition labelPosition;

/// 所有段隙的总角度，默认 10°，0 表示连续圆环。
@property (nonatomic, assign) CGFloat segmentSpacingDegrees;

/// 可选的环中心文字。
@property (nonatomic, copy) NSString *centerText;
@end
