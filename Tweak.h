#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <math.h>
#import <dlfcn.h>
#import <AudioToolbox/AudioToolbox.h>

@interface UIDevice (HapticPrivate)
- (NSInteger)_feedbackSupportLevel;
@end

@interface UIApplication (SpringBoard)
- (UIInterfaceOrientation)activeInterfaceOrientation;
@end

@interface SpringBoard : UIApplication
+ (id)sharedApplication;
- (void)takeScreenshot;
- (id)_accessibilityFrontMostApplication;
- (int)_frontMostAppOrientation;
- (void)_simulateLockButtonPress;
@end

// iOS 27
@interface SBMainDisplayLayoutState : NSObject
- (NSInteger)unlockedEnvironmentMode;
@end

@interface SBSwitcherController : NSObject
- (SBMainDisplayLayoutState *)layoutState;
@end

@interface SBWindowScene : UIWindowScene
- (SBSwitcherController *)switcherController;
@end

@interface SBGrabberTongue : NSObject {
    UIPanGestureRecognizer *_edgePullGestureRecognizer;
    UIView *_tongueContainer;
}
@end

@interface SBFluidSwitcherGestureManager : NSObject
@property(retain, nonatomic) SBGrabberTongue *deckGrabberTongue;
@end

@interface SBFluidSwitcherViewController : UIViewController @end
@interface SBFluidSwitcherScreenEdgePanGestureRecognizer : NSObject {
    SBFluidSwitcherViewController *_switcherViewController;
}
@end

@interface SBControlCenterController : NSObject
- (id)initWithWindowScene:(id)scene controlCenterCoordinator:(id)coordinator;// iOS 18.6 - ?
- (void)presentAnimated:(BOOL)animated;
@end

@interface SBCoverSheetSlidingViewController : UIViewController
@property (retain, nonatomic) SBGrabberTongue *grabberTongue;
- (CGPoint)_locationForGesture:(id)arg1;
- (id)dismissGestureRecognizer;
@end

@interface SBCoverSheetPresentationManager : NSObject
+ (SBCoverSheetPresentationManager *)sharedInstance;
+ (SBCoverSheetPresentationManager *)sharedInstanceForMainDisplay; // iOS 27
- (void)setCoverSheetPresented:(BOOL)arg1 animated:(BOOL)arg2 withCompletion:(id)arg3;
@end

@interface SBLockStateAggregator : NSObject
+ (id)sharedInstance;
- (unsigned long long)lockState;
@end
