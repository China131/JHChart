//
//  JHScatterChart.h
//  JHChartDemo
//
//  Created by Jian Hao on 2016/12/22.
//  Copyright © 2016 JH. All rights reserved.
//
/**
 *  Scatter chart.
 */

#import "JHChart.h"

@interface JHScatterChart : JHChart
/// Draw axis lines, ticks and their labels. Defaults to YES. Set before showAnimation.
@property (nonatomic) BOOL showsAxes;
/// A positive fixed radius enables signed scatter values and automatic X ticks. Bubble sizes take priority.
@property (nonatomic) CGFloat markerRadius;
@property (nonatomic) JHChartMarkerShape markerShape;
/// Optional hollow center as a 0...0.95 size ratio for circles, squares, diamonds and triangles.
@property (nonatomic) CGFloat markerHoleRatio;
/// Default point color where no level color applies. Nil uses blue.
@property (nonatomic, strong, nullable) UIColor *markerColor;



/**
 *  Scatter chart data as NSValue instances wrapping CGPoint.
 */
@property (nonatomic, strong, null_unspecified) NSArray *valueDataArray;

/// For bubbles, supply a third value per original index. Circle area is proportional to the value, with maxRadius for the largest bubble.
/// Skip missing, nonpositive, and infinite bubble sizes. Pass nil for regular scatter points. Omit X ticks in bubble mode to scale automatically.
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *bubbleSizeArray;

/**
 *  Whether to group points into levels. Defaults to NO.
 */
@property (nonatomic,assign) BOOL levelEnable;


/**
 *  Ascending Y boundaries. Boundary values belong to the lower interval.
 */
@property (nonatomic, strong, null_unspecified) NSArray *levelValueArray;


/**
 *  One UIColor per interval. The last entry covers values above the last boundary.
 */
@property (nonatomic, strong, null_unspecified) NSArray *levelColorArray;


/**
 *  Numeric X-axis ticks, positioned by their values.
 */
@property (nonatomic, strong, null_unspecified) NSArray *xLineDataArray;

/**
 *  Maximum radius. Defaults to 15.0.
 */
@property (nonatomic,assign) float maxRadius;
/// Set a color and submit to fit a least-squares line to drawable observations.
@property (nonatomic, strong, nullable) UIColor *trendlineColor;
/// Undefined coefficients and R² are NaN.
@property (nonatomic, readonly) double trendlineSlope;
@property (nonatomic, readonly) double trendlineIntercept;
@property (nonatomic, readonly) double trendlineRSquared;
@end
