#import "JHChart.h"
#import <Accessibility/AXAudiograph.h>

/// Shared descriptor construction for UIKit renderers.
@interface JHChart (AccessibilityInternal)
- (void)invalidateChartAccessibility;
- (NSString *)accessibilityNameForSeries:(NSUInteger)series;
- (AXChartDescriptor *)makeChartAccessibilityDescriptor API_AVAILABLE(ios(15.0), macCatalyst(15.0));
- (AXChartDescriptor *)descriptorWithXValues:(NSArray *)xValues
                                   direction:(AXChartDescriptorContentDirection)direction
                                 seriesCount:(NSUInteger)seriesCount
                                  continuous:(BOOL)continuous
                                     xLabels:(NSString *(^)(NSUInteger index))xLabels
                                      values:(double (^)(NSUInteger series, NSUInteger index))values
    API_AVAILABLE(ios(15.0), macCatalyst(15.0));
@end
