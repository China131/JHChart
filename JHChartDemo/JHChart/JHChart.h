//
//  JHChart.h
//  JHChartDemo
//
//  Created by Jian Hao on 16/4/10.
//  Copyright © 2016 JH. All rights reserved.
//


#import <UIKit/UIKit.h>
#import "JHChartEvent.h"
#import "JHChartOverlay.h"
#import <Foundation/Foundation.h>

@class AXChartDescriptor;
@class JHChart;

/// Marker shapes shared by line, scatter and bubble charts.
typedef NS_ENUM(NSInteger, JHChartMarkerShape) {
    JHChartMarkerShapeCircle,
    JHChartMarkerShapeSquare,
    JHChartMarkerShapeTriangle,
    JHChartMarkerShapeDiamond,
    JHChartMarkerShapePlus,
    JHChartMarkerShapeCross,
    JHChartMarkerShapeChevronUp,
    JHChartMarkerShapeChevronDown
};

/// Immutable readout for a visible chart element. Indexes are in submitted input order.
@interface JHChartDataSelection : NSObject
@property (nonatomic, readonly) NSUInteger index;
/// The second index for two-dimensional data or NSNotFound.
@property (nonatomic, readonly) NSUInteger secondaryIndex;
@property (nonatomic, copy, readonly, nonnull) NSString *title;
@property (nonatomic, copy, readonly, nonnull) NSDictionary<NSString *, NSNumber *> *readings;
- (nonnull instancetype)initWithIndex:(NSUInteger)index secondaryIndex:(NSUInteger)secondaryIndex
                                 title:(nonnull NSString *)title
                              readings:(nonnull NSDictionary<NSString *, NSNumber *> *)readings NS_DESIGNATED_INITIALIZER;
- (nonnull instancetype)init NS_UNAVAILABLE;
+ (nonnull instancetype)new NS_UNAVAILABLE;
@end

typedef void (^JHChartDataSelectionHandler)(JHChart * _Nonnull chart, JHChartDataSelection * _Nonnull selection);


#define P_M(x,y) CGPointMake(x, y)

#define weakSelf(weakSelf)  __weak typeof(self) weakself = self;
#define XORYLINEMAXSIZE CGSizeMake(CGFLOAT_MAX,30)

NS_ASSUME_NONNULL_BEGIN

/// Reusable colors in display order, suitable for a plot palette or per-series colors.
@interface JHChartPalette : NSObject
/// The default six colors for unrelated categories.
+ (NSArray<UIColor *> *)categoricalColors;
/// A light-to-dark blue ramp for ordered values.
+ (NSArray<UIColor *> *)sequentialColors;
/// Purple and teal on either side of a neutral midpoint.
+ (NSArray<UIColor *> *)divergingColors;
@end

@interface JHChart : UIView

/// Add a view to the visible chart. Supply a size or an intrinsic content size.
- (JHChartOverlay *)addOverlayView:(UIView *)view position:(JHChartPosition)position;
/// Follow a mark in the submitted data. A missing or offscreen anchor hides its view.
- (JHChartOverlay *)addOverlayView:(UIView *)view atIndex:(NSUInteger)index;
/// For two-dimensional inputs such as heatmap row/column or line sample/series.
- (JHChartOverlay *)addOverlayView:(UIView *)view atIndex:(NSUInteger)index secondaryIndex:(NSUInteger)secondaryIndex;
- (nullable JHChartOverlay *)overlayForIdentifier:(NSString *)identifier;
/// Use the provider for many marks. Only visible marks request views. Reuse is scoped to this chart.
@property (nonatomic, copy, nullable) JHChartViewProvider overlayViewProvider;
/// Maximum simultaneously managed provider views. Defaults to 100. Individual attachments are independent.
@property (nonatomic) NSUInteger maximumVisibleOverlays;
/// Include visible attachments, provider views and the tooltip in image and PDF exports. Defaults to YES.
@property (nonatomic) BOOL includesOverlaysInExport;
/// Replace the native tooltip on a selection. Returning nil suppresses the tooltip for that selection.
@property (nonatomic, copy, nullable) JHChartViewProvider tooltipViewProvider;
/// Reconfigure the visible provider views and measure attachments again.
- (void)reloadOverlays;
/// Hide the custom tooltip without changing the chart's selection.
- (void)dismissTooltip;
/// Remove all attachments, provider views and custom tooltip providers.
- (void)removeAllOverlays;

/// Observe gestures, rendering and chart actions independently of existing selection handlers.
@property (nonatomic, copy, nullable) JHChartEventHandler eventHandler;
/// Opt into event diagnostics for this instance only. Defaults to NO.
@property (nonatomic) BOOL debugEnabled;
/// Optional destination for debug messages. Nil uses NSLog. Ignored when debugging is off.
@property (nonatomic, copy, nullable) JHChartDebugLogHandler debugLogHandler;


/**
 *  The margin value of the content view chart view
 *  Chart bounds.
 */
@property (nonatomic, assign) UIEdgeInsets contentInsets;


/**
 *  The origin of the chart is different from the meaning of the origin of the chart. 
    As a pie chart and graph center ring. The line graph represents the origin.
 *  Chart origin, when applicable.
 */
@property (assign, nonatomic)  CGPoint chartOrigin;


/**
 *  Name of chart. The name is generally not displayed, just reserved fields
 *  Chart name.
 */
@property (copy, nonatomic, nullable) NSString *chartTitle;


/**
 *  The fontsize of Y line text.Default id 8;
 */
@property (nonatomic,assign) CGFloat yDescTextFontSize;

/*!
 * if animationDuration <= 0,this chart will display without animation.Default is 2.0;
 */
@property (nonatomic , assign)NSTimeInterval animationDuration;

/**
 *  The fontsize of X line text.Default id 8;
 */
@property (nonatomic,assign) CGFloat xDescTextFontSize;


/**
 *  X, Y axis line color
 */
@property (nonatomic, strong) UIColor * xAndYLineColor;


/**
 *  Start drawing chart.
 */
- (void)showAnimation;

/// Reveal the submitted chart from left to right and bottom to top, with independent durations.
/// Pass zero to skip one axis. Returns NO for an empty frame, disabled motion or an existing custom mask.
- (BOOL)revealWithHorizontalDuration:(NSTimeInterval)horizontal verticalDuration:(NSTimeInterval)vertical;

/**
 *  Clear current chart when refresh
 */
- (void)clear;

/// Enables tap and long-press inspection on charts implementing dataSelectionAtPoint:.
@property (nonatomic) BOOL dataInspectionEnabled;
@property (nonatomic, copy, nullable) JHChartDataSelectionHandler dataSelectionHandler;
/// Customize a shared readout. Returning nil keeps the standard title and numeric readings.
@property (nonatomic, copy, nullable) NSString * _Nullable (^dataReadoutFormatter)(JHChartDataSelection *selection);
@property (nonatomic, strong, readonly, nullable) JHChartDataSelection *selectedData;
/// Hit-tests the submitted data in this view's coordinates, without displaying or selecting it.
- (nullable JHChartDataSelection *)dataSelectionAtPoint:(CGPoint)point;
/// Displays the readout and calls the selection handler. A miss clears the previous readout.
- (BOOL)selectDataAtPoint:(CGPoint)point;
- (void)clearDataSelection;

/// Show an explicit loading or empty-state message without discarding the last submitted plot.
- (void)showStatusMessage:(NSString *)message loading:(BOOL)loading;
/// Remove the message and restore access to the plot.
- (void)hideStatusMessage;

/// Capture the chart's current bounds on the main thread, including visible readouts. Invalid sizes return nil.
- (nullable UIImage *)chartImageWithScale:(CGFloat)scale;
- (nullable NSData *)chartPNGDataWithScale:(CGFloat)scale;
- (nullable NSData *)chartJPEGDataWithScale:(CGFloat)scale quality:(CGFloat)quality;
/// Single-page PDF sized in points. Bitmap-backed layers remain bitmaps.
- (nullable NSData *)chartPDFData;
/// Encode application-supplied rows as UTF-8 CSV. Escape formula-like text and preserve numeric cells.
+ (NSData *)CSVDataForRows:(NSArray<NSArray *> *)rows;


/**
 *  Draw a line according to the conditions
 *  @param start：Draw Starting Point
 *  @param end：Draw Ending Point
 *  @param isDotted：Is the dotted line
 *  @param color：Line color
 */
- (void)drawLineWithContext:(CGContextRef )context
               andStarPoint:(CGPoint )start
                andEndPoint:(CGPoint)end
            andIsDottedLine:(BOOL)isDotted
                   andColor:(UIColor *)color;


/**
 *  Draw a piece of text at a point
 *  @param point：Draw position
 *  @param color：TextColor
 *  @param fontSize：Text font size
 */
- (void)drawText:(NSString *)text
      andContext:(CGContextRef )context
         atPoint:(CGPoint )point
       WithColor:(UIColor *)color
     andFontSize:(CGFloat)fontSize;



/**
 *  Similar to the above method
 *
 */
- (void)drawText:(NSString *)text
         context:(CGContextRef )context
         atPoint:(CGRect )rect
       WithColor:(UIColor *)color
            font:(UIFont*)font;



/**
 *  Determine the width of a certain segment of text in the default font.
 */
- (CGFloat)getTextWithWhenDrawWithText:(NSString *)text;



/**
 *  Draw a rectangle at a point
 *  p:Draw position
 *
 */
- (void)drawQuartWithColor:(UIColor *)color
             andBeginPoint:(CGPoint)p
                andContext:(CGContextRef)contex;


/**
 *  Draw a circle at a point
 *  @param redius：Circle redius
 *  @param p:Draw position
 *
 */
- (void)drawPointWithRedius:(CGFloat)redius
                   andColor:(UIColor *)color
                   andPoint:(CGPoint)p
                 andContext:(CGContextRef)contex;


/**
 *  According to the relevant conditions to determine the width of the text
 *  @param maxSize：Maximum range of text
 *  @param textFont：Text font
 *  @param aimString:Text that needs to be measured
 */
- (CGSize)sizeOfStringWithMaxSize:(CGSize)maxSize
                         textFont:(CGFloat)fontSize
                        aimString:(NSString *)aimString;

/// Draw horizontal ticks to fit the available width. The position block maps each original index to its X coordinate in the view.
- (void)drawHorizontalTicks:(NSArray *)ticks
                     origin:(CGPoint)origin
                      width:(CGFloat)width
                 labelOffset:(CGFloat)labelOffset
                   position:(CGFloat (^)(NSUInteger index))position
                    context:(CGContextRef)context;
/// Optional VoiceOver summary and names. Configure these before calling showAnimation.
@property (nonatomic, copy, nullable) NSString *chartAccessibilitySummary;
@property (nonatomic, copy, nullable) NSString *chartAccessibilityXTitle;
@property (nonatomic, copy, nullable) NSString *chartAccessibilityYTitle;
@property (nonatomic, copy, nullable) NSArray<NSString *> *chartAccessibilitySeriesNames;
/// A caller-supplied descriptor can also be assigned on supported systems.
@property (nonatomic, strong, nullable) AXChartDescriptor *accessibilityChartDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0));
@end

NS_ASSUME_NONNULL_END
