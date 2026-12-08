//
//  JHShowController.m
//  JHChartDemo
//
//  Created by cjatech-简豪 on 16/4/12.
//  Copyright © 2016年 JH. All rights reserved.
//

#import "JHShowController.h"
#import "JHChartHeader.h"
#define k_MainBoundsWidth [UIScreen mainScreen].bounds.size.width
#define k_MainBoundsHeight [UIScreen mainScreen].bounds.size.height
@interface JHShowController ()<JHColumnChartDelegate,JHTableChartDelegate,JHFinancialChartDelegate>
@property (nonatomic, strong) JHFinancialChart *financialChart;
@property (nonatomic, strong) UISegmentedControl *financialPeriodControl;
@property (nonatomic, strong) UILabel *financialHint;
@property (nonatomic, strong) JHFinancialSample *financialLastSample;
@property (nonatomic, strong) NSTimer *financialTimer;
@property (nonatomic) NSTimeInterval financialInterval;
@property (nonatomic) NSUInteger financialTick;
@end

@implementation JHShowController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.automaticallyAdjustsScrollViewInsets = NO;
    switch (_index) {
        case 0:
        {
            [self showFirstQuardrant];
        }
            break;
        case 1:
        {
            [self showFirstAndSecondQuardrant];
            
        }
            break;
        case 2:
        {
            [self showFirstAndFouthQuardrant];
        }
            break;
        case 3:
        {
            [self showAllQuardrant];
        }
            break;
        case 4:
        {
            [self showPieChartUpView];
        }
            break;
        case 5:
        {
            [self showRingChartView];
        }
            break;
        case 6:
        {
            [self showColumnView];
        }break;
            case 7:
        {
            [self showTableView];
        }break;
            case 8:
        {
            [self showRadarChartView];
        }break;
            case 9:
        {
            [self showScatterChart];
        }break;
        case 10:
            [self showHorizontalBars];
            break;
        case 11:
            [self showBubbleChart];
            break;
        case 12:
            [self showStackedAreas:JHLineChartAreaStackingAbsolute];
            break;
        case 13:
            [self showStackedAreas:JHLineChartAreaStackingPercent];
            break;
        case 14:
            [self showHistogram];
            break;
        case 15:
            [self showHeatmap:NO];
            break;
        case 16:
            [self showHeatmap:YES];
            break;
        case 17:
            [self showIntervals:JHIntervalChartStyleRangeArea];
            break;
        case 18:
            [self showIntervals:JHIntervalChartStyleRangeColumn];
            break;
        case 19:
            [self showIntervals:JHIntervalChartStyleErrorBar];
            break;
        case 20:
            [self showIntervals:JHIntervalChartStyleBoxPlot];
            break;
        case 21:
            [self showFinancialChart:JHFinancialChartStyleCandlestick];
            break;
        case 22:
            [self showFinancialChart:JHFinancialChartStyleOHLC];
            break;
        case 23:
            [self showWaterfall];
            break;
        case 24:
            [self showFunnel];
            break;
        case 25:
            [self showGauge];
            break;
        case 26:
            [self showGantt];
            break;
        case 27:
            [self showHierarchy:JHHierarchyChartStyleTreemap];
            break;
        case 28:
            [self showHierarchy:JHHierarchyChartStyleSunburst];
            break;
        case 29:
            [self showSankey];
            break;
        case 30:
            [self showMapChart];
            break;
        default:
            break;
    }
    
    
    
}


//第一象限折线图
- (void)showFirstQuardrant{
    /*     Create object        */
    JHLineChart *lineChart = [[JHLineChart alloc] initWithFrame:CGRectMake(10, 60, k_MainBoundsWidth-20, 300) andLineChartType:JHChartLineValueNotForEveryX];
    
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
    [self.view addSubview:lineChart];
    /*       Start animation        */
    [lineChart showAnimation];
}


//第一二象限
- (void)showFirstAndSecondQuardrant{
    JHLineChart *lineChart = [[JHLineChart alloc] initWithFrame:CGRectMake(10, 50, k_MainBoundsWidth-20, 300) andLineChartType:JHChartLineValueNotForEveryX];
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

 
    [self.view addSubview:lineChart];
    
    /*        设置是否填充内容         */
    lineChart.contentFill = YES;
    
    /*        设置曲线路径         */
    lineChart.pathCurve = YES;
    
    /*        填充颜色数组         */
    lineChart.contentFillColorArr = @[[UIColor colorWithRed:1.000 green:0.000 blue:0.000 alpha:0.386],[UIColor colorWithRed:0.000 green:1 blue:0 alpha:0.472]];
    [lineChart showAnimation];
    
    /* 清除折线图内容 */
//    [lineChart clear];
}

//第一四象限
- (void)showFirstAndFouthQuardrant{
    JHLineChart *lineChart = [[JHLineChart alloc] initWithFrame:CGRectMake(10, 54, k_MainBoundsWidth-20, 300) andLineChartType:JHChartLineValueNotForEveryX];
    lineChart.xLineDataArr = @[@"",@"二月份",@"三月份",@"四月份",@"五月份",@"六月份",@"七月份",@"八月份"];
    lineChart.lineChartQuadrantType = JHLineChartQuadrantTypeFirstAndFouthQuardrant;
    lineChart.valueArr = @[@[@"5",@"-220",@"170",@(-4),@25,@5,@6,@9],@[@"1",@"-12",@"1",@6,@4,@(-8),@6,@7]];
    lineChart.yDescTextFontSize = lineChart.xDescTextFontSize = 9.0;
    lineChart.valueFontSize = 9.0;
    /* 值折线的折线颜色 默认暗黑色*/
    lineChart.valueLineColorArr =@[ [UIColor redColor], [UIColor greenColor]];
    lineChart.showPointDescription = NO;
    /* 值点的颜色 默认橘黄色*/
    lineChart.pointColorArr = @[[UIColor orangeColor],[UIColor yellowColor]];
    lineChart.showXDescVertical = YES;
    lineChart.xDescMaxWidth = 15.0;
    /*        是否展示Y轴分层线条 默认否        */
    lineChart.showYLevelLine = NO;
    lineChart.showValueLeadingLine = NO;
    lineChart.showYLevelLine = YES;
    lineChart.showYLine = YES;
    //从下标为1的点开始绘制 默认从下标为0的点开始绘制
    lineChart.drawPathFromXIndex = 1;
    lineChart.contentInsets = UIEdgeInsetsMake(10, 30, 5, 10);
    /* X和Y轴的颜色 默认暗黑色 */
    lineChart.xAndYLineColor = [UIColor darkGrayColor];
    lineChart.backgroundColor = [UIColor whiteColor];
    /* XY轴的刻度颜色 m */
    lineChart.xAndYNumberColor = [UIColor darkGrayColor];
    
    lineChart.contentFill = YES;
    
    lineChart.pathCurve = YES;
    
    lineChart.contentFillColorArr = @[[UIColor colorWithRed:1.000 green:0.000 blue:0.000 alpha:0.386],[UIColor colorWithRed:0.000 green:1 blue:0 alpha:0.472]];
    [self.view addSubview:lineChart];
    [lineChart showAnimation];
}


/**
 *  折线图全象限 
 */
- (void)showAllQuardrant{
    
    JHLineChart *lineChart = [[JHLineChart alloc] initWithFrame:CGRectMake(10, 100, k_MainBoundsWidth-20, 300) andLineChartType:JHChartLineValueNotForEveryX];
    
    lineChart.xLineDataArr = @[@[@"-3",@"-2",@"-1"],@[@0,@1,@2,@3]];
    lineChart.lineChartQuadrantType = JHLineChartQuadrantTypeAllQuardrant;
      lineChart.valueArr = @[@[@"5",@"-22",@"70",@(-4),@25,@15,@6,@9],@[@"1",@"-12",@"1",@6,@4,@(-8),@6,@7]];    /* 值折线的折线颜色 默认暗黑色*/
    lineChart.valueLineColorArr =@[ [UIColor purpleColor], [UIColor brownColor]];
    
    /* 值点的颜色 默认橘黄色*/
    lineChart.pointColorArr = @[[UIColor orangeColor],[UIColor yellowColor]];
    
    /* X和Y轴的颜色 默认暗黑色 */
    lineChart.xAndYLineColor = [UIColor darkGrayColor];
    
    /* XY轴的刻度颜色 m */
    lineChart.xAndYNumberColor = [UIColor darkGrayColor];

    [self.view addSubview:lineChart];
    
    [lineChart showAnimation];
}


/**
 *  饼状图
 */
- (void)showPieChartUpView{
    JHPieChart *pie = [[JHPieChart alloc] initWithFrame:CGRectMake(100, 100, 321, 421)];
    pie.backgroundColor = [UIColor whiteColor];
    pie.center = CGPointMake(CGRectGetMaxX(self.view.frame)/2, CGRectGetMaxY(self.view.frame)/2);
    /* Pie chart value, will automatically according to the percentage of numerical calculation */
    pie.valueArr = @[@18,@14,@25,@40,@18,@18,@25,@40];
    /* The description of each sector must be filled, and the number must be the same as the pie chart. */
    pie.descArr = @[@"第一个元素",@"第二个元素",@"第三个元素",@"第四个元素",@"5",@"6",@"7",@"8"];
    pie.didClickType = JHPieChartDidClickTranslateToBig;
    pie.animationDuration = 1.0;
    [self.view addSubview:pie];
    /*    When touching a pie chart, the animation offset value     */
    pie.positionChangeLengthWhenClick = 15;
    pie.showDescripotion = NO;
    pie.animationType = JHPieChartAnimationByOrder;
//    pie.colorArr = @[[UIColor redColor],[UIColor redColor],[UIColor redColor],[UIColor redColor],[UIColor redColor],[UIColor redColor],[UIColor redColor],[UIColor yellowColor]];
    /*        Start animation         */
    [pie showAnimation];
    
}


//环状图
- (void)showRingChartView{
    JHRingChart *ring = [[JHRingChart alloc] initWithFrame:CGRectMake(0, 100, k_MainBoundsWidth, k_MainBoundsWidth)];
    /*        background color         */
    ring.backgroundColor = [UIColor whiteColor];
    /*        Data source array, only the incoming value, the corresponding ratio will be automatically calculated         */
    ring.valueDataArr = @[@"0.5",@"5",@"2",@"10",@"6",@"6"];
    ring.segmentTitles = @[@"华北", @"东北", @"华东", @"华南", @"西南", @"西北"];
    ring.labelPosition = JHRingChartLabelPositionBelow;
    ring.centerText = @"地区占比";
    /*         Width of ring graph        */
    ring.ringWidth = 35.0;
    /*        Fill color for each section of the ring diagram         */
    ring.fillColorArray = @[[UIColor colorWithRed:1.000 green:0.783 blue:0.371 alpha:1.000], [UIColor colorWithRed:1.000 green:0.562 blue:0.968 alpha:1.000],[UIColor colorWithRed:0.313 green:1.000 blue:0.983 alpha:1.000],[UIColor colorWithRed:0.560 green:1.000 blue:0.276 alpha:1.000],[UIColor colorWithRed:0.239 green:0.651 blue:0.170 alpha:1.000],[UIColor colorWithRed:0.239 green:0.651 blue:0.170 alpha:1.000]];
    /*        Start animation             */
    [ring showAnimation];
    [self.view addSubview:ring];
   
}

//柱状图
- (void)showColumnView{
    JHColumnChart *column = [[JHColumnChart alloc] initWithFrame:CGRectMake(0, 64, k_MainBoundsWidth, 320)];
    /*        Create an array of data sources, each array is a module data. For example, the first array can represent the average score of a class of different subjects, the next array represents the average score of different subjects in another class        */
    column.valueArr = @[
                        @[@[@15,@10]],//第一组元素 如果有多个元素，往该组添加，每一组只有一个元素，表示是单列柱状图| | | | |
                        @[@[@15,@20]],//第二组元素
                        @[@[@10,@5]],//第三组元素
                        @[@[@21,@12]],
                        @[@19],
                        @[@12],
                        @[@15],
                        @[@9],
                        @[@8],
                        @[@6],
                        @[@9],
                        @[@18],
                        @[@11],
                        ];
    /*       This point represents the distance from the lower left corner of the origin.         */
    column.originSize = CGPointMake(30, 20);
    /*    The first column of the distance from the starting point     */
    column.drawFromOriginX = 20;
    column.backgroundColor = [UIColor whiteColor];
    column.typeSpace = 10;
    column.isShowYLine = NO;
    column.contentInsets = UIEdgeInsetsMake(5, 0, 0, 0);
    /*        Column width         */
    column.columnWidth = 30;
    /*        Column backgroundColor         */
    column.bgVewBackgoundColor = [UIColor whiteColor];
    /*        X, Y axis font color         */
    column.drawTextColorForX_Y = [UIColor blackColor];
    /*        X, Y axis line color         */
    column.colorForXYLine = [UIColor darkGrayColor];
    /* Separate colors for stacked values. */
    UIColor *blue = [UIColor colorWithRed:0.16 green:0.40 blue:0.72 alpha:1];
    UIColor *teal = [UIColor colorWithRed:0.06 green:0.53 blue:0.54 alpha:1];
    column.columnBGcolorsArr = @[@[blue, teal]];
    /*        Module prompt         */
    column.xShowInfoText = @[@"A班级",@"B班级",@"C班级",@"D班级",@"E班级",@"F班级",@"G班级",@"H班级",@"i班级",@"J班级",@"L班级",@"M班级",@"N班级"];
    column.isShowLineChart = YES;
    column.lineValueArray =  @[
                               @6,
                               @12,
                               @10,
                               @1,
                               @9,
                               @5,
                               @9,
                               @9,
                               @5,
                               @6,
                               @4,
                               @8,
                               @11
                               ];

    column.delegate = self;
    /*       Start animation        */
    [column showAnimation];
    [self.view addSubview:column];
}

/// 展示分组横条、正负堆叠和数值轴配置。
- (void)showHorizontalBars {
    JHColumnChart *chart = [[JHColumnChart alloc] initWithFrame:CGRectMake(10, 64, k_MainBoundsWidth - 20, 300)];
    chart.orientation = JHColumnChartOrientationHorizontal;
    chart.xShowInfoText = @[@"一月", @"二月", @"三月"];
    chart.valueArr = @[@[@[@-2, @4, @3]], @[@[@-3, @6, @2]], @[@[@-1, @4, @2]]];
    NSArray *colors = @[UIColor.orangeColor, UIColor.blueColor, UIColor.greenColor];
    chart.columnBGcolorsArr = @[colors, colors, colors];
    chart.columnWidth = 28;
    chart.gridLineCount = 4;
    chart.delegate = self;
    [self.view addSubview:chart];
    [chart showAnimation];
}

/**
 *  创建表格视图
 */
- (void)showTableView{
    JHTableChart *table = [[JHTableChart alloc] initWithFrame:CGRectMake(10, 84, k_MainBoundsWidth-20, k_MainBoundsHeight)];
    /*       Table name         */
//    table.tableTitleString = @"全选jeep自由光";
    /*        Each column of the statement, one of the first to show if the rows and columns that can use the vertical segmentation of rows and columns         */
//    table.colTitleArr = @[@"属性|配置",@"外观",@"内饰",@"数量",@"",@"",@"",@"",@"",@""];
    table.colTitleArr = @[@"属性|配置",@"外观",@"内饰",@"数量",@"专业评价"];
    /*        The width of the column array, starting with the first column         */
    table.colWidthArr = @[@80.0,@100.0,@70,@40,@100];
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
    // 先确定高度，再提交一次绘制。
    table.frame = CGRectMake(10, 64, k_MainBoundsWidth-20, [table heightFromThisDataSource]);
    [self.view addSubview:table];
    [table showAnimation];
}


- (void)showRadarChartView{
    
    
    JHRadarChart *radarChart = [[JHRadarChart alloc] initWithFrame:CGRectMake(10, 74, k_MainBoundsWidth - 20, k_MainBoundsWidth - 20)];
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
    [radarChart showAnimation];
    
    [self.view addSubview:radarChart];
    
}





/// 用访客来源、页面与结果三列展示多入多出的真实比例。
- (void)showSankey {
    JHSankeyChart *chart = [[JHSankeyChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 275)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    chart.nodeTitles = @[@"搜索", @"分享", @"首页", @"活动页", @"下单", @"离开"];
    chart.links = @[[[JHSankeyLink alloc] initWithSourceIndex:0 targetIndex:2 value:80],
                    [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:2 value:28],
                    [[JHSankeyLink alloc] initWithSourceIndex:1 targetIndex:3 value:50],
                    [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:4 value:28],
                    [[JHSankeyLink alloc] initWithSourceIndex:2 targetIndex:5 value:80],
                    [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:4 value:22],
                    [[JHSankeyLink alloc] initWithSourceIndex:3 targetIndex:5 value:28]];
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 使用简化的美国四角州地理边界，展示离线分区着色和缺测区域。
- (void)showMapChart {
    JHMapChart *chart = [[JHMapChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 300)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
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
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 让矩形树图和旭日图对照展示同一组类别及其子分类的权重。
- (void)showHierarchy:(JHHierarchyChartStyle)style {
    JHHierarchyChart *chart = [[JHHierarchyChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 300)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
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
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 将设计、开发、测试与发布里程碑排到同一条时间轴上。
- (void)showGantt {
    JHGanttChart *chart = [[JHGanttChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 280)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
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
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 显示收入减掉成本和费用后的累计结果。
- (void)showWaterfall {
    JHWaterfallChart *chart = [[JHWaterfallChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 290)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    chart.xLabels = @[@"收入", @"成本", @"毛利", @"费用", @"其他", @"净额"];
    chart.values = @[@150, @-58, NSNull.null, @-37, @12, NSNull.null];
    NSMutableIndexSet *totals = [NSMutableIndexSet indexSetWithIndex:2];
    [totals addIndex:5];
    chart.totalIndexes = totals;
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 显示每个转化阶段的计数及其相对访客数的比例。
- (void)showFunnel {
    JHFunnelChart *chart = [[JHFunnelChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 260)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    chart.stageLabels = @[@"访客", @"查看商品", @"加入购物车", @"结账", @"付款完成"];
    chart.values = @[@1200, @870, @480, @350, @240];
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 用三个色段展示目标达成率当前的位置。
- (void)showGauge {
    JHGaugeChart *chart = [[JHGaugeChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 260)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    chart.value = 76;
    chart.unit = @"%";
    chart.bands = @[[[JHGaugeBand alloc] initWithUpperBound:45 color:[UIColor colorWithRed:0.78 green:0.29 blue:0.24 alpha:1]],
                    [[JHGaugeBand alloc] initWithUpperBound:70 color:[UIColor colorWithRed:0.82 green:0.53 blue:0.14 alpha:1]],
                    [[JHGaugeBand alloc] initWithUpperBound:100 color:[UIColor colorWithRed:0.14 green:0.55 blue:0.42 alpha:1]]];
    [self.view addSubview:chart];
    [chart showAnimation];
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
    CGFloat width = self.view.bounds.size.width;
    UISegmentedControl *periods = [[UISegmentedControl alloc] initWithItems:@[@"1m", @"15m", @"1H", @"1D"]];
    periods.frame = CGRectMake(10, 72, width - 104, 30);
    periods.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    periods.selectedSegmentIndex = 3;
    [periods addTarget:self action:@selector(changeFinancialInterval:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:periods];
    self.financialPeriodControl = periods;

    UIButton *latest = [UIButton buttonWithType:UIButtonTypeSystem];
    latest.frame = CGRectMake(width - 90, 72, 80, 30);
    latest.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [latest setTitle:@"回到最新" forState:UIControlStateNormal];
    [latest addTarget:self action:@selector(scrollFinancialToLatest) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:latest];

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

    for (UIButton *button in @[examples, indicators, scale, dates]) {
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:button];
    }
    NSDictionary *buttons = NSDictionaryOfVariableBindings(examples, indicators, scale, dates);
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-10-[examples]-2-[indicators(==examples)]-2-[scale(==examples)]-2-[dates(==examples)]-10-|"
        options:NSLayoutFormatAlignAllTop | NSLayoutFormatAlignAllBottom metrics:nil views:buttons]];
    [self.view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:|-110-[examples(28)]"
        options:0 metrics:nil views:buttons]];

    CGFloat height = MIN(430, MAX(280, self.view.bounds.size.height - 178));
    JHFinancialChart *chart = [[JHFinancialChart alloc] initWithFrame:CGRectMake(10, 148, width - 20, height)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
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

    UILabel *sourceLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, CGRectGetMaxY(chart.frame), width - 20, 24)];
    sourceLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    sourceLabel.text = @"模拟行情 · 拖动左侧价格轴缩放 · 双击复位";
    sourceLabel.font = [UIFont systemFontOfSize:12];
    sourceLabel.textColor = UIColor.darkGrayColor;
    [self.view addSubview:sourceLabel];
    self.financialHint = sourceLabel;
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
    JHIntervalChart *chart = [[JHIntervalChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 290)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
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
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 展示工作时段的矩阵热力图，或将日数据排成按周浏览的日历。
- (void)showHeatmap:(BOOL)calendarStyle {
    JHHeatmapChart *chart = [[JHHeatmapChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 270)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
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
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 将一组原始测量值分箱，展示相邻区间的频数。
- (void)showHistogram {
    JHHistogramChart *chart = [[JHHistogramChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 290)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    chart.samples = @[@36, @41, @42, @45, @48, @50, @50, @52, @53, @54, @56, @58,
                      @59, @60, @62, @64, @65, @66, @67, @71, @75, @81];
    chart.binEdges = @[@30, @40, @50, @60, @70, @80, @90];
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 在同一组时间数据上展示实际累计值或百分比构成。
- (void)showStackedAreas:(JHLineChartAreaStacking)stacking {
    JHLineChart *chart = [[JHLineChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 290)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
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
    [self.view addSubview:chart];
    [chart showAnimation];
}

/// 用纵横坐标与独立的面积值展示气泡图。
- (void)showBubbleChart {
    JHScatterChart *chart = [[JHScatterChart alloc] initWithFrame:CGRectMake(10, 72, k_MainBoundsWidth - 20, 290)];
    chart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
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
    [self.view addSubview:chart];
    [chart showAnimation];
}

- (void)showScatterChart{
    
    /*        创建对象         */
    JHScatterChart *scatterChart = [[JHScatterChart alloc] initWithFrame:CGRectMake(0, 64, k_MainBoundsWidth, 320)];
    
    /*        X轴刻度值         */
    scatterChart.xLineDataArray = @[@0,@1,@2,@3,@4,@5];
    
    /*        点的数组         */
    scatterChart.valueDataArray = @[
                                    [NSValue valueWithCGPoint:P_M(0, 1)],
                                    [NSValue valueWithCGPoint:P_M(0.5, 5.7)],
                                    [NSValue valueWithCGPoint:P_M(0.6, 5)],
                                    [NSValue valueWithCGPoint:P_M(0.7, 5)],
                                    [NSValue valueWithCGPoint:P_M(1, 3)],
                                    [NSValue valueWithCGPoint:P_M(0.2, 9)],
                                    [NSValue valueWithCGPoint:P_M(3.3, 5.9)],
                                    [NSValue valueWithCGPoint:P_M(4.5, 7.5)],
                                    [NSValue valueWithCGPoint:P_M(2, 3.5)],
                                    [NSValue valueWithCGPoint:P_M(4.9, 8.6)],
                                    [NSValue valueWithCGPoint:P_M(1.5,4)],
                                    [NSValue valueWithCGPoint:P_M(2.2, 2)],
                                    [NSValue valueWithCGPoint:P_M(4.1, 5.9)],
                                    [NSValue valueWithCGPoint:P_M(4.3, 3)],
                                    [NSValue valueWithCGPoint:P_M(3.2, 8.3)],
                                    [NSValue valueWithCGPoint:P_M(3.3, 5)],
                                    [NSValue valueWithCGPoint:P_M(2.5, 5.3)],
                                    [NSValue valueWithCGPoint:P_M(2, 3)],
                                    [NSValue valueWithCGPoint:P_M(5.9, 5.6)],
                                    [NSValue valueWithCGPoint:P_M(1.1, 5)],
                                    [NSValue valueWithCGPoint:P_M(2, 11)],
                                    [NSValue valueWithCGPoint:P_M(6, 15)],
                                    [NSValue valueWithCGPoint:P_M(1, 3)],
                                    [NSValue valueWithCGPoint:P_M(1, 1)],
                                    [NSValue valueWithCGPoint:P_M(2.3, 5)],
                                    [NSValue valueWithCGPoint:P_M(3.5, 8)],
                                    [NSValue valueWithCGPoint:P_M(4, 3.5)],
                                    [NSValue valueWithCGPoint:P_M(1.9, 8.6)],
                                    [NSValue valueWithCGPoint:P_M(1.5, 6.5)],
                                    [NSValue valueWithCGPoint:P_M(2.2,4)],
                                    [NSValue valueWithCGPoint:P_M(1.1, 5.9)],
                                    [NSValue valueWithCGPoint:P_M(4.3, 3)],
                                    [NSValue valueWithCGPoint:P_M(1.2, 9.8)],
                                    [NSValue valueWithCGPoint:P_M(3.3, 5)],
                                    [NSValue valueWithCGPoint:P_M(2.5, 8)],
                                    [NSValue valueWithCGPoint:P_M(2, 7)],
                                    [NSValue valueWithCGPoint:P_M(5.9, 5.6)]  ,
                                    
                                    [NSValue valueWithCGPoint:P_M(0.7, 14)],
                                    [NSValue valueWithCGPoint:P_M(0.9, 2)],
                                    [NSValue valueWithCGPoint:P_M(1.5, 12.7)],
                                    [NSValue valueWithCGPoint:P_M(0.1, 3)],
                                    [NSValue valueWithCGPoint:P_M(0.3, 2)],
                                    [NSValue valueWithCGPoint:P_M(0.3, 2.3)],
                                    [NSValue valueWithCGPoint:P_M(0.5, 2.5)],
                                    [NSValue valueWithCGPoint:P_M(2, 3.5)],
                                    [NSValue valueWithCGPoint:P_M(4.9, 8.6)],
                                    [NSValue valueWithCGPoint:P_M(1.5, 8)],
                                    [NSValue valueWithCGPoint:P_M(1.2, 7)],
                                    [NSValue valueWithCGPoint:P_M(1.1, 5.9)],
                                    [NSValue valueWithCGPoint:P_M(1.4, 3)],
                                    [NSValue valueWithCGPoint:P_M(2.2, 8)],
                                    [NSValue valueWithCGPoint:P_M(1.3, 1.3)],
                                    [NSValue valueWithCGPoint:P_M(1.5, 1.8)],
                                    [NSValue valueWithCGPoint:P_M(1.7, 1.4)],
                                    [NSValue valueWithCGPoint:P_M(5.9, 5.6)],
                                    
                                    [NSValue valueWithCGPoint:P_M(0.7, 7.5)],
                                    [NSValue valueWithCGPoint:P_M(0.6, 11)],
                                    [NSValue valueWithCGPoint:P_M(0.8, 15)],
                                    [NSValue valueWithCGPoint:P_M(4, 3)],
                                    [NSValue valueWithCGPoint:P_M(5, 8)],
                                    [NSValue valueWithCGPoint:P_M(3.3, 5)],
                                    [NSValue valueWithCGPoint:P_M(4.5, 8)],
                                    [NSValue valueWithCGPoint:P_M(2, 3.5)],
                                    [NSValue valueWithCGPoint:P_M(4.9, 8.6)],
                                    [NSValue valueWithCGPoint:P_M(1.5, 8)],
                                    [NSValue valueWithCGPoint:P_M(2.2, 7)],
                                    [NSValue valueWithCGPoint:P_M(4.1, 5.9)],
                                    [NSValue valueWithCGPoint:P_M(4.3, 3)],
                                    [NSValue valueWithCGPoint:P_M(3.2, 8)],
                                    [NSValue valueWithCGPoint:P_M(3.3, 5)],
                                    [NSValue valueWithCGPoint:P_M(2.5, 8)],
                                    [NSValue valueWithCGPoint:P_M(2, 7)],
                                    [NSValue valueWithCGPoint:P_M(5.9, 5.6)]];
    scatterChart.contentInsets = UIEdgeInsetsMake(10, 40, 20, 10);
    [scatterChart showAnimation];
    [self.view addSubview:scatterChart];
}


-(void)columnChart:(JHColumnChart*)chart columnItem:(UIView *)item didClickAtIndexRow:(NSIndexPath *)indexPath{
    NSLog(@"%@",indexPath);
}

-(void)columnChart:(JHColumnChart*)chart columnItem:(JHColumnItem *)item didClickAtIndexPath:(JHIndexPath *)indexPath{
    NSLog(@"%@",indexPath);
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











@end
