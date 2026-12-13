//
//  JHRadarChart.h
//  JHChartDemo
//
//  Created by Jian Hao on 16/9/9.
//  Copyright © 2016 JH. All rights reserved.
//



#import "JHChart.h"

typedef NS_ENUM(NSInteger, JHRadarChartLabelStyle) {
    JHRadarChartLabelStyleHorizontal,
    JHRadarChartLabelStyleTangent,
    JHRadarChartLabelStyleHidden
};

@interface JHRadarChart : JHChart

/// Horizontal by default. Tangential labels stay upright around the rim. Hidden labels have no tap targets.
@property (nonatomic) JHRadarChartLabelStyle labelStyle;

/// Space for axis labels in points. Defaults to 50 and cannot exceed half the available radius.
@property (nonatomic) CGFloat labelMargin;

/// Show all series values for a dimension when its label is tapped. Defaults to NO.
@property (nonatomic, assign) BOOL showsAxisValuesOnTap;


/**
 *  Data Source Arrays
 */
@property (nonatomic, strong) NSArray<NSArray*> * valueDataArray;


/**
 *  Each corner of the description text
 */
@property (nonatomic, strong) NSArray<NSString *> * valueDescArray;


/**
 *  The number of layers, the default is 3. (number of scales)
 */
@property (nonatomic, assign) NSInteger layerCount;

/**
 *  Layer of fill color, the best choice of translucent color, otherwise will block the line
 */
@property (nonatomic, strong) UIColor * layerFillColor;


/**
 *  Layer boundary line color
 */
@property (nonatomic, strong) UIColor * layerBoardColor;

/**
 *  Block line color
 */
@property (nonatomic, strong) UIColor * speraLineColor;

/**
 *  Maximum value
 */
@property (nonatomic, assign) CGFloat perfectNumber;

/**
 *  Describe the font and color of the text
 */
@property (nonatomic, strong) UIFont * descTextFont;
@property (nonatomic, strong) UIColor * descTextColor;


/**
 *  Fill color array of value module
 */
@property (nonatomic, strong) NSArray<UIColor *> * valueDrawFillColorArray;

/**
 *  Boundary color of value module
 */
@property (nonatomic, strong) NSArray<UIColor *> * valueBoardColorArray;


@end
