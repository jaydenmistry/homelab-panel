#import "HLTheme.h"

static BOOL gDark = NO;

static UIColor *RGB(unsigned hex, CGFloat a) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0 green:((hex >> 8) & 0xFF) / 255.0
                            blue:(hex & 0xFF) / 255.0 alpha:a];
}

@implementation HLTheme
+ (BOOL)dark { return gDark; }
+ (void)setDark:(BOOL)dark { gDark = dark; }

+ (UIColor *)bg        { return gDark ? RGB(0x000000, 1) : RGB(0xF2F2F7, 1); }
+ (UIColor *)bgTop     { return gDark ? RGB(0x0B1A33, 1) : RGB(0xDCE8FF, 1); }
+ (UIColor *)bgBottom  { return gDark ? RGB(0x1F1408, 1) : RGB(0xFFEBDA, 1); }
+ (UIColor *)card      { return gDark ? RGB(0x1C1C1E, 0.92) : RGB(0xFFFFFF, 0.9); }
+ (UIColor *)text      { return gDark ? RGB(0xF2F2F7, 1) : RGB(0x1C1C1E, 1); }
+ (UIColor *)sub       { return RGB(0x8E8E93, 1); }
+ (UIColor *)track     { return gDark ? RGB(0x2C2C2E, 1) : RGB(0xE5E5EA, 1); }
+ (UIColor *)separator { return gDark ? RGB(0x38383A, 1) : RGB(0xD8D8DC, 1); }
+ (UIColor *)accent    { return RGB(0x0A84FF, 1); }
+ (UIColor *)ok        { return RGB(0x34C759, 1); }
+ (UIColor *)warn      { return RGB(0xFF9F0A, 1); }
+ (UIColor *)crit      { return RGB(0xFF3B30, 1); }
+ (UIColor *)warnText  { return gDark ? RGB(0xFFB340, 1) : RGB(0xC77700, 1); }

+ (UIColor *)colorFor:(HLState)s {
    switch (s) {
        case HLStateOK: return [self ok];
        case HLStateWarn: return [self warn];
        case HLStateCrit: return [self crit];
        default: return [self sub];
    }
}
+ (HLState)stateFrom:(NSString *)s {
    if ([s isEqualToString:@"ok"]) return HLStateOK;
    if ([s isEqualToString:@"warn"] || [s isEqualToString:@"warning"]) return HLStateWarn;
    if ([s isEqualToString:@"crit"] || [s isEqualToString:@"critical"]) return HLStateCrit;
    return HLStateUnknown;
}

+ (UIFont *)font:(CGFloat)size weight:(NSInteger)w {
    NSString *name = w <= 300 ? @"Panel-Light" : w <= 400 ? @"Panel-Regular" : w <= 500 ? @"Panel-Medium"
                   : w <= 600 ? @"Panel-Semibold" : @"Panel-Bold";
    UIFont *f = [UIFont fontWithName:name size:size];
    if (f) return f;
    // fallback if the bundled fonts are missing
    return w >= 600 ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
}
+ (UIFont *)numFont:(CGFloat)size weight:(NSInteger)w {
    UIFont *f = [self font:size weight:w];
    // kNumberSpacingType (6) / kMonospacedNumbersSelector (0): tabular digits so counting numbers don't wobble
    UIFontDescriptor *d = [f.fontDescriptor fontDescriptorByAddingAttributes:@{
        UIFontDescriptorFeatureSettingsAttribute: @[@{UIFontFeatureTypeIdentifierKey: @6,
                                                      UIFontFeatureSelectorIdentifierKey: @0}]}];
    return [UIFont fontWithDescriptor:d size:size];
}
@end

NSString *HLStr(id v) {
    if (!v || v == [NSNull null]) return @"";
    if ([v isKindOfClass:[NSString class]]) return v;
    return [v description];
}
double HLNum(id v) {
    if (!v || v == [NSNull null]) return 0;
    return [v doubleValue];
}
NSDate *HLDate(NSString *iso) {
    if (![iso isKindOfClass:[NSString class]] || iso.length < 19) return nil;
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [NSDateFormatter new];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        f.timeZone = [NSTimeZone timeZoneWithName:@"UTC"];
        f.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss";
    });
    // server times are UTC ("...Z" or "+00:00"); parse the first 19 chars
    return [f dateFromString:[iso substringToIndex:19]];
}
NSString *HLAgo(NSString *iso) {
    NSDate *d = HLDate(iso);
    if (!d) return @"";
    double s = -[d timeIntervalSinceNow];
    if (s < 90) return @"just now";
    if (s < 5400) return [NSString stringWithFormat:@"%.0f min ago", s / 60];
    if (s < 129600) return [NSString stringWithFormat:@"%.0f h ago", s / 3600];
    return [NSString stringWithFormat:@"%.0f d ago", s / 86400];
}
NSString *HLClock(NSString *iso) {
    NSDate *d = HLDate(iso);
    if (!d) return @"";
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [NSDateFormatter new]; f.dateFormat = @"h:mm a"; });
    return [f stringFromDate:d];
}
