//
//  JHShowController.m
//  JHChartDemo
//
//  Created by cjatech-简豪 on 16/4/12.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHShowController.h"
#import "JHChartHeader.h"
@interface JHShowController ()<JHColumnChartDelegate,JHTableChartDelegate,JHFinancialChartDelegate>
@property (nonatomic, weak) JHLineChart *trendOverview;
@property (nonatomic, weak) JHLineChart *trendDetail;
@property (nonatomic, strong) UIScrollView *exampleScrollView;
@property (nonatomic, strong) JHChart *exampleChart;
@property (nonatomic, strong) JHChartViewportView *exampleViewport;
@property (nonatomic) CGFloat exampleHeight;
@property (nonatomic, strong) JHFinancialChart *financialChart;
@property (nonatomic, strong) UISegmentedControl *financialPeriodControl;
@property (nonatomic, strong) UIButton *financialLatestButton;
@property (nonatomic, copy) NSArray<UIButton *> *financialMenuButtons;
@property (nonatomic, strong) UILabel *financialHint;
@property (nonatomic, strong) JHFinancialSample *financialLastSample;
@property (nonatomic, strong) NSTimer *financialTimer;
@property (nonatomic) NSTimeInterval financialInterval;
@property (nonatomic) NSUInteger financialTick;
@end

typedef NS_ENUM(NSInteger, JHDemoColumnStyle) {
    JHDemoColumnsSingle,
    JHDemoColumnsGrouped,
    JHDemoColumnsWithLine
};

@implementation JHShowController

/// 根据目录中的索引装载对应的图表示例。
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.whiteColor;
    switch (self.index) {
        case 0: [self showFirstQuardrant]; break;
        case 1: [self showFirstAndSecondQuardrant]; break;
        case 2: [self showFirstAndFouthQuardrant]; break;
        case 3: [self showAllQuardrant]; break;
        case 4: [self showPieChartUpView]; break;
        case 5: [self showRingChartView]; break;
        case 6: [self showVerticalColumns:JHDemoColumnsWithLine]; break;
        case 7: [self showTableView]; break;
        case 8: [self showRadarChartView]; break;
        case 9: [self showScatterChart]; break;
        case 10: [self showHorizontalBars]; break;
        case 11: [self showBubbleChart]; break;
        case 12: [self showStackedAreas:JHLineChartAreaStackingAbsolute]; break;
        case 13: [self showStackedAreas:JHLineChartAreaStackingPercent]; break;
        case 14: [self showHistogram]; break;
        case 15: [self showHeatmap:NO]; break;
        case 16: [self showHeatmap:YES]; break;
        case 17: [self showIntervals:JHIntervalChartStyleRangeArea]; break;
        case 18: [self showIntervals:JHIntervalChartStyleRangeColumn]; break;
        case 19: [self showIntervals:JHIntervalChartStyleErrorBar]; break;
        case 20: [self showIntervals:JHIntervalChartStyleBoxPlot]; break;
        case 21: [self showFinancialChart:JHFinancialChartStyleCandlestick]; break;
        case 22: [self showFinancialChart:JHFinancialChartStyleOHLC]; break;
        case 23: [self showWaterfall]; break;
        case 24: [self showFunnel]; break;
        case 25: [self showGauge]; break;
        case 26: [self showGantt]; break;
        case 27: [self showHierarchy:JHHierarchyChartStyleTreemap]; break;
        case 28: [self showHierarchy:JHHierarchyChartStyleSunburst]; break;
        case 29: [self showSankey]; break;
        case 30: [self showMapChart]; break;
        case 31: [self showVerticalColumns:JHDemoColumnsSingle]; break;
        case 32: [self showVerticalColumns:JHDemoColumnsGrouped]; break;
        case 33: [self showWave:JHWaveChartUpType]; break;
        case 34: [self showWave:JHWaveChartUpAndDownType]; break;
        case 35: [self showStepTimeSeries]; break;
        case 36: [self showBulletChart]; break;
        case 37: [self showViolinChart]; break;
        case 38: [self showVolumeProfile]; break;
        case 39: [self showNetworkChart]; break;
        case 40: [self showMergedTable]; break;
        case 41: [self showLinkedTrends]; break;
        case 42: [self showParetoChart]; break;
        case 43: [self showOrderBookDepth]; break;
        case 44: [self showDumbbellChart]; break;
        case 45: [self showTreeChart]; break;
        default: break;
    }
}

/// 提供初始图表大小，正式宽度以容器的安全区为准。
- (CGRect)exampleFrameWithHeight:(CGFloat)height {
    return CGRectMake(0, 0, MAX(0, CGRectGetWidth(self.view.bounds) - 24), height);
}

/// 安装独立示例，横屏或短屏可滚动查看完整图表。
- (void)showExampleChart:(JHChart *)chart {
    self.exampleChart = chart;
    self.exampleHeight = CGRectGetHeight(chart.frame);
    if ([chart isKindOfClass:JHScatterChart.class] || [chart isKindOfClass:JHHeatmapChart.class] ||
        [chart isKindOfClass:JHMapChart.class] || [chart isKindOfClass:JHGanttChart.class]) {
        self.exampleViewport = [[JHChartViewportView alloc] initWithChart:chart];
        self.exampleViewport.chartSize = CGSizeMake(0, self.exampleHeight);
        self.exampleViewport.accessibilityIdentifier = @"chart-viewport";
        [self.view addSubview:self.exampleViewport];
    } else {
        self.exampleScrollView = [[UIScrollView alloc] initWithFrame:CGRectZero];
        self.exampleScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        [self.view addSubview:self.exampleScrollView];
        [self.exampleScrollView addSubview:chart];
    }
    [self layoutExampleChart];
    [chart showAnimation];
}

/// 更新视口宽度，并在表格宽度变化时重新测量可换行的内容。
- (void)layoutExampleChart {
    JHChart *chart = self.exampleChart;
    if (!chart) return;
    CGRect viewport = self.view.safeAreaLayoutGuide.layoutFrame;
    if (CGRectIsEmpty(viewport)) viewport = self.view.bounds;
    if (self.exampleViewport) {
        CGRect frame = CGRectInset(viewport, 12, 12);
        frame.size.height = MIN(frame.size.height, self.exampleHeight);
        self.exampleViewport.frame = frame;
        [self.exampleViewport layoutIfNeeded];
        return;
    }
    self.exampleScrollView.frame = viewport;
    CGRect frame = CGRectMake(12, 12, MAX(0, CGRectGetWidth(viewport) - 24), self.exampleHeight);
    if ([chart isKindOfClass:JHTableChart.class] &&
        (self.exampleHeight == 0 || CGRectGetWidth(chart.frame) != CGRectGetWidth(frame))) {
        chart.frame = frame;
        self.exampleHeight = [(JHTableChart *)chart heightFromThisDataSource];
        frame.size.height = self.exampleHeight;
    }
    chart.frame = frame;
    self.exampleScrollView.contentSize = CGSizeMake(CGRectGetWidth(viewport), CGRectGetMaxY(frame) + 12);
}

//第一象限折线图
- (void)showFirstQuardrant{
    /*     Create object        */
    JHLineChart *lineChart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:300] andLineChartType:JHChartLineValueNotForEveryX];
    lineChart.enablesViewportInteraction = YES;
    
    /* The scale value of the X axis can be passed into the NSString or NSNumber type and the data structure changes with the change of the line chart type. The details look at the document or other quadrant X axis data source sample.*/
    
    lineChart.xLineDataArr = @[@"一月份",@"二月份",@"三月份",@"四月份",@"五月份",@"六月份",@"七月份",@"八月份"];
    lineChart.contentInsets = UIEdgeInsetsMake(24, 25, 20, 25);
    lineChart.topDescription = @"月度数据";
    lineChart.referenceLineValue = @18;
    lineChart.referenceLineTitle = @"目标 18";
    /* The different types of the broken line chart, according to the quadrant division, different quadrant correspond to different X axis scale data source and different value data source. */
    
    lineChart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstQuardrant;
    
    lineChart.valueArr = @[@[@"0",@"12",@"1",@6,@4,@9,@6,@7]];
    lineChart.valueBaseRightYLineArray = @[@[@"3",@"1",@"2",@1,@2,@3,@2,@5]];
    lineChart.showYLevelLine = YES;
    lineChart.showYLine = YES;
    lineChart.yLineDataArr = @[@[@5,@10,@15,@20,@25,@30],@[@1,@2,@3,@4,@5,@6]];
//    lineChart.yLineDataArr = @[@5,@10,@15,@20,@25,@30];
//    lineChart.drawPathFromXIndex = 1;
    lineChart.animationDuration = 2.0;
    lineChart.showDoubleYLevelLine = YES;
    lineChart.showValueLeadingLine = NO;
    lineChart.valueFontSize = 9.0;
    lineChart.backgroundColor = [UIColor whiteColor];
    lineChart.showPointDescription = NO;
    lineChart.showXDescVertical = YES;
    lineChart.xDescMaxWidth = 15;
    /* Line Chart colors */
    lineChart.valueLineColorArr =@[ [UIColor greenColor], [UIColor orangeColor]];
    /* Colors for every line chart*/
    lineChart.pointColorArr = @[[UIColor orangeColor],[UIColor yellowColor]];
    /* color for XY axis */
    lineChart.xAndYLineColor = [UIColor blackColor];
    /* XY axis scale color */
    lineChart.xAndYNumberColor = [UIColor darkGrayColor];
    /* Dotted line color of the coordinate point */
    lineChart.positionLineColorArr = @[[UIColor blueColor],[UIColor greenColor]];
    /*        Set whether to fill the content, the default is False         */
    lineChart.contentFill = NO;
    /*        Set whether the curve path         */
    lineChart.pathCurve = YES;
    /*        Set fill color array         */
    lineChart.contentFillColorArr = @[[UIColor colorWithRed:0 green:1 blue:0 alpha:0.468],[UIColor colorWithRed:1 green:0 blue:0 alpha:0.468]];
    /*       Start animation        */
    [self showExampleChart:lineChart];
}


//第一二象限
- (void)showFirstAndSecondQuardrant{
    JHLineChart *lineChart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:300] andLineChartType:JHChartLineValueNotForEveryX];
    lineChart.enablesViewportInteraction = YES;
    lineChart.xLineDataArr = @[@[@"-3",@"-2",@"-1"],@[@0,@1,@2,@3]];
    lineChart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndSecondQuardrant;
    lineChart.valueArr = @[@[@"5",@"2",@"7",@4,@25,@15,@6],@[@"1",@"2",@"1",@6,@4,@9,@7]];
    /* 值折线的折线颜色 默认暗黑色*/
    lineChart.valueLineColorArr =@[ [UIColor redColor], [UIColor greenColor]];
    
    /* 值点的颜色 默认橘黄色*/
    lineChart.pointColorArr = @[[UIColor orangeColor],[UIColor yellowColor]];
    lineChart.showXDescVertical = YES;
    /* X和Y轴的颜色 默认暗黑色 */
    lineChart.xAndYLineColor = [UIColor darkGrayColor];
    lineChart.showYLevelLine = YES;
    lineChart.showValueLeadingLine = NO;
    lineChart.xAndYNumberColor = [UIColor darkGrayColor];
    lineChart.valueFontSize = 9.0;
    
    lineChart.showYLevelLine = YES;

 
    
    /*        设置是否填充内容         */
    lineChart.contentFill = YES;
    
    /*        设置曲线路径         */
    lineChart.pathCurve = YES;
    
    /*        填充颜色数组         */
    lineChart.contentFillColorArr = @[[UIColor colorWithRed:1.000 green:0.000 blue:0.000 alpha:0.386],[UIColor colorWithRed:0.000 green:1 blue:0 alpha:0.472]];
    [self showExampleChart:lineChart];
    
    /* 清除折线图内容 */
//    [lineChart clear];
}

//第一四象限
- (void)showFirstAndFouthQuardrant{
    JHLineChart *lineChart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:300] andLineChartType:JHChartLineValueNotForEveryX];
    lineChart.enablesViewportInteraction = YES;
    lineChart.xLineDataArr = @[@"",@"二月份",@"三月份",@"四月份",@"五月份",@"六月份",@"七月份",@"八月份"];
    lineChart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndFouthQuardrant;
    lineChart.valueArr = @[@[@0, @-22, @17, @-4, @25, @-5, @6, @9],
                           @[@0, @-12, @-6, @6, @4, @-8, @6, @-7]];
    lineChart.yDescTextFontSize = lineChart.xDescTextFontSize = 9.0;
    lineChart.valueFontSize = 9.0;
    /* 值折线的折线颜色 默认暗黑色*/
    lineChart.valueLineColorArr =@[ [UIColor redColor], [UIColor greenColor]];
    lineChart.showPointDescription = NO;
    /* 值点的颜色 默认橘黄色*/
    lineChart.pointColorArr = @[[UIColor orangeColor],[UIColor yellowColor]];
    lineChart.showValueLeadingLine = NO;
    lineChart.showYLevelLine = YES;
    lineChart.showYLine = YES;
    //从下标为1的点开始绘制 默认从下标为0的点开始绘制
    lineChart.drawPathFromXIndex = 1;
    lineChart.contentInsets = UIEdgeInsetsMake(18, 32, 16, 16);
    /* X和Y轴的颜色 默认暗黑色 */
    lineChart.xAndYLineColor = [UIColor darkGrayColor];
    lineChart.backgroundColor = [UIColor whiteColor];
    /* XY轴的刻度颜色 m */
    lineChart.xAndYNumberColor = [UIColor darkGrayColor];
    
    lineChart.contentFill = YES;
    
    lineChart.pathCurve = YES;
    
    lineChart.contentFillColorArr = @[[UIColor colorWithRed:1.000 green:0.000 blue:0.000 alpha:0.386],[UIColor colorWithRed:0.000 green:1 blue:0 alpha:0.472]];
    [self showExampleChart:lineChart];
}


/**
 *  折线图全象限 
 */
- (void)showAllQuardrant{
    
    JHLineChart *lineChart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:300] andLineChartType:JHChartLineValueNotForEveryX];
    lineChart.enablesViewportInteraction = YES;
    
    lineChart.xLineDataArr = @[@[@"-3",@"-2",@"-1"],@[@0,@1,@2,@3]];
    lineChart.lineChartQuadrantType = JHLineChartQuadrantTypeAllQuardrant;
    lineChart.valueArr = @[@[@5, @-22, @30, @-4, @25, @15, @6],
                           @[@1, @-12, @1, @6, @4, @-8, @7]];
    /* 值折线的折线颜色 默认暗黑色 */
    lineChart.valueLineColorArr =@[ [UIColor purpleColor], [UIColor brownColor]];
    
    /* 值点的颜色 默认橘黄色*/
    lineChart.pointColorArr = @[[UIColor orangeColor],[UIColor yellowColor]];
    
    /* X和Y轴的颜色 默认暗黑色 */
    lineChart.xAndYLineColor = [UIColor darkGrayColor];
    
    /* XY轴的刻度颜色 m */
    lineChart.xAndYNumberColor = [UIColor darkGrayColor];

    
    [self showExampleChart:lineChart];
}


/// 展示流量来源占比、图例和扇区点选。
- (void)showPieChartUpView {
    JHPieChart *chart = [[JHPieChart alloc] initWithFrame:[self exampleFrameWithHeight:330]];
    chart.backgroundColor = UIColor.whiteColor;
    chart.valueArr = @[@36, @24, @18, @13, @9];
    chart.descArr = @[@"搜索", @"推荐", @"直接", @"分享", @"其他"];
    chart.showDescripotion = YES;
    chart.didClickType = JHPieChartDidClickTranslateToBig;
    chart.positionChangeLengthWhenClick = 12;
    chart.animationType = JHPieChartAnimationByOrder;
    chart.animationDuration = 1.0;
    [self showExampleChart:chart];
}


//环状图
- (void)showRingChartView{
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:[self exampleFrameWithHeight:330]];
    ring.dataInspectionEnabled = YES;
    /*        background color         */
    ring.backgroundColor = [UIColor whiteColor];
    /*        Data source array, only the incoming value, the corresponding ratio will be automatically calculated         */
    ring.valueDataArr = @[@"0.5",@"5",@"2",@"10",@"6",@"6"];
    ring.segmentTitles = @[@"华北", @"东北", @"华东", @"华南", @"西南", @"西北"];
    ring.labelPosition = JHRingChartLabelPositionBelow;
    ring.centerText = @"占比";
    /*         Width of ring graph        */
    ring.ringWidth = 35.0;
    /*        Fill color for each section of the ring diagram         */
    ring.fillColorArray = @[
        [UIColor colorWithRed:0.82 green:0.58 blue:0.12 alpha:1],
        [UIColor colorWithRed:0.72 green:0.35 blue:0.59 alpha:1],
        [UIColor colorWithRed:0.15 green:0.57 blue:0.63 alpha:1],
        [UIColor colorWithRed:0.35 green:0.64 blue:0.29 alpha:1],
        [UIColor colorWithRed:0.15 green:0.49 blue:0.38 alpha:1],
        [UIColor colorWithRed:0.16 green:0.40 blue:0.72 alpha:1]
    ];
    /*        Start animation             */
    [self showExampleChart:ring];
   
}

/// 同一组月度数据分别展示单柱、分组柱和堆叠柱叠加趋势。
- (void)showVerticalColumns:(JHDemoColumnStyle)style {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:[self exampleFrameWithHeight:310]];
    chart.enablesCategoryZoom = YES;
    chart.xShowInfoText = @[@"一月", @"二月", @"三月", @"四月", @"五月"];
    chart.columnWidth = style == JHDemoColumnsGrouped ? 22 : 32;
    chart.typeSpace = 14;
    chart.originSize = CGPointMake(36, 24);
    chart.gridLineCount = 4;
    chart.colorForXYLine = UIColor.darkGrayColor;
    chart.delegate = self;

    UIColor *blue = [UIColor colorWithRed:0.16 green:0.40 blue:0.72 alpha:1];
    UIColor *teal = [UIColor colorWithRed:0.06 green:0.53 blue:0.54 alpha:1];
    NSArray<NSArray<NSNumber *> *> *monthlyValues = @[@[@12, @8], @[@18, @11], @[@14, @10], @[@20, @13], @[@23, @15]];
    if (style == JHDemoColumnsSingle) {
        chart.valueArr = @[@[@20], @[@29], @[@24], @[@33], @[@38]];
        chart.columnBGcolorsArr = @[blue];
    } else if (style == JHDemoColumnsGrouped) {
        chart.valueArr = monthlyValues;
        chart.columnBGcolorsArr = @[blue, teal];
    } else {
        NSMutableArray *stacks = [NSMutableArray arrayWithCapacity:monthlyValues.count];
        for (NSArray<NSNumber *> *month in monthlyValues) [stacks addObject:@[month]];
        NSMutableArray *labels = [NSMutableArray array];
        NSMutableArray *trendValues = [NSMutableArray array];
        for (NSUInteger i = 0; i < 36; i++) {
            if (i >= stacks.count) [stacks addObject:@[@[@(10 + i % 13), @(7 + i % 11)]]];
            [labels addObject:[NSString stringWithFormat:@"%lu-%02lu", 2024UL + i / 12, 1UL + i % 12]];
            [trendValues addObject:@(12 + i % 9 + 10 * sin(i / 7.0))];
        }
        chart.xShowInfoText = labels;
        chart.valueArr = stacks;
        chart.columnBGcolorsArr = @[@[blue, teal]];
        chart.isShowLineChart = YES;
        chart.lineValueArray = trendValues;
        chart.pinsValueAxis = YES;
        chart.enablesCategoryZoom = YES;
        chart.accessibilityIdentifier = @"mixed-column-chart";
        chart.chartTitle = @"销量与趋势";
        chart.chartAccessibilityXTitle = @"月份";
        chart.chartAccessibilityYTitle = @"数量";
        chart.chartAccessibilitySeriesNames = @[@"销量", @"趋势"];
        chart.chartAccessibilitySummary = @"三年每月销量及趋势，支持滚动、缩放和独立选中折线。";
        UIColor *trend = [UIColor colorWithRed:0.74 green:0.30 blue:0.12 alpha:1];
        chart.lineChartPathColor = trend;
        chart.lineChartValuePointColor = trend;
    }
    [self showExampleChart:chart];
}

/// 展示分组横条、正负堆叠和数值轴配置。
- (void)showHorizontalBars {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:[self exampleFrameWithHeight:300]];
    chart.enablesCategoryZoom = YES;
    chart.orientation = JHColumnChartOrientationHorizontal;
    chart.xShowInfoText = @[@"一月", @"二月", @"三月"];
    chart.valueArr = @[@[@[@-2, @4, @3]], @[@[@-3, @6, @2]], @[@[@-1, @4, @2]]];
    NSArray *colors = @[UIColor.orangeColor, UIColor.blueColor, UIColor.greenColor];
    chart.columnBGcolorsArr = @[colors, colors, colors];
    chart.columnWidth = 28;
    chart.gridLineCount = 4;
    chart.delegate = self;
    [self showExampleChart:chart];
}

/**
 *  创建表格视图
 */
- (void)showTableView{
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:[self exampleFrameWithHeight:0]];
    /*       Table name         */
//    table.tableTitleString = @"全选jeep自由光";
    /*        Each column of the statement, one of the first to show if the rows and columns that can use the vertical segmentation of rows and columns         */
//    table.colTitleArr = @[@"属性|配置",@"外观",@"内饰",@"数量",@"",@"",@"",@"",@"",@""];
    table.colTitleArr = @[@"属性|配置",@"外观",@"内饰",@"数量",@"专业评价"];
    /*        The width of the column array, starting with the first column         */
    table.colWidthArr = @[@62, @64, @76, @40, @100];
//    table.colWidthArr = @[@80.0,@30.0,@70,@50,@50,@50,@50,@50,@50,@50];
//    table.beginSpace = 30;
    UIColor *textColor = [UIColor redColor];
    /*        Text color of the table body         */
    table.bodyTextColor = textColor;
    
    table.bodyTextFont = [UIFont systemFontOfSize:13];
    table.automaticallySizesRows = YES;
    /*        Text color for every column         */
    table.bodyTextColorArr = @[textColor,textColor,textColor,textColor,[UIColor blueColor]];
    /*        Minimum grid height         */
    table.minHeightItems = 35;
    /*        The height of the column title*/
    table.colTitleHeight = 80;
    /*        Text color of the column title*/
    table.colTitleColor = [UIColor grayColor];
    /*        Font of the column title*/
    table.colTitleFont = [UIFont systemFontOfSize:15];
    /*        Text color for every column title        */
//    table.colTitleColorArr = @[textColor,textColor,textColor,textColor,[UIColor greenColor]];
    /*        Font of the table body*/
//    table.bodyTextFont = [UIFont systemFontOfSize:14];
    /*        Table line color         */
    table.lineColor = [UIColor orangeColor];
    table.tableTitleString = @"库存";
    table.backgroundColor = [UIColor whiteColor];
    /*       Data source array, in accordance with the data from top to bottom that each line of data, if one of the rows of a column in a number of cells, can be stored in an array of         */
    table.dataArr = @[
                      @[@"2.0L优越版",@"2016皓白标准漆蓝棕",@[@"鸽子白",@"鹅黄",@"炫彩绿"],@[@"4"],@"价格十分优惠，相信市场会非常好"],
                      @[@"2.4专业版",@[@"2016皓白标准漆蓝棕",@"2016晶黑珠光漆黑",@"2016流沙金珠光漆蓝棕"],@[@"鸽子白",@"鹅黄",@"炫彩绿",@"彩虹多样色"],@[@"4",@"5",@"3"],@"性价比还不错，内部配置较为不错，值得入手"]                      ];
    table.delegate = self;
    [self showExampleChart:table];
}


- (void)showRadarChartView{
    
    
    JHRadarChart *radarChart = [[JHRadarChart alloc] initWithFrame:[self exampleFrameWithHeight:330]];
    radarChart.backgroundColor = [UIColor whiteColor];
    /*       Each point of the description text, according to the number of the array to determine the number of basic modules         */
    radarChart.valueDescArray = @[@"击杀",@"能力",@"生存",@"推塔",@"补兵",@"其他"];
    radarChart.showsAxisValuesOnTap = YES;
    
    /*         Number of basic module layers        */
    radarChart.layerCount = 5;
    
    /*        Array of data sources, the need to add an array of arrays         */
    radarChart.valueDataArray = @[@[@"80",@"40",@"100",@"76",@"75",@"50"],@[@"50",@"80",@"30",@"46",@"35",@"50"]];
    
    /*        Color of each basic module layer         */
    radarChart.layerFillColor = [UIColor colorWithRed:94/ 256.0 green:187/256.0 blue:242 / 256.0 alpha:0.5];
    
    /*        The fill color of the value module is required to specify the color for each value module         */
    radarChart.valueDrawFillColorArray = @[[UIColor colorWithRed:57/ 256.0 green:137/256.0 blue:21 / 256.0 alpha:0.5],[UIColor colorWithRed:149/ 256.0 green:68/256.0 blue:68 / 256.0 alpha:0.5]];
    
    /*       show        */
    [self showExampleChart:radarChart];
    
}





/// 用访客来源、页面与结果三列展示多入多出的真实比例。
- (void)showSankey {
    JHSankeyChart *chart = [[JHSankeyChart alloc] initWithFrame:[self exampleFrameWithHeight:275]];
    chart.nodeTitles = @[@"搜索", @"分享", @"首页", @"活动页", @"下单", @"离开"];
    chart.links = @[[[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:2 value:80],
                    [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:2 value:28],
                    [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:3 value:50],
                    [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:4 value:28],
                    [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:5 value:80],
                    [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:4 value:22],
                    [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:5 value:28]];
    [self showExampleChart:chart];
}

/// 使用简化的美国四角州地理边界，展示离线分区着色和缺测区域。
- (void)showMapChart {
    JHMapChart *chart = [[JHMapChart alloc] initWithFrame:[self exampleFrameWithHeight:300]];
    NSString *json = @"{\"type\":\"FeatureCollection\",\"features\":["
      "{\"type\":\"Feature\",\"id\":\"UT\",\"properties\":{\"name\":\"犹他州\"},\"geometry\":{\"type\":\"Polygon\","
      "\"coordinates\":[[[-114.05,37],[-109.05,37],[-109.05,41],[-111.05,41],[-111.05,42],[-114.05,42],[-114.05,37]]]}},"
      "{\"type\":\"Feature\",\"id\":\"CO\",\"properties\":{\"name\":\"科罗拉多州\"},\"geometry\":{\"type\":\"Polygon\","
      "\"coordinates\":[[[-109.05,37],[-102.05,37],[-102.05,41],[-109.05,41],[-109.05,37]]]}},"
      "{\"type\":\"Feature\",\"id\":\"AZ\",\"properties\":{\"name\":\"亚利桑那州\"},\"geometry\":{\"type\":\"Polygon\","
      "\"coordinates\":[[[-114.05,37],[-109.05,37],[-109.05,31.33],[-111.08,31.33],[-114.73,32.72],[-114.05,37]]]}},"
      "{\"type\":\"Feature\",\"id\":\"NM\",\"properties\":{\"name\":\"新墨西哥州\"},\"geometry\":{\"type\":\"Polygon\","
      "\"coordinates\":[[[-109.05,37],[-103,37],[-103,32],[-106.62,32],[-106.62,31.33],[-109.05,31.33],[-109.05,37]]]}}]}";
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    chart.regions = [JHMapRegion regionsFromGeoJSONData:data identifierProperty:nil error:NULL];
    chart.valuesByRegion = @{@"UT": @42, @"CO": @78, @"AZ": @55};
    chart.colorDomain = @[@0, @100];
    [self showExampleChart:chart];
}

/// 让矩形树图和旭日图对照展示同一组类别及其子分类的权重。
- (void)showHierarchy:(JHHierarchyChartStyle)style {
    JHHierarchyChart *chart = [[JHHierarchyChart alloc] initWithFrame:[self exampleFrameWithHeight:300]];
    chart.style = style;
    JHHierarchyNode *electronics = [[JHHierarchyNode alloc] initWithTitle:@"电子产品" children:@[
        [[JHHierarchyNode alloc] initWithTitle:@"手机" weight:42],
        [[JHHierarchyNode alloc] initWithTitle:@"平板" weight:18],
        [[JHHierarchyNode alloc] initWithTitle:@"配件" weight:10]]];
    JHHierarchyNode *home = [[JHHierarchyNode alloc] initWithTitle:@"家居" children:@[
        [[JHHierarchyNode alloc] initWithTitle:@"灯具" weight:12],
        [[JHHierarchyNode alloc] initWithTitle:@"布艺" weight:10]]];
    JHHierarchyNode *books = [[JHHierarchyNode alloc] initWithTitle:@"图书" children:@[
        [[JHHierarchyNode alloc] initWithTitle:@"科普" weight:4],
        [[JHHierarchyNode alloc] initWithTitle:@"小说" weight:4]]];
    chart.root = [[JHHierarchyNode alloc] initWithTitle:@"销售分类" children:@[electronics, home, books]];
    [self showExampleChart:chart];
}

/// 将设计、开发、测试与发布里程碑排到同一条时间轴上。
- (void)showGantt {
    JHGanttChart *chart = [[JHGanttChart alloc] initWithFrame:[self exampleFrameWithHeight:280]];
    NSDate *start = [NSDate dateWithTimeIntervalSince1970:1788220800];
    NSDate *designEnd = [start dateByAddingTimeInterval:4 * 86400];
    NSDate *developmentEnd = [start dateByAddingTimeInterval:10 * 86400];
    NSDate *release = [start dateByAddingTimeInterval:15 * 86400];
    chart.tasks = @[[[JHGanttTask alloc] initWithTitle:@"设计" startDate:start endDate:designEnd progress:1],
                    [[JHGanttTask alloc] initWithTitle:@"开发" startDate:designEnd endDate:developmentEnd progress:0.65],
                    [[JHGanttTask alloc] initWithTitle:@"回归测试" startDate:developmentEnd endDate:release progress:0.20],
                    [[JHGanttTask alloc] initWithTitle:@"发布" startDate:release endDate:release progress:0]];
    chart.predecessorsByTaskIndex = @{@1: [NSIndexSet indexSetWithIndex:0], @2: [NSIndexSet indexSetWithIndex:1],
                                     @3: [NSIndexSet indexSetWithIndex:2]};
    [self showExampleChart:chart];
}

/// 显示收入减掉成本和费用后的累计结果。
- (void)showWaterfall {
    JHWaterfallChart *chart = [[JHWaterfallChart alloc] initWithFrame:[self exampleFrameWithHeight:290]];
    chart.dataInspectionEnabled = YES;
    chart.xLabels = @[@"收入", @"成本", @"毛利", @"费用", @"其他", @"净额"];
    chart.values = @[@150, @-58, NSNull.null, @-37, @12, NSNull.null];
    NSMutableIndexSet *totals = [NSMutableIndexSet indexSetWithIndex:2];
    [totals addIndex:5];
    chart.totalIndexes = totals;
    [self showExampleChart:chart];
}

/// 显示每个转化阶段的计数及其相对访客数的比例。
- (void)showFunnel {
    JHFunnelChart *chart = [[JHFunnelChart alloc] initWithFrame:[self exampleFrameWithHeight:260]];
    chart.dataInspectionEnabled = YES;
    chart.stageLabels = @[@"访客", @"查看商品", @"加入购物车", @"结账", @"付款完成"];
    chart.values = @[@1200, @870, @480, @350, @240];
    [self showExampleChart:chart];
}

/// 用三个色段展示目标达成率当前的位置。
- (void)showGauge {
    JHGaugeChart *chart = [[JHGaugeChart alloc] initWithFrame:[self exampleFrameWithHeight:260]];
    chart.dataInspectionEnabled = YES;
    chart.value = 76;
    chart.unit = @"%";
    chart.bands = @[[[JHGaugeBand alloc] initWithUpperBound:45 color:[UIColor colorWithRed:0.78 green:0.29 blue:0.24 alpha:1]],
                    [[JHGaugeBand alloc] initWithUpperBound:70 color:[UIColor colorWithRed:0.82 green:0.53 blue:0.14 alpha:1]],
                    [[JHGaugeBand alloc] initWithUpperBound:100 color:[UIColor colorWithRed:0.14 green:0.55 blue:0.42 alpha:1]]];
    [self showExampleChart:chart];
}

static const NSTimeInterval JHFinancialDemoEpoch = 1788220800;

typedef NS_ENUM(NSUInteger, JHFinancialDemoExample) {
    JHFinancialDemoExampleIntraday,
    JHFinancialDemoExampleTrend,
    JHFinancialDemoExampleVolume
};

/// 用相同的时间索引生成初始、历史分页和新增样本。
static JHFinancialSample *JHFinancialDemoSample(NSTimeInterval interval, NSUInteger index) {
    double open = 75 + index * 0.08 + sin(index * 0.24) * 4;
    double close = open + cos(index * 1.6) * 2.8;
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:JHFinancialDemoEpoch + index * interval];
    return [[JHFinancialSample alloc] initWithDate:date open:open high:MAX(open, close) + 1
                                             low:MIN(open, close) - 1 close:close volume:80 + (index * 37) % 280];
}

/// 按请求范围生成一个升序页面，不保留重复的全量历史副本。
static NSArray<JHFinancialSample *> *JHFinancialDemoPage(NSTimeInterval interval, NSUInteger start, NSUInteger end) {
    NSMutableArray<JHFinancialSample *> *page = [NSMutableArray arrayWithCapacity:end - start];
    for (NSUInteger index = start; index < end; index++) {
        [page addObject:JHFinancialDemoSample(interval, index)];
    }
    return page;
}

/// 在同一个行情视图中提供周期切换、组合示例和单项指标设置。
- (void)showFinancialChart:(JHFinancialChartStyle)style {
    UISegmentedControl *periods = [[UISegmentedControl alloc] initWithItems:@[@"1m", @"15m", @"1H", @"1D"]];
    periods.selectedSegmentIndex = 3;
    [periods addTarget:self action:@selector(changeFinancialInterval:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:periods];
    self.financialPeriodControl = periods;

    UIButton *latest = [UIButton buttonWithType:UIButtonTypeSystem];
    [latest setTitle:@"回到最新" forState:UIControlStateNormal];
    [latest addTarget:self action:@selector(scrollFinancialToLatest) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:latest];
    self.financialLatestButton = latest;

    UIButton *examples = [UIButton buttonWithType:UIButtonTypeSystem];
    [examples setTitle:@"组合示例" forState:UIControlStateNormal];
    [examples addTarget:self action:@selector(showFinancialExampleOptions:) forControlEvents:UIControlEventTouchUpInside];

    UIButton *indicators = [UIButton buttonWithType:UIButtonTypeSystem];
    [indicators setTitle:@"指标设置" forState:UIControlStateNormal];
    [indicators addTarget:self action:@selector(showFinancialIndicatorOptions:) forControlEvents:UIControlEventTouchUpInside];

    UIButton *scale = [UIButton buttonWithType:UIButtonTypeSystem];
    [scale setTitle:@"价格轴" forState:UIControlStateNormal];
    [scale addTarget:self action:@selector(showFinancialPriceAxisOptions:) forControlEvents:UIControlEventTouchUpInside];

    UIButton *dates = [UIButton buttonWithType:UIButtonTypeSystem];
    [dates setTitle:@"定位时间" forState:UIControlStateNormal];
    [dates addTarget:self action:@selector(showFinancialDateOptions:) forControlEvents:UIControlEventTouchUpInside];

    self.financialMenuButtons = @[examples, indicators, scale, dates];
    for (UIButton *button in self.financialMenuButtons) {
        [self.view addSubview:button];
    }
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectZero];
    chart.style = style;
    chart.risingColor = [UIColor colorWithRed:0.74 green:0.20 blue:0.19 alpha:1];
    chart.fallingColor = [UIColor colorWithRed:0.08 green:0.54 blue:0.32 alpha:1];
    chart.showsLatestPrice = YES;
    chart.showsCrosshairLabels = YES;
    chart.priceDecimalPlaces = 2;
    chart.priceMovingAveragePeriods = @[@7, @25, @99];
    chart.volumeMovingAveragePeriods = @[@5, @10];
    chart.delegate = self;
    self.financialChart = chart;
    [self.view addSubview:chart];
    chart.indicators = JHFinancialIndicatorMACD | JHFinancialIndicatorRSI;
    [self changeFinancialInterval:periods];

    UILabel *sourceLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    sourceLabel.text = @"模拟行情 · 拖动左侧价格轴缩放 · 双击复位";
    sourceLabel.font = [UIFont systemFontOfSize:12];
    sourceLabel.textColor = UIColor.darkGrayColor;
    [self.view addSubview:sourceLabel];
    self.financialHint = sourceLabel;
}

/// 旋转时按安全区重排工具栏和图表，给时间轴及操作提示留出空间。
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.financialChart) {
        [self layoutExampleChart];
        return;
    }
    CGRect safe = self.view.safeAreaLayoutGuide.layoutFrame;
    CGFloat left = CGRectGetMinX(safe) + 10;
    CGFloat width = MAX(0, CGRectGetWidth(safe) - 20);
    CGFloat top = CGRectGetMinY(safe) + 6;
    CGFloat latestWidth = MIN(80, width * 0.28);
    self.financialPeriodControl.frame = CGRectMake(left, top, MAX(0, width - latestWidth - 4), 30);
    self.financialLatestButton.frame = CGRectMake(left + width - latestWidth, top, latestWidth, 30);
    CGFloat menuWidth = MAX(0, width - 6) / self.financialMenuButtons.count;
    [self.financialMenuButtons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger index, BOOL *stop) {
        button.frame = CGRectMake(left + index * (menuWidth + 2), top + 36, menuWidth, 28);
    }];
    CGFloat chartTop = top + 69;
    CGFloat height = MIN(430, MAX(0, CGRectGetMaxY(safe) - chartTop - 24));
    self.financialChart.frame = CGRectMake(left, chartTop, width, height);
    self.financialHint.frame = CGRectMake(left, chartTop + height, width, 24);
}

/// 从演示菜单切换坐标轴类型、恢复自动缩放或调整右侧留白。
- (void)showFinancialPriceAxisOptions:(UIButton *)button {
    JHFinancialChart *chart = self.financialChart;
    NSArray<NSString *> *names = @[@"线性", @"对数", @"百分比"];
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"价格轴"
        message:@"上下拖动左侧价格轴可缩放，双击恢复自动。" preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSUInteger index = 0; index < names.count; index++) {
        NSString *title = chart.priceScaleMode == (NSInteger)index ? [names[index] stringByAppendingString:@" ✓"] : names[index];
        [menu addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            chart.priceScaleMode = (JHFinancialPriceScaleMode)index;
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"恢复自动缩放" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [chart resetPriceRange];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:chart.rightMargin > 0 ? @"取消右侧留白" : @"增加右侧留白"
                                            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        chart.rightMargin = chart.rightMargin > 0 ? 0 : 30;
    }]];
    __weak typeof(self) weakSelf = self;
    [menu addAction:[UIAlertAction actionWithTitle:chart.markers.count ? @"清除样例标注" : @"显示样例标注"
                                            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf toggleFinancialAnnotations];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.sourceView = button;
    menu.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}

/// 使用当前可见样本演示水平线、买卖点与事件标记。
- (void)toggleFinancialAnnotations {
    JHFinancialChart *chart = self.financialChart;
    if (chart.markers.count || chart.priceLines.count) {
        chart.markers = @[];
        chart.priceLines = @[];
        return;
    }
    NSRange window = chart.visibleRange;
    if (window.length < 4) return;
    NSArray<JHFinancialSample *> *samples = chart.samples;
    JHFinancialSample *entry = samples[window.location + window.length / 4];
    JHFinancialSample *event = samples[window.location + window.length / 2];
    JHFinancialSample *exit = samples[window.location + window.length * 3 / 4];
    chart.priceLines = @[[[JHFinancialPriceLine alloc] initWithPrice:event.close title:@"参考价" color:UIColor.darkGrayColor]];
    chart.markers = @[
        [[JHFinancialMarker alloc] initWithCandleDate:entry.date price:entry.close style:JHFinancialMarkerStyleBuy
            title:@"买入" color:UIColor.blueColor],
        [[JHFinancialMarker alloc] initWithCandleDate:event.date price:event.close style:JHFinancialMarkerStyleEvent
            title:@"事件" color:UIColor.purpleColor],
        [[JHFinancialMarker alloc] initWithCandleDate:exit.date price:exit.close style:JHFinancialMarkerStyleSell
            title:@"卖出" color:UIColor.redColor]
    ];
}

/// 在已加载的行情中查看快捷时间范围，或输入日期定位。
- (void)showFinancialDateOptions:(UIButton *)button {
    const struct { NSString * __unsafe_unretained title; NSTimeInterval duration; } ranges[] = {
        {@"最近 24 小时", 86400}, {@"最近 7 天", 7 * 86400}, {@"最近 30 天", 30 * 86400}
    };
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"定位时间"
        message:@"使用已加载的 K 线。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSUInteger index = 0; index < sizeof(ranges) / sizeof(ranges[0]); index++) {
        NSTimeInterval duration = ranges[index].duration;
        [menu addAction:[UIAlertAction actionWithTitle:ranges[index].title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSDate *end = weakSelf.financialLastSample.date;
            [weakSelf.financialChart showDateRangeFrom:[end dateByAddingTimeInterval:-duration] through:end];
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"跳到指定时间" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf promptForFinancialDate];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.sourceView = button;
    menu.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}

/// 使用演示行情的时区解析日期，定位后保留之前的缩放级别。
- (void)promptForFinancialDate {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.timeZone = self.financialChart.dateFormatter.timeZone;
    formatter.dateFormat = @"yyyy-MM-dd HH:mm";
    UIAlertController *prompt = [UIAlertController alertControllerWithTitle:@"跳到指定时间"
        message:@"输入 UTC 时间，格式为 yyyy-MM-dd HH:mm。" preferredStyle:UIAlertControllerStyleAlert];
    [prompt addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = [formatter stringFromDate:self.financialLastSample.date];
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakPrompt = prompt;
    [prompt addAction:[UIAlertAction actionWithTitle:@"定位" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSDate *date = [formatter dateFromString:weakPrompt.textFields.firstObject.text ?: @""];
        if (!date || ![weakSelf.financialChart scrollToDate:date]) {
            weakSelf.financialHint.text = @"无法定位，请检查输入的 UTC 日期和时间";
            return;
        }
        weakSelf.financialHint.text = @"已定位 · 点击“回到最新”可恢复跟随";
    }]];
    [prompt addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:prompt animated:YES completion:nil];
}

/// 使用同一个模拟行情和图表实例切换示例，个人指标设置仍可单独调整。
- (void)showFinancialExampleOptions:(UIButton *)button {
    NSArray<NSString *> *names = @[@"日内盯盘", @"趋势与波动", @"量价与动量"];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"K 线组合示例" message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak JHShowController *controller = self;
    for (NSUInteger i = 0; i < names.count; i++) {
        [sheet addAction:[UIAlertAction actionWithTitle:names[i] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [controller applyFinancialExample:(JHFinancialDemoExample)i];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = button;
    sheet.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

/// 每个示例给出指标、周期和视口，分别演示跟盘、回看历史和跨面板查值。
- (void)applyFinancialExample:(JHFinancialDemoExample)example {
    NSInteger period;
    NSRange range;
    JHFinancialIndicators indicators;
    NSString *hint;
    switch (example) {
        case JHFinancialDemoExampleIntraday:
            period = 1; // 15m
            range = NSMakeRange(NSNotFound, 60);
            indicators = JHFinancialIndicatorEMA | JHFinancialIndicatorVWAP | JHFinancialIndicatorMACD;
            hint = @"模拟行情 · 滑回右端继续跟盘";
            break;
        case JHFinancialDemoExampleTrend:
            period = 2; // 1H
            range = NSMakeRange(0, 72);
            indicators = JHFinancialIndicatorBollingerBands | JHFinancialIndicatorSupertrend |
                         JHFinancialIndicatorATR | JHFinancialIndicatorDMI;
            hint = @"模拟行情 · 向右拖动加载更早 K 线";
            break;
        case JHFinancialDemoExampleVolume:
            period = 3; // 1D
            range = NSMakeRange(NSNotFound, 48);
            indicators = JHFinancialIndicatorKDJ | JHFinancialIndicatorOBV | JHFinancialIndicatorRSI;
            hint = @"模拟行情 · 长按成交量或指标查值";
            break;
        default:
            return;
    }

    JHFinancialChart *chart = self.financialChart;
    chart.showsVolume = example != JHFinancialDemoExampleTrend;
    chart.priceMovingAveragePeriods = example == JHFinancialDemoExampleVolume ? @[@7, @25] : @[];
    chart.volumeMovingAveragePeriods = chart.showsVolume ? @[@5, @10] : @[];
    chart.indicators = indicators;
    if (self.financialPeriodControl.selectedSegmentIndex != period) {
        self.financialPeriodControl.selectedSegmentIndex = period;
        [self changeFinancialInterval:self.financialPeriodControl];
    }
    chart.visibleRange = range;
    NSRange visible = chart.visibleRange;
    NSUInteger selection = example == JHFinancialDemoExampleVolume && visible.length >= 12
        ? NSMaxRange(visible) - 12 : NSNotFound;
    [chart selectSampleAtIndex:selection];
    self.financialHint.text = hint;
}

/// 在窄屏也能逐项切换指标，保留图表的时间周期和缩放位置。
- (void)showFinancialIndicatorOptions:(UIButton *)button {
    NSArray<NSString *> *names = @[@"MACD", @"RSI", @"EMA", @"BOLL", @"KDJ", @"VWAP", @"ATR", @"OBV", @"DMI / ADX", @"Supertrend"];
    const JHFinancialIndicators flags[] = {JHFinancialIndicatorMACD, JHFinancialIndicatorRSI, JHFinancialIndicatorEMA,
        JHFinancialIndicatorBollingerBands, JHFinancialIndicatorKDJ, JHFinancialIndicatorVWAP, JHFinancialIndicatorATR,
        JHFinancialIndicatorOBV, JHFinancialIndicatorDMI, JHFinancialIndicatorSupertrend};
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"K 线指标" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak JHFinancialChart *chart = self.financialChart;
    JHFinancialIndicators all = JHFinancialIndicatorNone;
    for (NSUInteger i = 0; i < names.count; i++) {
        JHFinancialIndicators flag = flags[i];
        all |= flag;
        NSString *title = chart.indicators & flag ? [@"✓ " stringByAppendingString:names[i]] : names[i];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            chart.indicators ^= flag;
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"全部开启" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        chart.indicators = all;
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"全部关闭" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        chart.indicators = JHFinancialIndicatorNone;
    }]];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"编辑指标参数" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf editFinancialIndicatorParameters];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"恢复副图高度" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [chart resetIndicatorPanelHeights];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = button;
    sheet.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

/// 读取演示输入里的数值列表，允许中英文逗号和字段两侧的空白。
static NSArray<NSNumber *> *JHFinancialDemoNumbers(NSString *text) {
    NSString *normalized = [text stringByReplacingOccurrencesOfString:@"，" withString:@","];
    NSMutableArray<NSNumber *> *values = [NSMutableArray array];
    for (NSString *field in [normalized componentsSeparatedByString:@","]) {
        NSScanner *scanner = [NSScanner scannerWithString:[field stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]];
        scanner.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        double value = 0;
        if (![scanner scanDouble:&value] || !scanner.isAtEnd || !isfinite(value) || value <= 0) return nil;
        [values addObject:@(value)];
    }
    return values;
}

/// 检查演示中所有以 K 线根数为单位的设置。
static BOOL JHFinancialDemoPeriodsAreValid(NSArray<NSNumber *> *values) {
    for (NSNumber *value in values) {
        double period = value.doubleValue;
        if (period < 1 || period >= (double)NSUIntegerMax || period != floor(period)) return NO;
    }
    return YES;
}

/// 用同一个表单配置四组指标，保存前验证整组输入。
- (void)editFinancialIndicatorParameters {
    JHFinancialChart *chart = self.financialChart;
    NSMutableArray<NSString *> *ema = [NSMutableArray array];
    for (NSNumber *period in chart.emaPeriods) [ema addObject:period.stringValue];
    NSArray<NSString *> *labels = @[@"MACD 快线, 慢线, 信号", @"RSI 周期", @"EMA 周期，以逗号分隔", @"BOLL 周期, 倍数"];
    NSArray<NSString *> *defaults = @[
        [NSString stringWithFormat:@"%lu,%lu,%lu", (unsigned long)chart.macdFastPeriod,
            (unsigned long)chart.macdSlowPeriod, (unsigned long)chart.macdSignalPeriod],
        [NSString stringWithFormat:@"%lu", (unsigned long)chart.rsiPeriod],
        [ema componentsJoinedByString:@","],
        [NSString stringWithFormat:@"%lu,%g", (unsigned long)chart.bollingerPeriod, chart.bollingerDeviationMultiplier]
    ];
    UIAlertController *form = [UIAlertController alertControllerWithTitle:@"指标参数"
        message:@"依次填写 MACD、RSI、EMA 和布林带。EMA 最多六条。" preferredStyle:UIAlertControllerStyleAlert];
    for (NSUInteger i = 0; i < labels.count; i++) {
        [form addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.accessibilityLabel = labels[i];
            field.placeholder = labels[i];
            field.text = defaults[i];
        }];
    }
    __weak UIAlertController *weakForm = form;
    __weak typeof(self) weakSelf = self;
    [form addAction:[UIAlertAction actionWithTitle:@"应用" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSArray<UITextField *> *fields = weakForm.textFields;
        NSArray<NSNumber *> *macd = JHFinancialDemoNumbers(fields[0].text);
        NSArray<NSNumber *> *rsi = JHFinancialDemoNumbers(fields[1].text);
        NSString *emaInput = [fields[2].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSArray<NSNumber *> *emaPeriods = emaInput.length ? JHFinancialDemoNumbers(emaInput) : @[];
        NSArray<NSNumber *> *boll = JHFinancialDemoNumbers(fields[3].text);
        BOOL valid = macd.count == 3 && rsi.count == 1 && emaPeriods && emaPeriods.count <= 6 && boll.count == 2 &&
            JHFinancialDemoPeriodsAreValid(macd) && JHFinancialDemoPeriodsAreValid(rsi) &&
            JHFinancialDemoPeriodsAreValid(emaPeriods) && JHFinancialDemoPeriodsAreValid(@[boll[0]]) &&
            macd[0].unsignedIntegerValue < macd[1].unsignedIntegerValue;
        if (!valid || ![chart setBollingerPeriod:boll[0].unsignedIntegerValue deviationMultiplier:boll[1].doubleValue]) {
            weakSelf.financialHint.text = @"参数无效 · 请使用正整数周期及有效倍数";
            return;
        }
        [chart setMACDFastPeriod:macd[0].unsignedIntegerValue slowPeriod:macd[1].unsignedIntegerValue
                  signalPeriod:macd[2].unsignedIntegerValue];
        chart.rsiPeriod = rsi[0].unsignedIntegerValue;
        chart.emaPeriods = emaPeriods;
        weakSelf.financialHint.text = @"已更新参数 · 拖动副图右上短线调整高度";
    }]];
    [form addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:form animated:YES completion:nil];
}

/// 切换时间周期时替换初始页面，重置上一周期的手势及历史请求。
- (void)changeFinancialInterval:(UISegmentedControl *)control {
    const NSTimeInterval intervals[] = {60, 900, 3600, 86400};
    self.financialInterval = intervals[control.selectedSegmentIndex];
    self.financialTick = 0;
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = self.financialInterval < 86400 ? @"MM-dd HH:mm" : @"MM-dd";
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    self.financialChart.dateFormatter = formatter;
    self.financialChart.markers = @[];
    self.financialChart.priceLines = @[];
    NSArray<JHFinancialSample *> *samples = JHFinancialDemoPage(self.financialInterval, 480, 720);
    self.financialLastSample = samples.lastObject;
    [self.financialChart resetWithSamples:samples];
}

/// 用公共接口返回到正在更新的末端。
- (void)scrollFinancialToLatest {
    [self.financialChart scrollToLatest];
}

/// 只在行情演示可见时运行模拟行情。
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.financialChart && !self.financialTimer) {
        self.financialTimer = [NSTimer scheduledTimerWithTimeInterval:0.8 target:self
                                                            selector:@selector(advanceFinancialDemo:) userInfo:nil repeats:YES];
    }
}

/// 退出演示后释放计时器，避免后台绘制及循环持有。
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.financialTimer invalidate];
    self.financialTimer = nil;
}

/// 模拟同周期内的报价更新，每五次更新追加一根新 K 线。
- (void)advanceFinancialDemo:(NSTimer *)timer {
    JHFinancialSample *last = self.financialLastSample;
    NSTimeInterval interval = self.financialInterval;
    NSUInteger index = (NSUInteger)llround((last.date.timeIntervalSince1970 - JHFinancialDemoEpoch) / interval);
    self.financialTick++;
    JHFinancialSample *next;
    if (self.financialTick % 5 == 0) {
        next = JHFinancialDemoSample(interval, index + 1);
    } else {
        double close = last.close + 0.35 * sin(self.financialTick * 1.8);
        next = [[JHFinancialSample alloc] initWithDate:last.date open:last.open high:MAX(last.high, close)
                                                  low:MIN(last.low, close) close:close volume:last.volume + 12];
    }
    if ([self.financialChart upsertSample:next]) self.financialLastSample = next;
}

/// 模拟加载上一页，只返回早于图上第一根的时间段。
- (void)financialChart:(JHFinancialChart *)chart loadHistoryBeforeDate:(NSDate *)date
             completion:(JHFinancialHistoryCompletion)completion {
    NSTimeInterval interval = self.financialInterval;
    NSUInteger end = (NSUInteger)llround((date.timeIntervalSince1970 - JHFinancialDemoEpoch) / interval);
    NSUInteger start = end > 120 ? end - 120 : 0;
    completion(JHFinancialDemoPage(interval, start, end), start > 0);
}

/// 展示分组区间、带估计值的置信区间或样本分布。
- (void)showIntervals:(JHIntervalChartStyle)style {
    JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:[self exampleFrameWithHeight:290]];
    chart.dataInspectionEnabled = YES;
    chart.style = style;
    if (style == JHIntervalChartStyleBoxPlot) {
        chart.xLabels = @[@"A 组", @"B 组", @"C 组", @"D 组"];
        chart.samples = @[[JHIntervalSample boxWithValues:@[@11, @14, @15, @16, @18, @18, @20, @37]],
                          [JHIntervalSample boxWithValues:@[@8, @13, @15, @19, @21, @23, @25]],
                          [JHIntervalSample boxWithValues:@[@11, @12, @16, @22, @25, @25, @29, @32]],
                          [JHIntervalSample boxWithValues:@[@2, @18, @20, @22, @23, @27, @28, @30]]];
    } else {
        chart.xLabels = @[@"一月", @"二月", @"三月", @"四月", @"五月", @"六月"];
        chart.samples = @[[JHIntervalSample rangeFrom:8 to:19 estimate:12],
                          [JHIntervalSample rangeFrom:12 to:24 estimate:16],
                          [JHIntervalSample rangeFrom:13 to:26 estimate:19],
                          [JHIntervalSample rangeFrom:11 to:22 estimate:17],
                          [JHIntervalSample rangeFrom:16 to:33 estimate:26],
                          [JHIntervalSample rangeFrom:17 to:37 estimate:29]];
    }
    [self showExampleChart:chart];
}

/// 展示工作时段的矩阵热力图，或将日数据排成按周浏览的日历。
- (void)showHeatmap:(BOOL)calendarStyle {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:[self exampleFrameWithHeight:270]];
    chart.dataInspectionEnabled = YES;
    chart.colorDomain = @[@0, @60];
    if (calendarStyle) {
        NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
        calendar.firstWeekday = 2;
        NSDateComponents *components = [NSDateComponents new];
        components.year = 2026;
        components.month = 9;
        components.day = 1;
        NSDate *start = [calendar dateFromComponents:components], *end = start;
        NSMutableDictionary *daily = [NSMutableDictionary dictionary];
        for (NSUInteger day = 0; day < 66; day++) {
            end = [calendar dateByAddingUnit:NSCalendarUnitDay value:day toDate:start options:0];
            if (day % 9) daily[end] = @((day * day + 11 * day + 5) % 61);
        }
        [chart setCalendarValues:daily fromDate:start throughDate:end calendar:calendar];
    } else {
        chart.xLabels = @[@"08:00", @"10:00", @"12:00", @"14:00", @"16:00", @"18:00"];
        chart.yLabels = @[@"周一", @"周二", @"周三", @"周四", @"周五"];
        chart.values = @[@[@10, @28, @37, @53, @39, @12],
                         @[@15, @33, @45, @57, @34, @16],
                         @[@9, @40, NSNull.null, @60, @44, @13],
                         @[@12, @34, @39, @49, @37, @14],
                         @[@17, @29, @32, @42, @32, @21]];
    }
    [self showExampleChart:chart];
}

/// 将一组原始测量值分箱，展示相邻区间的频数。
- (void)showHistogram {
    JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:[self exampleFrameWithHeight:290]];
    chart.dataInspectionEnabled = YES;
    chart.samples = @[@36, @41, @42, @45, @48, @50, @50, @52, @53, @54, @56, @58,
                      @59, @60, @62, @64, @65, @66, @67, @71, @75, @81];
    chart.binEdges = @[@30, @40, @50, @60, @70, @80, @90];
    [self showExampleChart:chart];
}

/// 在同一组时间数据上展示实际累计值或百分比构成。
- (void)showStackedAreas:(JHLineChartAreaStacking)stacking {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:290]];
    chart.contentInsets = UIEdgeInsetsMake(24, 38, 24, 16);
    chart.xLineDataArr = @[@"一月", @"二月", @"三月", @"四月", @"五月", @"六月"];
    chart.valueArr = @[@[@12, @18, @17, @25, @20, @29],
                       @[@15, @14, @19, @21, @26, @18],
                       @[@7, @12, @11, @15, @19, @22]];
    NSArray<UIColor *> *colors = @[[UIColor colorWithRed:0.13 green:0.36 blue:0.70 alpha:1],
                                   [UIColor colorWithRed:0.07 green:0.52 blue:0.42 alpha:1],
                                   [UIColor colorWithRed:0.75 green:0.35 blue:0.10 alpha:1]];
    chart.valueLineColorArr = colors;
    chart.contentFillColorArr = @[[colors[0] colorWithAlphaComponent:0.36],
                                 [colors[1] colorWithAlphaComponent:0.36],
                                 [colors[2] colorWithAlphaComponent:0.36]];
    chart.contentFill = YES;
    chart.areaStacking = stacking;
    chart.hasPoint = NO;
    chart.showPointDescription = NO;
    chart.showValueLeadingLine = NO;
    chart.showYLevelLine = YES;
    [self showExampleChart:chart];
}

/// 用纵横坐标与独立的面积值展示气泡图。
- (void)showBubbleChart {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:[self exampleFrameWithHeight:290]];
    chart.dataInspectionEnabled = YES;
    chart.contentInsets = UIEdgeInsetsMake(24, 38, 28, 16);
    chart.maxRadius = 28;
    chart.valueDataArray = @[[NSValue valueWithCGPoint:CGPointMake(-2, -1)],
                             [NSValue valueWithCGPoint:CGPointMake(0, 2)],
                             [NSValue valueWithCGPoint:CGPointMake(3, 2)],
                             [NSValue valueWithCGPoint:CGPointMake(7, 5)]];
    chart.bubbleSizeArray = @[@3, @4, @9, @16];
    chart.levelEnable = YES;
    chart.levelValueArray = @[@0, @3];
    chart.levelColorArray = @[[UIColor colorWithRed:0.85 green:0.30 blue:0.24 alpha:0.8],
                             [UIColor colorWithRed:0.16 green:0.46 blue:0.76 alpha:0.8],
                             [UIColor colorWithRed:0.13 green:0.60 blue:0.48 alpha:0.8]];
    [self showExampleChart:chart];
}

/// 用数值位置和三个等级的颜色展示散点分布。
- (void)showScatterChart {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:[self exampleFrameWithHeight:310]];
    chart.dataInspectionEnabled = YES;
    chart.contentInsets = UIEdgeInsetsMake(18, 34, 26, 14);
    chart.xLineDataArray = @[@0, @2, @4, @6, @8, @10];
    chart.maxRadius = 9;
    chart.levelEnable = YES;
    chart.levelValueArray = @[@5, @10];
    chart.levelColorArray = @[
        [UIColor colorWithRed:0.14 green:0.44 blue:0.76 alpha:0.85],
        [UIColor colorWithRed:0.07 green:0.56 blue:0.52 alpha:0.85],
        [UIColor colorWithRed:0.79 green:0.37 blue:0.15 alpha:0.85]
    ];
    const CGPoint samples[] = {
        {0.6, 2}, {1.0, 3.8}, {1.4, 2.9}, {1.7, 5.5}, {2.0, 4.4}, {2.6, 6.1},
        {2.9, 3.3}, {3.1, 7.6}, {3.7, 5.7}, {4.0, 8.6}, {4.3, 6.4}, {4.8, 7.4},
        {5.1, 10.5}, {5.5, 8.1}, {5.9, 9.7}, {6.1, 7.9}, {6.6, 10.9}, {6.8, 8.7},
        {7.3, 12.7}, {7.9, 10.1}, {8.3, 13.8}, {8.8, 11.5}, {9.3, 14}
    };
    NSMutableArray<NSValue *> *points = [NSMutableArray array];
    for (NSUInteger i = 0; i < sizeof(samples) / sizeof(samples[0]); i++) {
        [points addObject:[NSValue valueWithCGPoint:samples[i]]];
    }
    chart.valueDataArray = points;
    [self showExampleChart:chart];
}

/// 使用同一段采样展示正值波形和以零为中心的双向波形。
- (void)showWave:(JHWaveChartType)type {
    JHWaveChart *chart = [[JHWaveChart alloc] initWithFrame:[self exampleFrameWithHeight:275] andType:type];
    chart.dataInspectionEnabled = YES;
    chart.contentInsets = UIEdgeInsetsMake(18, 16, 28, 16);
    chart.xAndYLineColor = [UIColor colorWithRed:0.04 green:0.43 blue:0.49 alpha:1];
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:41];
    NSMutableArray<NSNumber *> *values = [NSMutableArray arrayWithCapacity:41];
    for (NSUInteger i = 0; i <= 40; i++) {
        double amplitude = (1 + 0.35 * sin(i * 0.15)) * sin(i * 0.54);
        [values addObject:@(type == JHWaveChartUpType ? fabs(amplitude) : amplitude)];
        [labels addObject:i % 8 == 0 ? [NSString stringWithFormat:@"%lu s", (unsigned long)(i / 4)] : @""];
    }
    chart.xLineDataArr = labels;
    chart.valueDataArr = values;
    [self showExampleChart:chart];
}

-(void)columnChart:(JHColumnChart*)chart columnItem:(UIView *)item didClickAtIndexRow:(NSIndexPath *)indexPath{
    NSLog(@"%@",indexPath);
}

-(void)columnChart:(JHColumnChart*)chart columnItem:(JHColumnItem *)item didClickAtIndexPath:(JHIndexPath *)indexPath{
    self.navigationItem.title = [NSString stringWithFormat:@"柱 · 第 %lu 组", (unsigned long)indexPath.section + 1];
}

/// 显示折线所选的原始组和数值。
- (void)columnChart:(JHColumnChart *)chart didSelectLineValue:(double)value atGroup:(NSUInteger)group {
    self.navigationItem.title = [NSString stringWithFormat:@"线 · %@ · %.1f", chart.xShowInfoText[group], value];
}

/// 在导航栏显示选中的原始单元格值。
- (void)tableChart:(JHTableChart *)chart didSelectCellAtRow:(NSInteger)row column:(NSInteger)column
             subRow:(NSInteger)subRow value:(id)value {
    self.navigationItem.title = [value description];
}

/// 显示选中的列标题。
- (void)tableChart:(JHTableChart *)chart didSelectColumnTitleAtIndex:(NSInteger)column {
    self.navigationItem.title = chart.colTitleArr[column];
}

/// 点击表头时显示表格标题。
- (void)tableChartDidSelectTitle:(JHTableChart *)chart {
    self.navigationItem.title = chart.tableTitleString;
}












/// 阶梯线按事件实际时间绘图，用近一年高密度数据验证手势。
- (void)showStepTimeSeries {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:[self exampleFrameWithHeight:340]];
    chart.contentInsets = UIEdgeInsetsMake(34, 44, 34, 18);
    chart.animationDuration = 0;
    chart.enablesViewportInteraction = YES;
    chart.stepMode = JHLineChartStepModeAfter;
    chart.hasPoint = NO;
    chart.showPointDescription = NO;
    chart.showValueLeadingLine = NO;
    chart.showYLevelLine = YES;
    chart.accessibilityIdentifier = @"step-time-series";
    chart.chartTitle = @"库存变动";
    chart.topDescription = @"双指缩放 · 滑动浏览 · 长按查看原始值";
    chart.chartAccessibilityXTitle = @"实际变动时间";
    chart.chartAccessibilityYTitle = @"库存";
    chart.chartAccessibilitySeriesNames = @[@"库存"];
    chart.chartAccessibilitySummary = @"不等间隔的库存变动，库存量维持不变直到下一次记录。";
    NSDate *origin = [NSDate dateWithTimeIntervalSince1970:1735689600];
    NSMutableArray *times = [NSMutableArray array], *stock = [NSMutableArray array];
    for (NSUInteger i = 0; i < 1200; i++) {
        [times addObject:[origin dateByAddingTimeInterval:i * 25000 + i * i % 20000]];
        [stock addObject:@(85 + 30 * cos(i / 22.0) - 2 * (i % 12))];
    }
    chart.xLineDataArr = @[];
    chart.xValues = times;
    chart.valueArr = @[stock];
    [chart setViewportFromFraction:0.87 toFraction:1];
    __weak typeof(self) weakSelf = self;
    chart.selectionHandler = ^(JHLineChart *sender, NSUInteger series, NSUInteger index, double value) {
        weakSelf.navigationItem.title = [NSString stringWithFormat:@"库存 %.0f · 第 %lu 次记录", value, (unsigned long)index + 1];
    };
    [self showExampleChart:chart];
}

/// 并排比较不同业务单元的实际值和目标。
- (void)showBulletChart {
    JHBulletChart *chart = [[JHBulletChart alloc] initWithFrame:[self exampleFrameWithHeight:220]];
    chart.dataInspectionEnabled = YES;
    NSArray *ranges = @[@60, @85, @110];
    chart.items = @[
        [[JHBulletItem alloc] initWithTitle:@"一店" value:81 target:85 rangeLimits:ranges],
        [[JHBulletItem alloc] initWithTitle:@"二店" value:96 target:90 rangeLimits:ranges],
        [[JHBulletItem alloc] initWithTitle:@"三店" value:58 target:75 rangeLimits:ranges],
        [[JHBulletItem alloc] initWithTitle:@"四店" value:106 target:100 rangeLimits:ranges],
    ];
    [self showExampleChart:chart];
}

/// 显示中位数接近但分布形状不同的延迟数据。
- (void)showViolinChart {
    JHViolinChart *chart = [[JHViolinChart alloc] initWithFrame:[self exampleFrameWithHeight:300]];
    chart.dataInspectionEnabled = YES;
    NSMutableArray *first = [NSMutableArray array], *second = [NSMutableArray array], *third = [NSMutableArray array];
    for (NSUInteger i = 0; i < 240; i++) {
        double noise = sin(i * 2.13) * 6 + cos(i * 0.731) * 3;
        [first addObject:@(35 + noise)];
        [second addObject:@((i % 2 ? 22 : 48) + noise)];
        [third addObject:@(42 + noise * 2 + i % 8)];
    }
    chart.sampleGroups = @[first, second, third];
    chart.groupTitles = @[@"服务 A", @"服务 B", @"服务 C"];
    chart.groupColors = @[UIColor.blueColor, UIColor.purpleColor, UIColor.orangeColor];
    [self showExampleChart:chart];
}

/// 用模拟的按价成交记录展示成交量峰值和价值区。
- (void)showVolumeProfile {
    JHVolumeProfileChart *chart = [[JHVolumeProfileChart alloc] initWithFrame:[self exampleFrameWithHeight:320]];
    chart.dataInspectionEnabled = YES;
    NSMutableArray *trades = [NSMutableArray array];
    for (NSUInteger i = 0; i < 500; i++) {
        double price = 116 + 5 * sin(i * 0.132) + 1.4 * cos(i * 0.83);
        [trades addObject:[[JHPriceVolumeSample alloc] initWithPrice:price volume:6 + i % 19]];
    }
    chart.minimumPrice = @109;
    chart.maximumPrice = @123;
    chart.binCount = 22;
    [self showExampleChart:chart];
}

/// 展示有环、双向连接及自连的服务拓扑。
- (void)showNetworkChart {
    JHNetworkChart *chart = [[JHNetworkChart alloc] initWithFrame:[self exampleFrameWithHeight:340]];
    chart.contentInsets = UIEdgeInsetsMake(16, 16, 16, 48);
    chart.nodeTitles = @[@"客户端", @"网关", @"订单", @"支付", @"缓存", @"消息队列", @"报表", @"日志"];
    NSArray *pairs = @[@[@0,@1], @[@1,@2], @[@1,@3], @[@2,@4], @[@3,@5], @[@5,@2], @[@2,@3], @[@3,@2], @[@6,@6]];
    NSMutableArray *links = [NSMutableArray array];
    for (NSArray<NSNumber *> *pair in pairs) {
        [links addObject:[[JHNetworkLink alloc] initWithSourceIndex:pair[0].unsignedIntegerValue
                                                      targetIndex:pair[1].unsignedIntegerValue]];
    }
    chart.links = links;
    chart.directed = YES;
    __weak typeof(self) weakSelf = self;
    chart.selectionHandler = ^(JHNetworkChart *sender, NSUInteger index) {
        weakSelf.navigationItem.title = sender.nodeTitles[index];
    };
    [self showExampleChart:chart];
}

/// 展示跨行组别和跨列标题，点击合并区域任一点返回左上单元格。
- (void)showMergedTable {
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:[self exampleFrameWithHeight:0]];
    table.tableTitleString = @"周报";
    table.minHeightItems = 36;
    table.automaticallySizesRows = YES;
    table.dataArr = @[@[@"", @"请求指标", @"", @"备注"], @[@"一区", @"总量", @"成功率", @"对照组"],
                      @[@"", @"2200", @"98.7%", @"上周"], @[@"二区", @"3100", @"99.1%", @"本周"],
                      @[@"", @"2700", @"97.9%", @"上周"]];
    table.cellSpans = @[
        [[JHTableCellSpan alloc] initWithRows:NSMakeRange(0, 1) columns:NSMakeRange(1, 2)],
        [[JHTableCellSpan alloc] initWithRows:NSMakeRange(1, 2) columns:NSMakeRange(0, 1)],
        [[JHTableCellSpan alloc] initWithRows:NSMakeRange(3, 2) columns:NSMakeRange(0, 1)],
    ];
    table.delegate = self;
    [self showExampleChart:table];
}

/// 两张图共享业务时间，通过可切换模式体验点、区间和实时追加。
- (void)showLinkedTrends {
    JHChart *container = [[JHChart alloc] initWithFrame:[self exampleFrameWithHeight:548]];
    CGFloat width = CGRectGetWidth(container.bounds);
    UISegmentedControl *mode = [[UISegmentedControl alloc] initWithItems:@[@"滑动", @"选区"]];
    mode.selectedSegmentIndex = 0;
    mode.frame = CGRectMake(12, 4, 140, 32);
    [container addSubview:mode];

    JHLineChart *overview = [[JHLineChart alloc] initWithFrame:CGRectMake(0, 85, width, 210)];
    JHLineChart *detail = [[JHLineChart alloc] initWithFrame:CGRectMake(0, 314, width, 206)];
    NSDate *origin = [NSDate dateWithTimeIntervalSince1970:1735689600];
    NSMutableArray *dates = [NSMutableArray array], *first = [NSMutableArray array], *second = [NSMutableArray array], *third = [NSMutableArray array];
    for (NSUInteger i = 0; i < 24; i++) {
        [dates addObject:[origin dateByAddingTimeInterval:i * 60]];
        [first addObject:@(24 + 6 * sin(i / 3.0))];
        [second addObject:@(18 + 4 * cos(i / 3.0))];
        [third addObject:@(90 + 30 * sin(i / 3.0))];
    }
    for (JHLineChart *chart in @[overview, detail]) {
        chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        chart.xValues = dates;
        chart.contentInsets = UIEdgeInsetsMake(25, 42, 27, 10);
        chart.enablesViewportInteraction = YES;
        chart.animationDuration = 0;
        chart.hasPoint = NO;
        chart.showPointDescription = NO;
        chart.showValueLeadingLine = NO;
        chart.showsAllSeriesInSelection = YES;
        chart.streamCapacity = 60;
        NSDateFormatter *formatter = [NSDateFormatter new];
        formatter.dateFormat = @"HH:mm";
        chart.xDateFormatter = formatter;
        [container addSubview:chart];
    }
    overview.accessibilityIdentifier = @"linked-overview";
    detail.accessibilityIdentifier = @"linked-detail";
    overview.topDescription = @"服务延迟（毫秒）";
    overview.seriesNames = @[@"服务 A", @"服务 B"];
    overview.valueLineColorArr = @[UIColor.blueColor, UIColor.purpleColor];
    overview.valueArr = @[first, second];
    detail.topDescription = @"请求量";
    detail.seriesNames = @[@"请求"];
    detail.valueLineColorArr = @[UIColor.orangeColor];
    detail.valueArr = @[third];
    UIScrollView *legend = overview.seriesLegendView;
    legend.frame = CGRectMake(12, 41, MAX(0, width - 24), 44);
    legend.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [container addSubview:legend];

    __weak JHLineChart *peer = detail;
    __weak typeof(self) owner = self;
    overview.domainSelectionHandler = ^(JHLineChart *chart, id x, NSDictionary *values) { [peer selectXValue:x]; };
    overview.rangeSelectionHandler = ^(JHLineChart *chart, id lower, id upper) {
        if ([peer selectXRangeFrom:lower to:upper]) {
            owner.navigationItem.title = [NSString stringWithFormat:@"已联动 %@–%@",
                [chart.xDateFormatter stringFromDate:lower], [chart.xDateFormatter stringFromDate:upper]];
        }
    };
    self.trendOverview = overview;
    self.trendDetail = detail;
    [mode addTarget:self action:@selector(changeTrendMode:) forControlEvents:UIControlEventValueChanged];
    UIButton *append = [UIButton buttonWithType:UIButtonTypeSystem];
    append.frame = CGRectMake(162, 0, 116, 40);
    [append setTitle:@"追加一分钟" forState:UIControlStateNormal];
    [append addTarget:self action:@selector(appendTrendMinute:) forControlEvents:UIControlEventTouchUpInside];
    [container addSubview:append];
    [self showExampleChart:container];
    [overview showAnimation];
    [detail showAnimation];
}

/// 单指选区和视口平移使用同一手势入口。
- (void)changeTrendMode:(UISegmentedControl *)control {
    self.trendOverview.enablesRangeSelection = control.selectedSegmentIndex == 1;
    [self.trendOverview clearXRangeSelection];
    [self.trendDetail clearXRangeSelection];
}

/// 用批量追加入口给两张图写入同一个时间点。
- (void)appendTrendMinute:(UIButton *)button {
    NSDate *last = self.trendOverview.xValues.lastObject;
    NSDate *next = [last dateByAddingTimeInterval:60];
    double phase = next.timeIntervalSinceReferenceDate / 180;
    [self.trendOverview appendXValues:@[next] seriesValues:@[@[@(24 + 6 * sin(phase))], @[@(18 + 4 * cos(phase))]]];
    if ([self.trendDetail appendXValues:@[next] seriesValues:@[@[@(90 + 30 * sin(phase))]]]) {
        NSDateFormatter *formatter = self.trendOverview.xDateFormatter;
        self.navigationItem.title = [NSString stringWithFormat:@"已追加 %@", [formatter stringFromDate:next]];
    }
}

/// 用故障类别展示累计贡献，并保留原始类别索引。
- (void)showParetoChart {
    JHParetoChart *chart = [[JHParetoChart alloc] initWithFrame:[self exampleFrameWithHeight:310]];
    chart.categoryTitles = @[@"超时", @"配置", @"网络", @"上游", @"其它"];
    chart.categoryValues = @[@84, @24, @49, @11, @6];
    __weak typeof(self) owner = self;
    chart.categorySelectionHandler = ^(JHParetoChart *sender, NSUInteger index, double count, double percentage) {
        owner.navigationItem.title = [NSString stringWithFormat:@"%@ · %.0f · %.1f%%",
                                      sender.categoryTitles[index], count, percentage];
    };
    [self showExampleChart:chart];
}

/// 示例仅使用模拟挂单，两个方向从各自最优价向外累计。
- (void)showOrderBookDepth {
    JHOrderBookDepthChart *chart = [[JHOrderBookDepthChart alloc] initWithFrame:[self exampleFrameWithHeight:305]];
    chart.contentInsets = UIEdgeInsetsMake(30, 45, 30, 16);
    chart.animationDuration = 0;
    chart.enablesViewportInteraction = YES;
    chart.showsAllSeriesInSelection = YES;
    chart.seriesNames = @[@"买盘", @"卖盘"];
    NSMutableArray *bids = [NSMutableArray array], *asks = [NSMutableArray array];
    for (NSUInteger level = 0; level < 12; level++) {
        [bids addObject:[[JHOrderBookLevel alloc] initWithPrice:99.5 - level * 0.5 quantity:4 + level % 3]];
        [asks addObject:[[JHOrderBookLevel alloc] initWithPrice:100.5 + level * 0.5 quantity:3 + level % 5]];
    }
    chart.bids = bids;
    chart.asks = asks;
    chart.topDescription = @"模拟订单簿 · 买价 99.5 / 卖价 100.5";
    [self showExampleChart:chart];
}

/// 两期颜色固定，便于看出各地区变化的方向。
- (void)showDumbbellChart {
    JHDumbbellChart *chart = [[JHDumbbellChart alloc] initWithFrame:[self exampleFrameWithHeight:315]];
    chart.firstTitle = @"上月";
    chart.secondTitle = @"本月";
    chart.items = @[
        [[JHDumbbellItem alloc] initWithTitle:@"华东" firstValue:42 secondValue:65],
        [[JHDumbbellItem alloc] initWithTitle:@"华南" firstValue:61 secondValue:48],
        [[JHDumbbellItem alloc] initWithTitle:@"华北" firstValue:30 secondValue:51],
        [[JHDumbbellItem alloc] initWithTitle:@"西南" firstValue:37 secondValue:37]
    ];
    [self showExampleChart:chart];
}

/// 展开部门查看子团队，重新打开分支时保留内部状态。
- (void)showTreeChart {
    JHTreeChart *chart = [[JHTreeChart alloc] initWithFrame:[self exampleFrameWithHeight:420]];
    JHHierarchyNode *ios = [[JHHierarchyNode alloc] initWithTitle:@"iOS" weight:4];
    JHHierarchyNode *android = [[JHHierarchyNode alloc] initWithTitle:@"Android" weight:4];
    JHHierarchyNode *mobile = [[JHHierarchyNode alloc] initWithTitle:@"移动端" children:@[ios, android]];
    JHHierarchyNode *web = [[JHHierarchyNode alloc] initWithTitle:@"Web" weight:3];
    JHHierarchyNode *engine = [[JHHierarchyNode alloc] initWithTitle:@"研发" children:@[mobile, web]];
    JHHierarchyNode *support = [[JHHierarchyNode alloc] initWithTitle:@"客户支持" weight:2];
    chart.root = [[JHHierarchyNode alloc] initWithTitle:@"产品团队" children:@[engine, support]];
    [self showExampleChart:chart];
}

@end
