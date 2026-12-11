//
//  JHShowController.h
//  JHChartDemo
//
//  Created by cjatech-Jian Hao on 16/4/12.
//  Copyright © 2016 JH. All rights reserved.
//

#import <UIKit/UIKit.h>

@interface JHShowController : UIViewController

@property (assign , nonatomic) NSInteger  index ;

#if DEBUG && TARGET_OS_SIMULATOR
+ (void)exportGalleryFromController:(UIViewController *)host;
#endif

@end
