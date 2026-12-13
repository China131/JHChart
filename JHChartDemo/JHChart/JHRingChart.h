//
//  JHRingChart.h
//  JHChartDemo
//
//  Created by Jian Hao on 16/7/5.
//  Copyright © 2016 JH. All rights reserved.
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

/// Inner radius divided by outer radius (strictly between 0 and 1). Fits the plot and supersedes ringWidth.
/// The default of zero retains the original fixed-width layout.
@property (nonatomic) CGFloat holeRadiusRatio;

/// Optional segment names. Omit some or all names. Provided names are shown with their percentages.
@property (nonatomic, copy) NSArray<NSString *> *segmentTitles;

/// Defaults to outside leader labels. A legend below the ring and hidden labels are also supported.
@property (nonatomic, assign) JHRingChartLabelPosition labelPosition;

/// Total angular gap across all segments, 10° by default. Use zero for a continuous ring.
@property (nonatomic, assign) CGFloat segmentSpacingDegrees;

/// Optional text in the center of the ring.
@property (nonatomic, copy) NSString *centerText;
@end
