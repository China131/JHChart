#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHGanttTask : NSObject

@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSDate *startDate;
@property (nonatomic, copy, readonly) NSDate *endDate;
@property (nonatomic, readonly) double progress;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// Equal start and end dates mark a milestone. Progress ranges from 0 to 1.
- (nullable instancetype)initWithTitle:(NSString *)title startDate:(NSDate *)startDate endDate:(NSDate *)endDate
                               progress:(double)progress NS_DESIGNATED_INITIALIZER;

@end

@class JHGanttChart;

@protocol JHGanttChartDelegate <NSObject>
@optional
- (void)ganttChart:(JHGanttChart *)chart didSelectTask:(JHGanttTask *)task index:(NSUInteger)index;
@end

@interface JHGanttChart : JHChart

/// Supply tasks in display order and call showAnimation to submit them.
@property (nonatomic, copy, nullable) NSArray<JHGanttTask *> *tasks;

/// Key each predecessor set by the dependent task's index. Arrows run from predecessor ends to dependent starts.
@property (nonatomic, copy, nullable) NSDictionary<NSNumber *, NSIndexSet *> *predecessorsByTaskIndex;
@property (nonatomic, copy, nullable) NSDateFormatter *dateFormatter;
@property (nonatomic, strong) UIColor *taskColor;
@property (nonatomic, strong) UIColor *progressColor;
@property (nonatomic, strong) UIColor *dependencyColor;
@property (nonatomic, weak, nullable) id<JHGanttChartDelegate> delegate;

/// Find the task or milestone at a point in view coordinates. Return NSNotFound for empty space.
- (NSUInteger)taskIndexAtPoint:(CGPoint)point;

@end

NS_ASSUME_NONNULL_END
