#import "JHChartRenderingInternal.h"

JHChartEventType const JHChartEventSubmit = @"submit";
JHChartEventType const JHChartEventRender = @"render";
JHChartEventType const JHChartEventLayout = @"layout";
JHChartEventType const JHChartEventClear = @"clear";
JHChartEventType const JHChartEventTap = @"tap";
JHChartEventType const JHChartEventDoubleTap = @"doubleTap";
JHChartEventType const JHChartEventLongPress = @"longPress";
JHChartEventType const JHChartEventPan = @"pan";
JHChartEventType const JHChartEventPinch = @"pinch";
JHChartEventType const JHChartEventRotation = @"rotation";
JHChartEventType const JHChartEventSwipe = @"swipe";
JHChartEventType const JHChartEventSelection = @"selection";
JHChartEventType const JHChartEventDeselection = @"deselection";
JHChartEventType const JHChartEventViewport = @"viewport";
JHChartEventType const JHChartEventRange = @"range";
JHChartEventType const JHChartEventLegend = @"legend";
JHChartEventType const JHChartEventExpansion = @"expansion";
JHChartEventType const JHChartEventFilter = @"filter";
JHChartEventType const JHChartEventHistory = @"history";
JHChartEventType const JHChartEventStatus = @"status";
JHChartEventType const JHChartEventExport = @"export";
JHChartEventType const JHChartEventOverlay = @"overlay";

@implementation JHChartEvent {
    BOOL _gestureEvent;
}

/// Read UIKit's transient state once so a consumer may retain the event after the recognizer resets.
- (instancetype)initWithType:(JHChartEventType)type phase:(UIGestureRecognizerState)phase
                     gesture:(UIGestureRecognizer *)gesture details:(NSDictionary *)details {
    if ((self = [super init])) {
        _type = [type copy];
        _phase = phase;
        _details = [details copy] ?: @{};
        _scale = 1;
        _gestureEvent = gesture != nil;
        if (gesture) _location = [gesture locationInView:gesture.view];
        if ([gesture isKindOfClass:UIPanGestureRecognizer.class])
            _translation = [(UIPanGestureRecognizer *)gesture translationInView:gesture.view];
        if ([gesture isKindOfClass:UIPinchGestureRecognizer.class]) _scale = [(UIPinchGestureRecognizer *)gesture scale];
        if ([gesture isKindOfClass:UIRotationGestureRecognizer.class]) _rotation = [(UIRotationGestureRecognizer *)gesture rotation];
        if ([gesture isKindOfClass:UISwipeGestureRecognizer.class]) _swipeDirection = [(UISwipeGestureRecognizer *)gesture direction];
    }
    return self;
}

/// Identify the phase without dumping model objects, chart labels or application data.
- (NSString *)description {
    NSString *phase;
    switch (_phase) {
        case UIGestureRecognizerStateBegan: phase = @"began"; break;
        case UIGestureRecognizerStateChanged: phase = @"changed"; break;
        case UIGestureRecognizerStateEnded: phase = @"ended"; break;
        case UIGestureRecognizerStateCancelled: phase = @"cancelled"; break;
        case UIGestureRecognizerStateFailed: phase = @"failed"; break;
        default: phase = @"possible"; break;
    }
    NSMutableString *text = [NSMutableString stringWithFormat:@"%@ %@", _type, phase];
    if (_gestureEvent) {
        [text appendFormat:@" at %@", NSStringFromCGPoint(_location)];
        if ([_type isEqual:JHChartEventPan]) [text appendFormat:@" translation=%@", NSStringFromCGPoint(_translation)];
        if ([_type isEqual:JHChartEventPinch]) [text appendFormat:@" scale=%.3f", _scale];
        if ([_type isEqual:JHChartEventRotation]) [text appendFormat:@" radians=%.3f", _rotation];
        if ([_type isEqual:JHChartEventSwipe]) [text appendFormat:@" direction=%lu", (unsigned long)_swipeDirection];
    }
    for (NSString *key in @[@"source", @"index", @"secondaryIndex", @"start", @"end", @"scale", @"offset", @"size", @"success"]) {
        if (_details[key]) [text appendFormat:@" %@=%@", key, _details[key]];
    }
    return text;
}
@end

@interface JHChartEventObserver () <UIGestureRecognizerDelegate>
@property (nonatomic, weak) JHChart *chart;
@property (nonatomic, copy) NSArray<UIGestureRecognizer *> *gestures;
@end

@implementation JHChartEventObserver

/// Use separate passive recognizers. Never replace a native gesture's delegate or change its enabled state.
- (instancetype)initWithChart:(JHChart *)chart {
    if ((self = [super init])) {
        _chart = chart;
        UITapGestureRecognizer *tap = [UITapGestureRecognizer new];
        UITapGestureRecognizer *doubleTap = [UITapGestureRecognizer new];
        doubleTap.numberOfTapsRequired = 2;
        [tap requireGestureRecognizerToFail:doubleTap];
        UIPanGestureRecognizer *pan = [UIPanGestureRecognizer new];
        pan.maximumNumberOfTouches = 1;
        UILongPressGestureRecognizer *press = [UILongPressGestureRecognizer new];
        for (UIGestureRecognizer *native in chart.gestureRecognizers) {
            if ([native isKindOfClass:UILongPressGestureRecognizer.class]) {
                press.minimumPressDuration = [(UILongPressGestureRecognizer *)native minimumPressDuration];
                break;
            }
        }
        // Simultaneous observation must never reinterpret a completed hold as a tap on release.
        [tap requireGestureRecognizerToFail:press];
        [doubleTap requireGestureRecognizerToFail:press];
        NSMutableArray *gestures = [NSMutableArray arrayWithObjects:tap, doubleTap, pan, press,
            [UIPinchGestureRecognizer new], [UIRotationGestureRecognizer new], nil];
        for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight),
                                      @(UISwipeGestureRecognizerDirectionUp), @(UISwipeGestureRecognizerDirectionDown)]) {
            UISwipeGestureRecognizer *swipe = [UISwipeGestureRecognizer new];
            swipe.direction = direction.unsignedIntegerValue;
            [gestures addObject:swipe];
        }
        _gestures = [gestures copy];
        for (UIGestureRecognizer *gesture in _gestures) {
            gesture.delegate = self;
            gesture.cancelsTouchesInView = NO;
            gesture.delaysTouchesBegan = NO;
            gesture.delaysTouchesEnded = NO;
            [gesture addTarget:self action:@selector(observeGesture:)];
            [chart addGestureRecognizer:gesture];
        }
    }
    return self;
}

/// Remove exactly the observers we own, including when a callback turns off observation.
- (void)detach {
    for (UIGestureRecognizer *gesture in _gestures) {
        [gesture removeTarget:self action:@selector(observeGesture:)];
        [gesture.view removeGestureRecognizer:gesture];
    }
}

/// Preserve chart gestures, control taps and ancestor scrolling while observing the same input.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
        shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

/// Translate each recognized phase, including the last position on release or cancellation.
- (void)observeGesture:(UIGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStatePossible) return;
    JHChartEventType type;
    if ([gesture isKindOfClass:UITapGestureRecognizer.class]) {
        type = ((UITapGestureRecognizer *)gesture).numberOfTapsRequired == 2 ? JHChartEventDoubleTap : JHChartEventTap;
    } else if ([gesture isKindOfClass:UILongPressGestureRecognizer.class]) type = JHChartEventLongPress;
    else if ([gesture isKindOfClass:UIPanGestureRecognizer.class]) type = JHChartEventPan;
    else if ([gesture isKindOfClass:UIPinchGestureRecognizer.class]) type = JHChartEventPinch;
    else if ([gesture isKindOfClass:UIRotationGestureRecognizer.class]) type = JHChartEventRotation;
    else if ([gesture isKindOfClass:UISwipeGestureRecognizer.class]) type = JHChartEventSwipe;
    else return;
    [self deliver:[[JHChartEvent alloc] initWithType:type phase:gesture.state gesture:gesture details:nil]];
}

/// Deliver chart-specific actions through the same pipeline as recognized gestures.
- (void)emit:(JHChartEventType)type phase:(UIGestureRecognizerState)phase details:(NSDictionary *)details {
    [self deliver:[[JHChartEvent alloc] initWithType:type phase:phase gesture:nil details:details]];
}

/// Capture both destinations before either callback can change the chart configuration.
- (void)deliver:(JHChartEvent *)event {
    JHChart *chart = _chart;
    JHChartEventHandler handler = chart.eventHandler;
    if (chart.debugEnabled) {
        NSString *message = [NSString stringWithFormat:@"[JHChart %@ %p] %@", NSStringFromClass(chart.class), chart, event];
        JHChartDebugLogHandler logger = chart.debugLogHandler;
        if (logger) logger(message);
        else NSLog(@"%@", message);
    }
    if (handler) handler(chart, event);
}
@end
