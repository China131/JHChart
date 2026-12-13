//
//  ViewController.m
//  JHChartDemo
//
//  Created by cjatech-Jian Hao on 16/4/10.
//  Copyright © 2016 JH. All rights reserved.
//  T

#import "ViewController.h"
#import "JHShowController.h"
#import "JHChartDemo-Swift.h"

@interface ViewController () <UITableViewDelegate, UITableViewDataSource, UISearchBarDelegate>
@property (nonatomic, copy) NSArray<NSString *> *itemsArr;
@property (nonatomic, copy) NSArray<NSNumber *> *visibleIndexes;
@property (nonatomic, weak) UITableView *tableView;
@end

@implementation ViewController

/// List the runnable chart demos and adjust the list to the safe area on rotation.
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"JHChart 示例";
    self.view.backgroundColor = UIColor.whiteColor;
    self.itemsArr = @[
        @"折线图-第一象限", @"折线图-第一二象限", @"折线图-第一四象限", @"折线图-全象限",
        @"饼图", @"环状图", @"柱线组合图", @"表格", @"雷达图", @"散点图", @"横向条形图", @"气泡图",
        @"堆叠面积图", @"百分比堆叠面积图", @"直方图", @"热力图", @"日历热力图",
        @"区间带", @"区间柱", @"误差棒", @"箱线图", @"K 线图", @"OHLC 图",
        @"瀑布图", @"漏斗图", @"仪表盘", @"甘特图", @"矩形树图", @"旭日图", @"桑基图", @"地图图表",
        @"普通柱图", @"分组柱图", @"正值波形", @"双向波形",
        @"阶梯折线与时间轴", @"子弹图", @"小提琴图", @"价格成交量分布", @"节点关系图", @"合并单元格",
        @"图例与联动趋势", @"帕累托图", @"盘口深度图", @"哑铃图", @"可折叠树图",
        @"百分比堆叠柱图", @"马赛克图", @"变宽柱状图", @"南丁格尔玫瑰图", @"径向条形图",
        @"金字塔图", @"华夫饼图", @"紧凑气泡图", @"词云图", @"韦恩图",
        @"平行坐标图", @"三元相图", @"弦图", @"主题河流图", @"基准线图",
        @"迷你折线图", @"迷你面积图", @"迷你柱图", @"盈亏迷你图", @"线性回归散点图",
        @"相关性矩阵", @"平均 K 线图", @"砖形图",
        @"自定义视图 · 标记与提示框", @"自定义视图 · 环形图中心", @"自定义视图 · 热力图标签",
        @"多系列组合图", @"同心进度环", @"渐变与虚线折线图", @"正负柱状图", @"空心散点图", @"扇区百分比"
    ];

    if (@available(iOS 13.0, *)) self.itemsArr = [self.itemsArr arrayByAddingObject:@"SwiftUI 趋势图"];

    UITableView *tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    tableView.translatesAutoresizingMaskIntoConstraints = NO;
    tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.tableView = tableView;
    UISearchBar *search = [[UISearchBar alloc] initWithFrame:CGRectMake(0,0,self.view.bounds.size.width,52)];
    search.placeholder = @"搜索图表 · Search charts";
    search.delegate = self;
    search.autocorrectionType = UITextAutocorrectionTypeNo;
    search.autocapitalizationType = UITextAutocapitalizationTypeNone;
    search.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:search];
    tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self searchBar:search textDidChange:@""];
    tableView.dataSource = self;
    tableView.delegate = self;
    [tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"example"];
    [self.view addSubview:tableView];
    UILayoutGuide *safeArea = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [search.topAnchor constraintEqualToAnchor:safeArea.topAnchor],
        [search.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor],
        [search.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor],
        [tableView.topAnchor constraintEqualToAnchor:search.bottomAnchor],
        [tableView.bottomAnchor constraintEqualToAnchor:safeArea.bottomAnchor],
        [tableView.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor],
        [tableView.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor]
    ]];
}

/// Keep original indexes when searching by localized name, English card title or gallery slug.
- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    NSString *term = [searchText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray *indexes = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.itemsArr.count; i++) {
        if (!term.length || [self.itemsArr[i] localizedCaseInsensitiveContainsString:term] ||
            [[JHShowController searchTermsForExample:i] localizedCaseInsensitiveContainsString:term]) [indexes addObject:@(i)];
    }
    self.visibleIndexes = indexes;
    [self.tableView reloadData];
}

/// Dismiss the keyboard and leave the filtered results in view.
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

/// Return the number of available demos.
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.visibleIndexes.count;
}

/// Display the demo name and an affordance to open it.
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"example" forIndexPath:indexPath];
    cell.textLabel.text = self.itemsArr[self.visibleIndexes[indexPath.row].unsignedIntegerValue];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

/// Open the selected chart using its list name as the navigation title.
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.view endEditing:YES];
    NSUInteger index = self.visibleIndexes[indexPath.row].unsignedIntegerValue;
    if (@available(iOS 13.0, *)) {
        if (index == self.itemsArr.count - 1) {
            UIViewController *example = [JHSwiftUIExample makeController];
            example.title = self.itemsArr[index];
            [self.navigationController pushViewController:example animated:YES];
            return;
        }
    }
    JHShowController *show = [JHShowController new];
    show.index = index;
    show.title = self.itemsArr[index];
    [self.navigationController pushViewController:show animated:YES];
}

@end
