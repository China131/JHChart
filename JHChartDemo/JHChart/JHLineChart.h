//
//  JHLineChart.h
//  JHChartDemo
//
//  Created by Jian Hao on 16/4/10.
//  Copyright © 2016 JH. All rights reserved.
//

#import <UIKit/UIKit.h>
#import "JHChart.h"

/**
 *  Line chart type, has been abandoned
 */
typedef  NS_ENUM(NSInteger,JHLineChartType){

    JHChartLineEveryValueForEveryX=0, /*        Default         */
    JHChartLineValueNotForEveryX
};



/**
 *  Distribution type of line graph
 */
typedef NS_ENUM(NSInteger,JHLineChartQuadrantType){
    
    /**
     *  The line chart is distributed in the first quadrant.
     */
    JHLineChartQuadrantTypeFirstQuardrant,
    
    /**
     *  The line chart is distributed in the first two quadrant
     */
    JHLineChartQuadrantTypeFirstAndSecondQuardrant,
    
    /**
     *  The line chart is distributed in the first four quadrant
     */
    JHLineChartQuadrantTypeFirstAndFouthQuardrant,
    
    /**
     *  The line graph is distributed in the whole quadrant
     */
    JHLineChartQuadrantTypeAllQuardrant
    
    
};



/****************************Line chart settings ***********************************/



typedef NS_ENUM(NSInteger, JHLineChartAreaStacking) {
    JHLineChartAreaStackingNone,
    JHLineChartAreaStackingAbsolute,
    JHLineChartAreaStackingPercent
};

typedef NS_ENUM(NSInteger, JHLineChartStepMode) {
    JHLineChartStepModeNone,
    JHLineChartStepModeAfter,
    JHLineChartStepModeBefore,
    JHLineChartStepModeCenter,
};

@class JHLineChart;
typedef void (^JHLineChartSelectionHandler)(JHLineChart *chart, NSUInteger series, NSUInteger index, double value);

typedef void (^JHLineChartDomainSelectionHandler)(JHLineChart *chart, id xValue, NSDictionary<NSNumber *, NSNumber *> *values);
typedef void (^JHLineChartRangeSelectionHandler)(JHLineChart *chart, id lowerX, id upperX);

@interface JHLineChart :JHChart
/// Follow the original sample, including irregular dates and sampled paths.
- (JHChartOverlay *)addOverlayView:(UIView *)view series:(NSUInteger)series index:(NSUInteger)index;


/**
 *  X axis scale data of a broken line graph, the proposed use of NSNumber or the number of strings
 */
@property (nonatomic, strong) NSArray * xLineDataArr;


/**
 *  Y axis ticks accept numbers or numeric strings. Set nil or an empty array to restore automatic ticks.
 *  Explicit ticks remain in effect across value updates. Provide two arrays for signed or dual Y axes.
 */
@property (nonatomic, strong) NSArray * yLineDataArr;


/**
 *  Each series contains numbers or numeric strings. NSNull and non-finite values leave gaps.
 */
@property (nonatomic, strong) NSArray * valueArr;


/**
 *  The type of broken line graph has been abandoned.
 */
@property (assign , nonatomic) JHLineChartType  lineType ;


/**
 *  The quadrant of the specified line chart
 */
@property (assign, nonatomic) JHLineChartQuadrantType  lineChartQuadrantType;


/**
 *  Width of the axes, tick marks and grid lines. Default is 0.5 pt.
 *  Nonpositive or non-finite values restore the default.
 */
@property (assign, nonatomic) CGFloat lineWidth;


/**
 *  To draw the line color of the target
 */
@property (nonatomic, strong) NSArray * valueLineColorArr;




/**
 *  Color for each value draw point
 */
@property (nonatomic, strong) NSArray * pointColorArr;


/**
 *  Y, X axis scale numerical color
 */
@property (nonatomic, strong) UIColor * xAndYNumberColor;


/**
 *  Draw dotted line color
 */
@property (nonatomic, strong) NSArray * positionLineColorArr;



/**
 *  Draw the text color of the information.
 */
@property (nonatomic, strong) NSArray * pointNumberColorArr;



/**
 *  Value path is required to draw points
 */
@property (assign,  nonatomic) BOOL hasPoint;



/**
 *  Draw path line width
 */
@property (nonatomic, assign) CGFloat animationPathWidth;


/**
 *  Drawing path is the curve, the default NO
 */
@property (nonatomic, assign) BOOL pathCurve;





/**
 *  Whether to fill the contents of the drawing path, the default NO
 */
@property (nonatomic, assign) BOOL contentFill;

/// Enable contentFill to stack areas. Positive and negative values accumulate separately from zero. Negative values require a quadrant with negative Y.
/// Percent mode normalizes positive and negative totals separately to 100 percent at every X value. Stacked mode uses one Y axis.
@property (nonatomic, assign) JHLineChartAreaStacking areaStacking;




/**
 *  Draw path fill color, default is grey
 */
@property (nonatomic, strong) NSArray * contentFillColorArr;


/*!
 * whether this chart shows the pointDescription or not.Default is YES
 */
@property (nonatomic , assign)BOOL showPointDescription;

/**
 *  whether this chart shows the Y line or not.Default is YES
 */
@property (nonatomic,assign) BOOL showYLine ;


/**
 *  whether this chart shows the Y level lines or not.Default is NO
 */
@property (nonatomic,assign) BOOL showYLevelLine;

/// Draw horizontal grid lines dashed when YES. Defaults to YES.
@property (nonatomic, assign) BOOL yGridLinesDashed;

/// Number of automatic horizontal ticks. Zero uses the standard automatic rule. Explicit yLineDataArr takes precedence.
@property (nonatomic, assign) NSUInteger yGridLineCount;

/// Minimum automatic tick for a single nonnegative Y axis, defaulting to zero. Points below it pin to the baseline.
@property (nonatomic, assign) CGFloat minimumYValue;

/// Value of the reference line on the left Y axis. Pass nil to hide it.
@property (nonatomic, copy) NSNumber *referenceLineValue;
@property (nonatomic, copy) NSString *referenceLineTitle;
@property (nonatomic, strong) UIColor *referenceLineColor;

/// Optional top note drawn in the space provided by contentInsets.top.
@property (nonatomic, copy) NSString *topDescription;


/**
 *  whether this chart shows leading lines for value point or not,default is YES
 */
@property (nonatomic,assign) BOOL showValueLeadingLine;


/**
 *  fontsize of value point.Default 8.0;
 */
@property (nonatomic,assign) CGFloat valueFontSize;

/*!
 * whether chart shows XLineDescription vertical or not。Default is NO；
 */
@property (nonatomic , assign)BOOL showXDescVertical;

/*!
 * if showXDescVertical is YES,this property will control xDescription width.Default is 20.0
 */
@property (nonatomic , assign)CGFloat xDescMaxWidth;

/*!
 * if showXDescVertical is YES,this property will control xDescription angle;
 */
@property (nonatomic , assign)CGFloat xDescriptionAngle;

/*!
 * if showDoubleYLevelLine is true ,this chart will show two y levelLine.Default is NO;
 */
@property (nonatomic , assign)BOOL showDoubleYLevelLine;

/*!
 * if showDoubleYLevelLine is true ,this chart will display others vlaues from this Array;
 */
@property (nonatomic , strong)NSArray * valueBaseRightYLineArray;

/*!
 * it will draw path start will point valueArray[drawPathFromXIndex];Default 0;Action:this property only take effect when chart type in JHLineChartQuadrantTypeFirstQuardrant and
  JHLineChartQuadrantTypeFirstAndFouthQuardrant;
 */
@property (nonatomic , assign)NSInteger drawPathFromXIndex;
/**
 *  Custom initialization method
 *
 *  @param frame         frame
 *  @param lineChartType Abandoned
 *
 */
-(instancetype)initWithFrame:(CGRect)frame
            andLineChartType:(JHLineChartType)lineChartType;




/// Optional nondecreasing finite numbers or dates. The array defines the sample count.
@property (nonatomic, copy) NSArray *xValues;
/// Formats date values for ticks, VoiceOver and selection.
@property (nonatomic, copy) NSDateFormatter *xDateFormatter;
/// Step modes take precedence over pathCurve.
@property (nonatomic) JHLineChartStepMode stepMode;
/// Enables pan, pinch, tap and long-press inspection in layouts with nonnegative X.
@property (nonatomic) BOOL enablesViewportInteraction;
/// Receives the original series and sample indexes.
@property (nonatomic, copy) JHLineChartSelectionHandler selectionHandler;
/// Fractional window in the full X domain. The default window is [0, 1].
@property (nonatomic, readonly) double viewportStart;
@property (nonatomic, readonly) double viewportEnd;
/// Applies a finite increasing window within [0, 1], or returns NO.
- (BOOL)setViewportFromFraction:(double)start toFraction:(double)end;
/// Resolves the nearest visible original sample and updates the selection overlay.
- (BOOL)selectSampleNearPoint:(CGPoint)point;
/// Display names in original series order. Falls back to chartAccessibilitySeriesNames.
@property (nonatomic, copy) NSArray<NSString *> *seriesNames;
/// A reusable, horizontally scrolling legend. Place it next to the chart in your layout.
@property (nonatomic, readonly) UIScrollView *seriesLegendView;
/// Hides series by their original indexes without renumbering the remaining series.
@property (nonatomic, copy) NSIndexSet *hiddenSeriesIndexes;
/// Shows all available visible series values at the selected X in the callout.
@property (nonatomic) BOOL showsAllSeriesInSelection;
/// Reports a user selection using its original date, number, or category.
@property (nonatomic, copy) JHLineChartDomainSelectionHandler domainSelectionHandler;
/// In this mode, one-finger dragging selects an X range. Pinch still zooms.
@property (nonatomic) BOOL enablesRangeSelection;
@property (nonatomic, copy) JHLineChartRangeSelectionHandler rangeSelectionHandler;
/// Selects the nearest visible numeric or date sample without sending callbacks. Clears the point on failure.
- (BOOL)selectXValue:(id)xValue;
/// Highlights the visible part of the closed range. An invalid or disjoint range clears the highlight and returns NO.
- (BOOL)selectXRangeFrom:(id)lower to:(id)upper;
- (void)clearXRangeSelection;

/// Maximum retained samples during incremental updates. Zero means unlimited.
@property (nonatomic) NSUInteger streamCapacity;
/// Follow new samples when already at the right edge. Defaults to YES.
@property (nonatomic) BOOL followsLatestSamples;
/// Appends strictly increasing numbers or dates, with one values array per series.
/// Missing values can be NSNull. Each series must match the submitted batch length.
/// Explicit labels follow retained samples. Newly appended samples use their X values as labels.
- (BOOL)appendXValues:(NSArray *)xValues seriesValues:(NSArray<NSArray *> *)seriesValues;
/// Replaces the latest sample's Y values without changing its X or the viewport.
- (BOOL)replaceLatestSampleValues:(NSArray *)values;
@end
