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
@property (nonatomic, strong, null_unspecified) NSArray *valueDataArray;

/// 启用气泡图时，按原始数据下标传入第三个量。圆的面积与数值成比例，最大值使用 maxRadius。
/// 过滤非正、无穷与缺失的尺寸。传 nil 恢复传统散点，气泡模式可省略 X 轴刻度并自动定标。
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *bubbleSizeArray;

/**
 *  散点图是否区分等级 默认值 NO
 */
@property (nonatomic,assign) BOOL levelEnable;


/**
 *  按升序排列的 Y 值分界，分界值归入较低区间
 */
@property (nonatomic, strong, null_unspecified) NSArray *levelValueArray;


/**
 *  每个区间一个 UIColor，最后一项对应超过最后分界的值
 */
@property (nonatomic, strong, null_unspecified) NSArray *levelColorArray;


/**
 *  X 轴数值刻度，位置由刻度数值决定
 */
@property (nonatomic, strong, null_unspecified) NSArray *xLineDataArray;

/**
 *  最大半径 默认为15.0
 */
@property (nonatomic,assign) float maxRadius;
@end
