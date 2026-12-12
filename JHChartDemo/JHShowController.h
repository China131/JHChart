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
/// English title and chart slug for the bilingual catalog search.
+ (NSString *)searchTermsForExample:(NSUInteger)index;

#if DEBUG && TARGET_OS_SIMULATOR
+ (void)exportGalleryFromController:(UIViewController *)host;
#endif

@end
