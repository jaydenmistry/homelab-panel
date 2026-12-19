// A 5x7 dot-matrix font drawn from bitmaps: pixel-art text, LCD and VFD displays and the LED ticker
// all use it, so they look like real hardware at any size (and pixel-perfect on a non-Retina screen).
// Each character is 5 dots wide plus 1 dot of spacing; lowercase is drawn as uppercase.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, HLDotShape) { HLDotSquare, HLDotRound };

@interface HLDotFont : NSObject
+ (CGFloat)widthOf:(NSString *)s pitch:(CGFloat)pitch;           // pitch = distance between dot centres
// draw at p (top-left of the first cell). off: colour for unlit dots (nil = none), as on an LCD
+ (void)draw:(NSString *)s at:(CGPoint)p pitch:(CGFloat)pitch dot:(CGFloat)dot shape:(HLDotShape)shape
          on:(UIColor *)on off:(UIColor *)off context:(CGContextRef)c;
+ (UIImage *)image:(NSString *)s pitch:(CGFloat)pitch dot:(CGFloat)dot shape:(HLDotShape)shape
                on:(UIColor *)on off:(UIColor *)off;
+ (BOOL)dotAt:(unichar)ch col:(int)col row:(int)row;            // the bitmap itself
@end
