//
//  JHTableChart.h
//  JHChartDemo
//
//  Created by Jian Hao on 16/8/24.
//  Copyright © 2016 JH. All rights reserved.
//
/************************************************************
 *                                                           *
 *                                                           *
                            Table chart.
 *                                                           *
 *                                                           *
 ************************************************************/


#import "JHChart.h"
@class JHTableChart;
@protocol JHTableChartDelegate<NSObject>
@optional
///Table body content, excluding the table and attribute headers.
- (UIView *)tableChart:(JHTableChart *)chart viewForContentAtRow:(NSInteger)row column:(NSInteger)column subRow:(NSInteger)subRow contentSize:(CGSize)contentSize;
- (UIView *)tableChart:(JHTableChart *)chart viewForPropertyAtColumn:(NSInteger)column contentSize:(CGSize)contentSize;
- (UIView *)tableChart:(JHTableChart *)chart viewForTableHeaderWithContentSize:(CGSize)contentSize;

/// Report the original content and zero-based row and column when a body cell is tapped. Regular cells use subRow 0.
- (void)tableChart:(JHTableChart *)chart didSelectCellAtRow:(NSInteger)row column:(NSInteger)column
             subRow:(NSInteger)subRow value:(id)value;
- (void)tableChart:(JHTableChart *)chart didSelectColumnTitleAtIndex:(NSInteger)column;
- (void)tableChartDidSelectTitle:(JHTableChart *)chart;
@end
/// A rectangular span of body cells, with content owned by its upper-left cell.
@interface JHTableCellSpan : NSObject
@property (nonatomic, readonly) NSRange rows;
@property (nonatomic, readonly) NSRange columns;
- (instancetype)initWithRows:(NSRange)rows columns:(NSRange)columns;
@end

@interface JHTableChart : JHChart
/**
 *  Table name, if it is empty, does not display a table name
 */
@property (nonatomic, copy) NSString * tableTitleString;

/**
 *  Table header row height, default 50
 */
@property (nonatomic, assign) CGFloat tableChartTitleItemsHeight;


/**
 *  Table header text font size (default 15), color (default depth)
 */
@property (nonatomic, strong) UIFont * tableTitleFont;
@property (nonatomic, strong) UIColor * tableTitleColor;



/**
 *  Table line color
 */
@property (nonatomic, strong) UIColor  * lineColor;


/**
 *  Data Source Arrays
 */
@property (nonatomic, strong) NSArray * dataArr;


/**
 *  Configured column widths. The last column fills the remaining space. If the widths
 *  do not fit, that layout uses equal columns and preserves the original configuration.
 */
@property (nonatomic, strong) NSArray * colWidthArr;

/**
 *  The smallest line is high, the default is 50
 */
@property (nonatomic, assign) CGFloat minHeightItems;

/// Grow body rows to fit their text at the current column width. Defaults to NO.
@property (nonatomic, assign) BOOL automaticallySizesRows;

/**
 *  Body text font. Set to nil to restore the default 15-point system font.
 */
@property (nonatomic, strong) UIFont * bodyTextFont;

/**
 *  Table data display color
 */
@property (nonatomic, strong) UIColor * bodyTextColor;

/**
 *  Color of each column data, use 'bodyTextColor' instead if you want to display only one color
 */
@property (nonatomic, strong) NSArray * bodyTextColorArr;

/**
 *  The column header font, equals to 'bodyTextFont' if it's set to nil
 */
@property (nonatomic, strong) UIFont * colTitleFont;
/**
 *  The column header name, the first column horizontal statement, need to use | segmentation
 */
@property (nonatomic, strong) NSArray * colTitleArr;

/**
 *  The column header color, use 'bodyTextColor' instead if header and body are the same
 */
@property (nonatomic, strong) UIColor * colTitleColor;

/**
 *  Color of each column header, use 'colTitleColor' instead if you want to display only one color
 */
@property (nonatomic, strong) NSArray * colTitleColorArr;

/**
 *  The column header height, use 'minHeightItems' instead if it's set to 0
 */
@property (nonatomic, assign) CGFloat colTitleHeight;

/**
 *  Anyway, the ranks of name statement, if it is necessary to fill out a two data
 */
@property (nonatomic, strong) NSArray * rowAndColTitleArr;


/**
 *  Offset value of start point
 */
@property (nonatomic, assign) CGFloat beginSpace;

@property (nonatomic , weak)id <JHTableChartDelegate> delegate;

/**
 *  According to the current data source to determine the desired table view
 */
- (CGFloat)heightFromThisDataSource;

/// Rectangular body merges. Out-of-bounds and overlapping spans are skipped in input order.
@property (nonatomic, copy) NSArray<JHTableCellSpan *> *cellSpans;
/// Returns the anchor span for a merged cell, or nil for an ordinary cell.
- (JHTableCellSpan *)cellSpanAtRow:(NSUInteger)row column:(NSUInteger)column;
@end
