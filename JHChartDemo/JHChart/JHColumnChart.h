//
//  JHColumnChart.h
//  JHChartDemo
//
//  Created by Jian Hao on 16/5/10.
//  Copyright © 2016 JH. All rights reserved.
//

#import "JHChart.h"
@class JHColumnItem,JHIndexPath,JHColumnChart;
@protocol JHColumnChartDelegate<NSObject>

@optional
/// Reports the original group index when the overlay marker is selected.
- (void)columnChart:(JHColumnChart *)chart didSelectLineValue:(double)value atGroup:(NSUInteger)group;
- (void)columnChart:(JHColumnChart *)chart columnItem:(UIView *)item didClickAtIndexRow:(NSIndexPath *)indexPath; //1.2.0
- (void)columnChart:(JHColumnChart *)chart columnItem:(JHColumnItem *)item didClickAtIndexPath:(JHIndexPath *)indexPath;//1.2.1
@end

typedef NS_ENUM(NSInteger, JHColumnChartOrientation) {
    JHColumnChartOrientationVertical,
    JHColumnChartOrientationHorizontal
};

@interface JHColumnChart : JHChart
/// Align to an edge or center of a visible bar in its original group.
- (JHChartOverlay *)addOverlayView:(UIView *)view group:(NSUInteger)group row:(NSUInteger)row position:(JHChartPosition)position;


/// Defaults to vertical columns. Horizontal bars reuse grouping, stacking, colors, and tap handling, and show negative values left of zero.
@property (nonatomic, assign) JHColumnChartOrientation orientation;

/// Hide per-bar total labels for compact layouts. Defaults to YES.
@property (nonatomic) BOOL showsValueLabels;
/// Draw symbols on the optional line. Hiding them preserves line selection. Defaults to YES.
@property (nonatomic) BOOL showsLineMarkers;
/// Plot negative vertical bars below zero and split mixed stacks by sign. NO preserves legacy net totals.
@property (nonatomic) BOOL usesSignedVerticalScale;
/// Optional bar styling. Gradients follow the value axis and apply to unstacked bars only.
@property (nonatomic) CGFloat barCornerRadius;
@property (nonatomic) CGFloat barBorderWidth;
@property (nonatomic, strong) UIColor *barBorderColor;
@property (nonatomic, copy) NSArray<UIColor *> *barGradientColors;
/// Format the original total at each end of a bar. Return an empty string to omit a label.
@property (nonatomic, copy) NSString *(^valueLabelFormatter)(double value);

/// Number of value-axis grid lines. The default is 5. Set to 0 to hide the grid lines and corresponding ticks.
@property (nonatomic, assign) NSUInteger gridLineCount;


/**
 *  Colors by column within a group. A stacked column accepts an array of segment colors.
 *  For groups containing one column each, one entry per group colors each group independently.
 *  Unspecified colors default to green.
 */
@property (nonatomic, strong) NSArray * columnBGcolorsArr;

/// Delegate that receives taps on individual chart items.
@property (nonatomic , weak)id <JHColumnChartDelegate> delegate;

/**
 *  Data source array
 */
@property (nonatomic, strong) NSArray<NSArray *> * valueArr;

/**
 *  X axis classification of each icon
 */
@property (nonatomic, strong) NSArray * xShowInfoText;


/**
 *  The background color of the content view
 */
@property (nonatomic, strong) UIColor  * bgVewBackgoundColor;


/**
 *  Column spacing, non continuous, default is 5
 */
@property (nonatomic, assign) CGFloat typeSpace;

/**
 *  The width of the column, the default is 40
 */
@property (nonatomic, assign) CGFloat columnWidth;

/**
 *  Whether the need for Y, X axis, the default YES
 */
@property (nonatomic, assign) BOOL needXandYLine;

/**
 *  Y, X axis line color
 */
@property (nonatomic, strong) UIColor * colorForXYLine;

/**
 *  X, Y axis text description color
 */
@property (nonatomic, strong) UIColor * drawTextColorForX_Y;

/**
 *  Dotted line guide color
 */
@property (nonatomic, strong) UIColor * dashColor;

/**
 *  Left and bottom margins. A zero component in vertical mode reserves space automatically for its axis labels.
 */
@property (nonatomic, assign) CGPoint originSize;

/**
 *  Starting from the origin of the horizontal distance histogram
 */
@property (nonatomic, assign) CGFloat drawFromOriginX;

/**
 *  Whether this chart show Y line or not .Default is Yes
 */
@property (nonatomic,assign) BOOL isShowYLine;

/**
 *  Whether this chart show line or not.Default is NO;
 */
@property (nonatomic,assign) BOOL isShowLineChart;


/**
 *  If isShowLineChart proprety is YES,we need this value array to draw chart
 */
@property (nonatomic,strong)NSArray * lineValueArray;


/**
 *  If isShowLineChart proprety is Yes,we will draw path of this linechart with this color
 *  Default is blue
 */
@property (nonatomic,strong)UIColor * lineChartPathColor;

/// Width of the line over the bars, in points. Nonpositive values restore the 2.5 pt default.
@property (nonatomic) CGFloat lineChartPathWidth;

/**
 *  if isShowLineChart proprety is Yes,we will draw this linechart valuepoint with this color
 *  Default is yellow
 */
@property (nonatomic,strong)UIColor * lineChartValuePointColor;




/// Keeps the vertical chart's value axis visible during horizontal scrolling.
@property (nonatomic) BOOL pinsValueAxis;
/// Enables pinch zoom along the category axis.
@property (nonatomic) BOOL enablesCategoryZoom;
/// Current category scaling, clamped to 0.25–4. The initial value is 1.
@property (nonatomic, readonly) CGFloat categoryScale;
/// Changes category scale while keeping the supplied view point stationary where possible.
- (void)setCategoryScale:(CGFloat)scale anchoredAtPoint:(CGPoint)point;
/// Returns the original group of the nearest overlay marker within the hit radius.
- (NSUInteger)lineGroupAtPoint:(CGPoint)point;
@end
