#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

@interface JHGanttTask : NSObject

@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSDate *startDate;
@property (nonatomic, copy, readonly) NSDate *endDate;
@property (nonatomic, readonly) double progress;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// 起止同一时刻表示里程碑，进度范围为 0 到 1。
- (nullable instancetype)initWithTitle:(NSString *)title startDate:(NSDate *)startDate endDate:(NSDate *)endDate
                               progress:(double)progress NS_DESIGNATED_INITIALIZER;

@end

@class JHGanttChart;

@protocol JHGanttChartDelegate <NSObject>
@optional
- (void)ganttChart:(JHGanttChart *)chart didSelectTask:(JHGanttTask *)task index:(NSUInteger)index;
@end

@interface JHGanttChart : JHChart

/// 按显示的行顺序传入任务，调用 showAnimation 提交。
@property (nonatomic, copy, nullable) NSArray<JHGanttTask *> *tasks;

/// 键为后置任务索引，集合为前置任务索引，箭头从前置任务的结束时间指向后置任务的开始时间。
@property (nonatomic, copy, nullable) NSDictionary<NSNumber *, NSIndexSet *> *predecessorsByTaskIndex;
@property (nonatomic, copy, nullable) NSDateFormatter *dateFormatter;
@property (nonatomic, strong) UIColor *taskColor;
@property (nonatomic, strong) UIColor *progressColor;
@property (nonatomic, strong) UIColor *dependencyColor;
@property (nonatomic, weak, nullable) id<JHGanttChartDelegate> delegate;

/// 查找视图坐标命中的任务或里程碑。空白区域返回 NSNotFound。
- (NSUInteger)taskIndexAtPoint:(CGPoint)point;

@end

NS_ASSUME_NONNULL_END
