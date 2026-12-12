//
//  JHPieChart.h
//  JHCALayer
//
//  Created by Jian Hao on 16/5/3.
//  Copyright © 2016 JH. All rights reserved.
//

#import <UIKit/UIKit.h>
#import "JHChart.h"
typedef  NS_ENUM(NSInteger,JHPieChartAnimationType){
    JHPieChartAnimationNormalType = 0,//Default
    JHPieChartAnimationByOrder = 1
};

typedef NS_ENUM(NSInteger,JHPieChartDidClickType) {
    JHPieChartDidClickNormalType = 0,//Default
    JHPieChartDidClickTranslateToBig = 1
};

@interface JHPieChart : JHChart
/// Follow the angular center of the slice, including its selection offset.
- (JHChartOverlay *)addOverlayView:(UIView *)view slice:(NSUInteger)index;


/**
 *  Need to draw the specific values。Elements can be either NSString or NSNumber type
 */
@property (nonatomic, strong) NSArray * valueArr;


/**
 *  Description of each segment of a pie graph
 */
@property (nonatomic, strong) NSArray * descArr;


/**
 *  An array of colors for each section of the pie
 */
@property (nonatomic, strong) NSArray * colorArr;


/**
 *  The length of the outward shift when the pie chart hits
 */
@property (assign , nonatomic) CGFloat positionChangeLengthWhenClick;


/**
 *  whether this chart show the description or not,default is YES.
 */
@property (nonatomic,assign) BOOL showDescripotion;

/*!
 * Default is JHPieChartAnimationNormalType
 */
@property (nonatomic , assign)JHPieChartAnimationType animationType;

/*!
 * Default is JHPieChartDidClickNormalType;
 */
@property (nonatomic , assign)JHPieChartDidClickType didClickType;
@end
