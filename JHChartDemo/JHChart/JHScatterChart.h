//
//  JHScatterChart.h
//  JHChartDemo
//
//  Created by 简豪 on 2016/12/22.
//  Copyright © 2016年 JH. All rights reserved.
//
/**
 *  散点图
 */

#import "JHChart.h"

@interface JHScatterChart : JHChart



/**
 *  散点图数据源，元素为包装 CGPoint 的 NSValue
 */
@property (nonatomic,strong)NSArray * valueDataArray;

/**
 *  散点图是否区分等级 默认值 NO
 */
@property (nonatomic,assign) BOOL levelEnable;


/**
 *  按升序排列的 Y 值分界，分界值归入较低区间
 */
@property (nonatomic,strong)NSArray * levelValueArray;


/**
 *  每个区间一个 UIColor，最后一项对应超过最后分界的值
 */
@property (nonatomic,strong)NSArray * levelColorArray;


/**
 *  X 轴数值刻度，位置由刻度数值决定
 */
@property (nonatomic,strong)NSArray * xLineDataArray;

/**
 *  最大半径 默认为15.0
 */
@property (nonatomic,assign) float maxRadius;
@end
