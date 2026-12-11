//
//  JHShowInfoView.h
//  JHChartDemo
//
//  Created by Jian Hao on 16/5/4.
//  Copyright © 2016 JH. All rights reserved.
//

#import <UIKit/UIKit.h>

@interface JHShowInfoView : UIView



@property (copy, nonatomic) NSString * showContentString;


- (void)updateFrameTo:(CGRect)frame andBGColor:(UIColor *)bgColor andShowContentString:(NSString *)contentString;

@end
