#import "HLAppDelegate.h"
#import "HLRootVC.h"
#import "HLStore.h"
#import <AVFoundation/AVFoundation.h>

// The keeper LaunchDaemon (/usr/libexec/homelab-panel-keeper) reopens the app when this file
// is more than 2 minutes old, i.e. when the panel hasn't been on screen for 2 minutes.
static NSString *const kHeartbeat = @"/var/mobile/Library/Caches/com.homelab.panel.heartbeat";

@implementation HLWindow
- (void)sendEvent:(UIEvent *)e {
    if (e.type == UIEventTypeTouches) self.lastTouch = [NSDate timeIntervalSinceReferenceDate];
    [super sendEvent:e];
}
@end

@implementation HLChime
+ (void)play {
    static AVAudioPlayer *p;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback
                                         withOptions:AVAudioSessionCategoryOptionMixWithOthers error:nil];
        NSURL *u = [[NSBundle mainBundle] URLForResource:@"chime" withExtension:@"wav"];
        if (u) { p = [[AVAudioPlayer alloc] initWithContentsOfURL:u error:nil]; [p prepareToPlay]; }
    });
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
    p.currentTime = 0;
    [p play];
}
@end

@implementation HLAppDelegate {
    NSTimer *_beat;
}
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    app.idleTimerDisabled = YES;                         // never auto-lock: it's a wall panel
    self.window = [[HLWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.lastTouch = [NSDate timeIntervalSinceReferenceDate];
    self.window.rootViewController = [HLRootVC new];
    [self.window makeKeyAndVisible];
    [[HLStore shared] start];
    _beat = [NSTimer scheduledTimerWithTimeInterval:15 target:self selector:@selector(beat) userInfo:nil repeats:YES];
    [self beat];
    return YES;
}
- (void)beat {
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) return;
    [[NSString stringWithFormat:@"%.0f", [[NSDate date] timeIntervalSince1970]]
        writeToFile:kHeartbeat atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
- (void)applicationDidBecomeActive:(UIApplication *)app {
    app.idleTimerDisabled = YES;
    [self beat];
    [[NSNotificationCenter defaultCenter] postNotificationName:HLStateChanged object:nil];   // re-apply brightness etc.
}
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url sourceApplication:(NSString *)src annotation:(id)a {
    return YES;   // homelab:// just brings the panel to the front
}
@end
