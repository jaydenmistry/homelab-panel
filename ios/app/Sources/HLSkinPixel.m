// Pixel art: the whole overview is a 256x192 pixel scene scaled up 4x with nearest-neighbour filtering,
// so every pixel is a crisp 4x4 block (and pixel-exact on the iPad mini's non-Retina screen).
// Each host is a little server character standing in front of a city skyline: happy when healthy,
// sweating with warnings, alarmed when critical, asleep when unreachable. The sky follows the real
// sun, clouds drift, the summary types itself into a speech bubble, and the chips are lamps on a sign.
//
// Static parts (sky, skyline, ground, text) are drawn into cached images; each animation frame
// (4 fps, only while visible) just composites those and draws the sprites.
#import "HLSkin.h"
#import "HLViews.h"
#import "HLDotFont.h"
#import <QuartzCore/QuartzCore.h>

static const int PW = 256, PH = 192, PS = 4;    // pixel canvas and scale

static unsigned ps_(unsigned *s) { *s = *s * 1103515245u + 12345u; return (*s >> 16) & 0x7FFF; }
static CGFloat pf(unsigned *s) { return ps_(s) / 32767.0; }
static void px(CGContextRef c, int x, int y, int w, int h, unsigned hex) {
    CGContextSetRGBFillColor(c, ((hex >> 16) & 255) / 255.0, ((hex >> 8) & 255) / 255.0, (hex & 255) / 255.0, 1);
    CGContextFillRect(c, CGRectMake(x, y, w, h));
}
static void text(CGContextRef c, NSString *t, int x, int y, int scale, unsigned hex, unsigned shadow) {
    if (shadow) [HLDotFont draw:t at:CGPointMake(x + scale, y + scale) pitch:scale dot:scale shape:HLDotSquare
                             on:HLHex(shadow, 1) off:nil context:c];
    [HLDotFont draw:t at:CGPointMake(x, y) pitch:scale dot:scale shape:HLDotSquare on:HLHex(hex, 1) off:nil context:c];
}
static int textW(NSString *t, int scale) { return (int)[HLDotFont widthOf:t pitch:scale]; }

@interface HLSkinPixel : HLSkin
@end

@implementation HLSkinPixel {
    CALayer *_canvas;
    UIImage *_bg, *_overlay;
    NSString *_bgKey;
    NSTimer *_timer;
    int _frame;
    NSString *_bubble;
    NSUInteger _typed;
    BOOL _night, _dusk;
    NSArray *_hosts;
}

- (void)build {
    _canvas = [CALayer layer];
    _canvas.frame = self.screen;
    _canvas.magnificationFilter = kCAFilterNearest;
    [self.backdrop.layer addSublayer:_canvas];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap:)]];
}

#pragma mark time of day

- (NSDate *)now {
    NSDate *d = [NSDate date];
    if (HLDebug(@"hour")) d = [[[NSCalendar currentCalendar] startOfDayForDate:d] dateByAddingTimeInterval:[HLDebug(@"hour") doubleValue] * 3600];
    return d;
}
- (void)phase {
    NSDictionary *sun = self.state[@"sun"];
    NSDate *rise = HLDate(HLStr(sun[@"rise"])), *set = HLDate(HLStr(sun[@"set"]));
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *now = [self now];
    NSTimeInterval t = [now timeIntervalSinceDate:[cal startOfDayForDate:now]];
    NSTimeInterval r = rise ? [rise timeIntervalSinceDate:[cal startOfDayForDate:rise]] : 7 * 3600;
    NSTimeInterval s = set ? [set timeIntervalSinceDate:[cal startOfDayForDate:set]] : 18 * 3600;
    _night = t < r - 1800 || t > s + 1800;
    _dusk = !_night && (fabs(t - r) < 2700 || fabs(t - s) < 2700);
}
- (int)weatherCode {
    if (HLDebug(@"wx")) return [HLDebug(@"wx") intValue];
    NSDictionary *w = self.state[@"weather"];
    return [w isKindOfClass:[NSDictionary class]] ? (int)HLNum(w[@"code"]) : 0;
}

#pragma mark static art

// sky bands, sun or moon, skyline and ground
- (UIImage *)background {
    BOOL night = _night, dusk = _dusk;
    int code = [self weatherCode];
    BOOL grey = code >= 3;
    double moon = HLMoonPhase([self now]);
    return HLImage(CGSizeMake(PW, PH), YES, ^(CGContextRef c, CGSize s) {
        unsigned day[] = {0x3E8EE8, 0x4E9CF0, 0x62ACF5, 0x79BDF8, 0x93CDFA, 0xAEDDFC};
        unsigned nig[] = {0x0E1030, 0x131640, 0x191D4E, 0x20255C, 0x282E6A, 0x323A78};
        unsigned dus[] = {0x2C2F6E, 0x4A3A84, 0x7B4A92, 0xC0567E, 0xF07A64, 0xFFB262};
        unsigned gry[] = {0x5E6878, 0x67717F, 0x717B88, 0x7C8692, 0x87909B, 0x939BA5};
        unsigned *band = night ? nig : dusk ? dus : grey ? gry : day;
        for (int i = 0; i < 6; i++) px(c, 0, i * 14, PW, 14, band[i]);
        // dithered seams between bands
        for (int i = 1; i < 6; i++) for (int x = (i % 2); x < PW; x += 2) px(c, x, i * 14 - 1, 1, 1, band[i]);
        px(c, 0, 84, PW, 30, band[5]);
        if (night) {   // stars and the moon in its phase
            unsigned sd = 12;
            for (int i = 0; i < 70; i++) px(c, (int)(pf(&sd) * PW), (int)(pf(&sd) * 80), 1, 1, pf(&sd) > 0.7 ? 0xFFFFFF : 0x9AA4D8);
            int mx = 226, my = 72, r = 7;
            for (int y = -r; y <= r; y++) for (int x = -r; x <= r; x++) {
                if (x * x + y * y > r * r) continue;
                // lit if inside the disc and outside the shadow disc that slides across with the phase
                double off = moon < 0.5 ? -2 * r * (moon * 2) : 2 * r * (2 - moon * 2);
                BOOL shadow = (x - off) * (x - off) + y * y <= r * r;
                px(c, mx + x, my + y, 1, 1, shadow ? 0x262C5C : ((x + y) % 5 == 0 ? 0xE2DCC4 : 0xFFF6DA));
            }
        } else if (!grey) {   // the sun: a chunky disc with a ring
            int sx = 226, sy = dusk ? 80 : 70, r = 8;
            for (int y = -r - 2; y <= r + 2; y++) for (int x = -r - 2; x <= r + 2; x++) {
                int d2 = x * x + y * y;
                if (d2 <= r * r) px(c, sx + x, sy + y, 1, 1, dusk ? 0xFFD166 : 0xFFF3A6);
                else if (d2 <= (r + 2) * (r + 2) && (x + y) % 2 == 0) px(c, sx + x, sy + y, 1, 1, dusk ? 0xFF9F5A : 0xFFE27A);
            }
        }
        // skyline: two rows of buildings, windows lit at night
        unsigned far = night ? 0x252A5A : dusk ? 0x5B4A8A : grey ? 0x5A6475 : 0x7F9CD6;
        unsigned nearC = night ? 0x181B3E : dusk ? 0x3B2F64 : grey ? 0x454E5E : 0x5B78B8;
        unsigned sd = 77;
        for (int row = 0; row < 2; row++) {
            int x = -4;
            while (x < PW) {
                int w = 10 + (int)(pf(&sd) * 16), h = (row ? 16 : 22) + (int)(pf(&sd) * (row ? 18 : 20));
                if (x > 196 && x < 250) h = MIN(h, row ? 24 : 30);   // leave the sky clear around the sun/moon
                int base = 114, top = base - h;
                px(c, x, top, w, h, row ? nearC : far);
                if (pf(&sd) > 0.6) px(c, x + w / 2 - 1, top - 4, 1, 4, row ? nearC : far);   // antenna
                for (int wy = top + 3; wy < base - 2; wy += 4) for (int wx = x + 2; wx < x + w - 2; wx += 3) {
                    BOOL lit = night ? pf(&sd) > 0.55 : pf(&sd) > 0.85;
                    if (lit) px(c, wx, wy, 1, 2, night ? 0xFFD36B : (row ? 0x9EC1F5 : 0xB9D3FA));
                }
                x += w + (row ? 1 : 3);
            }
        }
        // ground: grass edge, tufts, soil
        unsigned grass = night ? 0x1F5A3A : 0x3FAE5A, grassD = night ? 0x17452C : 0x2F8A47, soil = night ? 0x2A2030 : 0x7A5236;
        px(c, 0, 114, PW, 78, grass);
        for (int x = 0; x < PW; x += 2) px(c, x, 114, 1, 1, night ? 0x2B7A4E : 0x6BD47A);
        sd = 3;
        for (int i = 0; i < 60; i++) px(c, (int)(pf(&sd) * PW), 118 + (int)(pf(&sd) * 50), 2, 1, grassD);
        px(c, 0, 172, PW, 20, soil);
        for (int x = 0; x < PW; x += 3) px(c, x, 172, 2, 1, grassD);
    });
}

// text that changes only with the data or the minute: clock, date, weather, name tags, stats, chips
- (UIImage *)overlay {
    NSDictionary *s = self.state;
    NSDate *now = [NSDate date];
    return HLImage(CGSizeMake(PW, PH), NO, ^(CGContextRef c, CGSize sz) {
        unsigned ink = 0xFFFFFF, sh = 0x1B1D33;
        // clock, big, with AM/PM
        NSString *clock = HLTimeString(now, @"h:mm");
        text(c, clock, 6, 5, 2, ink, sh);
        text(c, [HLTimeString(now, @"a") uppercaseString], 8 + textW(clock, 2), 12, 1, ink, sh);
        text(c, [HLTimeString(now, @"EEE MMM d") uppercaseString], 6, 23, 1, 0xDDE6FF, sh);
        NSDictionary *w = s[@"weather"];
        if ([w isKindOfClass:[NSDictionary class]]) {
            [self weatherIcon:c x:6 y:33];
            // one word, so it never runs under the speech bubble ("PARTLY CLOUDY" -> "CLOUDY")
            NSString *wt = [[[HLStr(w[@"text"]) uppercaseString] componentsSeparatedByString:@" "] lastObject];
            if ([wt isEqualToString:@"THUNDERSTORM"]) wt = @"STORM";
            text(c, [NSString stringWithFormat:@"%.0f°F %@", HLNum(w[@"temp_f"]), wt], 18, 35, 1, ink, sh);
        }
        // chips: a sign with a lamp per service
        NSArray *chips = HLChips(s);
        int x = 6, y = 48;
        for (NSDictionary *ch in chips) {
            NSString *id_ = HLStr(ch[@"id"]);
            NSDictionary *map = @{@"internet": @"NET", @"vpn": @"VPN", @"dns": @"DNS", @"tailscale": @"MESH", @"backups": @"BKUP"};
            NSString *lab = map[id_] ?: [[[HLStr(ch[@"label"]) componentsSeparatedByString:@" "] firstObject] uppercaseString];
            HLState st = [HLTheme stateFrom:HLStr(ch[@"state"])];
            unsigned lamp = st == HLStateCrit ? 0xFF4D5E : st == HLStateWarn ? 0xFFC94A : st == HLStateOK ? 0x52E07A : 0x8890A8;
            int w = textW(lab, 1) + 9;
            NSDictionary *b = HLBattery(ch);
            if (b) w += 12;
            px(c, x, y, w, 11, 0x1B1D33);
            px(c, x + 1, y + 1, w - 2, 9, 0x2E3358);
            px(c, x + 2, y + 3, 4, 5, lamp);
            px(c, x + 2, y + 3, 1, 1, 0xFFFFFF);
            text(c, lab, x + 8, y + 2, 1, ink, 0);
            if (b) [self battery:c x:x + 8 + textW(lab, 1) + 2 y:y + 3 info:b];
            x += w + 3;
        }
        // name tags and stats under each character
        NSArray *hosts = HLHosts(s);
        for (NSUInteger i = 0; i < hosts.count; i++) {
            NSDictionary *h = hosts[i];
            int cx = 31 + (int)i * 64;
            NSString *name = [HLStr(h[@"title"]) uppercaseString];
            if (name.length > 9) name = [name substringToIndex:9];
            int nw = textW(name, 1);
            NSDictionary *b = HLBattery(h);
            int tagW = nw + 6 + (b ? 12 : 0);
            px(c, cx - tagW / 2, 119, tagW, 11, 0x1B1D33);
            px(c, cx - tagW / 2 + 1, 120, tagW - 2, 9, 0xF6F3E8);
            text(c, name, cx - tagW / 2 + 3, 121, 1, 0x1B1D33, 0);
            if (b) [self battery:c x:cx - tagW / 2 + 3 + nw + 2 y:122 info:b];
            double tp; NSString *tl;
            NSString *tv = [[HLThird(h, &tp, &tl) uppercaseString] stringByReplacingOccurrencesOfString:@"°" withString:@""];
            NSArray *rows = @[@[@"CPU", @(HLNum(h[@"cpu"])), [NSString stringWithFormat:@"%.0f%%", HLNum(h[@"cpu"])]],
                              @[@"RAM", @(HLNum(h[@"ram"])), [NSString stringWithFormat:@"%.0f%%", HLNum(h[@"ram"])]],
                              @[[tl isEqualToString:@"Temp"] ? @"TMP" : @"DSK", @(tp), tv]];
            for (NSUInteger k = 0; k < rows.count; k++) {
                int ry = 134 + (int)k * 10;
                // label, a 4-block meter, and the value coloured by how high it is
                double v = [rows[k][1] doubleValue];
                unsigned vc = v > 85 ? 0xFF6B7D : v > 70 ? 0xFFD36B : ink;
                text(c, rows[k][0], cx - 29, ry, 1, 0xC9D4F2, sh);
                int lit = (int)ceil(MIN(100, v) / 25 - 0.001);
                for (int q = 0; q < 4; q++) {
                    unsigned col = q < MAX(1, lit) ? (q >= 3 ? 0xFF4D5E : q >= 2 ? 0xFFC94A : 0x52E07A) : 0x1B1D33;
                    px(c, cx - 10 + q * 4, ry + 1, 3, 5, col);
                }
                NSString *val = rows[k][2];
                text(c, val, cx + 29 - textW(val, 1), ry, 1, vc, sh);
            }
        }
    });
}
- (void)battery:(CGContextRef)c x:(int)x y:(int)y info:(NSDictionary *)b {
    double lv = HLNum(b[@"level"]);
    px(c, x, y, 9, 5, 0x1B1D33);
    px(c, x + 9, y + 1, 1, 3, 0x1B1D33);
    px(c, x + 1, y + 1, 7, 3, 0x3A3F66);
    unsigned col = lv <= 10 ? 0xFF4D5E : lv <= 20 ? 0xFFC94A : 0x52E07A;
    px(c, x + 1, y + 1, MAX(1, (int)round(7 * lv / 100)), 3, col);
}
- (void)weatherIcon:(CGContextRef)c x:(int)x y:(int)y {
    int code = [self weatherCode];
    BOOL rain = (code >= 51 && code <= 67) || (code >= 80 && code <= 82) || code >= 95;
    BOOL snow = (code >= 71 && code <= 77) || code == 85 || code == 86;
    if (code <= 1) {
        if (_night) {   // crescent
            const char *rows[] = {"..###", ".##..", "##...", "##...", "##...", ".##..", "..###"};
            for (int r = 0; r < 7; r++) for (int k = 0; k < 5; k++) if (rows[r][k] == '#') px(c, x + 2 + k, y + 1 + r, 1, 1, 0xFFF6DA);
        }
        else { px(c, x + 2, y + 2, 6, 6, 0xFFE27A); px(c, x + 4, y, 2, 10, 0xFFE27A); px(c, x, y + 4, 10, 2, 0xFFE27A); }
        return;
    }
    px(c, x + 1, y + 3, 9, 4, 0xF2F4FA); px(c, x + 3, y + 1, 4, 3, 0xF2F4FA); px(c, x + 2, y + 6, 7, 1, 0xC9CFDE);
    if (rain) for (int i = 0; i < 3; i++) px(c, x + 2 + i * 3, y + 8, 1, 2, 0x7CC0FF);
    if (snow) for (int i = 0; i < 3; i++) px(c, x + 2 + i * 3, y + 8 + (i % 2), 1, 1, 0xFFFFFF);
}

#pragma mark sprites

- (void)character:(CGContextRef)c host:(NSDictionary *)h index:(int)i frame:(int)f {
    unsigned bodies[] = {0xB8C2D8, 0x6C7BE0, 0xB57BE0, 0xF2A65A};
    unsigned body = bodies[i % 4], dark = 0x1B1D33;
    BOOL up = [h[@"reachable"] boolValue];
    HLState st = HLHostState(h);
    int cx = 31 + i * 64, bob = up && ((f / 2 + i) % 2) ? -1 : 0;
    int x = cx - 11, y = 86 + bob;            // 22 x 28 body, feet on the grass line at 114
    // shadow
    px(c, cx - 10, 114, 20, 2, 0x2A7A40);
    // body with outline, highlight and shade
    px(c, x, y, 22, 26, dark);
    px(c, x + 1, y + 1, 20, 24, body);
    px(c, x + 1, y + 1, 20, 1, 0xFFFFFF);
    px(c, x + 19, y + 2, 2, 23, 0x000000);
    CGContextSetRGBFillColor(c, 0, 0, 0, 0.18); CGContextFillRect(c, CGRectMake(x + 17, y + 2, 4, 23));
    // feet
    px(c, x + 3, y + 26, 5, 2 - bob, dark); px(c, x + 14, y + 26, 5, 2 - bob, dark);
    // face screen
    unsigned scr = !up ? 0x8890A8 : st == HLStateCrit ? 0xFF6B7D : st == HLStateWarn ? 0xFFD36B : 0x7DFFB0;
    px(c, x + 3, y + 3, 16, 11, dark);
    px(c, x + 4, y + 4, 14, 9, 0x0F1A2A);
    BOOL blinkNow = up && ((f + i * 7) % 23 == 0);
    if (!up) {                                   // asleep: closed eyes
        px(c, x + 6, y + 8, 3, 1, scr); px(c, x + 13, y + 8, 3, 1, scr);
        px(c, x + 9, y + 11, 4, 1, scr);
    } else if (st == HLStateCrit) {             // x x eyes, frown
        for (int k = 0; k < 3; k++) { px(c, x + 6 + k, y + 6 + k, 1, 1, scr); px(c, x + 8 - k, y + 6 + k, 1, 1, scr);
                                      px(c, x + 13 + k, y + 6 + k, 1, 1, scr); px(c, x + 15 - k, y + 6 + k, 1, 1, scr); }
        px(c, x + 9, y + 11, 4, 1, scr); px(c, x + 8, y + 12, 1, 1, scr); px(c, x + 13, y + 12, 1, 1, scr);
    } else if (st == HLStateWarn) {             // round eyes, flat mouth
        if (blinkNow) { px(c, x + 6, y + 7, 3, 1, scr); px(c, x + 13, y + 7, 3, 1, scr); }
        else { px(c, x + 6, y + 6, 3, 3, scr); px(c, x + 13, y + 6, 3, 3, scr); px(c, x + 7, y + 7, 1, 1, 0x0F1A2A); px(c, x + 14, y + 7, 1, 1, 0x0F1A2A); }
        px(c, x + 8, y + 11, 6, 1, scr);
    } else {                                     // happy: ^ ^ and a smile
        if (blinkNow) { px(c, x + 6, y + 7, 3, 1, scr); px(c, x + 13, y + 7, 3, 1, scr); }
        else { px(c, x + 6, y + 7, 1, 1, scr); px(c, x + 7, y + 6, 1, 1, scr); px(c, x + 8, y + 7, 1, 1, scr);
               px(c, x + 13, y + 7, 1, 1, scr); px(c, x + 14, y + 6, 1, 1, scr); px(c, x + 15, y + 7, 1, 1, scr); }
        px(c, x + 8, y + 10, 1, 1, scr); px(c, x + 9, y + 11, 4, 1, scr); px(c, x + 13, y + 10, 1, 1, scr);
    }
    // drive slots and blinking LEDs; speed follows CPU
    px(c, x + 4, y + 17, 12, 1, dark); px(c, x + 4, y + 20, 12, 1, dark);
    int rate = MAX(1, 4 - (int)(HLNum(h[@"cpu"]) / 25));
    BOOL ledOn = up && ((f / rate + i) % 2 == 0);
    px(c, x + 17, y + 17, 2, 1, ledOn ? 0x52E07A : 0x2A3350);
    px(c, x + 17, y + 20, 2, 1, up ? (st == HLStateOK ? 0x52E07A : st == HLStateWarn ? 0xFFC94A : 0xFF4D5E) : 0x2A3350);
    // mood extras
    if (!up) {                                   // Zz floating up
        int zy = y - 4 - (f % 8);
        text(c, @"Z", x + 18, zy, 1, 0xDDE6FF, 0x1B1D33);
    } else if (st == HLStateCrit && f % 2 == 0) { // alarm bubble
        px(c, cx - 4, y - 13, 9, 10, 0x1B1D33); px(c, cx - 3, y - 12, 7, 8, 0xFF4D5E);
        px(c, cx, y - 11, 1, 4, 0xFFFFFF); px(c, cx, y - 6, 1, 1, 0xFFFFFF);
        px(c, cx - 1, y - 3, 3, 1, 0x1B1D33);
    } else if (st == HLStateWarn) {             // a sweat drop sliding down
        int dy = (f / 2) % 6;
        px(c, x - 2, y + 2 + dy, 2, 3, 0x7CC0FF); px(c, x - 1, y + 1 + dy, 1, 1, 0x7CC0FF);
    }
}

#pragma mark frames

- (void)drawFrame {
    if (!self.state) return;
    [self phase];
    NSString *key = [NSString stringWithFormat:@"%d%d%d%.2f", _night, _dusk, [self weatherCode] >= 3, HLMoonPhase([self now])];
    if (![key isEqualToString:_bgKey]) { _bgKey = key; _bg = [self background]; }
    int f = _frame;
    NSArray *hosts = _hosts;
    UIImage *bg = _bg, *ov = _overlay;
    int code = [self weatherCode];
    BOOL night = _night;
    NSString *bubble = _bubble ?: @"";
    NSUInteger typed = MIN(_typed, bubble.length);
    UIImage *img = HLImage(CGSizeMake(PW, PH), YES, ^(CGContextRef c, CGSize s) {
        CGContextSetInterpolationQuality(c, kCGInterpolationNone);
        [bg drawAtPoint:CGPointZero];
        // twinkling stars
        if (night) { unsigned sd = 12 + f / 3; for (int i = 0; i < 8; i++) px(c, (int)(pf(&sd) * PW), (int)(pf(&sd) * 80), 1, 1, 0xFFFFFF); }
        // drifting clouds
        int n = code == 0 ? 1 : code <= 2 ? 3 : 5;
        unsigned cloud = night ? 0x4A5285 : code >= 3 ? 0xC9CFDA : 0xFFFFFF, cshade = night ? 0x383F6E : code >= 3 ? 0xA4ACBA : 0xD8E4F5;
        for (int i = 0; i < n; i++) {
            int w = 22 + (i * 13) % 18, y = 58 + (i * 11) % 22;
            int x = ((i * 97 + f / (2 + i % 2)) % (PW + w + 20)) - w - 10;
            px(c, x + 4, y, w - 8, 3, cloud); px(c, x, y + 3, w, 5, cloud); px(c, x + 2, y + 8, w - 4, 2, cshade);
            px(c, x + w / 3, y - 2, w / 3, 2, cloud);
        }
        // rain or snow
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82) || code >= 95)
            for (int i = 0; i < 40; i++) { int rx = (i * 37 + f * 3) % PW, ry = (i * 53 + f * 9) % 140; px(c, rx, ry, 1, 3, 0x9CCBFF); }
        if ((code >= 71 && code <= 77) || code == 85 || code == 86)
            for (int i = 0; i < 40; i++) { int rx = (i * 37 + f / 2 + (int)(3 * sin((f + i) / 4.0))) % PW, ry = (i * 53 + f * 2) % 140; px(c, rx, ry, 1, 1, 0xFFFFFF); }
        [ov drawAtPoint:CGPointZero];
        for (NSUInteger i = 0; i < hosts.count; i++) [self character:c host:hosts[i] index:(int)i frame:f];
        // speech bubble with the summary, typed out
        [self bubble:c text:[bubble substringToIndex:typed] full:bubble];
    });
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _canvas.contents = (id)img.CGImage;
    [CATransaction commit];
}
- (void)bubble:(CGContextRef)c text:(NSString *)t full:(NSString *)full {
    // wrap to 3 lines of 21 characters
    NSArray *lines = [self wrap:full width:21 max:3];
    int bw = 6 * 21 + 8, bh = 9 * (int)MAX(1, lines.count) + 7, bx = PW - bw - 6, by = 6;
    px(c, bx + 1, by, bw - 2, bh, 0x1B1D33); px(c, bx, by + 1, bw, bh - 2, 0x1B1D33);
    px(c, bx + 1, by + 1, bw - 2, bh - 2, 0xF6F3E8);
    // tail pointing down-left
    px(c, bx + 14, by + bh - 1, 6, 2, 0xF6F3E8); px(c, bx + 12, by + bh + 1, 5, 2, 0xF6F3E8);
    px(c, bx + 11, by + bh + 1, 1, 3, 0x1B1D33); px(c, bx + 12, by + bh + 3, 3, 1, 0x1B1D33);
    px(c, bx + 20, by + bh - 1, 1, 2, 0x1B1D33); px(c, bx + 17, by + bh + 1, 3, 1, 0x1B1D33);
    NSUInteger left = t.length;
    BOOL crit = [self.state[@"critical"] boolValue];
    unsigned ink = crit ? 0xC0283A : [HLProblems(self.state) count] ? 0x8A4B00 : 0x1B6E3A;
    for (NSUInteger i = 0; i < lines.count && left > 0; i++) {
        NSString *ln = lines[i];
        NSString *part = left >= ln.length ? ln : [ln substringToIndex:left];
        text(c, part, bx + 5, by + 4 + (int)i * 9, 1, ink, 0);
        left = left > ln.length + 1 ? left - ln.length - 1 : 0;
    }
}
- (NSArray *)wrap:(NSString *)s width:(NSUInteger)w max:(NSUInteger)max {
    NSMutableArray *lines = [NSMutableArray array];
    NSMutableString *cur = [NSMutableString string];
    for (NSString *word in [s componentsSeparatedByString:@" "]) {
        if (cur.length && cur.length + 1 + word.length > w) { [lines addObject:[cur copy]]; [cur setString:@""]; }
        if (cur.length) [cur appendString:@" "];
        [cur appendString:word.length > w ? [word substringToIndex:w] : word];
    }
    if (cur.length) [lines addObject:cur];
    if (lines.count > max) {
        lines = [[lines subarrayWithRange:NSMakeRange(0, max)] mutableCopy];
        NSString *last = lines[max - 1];
        lines[max - 1] = [(last.length > w - 2 ? [last substringToIndex:w - 2] : last) stringByAppendingString:@".."];
    }
    return lines;
}
- (void)step {
    _frame++;
    if (_typed < _bubble.length) _typed += 2;
    [self drawFrame];
}

#pragma mark skin

- (void)update:(NSDictionary *)s animated:(BOOL)animated {
    [super update:s animated:animated];
    _hosts = HLHosts(s);
    NSArray *p = HLProblems(s);
    NSString *b = p.count ? [p[0] uppercaseString] : @"ALL SYSTEMS GO! EVERYONE IS HAPPY.";
    if (p.count > 1) b = [b stringByAppendingFormat:@" (+%lu MORE)", (unsigned long)p.count - 1];
    if (![b isEqualToString:_bubble]) { _bubble = b; _typed = self.running ? 0 : b.length; }
    _overlay = [self overlay];
    [self drawFrame];
}
- (void)tick:(NSDate *)now {
    static NSString *lastMinute;
    NSString *m = HLTimeString(now, @"h:mm");
    if (self.state && ![m isEqualToString:lastMinute]) { lastMinute = m; _overlay = [self overlay]; if (!self.running) [self drawFrame]; }
}
- (void)runningChanged {
    [_timer invalidate]; _timer = nil;
    if (self.running) _timer = [NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(step) userInfo:nil repeats:YES];
    else { _typed = _bubble.length; [self drawFrame]; }
}
- (void)removeFromSuperview { [_timer invalidate]; _timer = nil; [super removeFromSuperview]; }
- (void)tap:(UITapGestureRecognizer *)g {
    CGPoint p = [g locationInView:self];
    int x = (int)(p.x / PS), y = (int)(p.y / PS);
    for (NSUInteger i = 0; i < _hosts.count; i++) {
        int cx = 31 + (int)i * 64;
        if (abs(x - cx) < 30 && y > 70 && y < 166 && self.onHost) { self.onHost(HLStr(_hosts[i][@"id"])); return; }
    }
}
@end
