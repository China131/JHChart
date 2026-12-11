//
//  JHWaveChart.h
//  JHChartDemo
//
//  Created by Jian Hao on 16/4/13.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHChart.h"

typedef NS_ENUM(NSInteger,JHWaveChartType){
    
    JHWaveChartUpType = 0,
    JHWaveChartUpAndDownType
    
};

@interface JHWaveChart : JHChart




/*         X-axis tick data.          */
@property (nonatomic, strong) NSArray * xLineDataArr;


/** Y samples accept NSNumber and numeric strings. NSNull marks missing data. */
@property (nonatomic, strong) NSArray * valueDataArr;


-(instancetype)initWithFrame:(CGRect)frame andType:(JHWaveChartType)waveChartType;



@end
