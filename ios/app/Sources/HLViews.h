// Reusable views: counting numbers, metric bars, host cards, chips, block buttons, and a
// grouped-list builder (Settings-app style) used by every sheet and the host page.
#import <UIKit/UIKit.h>
#import "HLTheme.h"

// A label that counts smoothly to new numeric values (subtle motion).
@interface HLCountLabel : UILabel
@property (nonatomic, copy) NSString *suffix;
- (void)setValue:(double)v animated:(BOOL)animated;
@end

// "CPU ▬▬▬▬───── 14%"
@interface HLBarRow : UIView
@property (nonatomic, readonly) UILabel *name;
@property (nonatomic, readonly) HLCountLabel *value;
- (void)setPercent:(double)pct display:(double)display suffix:(NSString *)suffix na:(BOOL)na animated:(BOOL)animated;
- (void)restyle;
@end

@interface HLCardView : UIView
@property (nonatomic, copy) NSString *hostId;
@property (nonatomic, copy) void (^onTap)(NSString *hostId);
- (void)update:(NSDictionary *)host animated:(BOOL)animated;
- (void)restyle;
@end

// Apple-style battery glyph (12 pt tall): fill green on power, amber <= 20%, red <= 10%; bolt when plugged in.
@interface HLBatteryView : UIView
+ (instancetype)battery;
+ (CGFloat)widthPlugged:(BOOL)plugged;
- (void)setInfo:(NSDictionary *)b;     // {"level", "plugged", "charging"} from /api/state
@property (nonatomic, readonly) BOOL plugged;
@property (nonatomic, strong) UIColor *ink;   // outline, bolt and on-battery fill; default [HLTheme text]
@end

@interface HLDot : UIView
+ (instancetype)dotWithColor:(UIColor *)c size:(CGFloat)s;
@end

@interface HLButton : UIButton
@property (nonatomic, copy) void (^action)(HLButton *b);
+ (instancetype)pill:(NSString *)title color:(UIColor *)c action:(void (^)(HLButton *b))action;
@end

// Grouped list: call section/row repeatedly, then -finish. Lays itself out vertically in a scroll view.
@interface HLList : NSObject
- (instancetype)initWithScrollView:(UIScrollView *)sv width:(CGFloat)w top:(CGFloat)top;
- (void)title:(NSString *)t;
- (void)section:(NSString *)t;
- (UIView *)row:(NSString *)left right:(NSString *)right;
- (UIView *)row:(NSString *)left right:(NSString *)right detail:(NSString *)detail dot:(UIColor *)dot
      accessory:(UIView *)acc;
- (UIView *)row:(NSString *)left rightAttributed:(NSAttributedString *)right detail:(NSString *)detail
            dot:(UIColor *)dot accessory:(UIView *)acc;
- (void)note:(NSString *)t color:(UIColor *)c;
- (void)custom:(UIView *)v;      // a full-width row of v's own height in the current group
- (void)finish;
@property (nonatomic, readonly) CGFloat y;
@property (nonatomic, readonly) CGFloat width;    // of a group
@end
