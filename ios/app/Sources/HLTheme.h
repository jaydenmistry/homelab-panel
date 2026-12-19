// Colors, fonts and small helpers shared by every view.
// The palette follows the overview style (see HLSkin): "classic" is the original Apple-Home-like look with
// its own light/dark mode; every other style brings a palette that the tab bar and the sheets (alerts,
// actions, settings, host pages) take on, so the whole app matches the theme on the overview.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, HLState) { HLStateOK, HLStateWarn, HLStateCrit, HLStateUnknown };

@interface HLTheme : NSObject
+ (BOOL)dark;                 // the current palette is dark (classic dark, or a dark theme)
+ (void)setDark:(BOOL)dark;   // classic's light/dark mode
+ (NSString *)style;          // "classic", "cluster", ... (see HLSkin)
+ (BOOL)daylight;             // the sun is up where the panel is (from the server)
+ (void)setStyle:(NSString *)style daylight:(BOOL)daylight;

+ (UIColor *)bg;
+ (UIColor *)bgTop;        // gradient top tint
+ (UIColor *)bgBottom;     // gradient bottom tint
+ (UIColor *)card;
+ (UIColor *)text;
+ (UIColor *)sub;
+ (UIColor *)track;
+ (UIColor *)separator;
+ (UIColor *)accent;
+ (UIColor *)ok;
+ (UIColor *)warn;
+ (UIColor *)crit;
+ (UIColor *)warnText;
+ (UIColor *)colorFor:(HLState)s;
+ (HLState)stateFrom:(NSString *)s;

+ (UIFont *)font:(CGFloat)size weight:(NSInteger)w;          // w: 300/400/500/600/700
+ (UIFont *)numFont:(CGFloat)size weight:(NSInteger)w;       // tabular digits
// a font by PostScript name (iOS 8 ships DINCondensed-Bold, DBLCDTempBlack, Menlo-Bold, Futura-Medium, ...),
// or the panel font at weight w where it's missing
+ (UIFont *)face:(NSString *)name size:(CGFloat)size weight:(NSInteger)w;
@end

UIColor *HLHex(unsigned hex, CGFloat alpha);

// tiny helpers
NSString *HLStr(id v);
double HLNum(id v);
NSString *HLAgo(NSString *iso);
NSString *HLClock(NSString *iso);
NSDate *HLDate(NSString *iso);
