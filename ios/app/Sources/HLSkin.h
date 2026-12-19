// Overview themes ("styles"). The root view controller keeps the tab bar, the sheets and the critical
// takeover; a skin draws everything on the overview: clock, weather, summary, the host cards and the chips.
//
//   classic     the original Apple-Home-like cards (light / dark / auto)
//   cluster     a car instrument cluster: a gauge pod per host, warning lights for the chips
//   departures  a split-flap departure board: hosts are trains, problems are delays
//   aurora      a polar night sky whose northern lights change colour with the lab's health
//   rack        a server rack: brushed faceplates, LEDs that blink with real load, a VFD clock
//   window      the sky outside right now: sun, moon, clouds, rain or snow from the real weather
//   pixel       a pixel-art skyline with a little server character per host
//   bedside     dim red clock for the bedroom; only speaks up when something is wrong
//
// Skins keep CPU low on the A5: Core Animation does the motion (layer animations run on the render
// server), art is drawn once into images, and nothing animates while the overview is covered or the
// app is in the background (-setRunning:).
#import <UIKit/UIKit.h>
#import "HLTheme.h"

@interface HLSkin : UIView
+ (NSArray<NSString *> *)styles;                   // picker order
+ (NSString *)titleForStyle:(NSString *)style;
+ (NSString *)blurbForStyle:(NSString *)style;
+ (HLSkin *)skinForStyle:(NSString *)style frame:(CGRect)frame screen:(CGRect)screen;

@property (nonatomic, readonly) NSString *style;
@property (nonatomic, readonly) UIView *backdrop;   // full screen, behind the scrolling overview and the bar
@property (nonatomic, copy) void (^onHost)(NSString *hostId);
@property (nonatomic, readonly) NSDictionary *state;
@property (nonatomic) BOOL running;                 // overview on screen and the app active
@property (nonatomic, readonly) BOOL autoHideBar;   // bedside: the tab bar fades out when idle

// for subclasses
- (void)build;                                      // make views (frame and backdrop are set)
- (void)update:(NSDictionary *)state animated:(BOOL)animated;   // call super first: stores state
- (void)tick:(NSDate *)now;                         // once a second
- (void)restyle;                                    // palette changed (classic light/dark, day/night)
- (void)runningChanged;                             // start/stop animations
- (CGRect)screen;                                   // full-screen rect in backdrop coordinates
@end

// ---- shared helpers for skins

NSArray *HLHosts(NSDictionary *state);              // host dicts (at most 4: the layouts are built for 4)
NSArray *HLChips(NSDictionary *state);
NSString *HLHostStatus(NSDictionary *host);         // "Healthy", "2 warnings", "1 critical", "Unreachable"
HLState HLHostState(NSDictionary *host);
NSString *HLThird(NSDictionary *host, double *pct, NSString **label);   // "129°F" / "36%"; pct for the bar
NSString *HLUptime(double seconds);                 // "5d 20h"
NSString *HLWeatherGlyph(NSDictionary *w);          // emoji
NSString *HLWeatherLine(NSDictionary *w);           // "49°F · Clear"
NSArray<NSString *> *HLProblems(NSDictionary *state);   // summary title + more, or empty when all is well
NSDictionary *HLBattery(NSDictionary *d);           // d[@"battery"] if it's a dictionary
NSString *HLTimeString(NSDate *d, NSString *format);
double HLMoonPhase(NSDate *d);                      // 0 new … 0.5 full … 1 new
NSString *HLDebug(NSString *key);                   // test override set with homelab://debug?key=value

// art helpers (drawn once, cached by the caller)
UIImage *HLImage(CGSize size, BOOL opaque, void (^draw)(CGContextRef c, CGSize s));
UIImage *HLGlow(CGFloat radius, UIColor *color);    // soft radial glow, size 2r x 2r
CALayer *HLImageLayer(UIImage *img, CGRect frame);
CABasicAnimation *HLAnim(NSString *keyPath, id from, id to, CFTimeInterval dur, BOOL autoreverse);

// ---- a compact translucent host card and a chip row, shared by the atmospheric themes (aurora, window)

@interface HLGlassStyle : NSObject
@property (nonatomic, strong) UIColor *bg, *border, *text, *sub, *track, *fill;
+ (instancetype)bg:(UIColor *)bg border:(UIColor *)border text:(UIColor *)text sub:(UIColor *)sub
             track:(UIColor *)track fill:(UIColor *)fill;
@end

@interface HLGlassCard : UIView
@property (nonatomic, copy) NSString *hostId;
@property (nonatomic, copy) void (^onTap)(NSString *hostId);
- (void)update:(NSDictionary *)host style:(HLGlassStyle *)st animated:(BOOL)animated;
@end

// lays chips out left to right inside `row`, replacing what was there
void HLGlassChips(UIView *row, NSArray *chips, HLGlassStyle *st);
