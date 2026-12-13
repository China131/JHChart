#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
/// Submit prepared scalar data through the native Objective-C APIs. A nil view requests a fresh chart.
UIView *PeerSubmit(NSString *library, NSString *kind, CGRect frame, NSArray<NSNumber *> *values,
                   NSArray<NSString *> *labels, UIView * _Nullable existing);
/// Update an interactive viewport without submitting new data.
void PeerViewport(UIView *chart, double start, double end);
/// Select the nearest X coordinate and return whether it exists.
BOOL PeerSelect(UIView *chart, double x);
NS_ASSUME_NONNULL_END
