//
//  JHColumnItem.h
//  JHChartDemo
//
//  Created by Jian Hao on 2017/7/3.
//  Copyright © 2017 JH. All rights reserved.
//

#import <UIKit/UIKit.h>
@class JHIndexPath;
@class JHColumnItem;
@protocol JHColumnItemActionDelegate <NSObject>

- (void)columnItem:(JHColumnItem *)item didClickAtIndexPath:(JHIndexPath *)indexPath;

@end

@interface JHColumnItem : UIView

@property (nonatomic , strong)NSIndexPath * index;//Retained for compatibility with older versions.
@property (nonatomic , strong)JHIndexPath * indexPath;
@property (nonatomic , weak)id<JHColumnItemActionDelegate> delegate;
-(instancetype)initWithFrame:(CGRect)frame
                   perHeight:(CGFloat)perHeight
                  valueArray:(id)values
                      colors:(id)colors;
@end
