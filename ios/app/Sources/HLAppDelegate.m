#import "HLAppDelegate.h"
#import "HLRootVC.h"
#import "HLStore.h"
#import <AVFoundation/AVFoundation.h>

#ifndef PANEL_URL
#define PANEL_URL "http://192.168.1.50:8099"
#endif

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

// An uncaught exception is written to Caches/homelab-crash.txt (read it over SSH; iOS 8 often keeps no report).
static void HLCrash(NSException *e) {
    NSString *t = [NSString stringWithFormat:@"%@\n%@: %@\n%@\n", [NSDate date], e.name, e.reason,
                   [e.callStackSymbols componentsJoinedByString:@"\n"]];
    [t writeToFile:@"/var/mobile/Library/Caches/homelab-crash.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

@implementation HLAppDelegate {
    NSTimer *_beat;
    UIWebView *_snapView;
}
// Render a web page behind the panel, wait for it to settle, save a picture and its script errors.
- (void)websnap:(NSString *)u {
    [_snapView removeFromSuperview];
    UIWebView *wv = [[UIWebView alloc] initWithFrame:CGRectMake(0, 0, 1024, 768)];
    wv.userInteractionEnabled = NO;
    [self.window insertSubview:wv atIndex:0];          // behind the panel: rendered, but never seen
    _snapView = wv;
    [wv loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:u]]];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self->_snapView != wv) return;
        UIGraphicsBeginImageContextWithOptions(wv.bounds.size, YES, 1);
        [wv.layer renderInContext:UIGraphicsGetCurrentContext()];
        UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        [UIImagePNGRepresentation(img) writeToFile:@"/var/mobile/Library/Caches/homelab-websnap.png" atomically:YES];
        NSString *errs = [wv stringByEvaluatingJavaScriptFromString:
            @"(window.JS_ERRORS ? JS_ERRORS.join('\\n') : 'no JS_ERRORS (themes.js not loaded?)') + '\\nskin=' + (window.SKIN_NAME || '?')"];
        [errs writeToFile:@"/var/mobile/Library/Caches/homelab-websnap.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [wv removeFromSuperview];
        self->_snapView = nil;
    });
}
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    NSSetUncaughtExceptionHandler(&HLCrash);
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
// homelab://                      bring the panel to the front (used by the keeper)
// homelab://open/<sheet>[/<host>]   alerts | actions | settings | overview | host/<id>
// homelab://server?url=http://host:8099   switch servers (remembered); homelab://server resets to the build default
// homelab://snapshot               save a PNG of the screen to Caches/homelab-snapshot.png (for remote checks)
// homelab://theme/<style>          switch the overview theme (saved on the server, like tapping it in Settings)
// homelab://theme/<style>?preview  show a theme on this iPad only, without saving; homelab://theme/live ends it
// homelab://debug?key=value&...    test overrides for themes (e.g. wx=61 for rain in Live Window, hour=21);
//                                  homelab://debug clears them
// homelab://websnap?url=<page>     load a page in iOS's own web view (the same engine as Safari here) and save
//                                  Caches/homelab-websnap.png plus homelab-websnap.txt with its script errors
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url sourceApplication:(NSString *)src annotation:(id)a {
    if ([url.host isEqualToString:@"server"]) {
        NSString *target = nil;
        for (NSString *kv in [url.query componentsSeparatedByString:@"&"])
            if ([kv hasPrefix:@"url="]) target = [[kv substringFromIndex:4] stringByRemovingPercentEncoding];
        if (target) [[HLStore shared] setServer:target];
        else {
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"baseURL"];
            [[HLStore shared] setServer:@PANEL_URL];
        }
    } else if ([url.host isEqualToString:@"open"]) {
        [[NSNotificationCenter defaultCenter] postNotificationName:@"HLOpen" object:url.path];
    } else if ([url.host isEqualToString:@"theme"]) {
        [[NSNotificationCenter defaultCenter] postNotificationName:@"HLThemeLink" object:url];
    } else if ([url.host isEqualToString:@"debug"]) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        for (NSString *kv in [url.query componentsSeparatedByString:@"&"]) {
            NSArray *p = [kv componentsSeparatedByString:@"="];
            if (p.count == 2) d[p[0]] = [p[1] stringByRemovingPercentEncoding];
        }
        [[NSUserDefaults standardUserDefaults] setObject:d forKey:@"debug"];
        [[NSNotificationCenter defaultCenter] postNotificationName:HLStateChanged object:nil];
    } else if ([url.host isEqualToString:@"websnap"]) {
        NSString *target = nil;
        for (NSString *kv in [url.query componentsSeparatedByString:@"&"])
            if ([kv hasPrefix:@"url="]) target = [[kv substringFromIndex:4] stringByRemovingPercentEncoding];
        if (target) [self websnap:target];
    } else if ([url.host isEqualToString:@"snapshot"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            // renderInContext draws the layer tree as composited (drawViewHierarchy mis-renders
            // semi-transparent layers on iOS 8). Blur views come out as their tint only.
            UIGraphicsBeginImageContextWithOptions(self.window.bounds.size, YES, 1);
            [self.window.layer renderInContext:UIGraphicsGetCurrentContext()];
            UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
            [UIImagePNGRepresentation(img) writeToFile:@"/var/mobile/Library/Caches/homelab-snapshot.png" atomically:YES];
        });
    }
    return YES;
}
@end
