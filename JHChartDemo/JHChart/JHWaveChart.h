//
//  JHWaveChart.h
//  JHChartDemo
//
//  Created by 简豪 on 16/4/13.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHChart.h"

typedef NS_ENUM(NSInteger,JHWaveChartType){
    
    JHWaveChartUpType = 0,
    JHWaveChartUpAndDownType
    
};

@interface JHWaveChart : JHChart




/*         X轴刻度数据          */
@property (nonatomic, strong) NSArray * xLineDataArr;


/** Y 轴采样值，支持 NSNumber 和数字字符串，NSNull 表示缺失。 */
@property (nonatomic, strong) NSArray * valueDataArr;


-(instancetype)initWithFrame:(CGRect)frame andType:(JHWaveChartType)waveChartType;



@end
