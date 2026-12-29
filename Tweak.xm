#import "Tweak.h"
#import "Common.h"

#define Home                1
#define CCC                 2
#define Lock                3
#define CS                  9
#define ScreenShot          5
#define SecretShot          6
#define NoAction            10

static BOOL enable;

static int SBBottomLeftGesture;
static int SBBottomCenterGesture;
static int SBBottomRightGesture;

static int LBottomLeftGesture;
static int LBottomCenterGesture;
static int LBottomRightGesture;

static int AppBottomLeftGesture;
static int AppBottomCenterGesture;
static int AppBottomRightGesture;

static CGFloat leftValue;
static CGFloat rightValue;
static BOOL hapticEnabled = YES;
static int hapticStrength = 4;
static float velocityValue;
static BOOL lowerSensibility;
static BOOL useLandscape;
static BOOL passcode;

static void settingsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:PREF_PATH];
    
    enable = (BOOL)[dict[@"enable"] ? : @YES boolValue];
    
    SBBottomLeftGesture = (int)[dict[@"SBBottomLeftGesture"] ? : @1 intValue];
    SBBottomCenterGesture = (int)[dict[@"SBBottomCenterGesture"] ? : @1 intValue];
    SBBottomRightGesture = (int)[dict[@"SBBottomRightGesture"] ? : @1 intValue];
    
    LBottomLeftGesture = (int)[dict[@"LBottomLeftGesture"] ? : @1 intValue];
    LBottomCenterGesture = (int)[dict[@"LBottomCenterGesture"] ? : @1 intValue];
    LBottomRightGesture = (int)[dict[@"LBottomRightGesture"] ? : @1 intValue];
    
    AppBottomLeftGesture = (int)[dict[@"AppBottomLeftGesture"] ? : @1 intValue];
    AppBottomCenterGesture = (int)[dict[@"AppBottomCenterGesture"] ? : @1 intValue];
    AppBottomRightGesture = (int)[dict[@"AppBottomRightGesture"] ? : @1 intValue];
    
    leftValue = (CGFloat)[dict[@"leftValue"] ? : @0.25 doubleValue];
    rightValue = (CGFloat)[dict[@"rightValue"] ? : @0.75 doubleValue];
    hapticEnabled = (BOOL)[dict[@"hapticEnabled"] ? : @YES boolValue];
    hapticStrength = (int)[dict[@"hapticStrength"] ? : @4 intValue];
    velocityValue = (float)[dict[@"velocityValue"] ? : @150 floatValue];
    
    lowerSensibility = (BOOL)[dict[@"lowerSensibility"] ? : @NO boolValue];
    useLandscape = (BOOL)[dict[@"useLandscape"] ? : @YES boolValue];
    
    passcode = (BOOL)[dict[@"passcode"] ? : @NO boolValue];
}

static inline BOOL isAppInForeground() {
    SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
    if ([sb respondsToSelector:@selector(_accessibilityFrontMostApplication)]) {
        return [sb _accessibilityFrontMostApplication] != nil;
    }
    // iOS 27: ask the switcher layout state (1 = Home Screen, 2 = App Switcher, 3 = app).
    // Don't use _accessibility* methods: they only exist while the Accessibility bundle is loaded.
    for (UIScene *scene in sb.connectedScenes) {
        if ([scene respondsToSelector:@selector(switcherController)]) {
            return [[[(SBWindowScene *)scene switcherController] layoutState] unlockedEnvironmentMode] == 3;
        }
    }
    return NO;
}

static id gControl = nil;

%hook SBControlCenterController
- (id)init {
    gControl = %orig;
    return gControl;
}
- (id)initWithWindowScene:(id)scene controlCenterCoordinator:(id)coordinator {
    if (!gControl) {
        gControl = %orig;
        return gControl;
    }
    return %orig;
}
// iOS 27
- (id)initWithWindowScene:(id)scene controlCenterCoordinator:(id)coordinator applicationController:(id)controller {
    if (!gControl) {
        gControl = %orig;
        return gControl;
    }
    return %orig;
}
%end

// iOS 27 removed +[SBLockStateAggregator sharedInstance], so keep the instance SpringBoard creates
static SBLockStateAggregator *gLockState = nil;

%hook SBLockStateAggregator
// Runs on every lock state change, so the first unlock at the latest captures it
- (void)_updateLockState {
    gLockState = self;
    %orig;
}
%end

static void showControlCenter(void) {
    SEL present = @selector(presentAnimated:);
    if (gControl && [gControl respondsToSelector:present]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(gControl, present, YES);
    }
}

// SecretShot https://github.com/iCrazeiOS/SBShot https://stackoverflow.com/questions/21415080/make-screenshot-of-the-whole-screen-in-ios7
OBJC_EXTERN UIImage *_UICreateScreenUIImage(void);
void takeScreenshotAndSave() {
    UIImage *image = _UICreateScreenUIImage();
    if (image == nil) return;
    UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil);
}

// Haptic feedback
static NSInteger hapticSupportLevel(void) {
    static NSInteger level = 0;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        UIDevice *device = [UIDevice currentDevice];
        if ([device respondsToSelector:@selector(_feedbackSupportLevel)]) {
            level = [device _feedbackSupportLevel];
        }
    });
    return level;
}
// Haptic feedback
static void triggerHaptic(void) {
    if (!hapticEnabled) return;
    NSInteger level = hapticSupportLevel();
    if (level >= 2) {
        // iPhone 7 or later
        if (hapticStrength == 0) {
            // Extra Light: system selection tick
            UISelectionFeedbackGenerator *generator = [UISelectionFeedbackGenerator new];
            [generator prepare];
            [generator selectionChanged];
        } else {
            UIImpactFeedbackStyle style;
            switch (hapticStrength) {
                case 1:  style = UIImpactFeedbackStyleSoft;   break;
                case 2:  style = UIImpactFeedbackStyleLight;  break;
                case 3:  style = UIImpactFeedbackStyleMedium; break;
                case 4:
                default: style = UIImpactFeedbackStyleHeavy;  break;
            }
            UIImpactFeedbackGenerator *generator =
                [[UIImpactFeedbackGenerator alloc] initWithStyle:style];
            [generator prepare];
            [generator impactOccurred];
        }
    } else if (level == 1) {
        // iPhone 6s
        AudioServicesPlaySystemSound(1520);
    } else {
        // No with Taptic Engine
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
    }
}

static BOOL isPassCodeLocked() {
    if (passcode) return NO;

    Class cls = %c(SBLockStateAggregator);
    SBLockStateAggregator *aggregator = [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : gLockState;
    return ([aggregator lockState] & 0x02) != 0;
}

typedef NS_ENUM(NSInteger, GestureZone) {
    GestureZoneLeft,
    GestureZoneCenter,
    GestureZoneRight
};

// Get the exact orientation of the foreground app
static inline UIInterfaceOrientation getAppOrientation() {
    SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
    if ([sb respondsToSelector:@selector(_frontMostAppOrientation)]) {
        int ori = [sb _frontMostAppOrientation];
        if (ori > 0) return (UIInterfaceOrientation)ori;
    }
    return [UIApplication sharedApplication].activeInterfaceOrientation;
}

static inline BOOL isValidUpwardSwipe(CGPoint v, CGFloat minAngleDegrees) {
    if (v.y >= 0) return NO; // Reject anything other than the upward direction (v.y < 0)
    CGFloat swipeAngle = fabs(atan2(v.y, v.x) - (-M_PI_2));
    CGFloat maxAllowedDeviation = (90.0f - minAngleDegrees) * (M_PI / 180.0f);
    return swipeAngle <= maxAllowedDeviation;
}

// Normalization of Points
static inline CGPoint getNormalizedPoint(CGPoint point, UIInterfaceOrientation orientation, CGSize portraitSize) {
    switch (orientation) {
        case UIInterfaceOrientationLandscapeRight:
            // 3: right dock
            return CGPointMake(point.y, portraitSize.width - point.x);
        case UIInterfaceOrientationLandscapeLeft:
            // 4: left dock
            return CGPointMake(portraitSize.height - point.y, point.x);
        case UIInterfaceOrientationPortraitUpsideDown:
            // 2: up dock
            return CGPointMake(portraitSize.width - point.x, portraitSize.height - point.y);
        case UIInterfaceOrientationPortrait:
            // 1: portrait
        default:
            return point;
    }
}
// Normalization of the velocity vector
static inline CGPoint getNormalizedVelocity(CGPoint v, UIInterfaceOrientation orientation) {
    switch (orientation) {
        case UIInterfaceOrientationLandscapeRight:
            // A swipe from bottom to top (in the negative Y direction on the screen) corresponds to the positive X direction in Portrait mode
            return CGPointMake(v.y, -v.x);

        case UIInterfaceOrientationLandscapeLeft:
            // Swiping from bottom to top corresponds to the negative X direction in Portrait mode
            return CGPointMake(-v.y, v.x);

        case UIInterfaceOrientationPortraitUpsideDown:
            return CGPointMake(-v.x, -v.y);

        case UIInterfaceOrientationPortrait:
        default:
            return v;
    }
}
// Zone determination based on ratios
static inline GestureZone getZoneByRatio(CGFloat touchX, CGFloat screenWidth) {
    if (touchX <= screenWidth * leftValue) {
        return GestureZoneLeft;
    } else if (touchX <= screenWidth * rightValue) {
        return GestureZoneCenter;
    }
    return GestureZoneRight;
}

static inline int handleSwipeUpGestureInternal(CGFloat startPointX, int leftAction, int centerAction, int rightAction, CGPoint velocity) {
    if (!isValidUpwardSwipe(velocity, 35.f)) {
        return 0;
    }

    UIInterfaceOrientation orientation = getAppOrientation();
    CGRect mainBounds = [UIScreen mainScreen].bounds;
    
    CGFloat currentWidth = UIInterfaceOrientationIsLandscape(orientation)
                           ? fmax(mainBounds.size.width, mainBounds.size.height)
                           : fmin(mainBounds.size.width, mainBounds.size.height);

    GestureZone zone = getZoneByRatio(startPointX, currentWidth);
    int targetAction = (zone == GestureZoneLeft)   ? leftAction
                     : (zone == GestureZoneCenter) ? centerAction
                                                   : rightAction;

    switch (targetAction) {
        case CCC:
            showControlCenter();
            return 1;
        case Lock:
            [(SpringBoard *)[UIApplication sharedApplication] _simulateLockButtonPress];
            return 1;
        case CS: {
            Class cls = %c(SBCoverSheetPresentationManager);
            SBCoverSheetPresentationManager *manager = [cls respondsToSelector:@selector(sharedInstanceForMainDisplay)]
                ? [cls sharedInstanceForMainDisplay]
                : [cls sharedInstance];
            [manager setCoverSheetPresented:YES animated:YES withCompletion:nil];
            return 1;
        }
        case ScreenShot:
            [(SpringBoard *)[UIApplication sharedApplication] takeScreenshot];
            return 1;
        case SecretShot:
            takeScreenshotAndSave();
            return 1;
        case NoAction:
            return -1;
        case Home:
        default:
            return 0;
    }
}

inline int handleSwipeUpGesture(CGFloat startPointX, int leftAction, int centerAction, int rightAction, CGPoint velocity = CGPointMake(1, -6)) {
    int result = handleSwipeUpGestureInternal(startPointX, leftAction, centerAction, rightAction, velocity);
    if (result == 1) {
        triggerHaptic();
    }
    return result;
}

// handle coversheet gesture
static BOOL hasTriggered;

%hook SBCoverSheetSlidingViewController
- (void)_handleDismissGesture:(UIGestureRecognizer *)arg1 {
    if (!enable || isPassCodeLocked()) {
        %orig;
        return;
    }
    if (arg1.state == UIGestureRecognizerStateBegan) {
        hasTriggered = NO;
    }
    
    if (!hasTriggered && (arg1.state == UIGestureRecognizerStateChanged || arg1.state == UIGestureRecognizerStateEnded)) {
        CGPoint point = [self _locationForGesture:[self dismissGestureRecognizer]];
        
        int result = handleSwipeUpGesture(point.x, LBottomLeftGesture, LBottomCenterGesture, LBottomRightGesture);
        if (result != 0) {
            hasTriggered = YES;
            return;
        } else {
            %orig;
        }
    }
    
    if (arg1.state == UIGestureRecognizerStateEnded || arg1.state == UIGestureRecognizerStateCancelled || arg1.state == UIGestureRecognizerStateFailed) {
        hasTriggered = NO;
    }
}
%end

// handle fluid gesture
static BOOL isFluidGestureTriggered = NO;

%hook SBFluidSwitcherGestureManager
// iOS 11 - 13.x
// https://developer.limneos.net/?ios=11.1.2&framework=SpringBoard&header=SBFluidSwitcherGestureManager.h
- (void)grabberTongueBeganPulling:(id)arg1 withDistance:(double)arg2 andVelocity:(double)arg3 {
    if ((arg3 <= velocityValue && lowerSensibility) || !enable) {
        %orig;
        return;
    }

    UIPanGestureRecognizer *recognizer = [self.deckGrabberTongue valueForKey:@"_edgePullGestureRecognizer"];
    
    if (recognizer.state == UIGestureRecognizerStateBegan) {
        isFluidGestureTriggered = NO;
    }

    if (isFluidGestureTriggered) {
        return;
    }

    UIView *container = [self.deckGrabberTongue valueForKey:@"_tongueContainer"];
    CGPoint rawPoint = [recognizer locationInView:container];
    CGPoint rawVelocity = [recognizer velocityInView:container];

    UIInterfaceOrientation orientation = getAppOrientation();
    
    // Since the `bounds` may already be rotated depending on the iOS version, ensure the dimensions correspond to Portrait orientation
    CGSize screenSize = [UIScreen mainScreen].bounds.size;
    CGSize portraitSize = CGSizeMake(fmin(screenSize.width, screenSize.height), fmax(screenSize.width, screenSize.height));

    CGPoint normalizedPoint = getNormalizedPoint(rawPoint, orientation, portraitSize);
    CGPoint normalizedVelocity = getNormalizedVelocity(rawVelocity, orientation);
    
    BOOL isInApp = isAppInForeground();
    
    int result = isInApp
        ? handleSwipeUpGesture(normalizedPoint.x, AppBottomLeftGesture, AppBottomCenterGesture, AppBottomRightGesture, normalizedVelocity)
        : handleSwipeUpGesture(normalizedPoint.x, SBBottomLeftGesture, SBBottomCenterGesture, SBBottomRightGesture, normalizedVelocity);

    if (result != 0) {
        isFluidGestureTriggered = YES;
        return;
    } else {
        %orig;
    }
}
// iOS 13.4? or laetr
- (void)grabberTongueBeganPulling:(id)arg1 withDistance:(double)arg2 andVelocity:(double)arg3 andGesture:(id)arg4 {
    if ((arg3 <= velocityValue && lowerSensibility) || !enable) {
        %orig;
        return;
    }

    UIPanGestureRecognizer *recognizer = [self.deckGrabberTongue valueForKey:@"_edgePullGestureRecognizer"];
    
    if (recognizer.state == UIGestureRecognizerStateBegan) {
        isFluidGestureTriggered = NO;
    }

    if (isFluidGestureTriggered) {
        return;
    }

    UIView *container = [self.deckGrabberTongue valueForKey:@"_tongueContainer"];
    CGPoint rawPoint = [recognizer locationInView:container];
    CGPoint rawVelocity = [recognizer velocityInView:container];

    UIInterfaceOrientation orientation = getAppOrientation();
    
    // Since the `bounds` may already be rotated depending on the iOS version, ensure the dimensions correspond to Portrait orientation
    CGSize screenSize = [UIScreen mainScreen].bounds.size;
    CGSize portraitSize = CGSizeMake(fmin(screenSize.width, screenSize.height), fmax(screenSize.width, screenSize.height));

    CGPoint normalizedPoint = getNormalizedPoint(rawPoint, orientation, portraitSize);
    CGPoint normalizedVelocity = getNormalizedVelocity(rawVelocity, orientation);
    
    BOOL isInApp = isAppInForeground();
    
    int result = isInApp
        ? handleSwipeUpGesture(normalizedPoint.x, AppBottomLeftGesture, AppBottomCenterGesture, AppBottomRightGesture, normalizedVelocity)
        : handleSwipeUpGesture(normalizedPoint.x, SBBottomLeftGesture, SBBottomCenterGesture, SBBottomRightGesture, normalizedVelocity);

    if (result != 0) {
        isFluidGestureTriggered = YES;
        return;
    } else {
        %orig;
    }
}
%end

// expand the gesture area when using landscape mode
%hook SBFluidSwitcherGestureExclusionTrapezoid
- (BOOL)shouldBeginGestureAtStartingPoint:(CGPoint)arg1 velocity:(CGPoint)arg2 bounds:(CGRect)arg3 {
    if (enable && useLandscape) {
        return YES;
    } else {
        return %orig;
    }
}

- (BOOL)allowHorizontalSwipesOutsideTrapezoid {
    if (enable && useLandscape) {
        return YES;
    } else {
        return %orig;
    }
}
%end

%ctor {
    %init;
    // Settings Notifications
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    settingsChanged,
                                    CFSTR(Notify_Preferences),
                                    NULL,
                                    CFNotificationSuspensionBehaviorCoalesce);

    settingsChanged(NULL, NULL, NULL, NULL, NULL);
}
