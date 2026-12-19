#import "HLTheme.h"

static BOOL gDark = NO, gDaylight = YES;
static NSString *gStyle = @"classic";

UIColor *HLHex(unsigned hex, CGFloat a) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0 green:((hex >> 8) & 0xFF) / 255.0
                            blue:(hex & 0xFF) / 255.0 alpha:a];
}
#define RGB HLHex

// One palette per style: what the tab bar, the sheets and the shared views use.
typedef struct { BOOL dark; unsigned bg, bgTop, bgBottom, card, text, sub, track, sep, accent, ok, warn, crit, warnText;
                 CGFloat cardAlpha; } HLPalette;

static HLPalette paletteFor(NSString *style, BOOL classicDark, BOOL daylight) {
    if ([style isEqualToString:@"cluster"])     // carbon, white type, orange needles
        return (HLPalette){YES, 0x07080A, 0x14171C, 0x07080A, 0x15181D, 0xEEF1F5, 0x7D8694, 0x252A31, 0x30353D,
                           0xFF6A1F, 0x34D27B, 0xFFB020, 0xFF3B30, 0xFFC14D, 0.96};
    if ([style isEqualToString:@"departures"])  // black board, white flaps, yellow headings
        return (HLPalette){YES, 0x0B0B0C, 0x141414, 0x0B0B0C, 0x171718, 0xF2F1EC, 0x8B8A84, 0x29292A, 0x2E2E30,
                           0xFFCC00, 0x4CD964, 0xFF9F0A, 0xFF453A, 0xFFCC00, 0.97};
    if ([style isEqualToString:@"aurora"])      // polar night, green light
        return (HLPalette){YES, 0x050B16, 0x0A1A2E, 0x050913, 0x0E1A2C, 0xE9F3FF, 0x8EA3BF, 0x1C2C44, 0x22344F,
                           0x4FEBB5, 0x3EE6A1, 0xFFB347, 0xFF5C7A, 0xFFC977, 0.94};
    if ([style isEqualToString:@"rack"])        // gunmetal, VFD cyan
        return (HLPalette){YES, 0x0E0F11, 0x17191C, 0x0B0C0E, 0x1D1F23, 0xE6E8EB, 0x8A9099, 0x2B2E34, 0x33363D,
                           0x35C6FF, 0x2FE05B, 0xFFB000, 0xFF3B30, 0xFFC233, 0.97};
    if ([style isEqualToString:@"pixel"])       // ink navy, candy colours
        return (HLPalette){YES, 0x1B1D33, 0x23264A, 0x16182A, 0x262A48, 0xF6F3E8, 0x98A6C8, 0x343A62, 0x3A4170,
                           0x4AA8FF, 0x52D273, 0xFFC94A, 0xFF5D73, 0xFFD36B, 1};
    if ([style isEqualToString:@"bedside"])     // nothing but dim red
        return (HLPalette){YES, 0x000000, 0x000000, 0x000000, 0x0E0303, 0xC23A2C, 0x74241C, 0x220806, 0x2A0A08,
                           0xD8432F, 0x8E2C21, 0xE0602A, 0xFF3020, 0xE0602A, 1};
    if ([style isEqualToString:@"window"]) {    // follows the sky: frosted daylight, or blue night
        if (daylight)
            return (HLPalette){NO, 0xEEF4FA, 0xD6E8FB, 0xF6EBDD, 0xFFFFFF, 0x13202D, 0x5D6B78, 0xE2E7ED, 0xD5DBE2,
                               0x0A84FF, 0x34C759, 0xFF9F0A, 0xFF3B30, 0xC77700, 0.92};
        return (HLPalette){YES, 0x060B18, 0x0C1830, 0x090A14, 0x131B2E, 0xEEF2FA, 0x8A94AD, 0x243049, 0x2B3652,
                           0x5AA2FF, 0x34C759, 0xFF9F0A, 0xFF453A, 0xFFB340, 0.92};
    }
    // classic
    if (classicDark)
        return (HLPalette){YES, 0x000000, 0x0B1A33, 0x1F1408, 0x1C1C1E, 0xF2F2F7, 0x8E8E93, 0x2C2C2E, 0x38383A,
                           0x0A84FF, 0x34C759, 0xFF9F0A, 0xFF3B30, 0xFFB340, 0.92};
    return (HLPalette){NO, 0xF2F2F7, 0xDCE8FF, 0xFFEBDA, 0xFFFFFF, 0x1C1C1E, 0x8E8E93, 0xE5E5EA, 0xD8D8DC,
                       0x0A84FF, 0x34C759, 0xFF9F0A, 0xFF3B30, 0xC77700, 0.9};
}
static HLPalette P(void) { return paletteFor(gStyle, gDark, gDaylight); }

@implementation HLTheme
+ (BOOL)dark { return P().dark; }
+ (void)setDark:(BOOL)dark { gDark = dark; }
+ (NSString *)style { return gStyle; }
+ (BOOL)daylight { return gDaylight; }
+ (void)setStyle:(NSString *)style daylight:(BOOL)daylight { gStyle = style.length ? [style copy] : @"classic"; gDaylight = daylight; }

+ (UIColor *)bg        { return RGB(P().bg, 1); }
+ (UIColor *)bgTop     { return RGB(P().bgTop, 1); }
+ (UIColor *)bgBottom  { return RGB(P().bgBottom, 1); }
+ (UIColor *)card      { return RGB(P().card, P().cardAlpha); }
+ (UIColor *)text      { return RGB(P().text, 1); }
+ (UIColor *)sub       { return RGB(P().sub, 1); }
+ (UIColor *)track     { return RGB(P().track, 1); }
+ (UIColor *)separator { return RGB(P().sep, 1); }
+ (UIColor *)accent    { return RGB(P().accent, 1); }
+ (UIColor *)ok        { return RGB(P().ok, 1); }
+ (UIColor *)warn      { return RGB(P().warn, 1); }
+ (UIColor *)crit      { return RGB(P().crit, 1); }
+ (UIColor *)warnText  { return RGB(P().warnText, 1); }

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
+ (UIFont *)face:(NSString *)name size:(CGFloat)size weight:(NSInteger)w {
    UIFont *f = [UIFont fontWithName:name size:size];
    return f ?: [self font:size weight:w];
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
