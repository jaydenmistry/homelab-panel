// Colors, fonts and small helpers shared by every view. Apple-Home-like light and dark palettes.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, HLState) { HLStateOK, HLStateWarn, HLStateCrit, HLStateUnknown };

@interface HLTheme : NSObject
+ (BOOL)dark;
+ (void)setDark:(BOOL)dark;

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
@end

// tiny helpers
NSString *HLStr(id v);
double HLNum(id v);
NSString *HLAgo(NSString *iso);
NSString *HLClock(NSString *iso);
NSDate *HLDate(NSString *iso);
