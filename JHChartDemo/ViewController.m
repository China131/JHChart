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

@interface ViewController () <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, copy) NSArray<NSString *> *itemsArr;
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
        @"图例与联动趋势", @"帕累托图", @"盘口深度图", @"哑铃图", @"可折叠树图"
    ];

    if (@available(iOS 13.0, *)) self.itemsArr = [self.itemsArr arrayByAddingObject:@"SwiftUI 趋势图"];

    UITableView *tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    tableView.translatesAutoresizingMaskIntoConstraints = NO;
    tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    tableView.dataSource = self;
    tableView.delegate = self;
    [tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"example"];
    [self.view addSubview:tableView];
    UILayoutGuide *safeArea = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [tableView.topAnchor constraintEqualToAnchor:safeArea.topAnchor],
        [tableView.bottomAnchor constraintEqualToAnchor:safeArea.bottomAnchor],
        [tableView.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor],
        [tableView.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor]
    ]];
}

/// Return the number of available demos.
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.itemsArr.count;
}

/// Display the demo name and an affordance to open it.
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"example" forIndexPath:indexPath];
    cell.textLabel.text = self.itemsArr[indexPath.row];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

/// Open the selected chart using its list name as the navigation title.
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (@available(iOS 13.0, *)) {
        if (indexPath.row == self.itemsArr.count - 1) {
            UIViewController *example = [JHSwiftUIExample makeController];
            example.title = self.itemsArr[indexPath.row];
            [self.navigationController pushViewController:example animated:YES];
            return;
        }
    }
    JHShowController *show = [JHShowController new];
    show.index = indexPath.row;
    show.title = self.itemsArr[indexPath.row];
    [self.navigationController pushViewController:show animated:YES];
}

@end
