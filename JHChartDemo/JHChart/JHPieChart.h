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

/// Format a raw slice value and its share (0...1). Return nil or an empty string to omit the text.
typedef NSString * _Nullable (^JHPieValueFormatter)(NSUInteger index, double value, double share);

@interface JHPieChart : JHChart
/// Clockwise degrees from 3 o'clock. Use -90 to begin at the top.
@property (nonatomic) CGFloat startAngleDegrees;
/// Space between slices in degrees. Narrow slices keep at least half their original angle.
@property (nonatomic) CGFloat sliceSpacingDegrees;
/// Show percentages inside slices large enough to fit their label. Defaults to NO.
@property (nonatomic) BOOL showsSliceValues;
@property (nonatomic, copy, nullable) JHPieValueFormatter sliceValueFormatter;
@property (nonatomic, strong, nullable) UIColor *sliceValueColor;
@property (nonatomic, strong, nullable) UIFont *sliceValueFont;

/// Follow the angular center of the slice, including its selection offset.
- (JHChartOverlay * _Null_unspecified)addOverlayView:(UIView * _Null_unspecified)view slice:(NSUInteger)index;


/**
 *  Need to draw the specific values。Elements can be either NSString or NSNumber type
 */
@property (nonatomic, strong) NSArray * _Null_unspecified valueArr;


/**
 *  Description of each segment of a pie graph
 */
@property (nonatomic, strong) NSArray * _Null_unspecified descArr;


/**
 *  An array of colors for each section of the pie
 */
@property (nonatomic, strong) NSArray * _Null_unspecified colorArr;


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
