#import "JHChart.h"

/// Draws mirrored kernel density estimates and exact quartiles for grouped samples.
@interface JHViolinChart : JHChart
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *sampleGroups;
@property (nonatomic, copy) NSArray<NSString *> *groupTitles;
@property (nonatomic, copy) NSArray<UIColor *> *groupColors;
/// Gaussian bandwidth in data units; zero derives it from the group.
@property (nonatomic) double bandwidth;
/// Entries are [Q1, median, Q3] or an empty array for a group without finite samples.
@property (nonatomic, copy, readonly) NSArray<NSArray<NSNumber *> *> *quartiles;
@end
