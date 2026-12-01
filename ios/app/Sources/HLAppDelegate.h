#import <UIKit/UIKit.h>

// Window that remembers the last touch (for auto-return to the overview after 2 min idle).
@interface HLWindow : UIWindow
@property (nonatomic) NSTimeInterval lastTouch;
@end

@interface HLAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) HLWindow *window;
@end

// Plays the bundled soft two-tone chime (Resources/chime.wav), even with the mute switch on.
@interface HLChime : NSObject
+ (void)play;
@end
