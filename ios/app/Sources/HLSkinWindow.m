// Live window: the sky outside, right now. The sky's colours follow the sun (night, dawn, day, dusk from
// the real sunrise and sunset), the sun or the moon (in its real phase) travels its arc, and the
// weather code from the server brings clouds, rain, snow, fog or lightning. Translucent cards sit along
// the bottom like stickers on the glass.
//
// Test other skies with homelab://debug?wx=<WMO code>&hour=<0-24> (homelab://debug clears it).
#import "HLSkin.h"
#import "HLViews.h"
#import <QuartzCore/QuartzCore.h>

static unsigned ws(unsigned *s) { *s = *s * 1103515245u + 12345u; return (*s >> 16) & 0x7FFF; }
static CGFloat wf(unsigned *s) { return ws(s) / 32767.0; }

typedef struct { CGFloat r, g, b; } RGBf;
static RGBf hexf(unsigned h) { return (RGBf){((h >> 16) & 255) / 255.0, ((h >> 8) & 255) / 255.0, (h & 255) / 255.0}; }
static RGBf mixf(RGBf a, RGBf b, CGFloat t) { t = MAX(0, MIN(1, t)); return (RGBf){a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t}; }
static UIColor *colf(RGBf c) { return [UIColor colorWithRed:c.r green:c.g blue:c.b alpha:1]; }

@interface HLSkinWindow : HLSkin
@end

@implementation HLSkinWindow {
    CAGradientLayer *_sky;
    CALayer *_stars, *_sun, *_moon, *_clouds, *_hills, *_flash, *_fog;
    CAEmitterLayer *_rain, *_snow;
    int _code;                 // WMO weather code shown
    NSString *_cloudKey, *_hillKey;
    CGFloat _dayness, _twilight;
    double _moonPhase;
    UILabel *_clock, *_date, *_weather, *_sumTitle, *_sumLine, *_sumMore;
    NSMutableArray<HLGlassCard *> *_cards;
    UIView *_chips;
    NSTimeInterval _lastSky;
}

- (UILabel *)lab { UILabel *l = [UILabel new]; [self addSubview:l]; return l; }
- (void)build {
    CGRect S = self.screen;
    _sky = [CAGradientLayer layer];
    _sky.frame = S;
    _sky.locations = @[@0, @0.55, @0.85];
    [self.backdrop.layer addSublayer:_sky];
    _stars = HLImageLayer(HLImage(S.size, NO, ^(CGContextRef c, CGSize s) {
        unsigned sd = 4242;
        for (int i = 0; i < 300; i++) {
            CGFloat x = wf(&sd) * s.width, y = wf(&sd) * s.height * 0.7, r = wf(&sd) < 0.9 ? 0.6 + wf(&sd) * 0.5 : 1.3;
            CGContextSetRGBFillColor(c, 1, 1, 1, 0.3 + 0.6 * wf(&sd));
            CGContextFillEllipseInRect(c, CGRectMake(x, y, r * 2, r * 2));
        }
    }), S);
    [self.backdrop.layer addSublayer:_stars];
    // the sun: a warm disc in a big soft glow
    _sun = HLImageLayer(HLGlow(110, [UIColor colorWithRed:1 green:0.9 blue:0.6 alpha:0.9]), CGRectMake(0, 0, 220, 220));
    CALayer *disc = [CALayer layer];
    disc.frame = CGRectMake(110 - 28, 110 - 28, 56, 56);
    disc.cornerRadius = 28;
    disc.backgroundColor = [UIColor colorWithRed:1 green:0.97 blue:0.86 alpha:1].CGColor;
    [_sun addSublayer:disc];
    [self.backdrop.layer addSublayer:_sun];
    _moon = [CALayer layer];
    _moon.frame = CGRectMake(0, 0, 120, 120);
    [self.backdrop.layer addSublayer:_moon];
    _clouds = [CALayer layer];
    _clouds.frame = S;
    [self.backdrop.layer addSublayer:_clouds];
    _fog = [CALayer layer];
    _fog.frame = S;
    [self.backdrop.layer addSublayer:_fog];
    _rain = [CAEmitterLayer layer];
    _snow = [CAEmitterLayer layer];
    for (CAEmitterLayer *e in @[_rain, _snow]) {
        e.frame = S;
        e.emitterShape = kCAEmitterLayerLine;
        e.emitterPosition = CGPointMake(S.size.width / 2, -20);
        e.emitterSize = CGSizeMake(S.size.width * 1.3, 1);
        e.birthRate = 0;
        [self.backdrop.layer addSublayer:e];
    }
    CAEmitterCell *drop = [CAEmitterCell emitterCell];
    drop.contents = (id)HLImage(CGSizeMake(2, 22), NO, ^(CGContextRef c, CGSize s) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = {0.85, 0.9, 1, 0, 0.85, 0.9, 1, 0.55};
        CGFloat locs[] = {0, 1};
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 2);
        CGContextDrawLinearGradient(c, g, CGPointZero, CGPointMake(0, s.height), 0);
        CGGradientRelease(g); CGColorSpaceRelease(cs);
    }).CGImage;
    drop.birthRate = 160; drop.lifetime = 1.4;
    drop.velocity = 760; drop.velocityRange = 120;
    drop.emissionLongitude = M_PI_2 + 0.12;   // down, leaning with the wind
    drop.scale = 1; drop.scaleRange = 0.4;
    drop.alphaRange = 0.4;
    _rain.emitterCells = @[drop];
    CAEmitterCell *flake = [CAEmitterCell emitterCell];
    flake.contents = (id)HLGlow(5, [UIColor whiteColor]).CGImage;
    flake.birthRate = 50; flake.lifetime = 14;
    flake.velocity = 55; flake.velocityRange = 25;
    flake.emissionLongitude = M_PI_2; flake.emissionRange = 0.5;
    flake.xAcceleration = 4; flake.yAcceleration = 4;
    flake.scale = 0.9; flake.scaleRange = 0.6;
    flake.spinRange = 1;
    flake.alphaRange = 0.5;
    _snow.emitterCells = @[flake];
    _hills = [CALayer layer];
    _hills.frame = S;
    [self.backdrop.layer addSublayer:_hills];
    _flash = [CALayer layer];
    _flash.frame = S;
    _flash.backgroundColor = [UIColor colorWithRed:0.9 green:0.93 blue:1 alpha:1].CGColor;
    _flash.opacity = 0;
    [self.backdrop.layer addSublayer:_flash];

    _clock = [self lab]; _date = [self lab]; _weather = [self lab];
    _sumTitle = [self lab]; _sumLine = [self lab]; _sumMore = [self lab];
    for (UILabel *l in @[_sumTitle, _sumLine, _sumMore]) l.textAlignment = NSTextAlignmentRight;
    _sumMore.numberOfLines = 2;
    _clock.font = [HLTheme font:104 weight:300];
    _date.font = [HLTheme font:20 weight:500];
    _weather.font = [HLTheme font:20 weight:500];
    _sumTitle.font = [HLTheme font:26 weight:600];
    _sumLine.font = _sumMore.font = [HLTheme font:15 weight:500];
    for (UILabel *l in @[_clock, _date, _weather, _sumTitle, _sumLine, _sumMore]) {
        l.textColor = [UIColor whiteColor];
        l.layer.shadowColor = [UIColor colorWithRed:0 green:0.05 blue:0.15 alpha:1].CGColor;
        l.layer.shadowOpacity = 0.45; l.layer.shadowRadius = 6; l.layer.shadowOffset = CGSizeMake(0, 1);
    }
    _cards = [NSMutableArray array];
    __weak HLSkinWindow *weak = self;
    for (int i = 0; i < 4; i++) {
        HLGlassCard *c = [HLGlassCard new];
        c.onTap = ^(NSString *hid) { if (weak.onHost) weak.onHost(hid); };
        [self addSubview:c];
        [_cards addObject:c];
    }
    _chips = [UIView new];
    [self addSubview:_chips];
    _code = -1;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, p = 32;
    _clock.frame = CGRectMake(p - 4, 6, 520, 116);
    _date.frame = CGRectMake(p, 120, 460, 24);
    _weather.frame = CGRectMake(p, 146, 460, 24);
    _sumTitle.frame = CGRectMake(W - p - 540, 30, 540, 32);
    _sumLine.frame = CGRectMake(W - p - 540, 66, 540, 20);
    _sumMore.frame = CGRectMake(W - p - 540, 88, 540, 40);
    CGFloat gap = 14, cw = (W - 2 * p - 3 * gap) / 4, ch = 178, top = 452;
    for (NSUInteger i = 0; i < _cards.count; i++) _cards[i].frame = CGRectMake(p + i * (cw + gap), top, cw, ch);
    _chips.frame = CGRectMake(p, top + ch + 14, W - 2 * p, 36);
}

#pragma mark sky

- (int)weatherCode {
    if (HLDebug(@"wx")) return [HLDebug(@"wx") intValue];
    NSDictionary *w = self.state[@"weather"];
    return [w isKindOfClass:[NSDictionary class]] ? (int)HLNum(w[@"code"]) : 0;
}
- (NSDate *)now {
    NSDate *d = [NSDate date];
    if (HLDebug(@"hour")) {
        NSDate *mid = [[NSCalendar currentCalendar] startOfDayForDate:d];
        d = [mid dateByAddingTimeInterval:[HLDebug(@"hour") doubleValue] * 3600];
    }
    return d;
}
static BOOL isRain(int c) { return (c >= 51 && c <= 67) || (c >= 80 && c <= 82) || c >= 95; }
static BOOL isSnow(int c) { return (c >= 71 && c <= 77) || c == 85 || c == 86; }
static CGFloat cloudiness(int c) { return c == 0 ? 0.05 : c == 1 ? 0.2 : c == 2 ? 0.45 : c == 3 ? 0.9 : (c == 45 || c == 48) ? 0.7 : 0.95; }

// Where the sun is: dayness 0 (night) … 1 (day), twilight 0 … 1 (at sunrise/sunset), and progress
// along today's arc (sun: rise→set; moon: set→next rise).
- (void)sunAt:(NSDate *)now dayness:(CGFloat *)dn twilight:(CGFloat *)tw sunT:(CGFloat *)st nightT:(CGFloat *)nt {
    NSDictionary *sun = self.state[@"sun"];
    NSDate *rise = HLDate(HLStr(sun[@"rise"])), *set = HLDate(HLStr(sun[@"set"]));
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *mid = [cal startOfDayForDate:now];
    // the server's times are for today; move them onto the (possibly faked) day being drawn
    NSTimeInterval r = rise ? fmod([rise timeIntervalSinceDate:[cal startOfDayForDate:rise]], 86400) : 7 * 3600;
    NSTimeInterval s = set ? fmod([set timeIntervalSinceDate:[cal startOfDayForDate:set]], 86400) : 18 * 3600;
    NSTimeInterval t = [now timeIntervalSinceDate:mid];
    CGFloat tw40 = 45 * 60;
    CGFloat up = (t > r && t < s) ? 1 : 0;
    CGFloat dr = (t - r) / tw40, ds = (s - t) / tw40;
    *dn = MAX(0, MIN(1, MIN(dr, ds) * 0.5 + 0.5));
    *tw = MAX(0, 1 - MIN(fabs(t - r), fabs(t - s)) / tw40);
    *st = (t - r) / (s - r);
    CGFloat nightLen = 86400 - (s - r);
    CGFloat sinceSet = t >= s ? t - s : t + 86400 - s;
    *nt = up ? -1 : sinceSet / nightLen;
}
- (void)updateSky:(BOOL)animated {
    CGRect S = self.screen;
    NSDate *now = [self now];
    int code = [self weatherCode];
    CGFloat dn, tw, st, nt;
    [self sunAt:now dayness:&dn twilight:&tw sunT:&st nightT:&nt];
    _dayness = dn; _twilight = tw;
    CGFloat cl = cloudiness(code);
    // sky colours: night ↔ day, pulled toward sunset colours near the horizon at twilight, grey with cloud
    RGBf top = mixf(hexf(0x050A1A), hexf(0x2F7FD6), dn), midc = mixf(hexf(0x0B1630), hexf(0x5FA6E8), dn),
         hor = mixf(hexf(0x17233F), hexf(0xA9D4F5), dn);
    top = mixf(top, hexf(0x233066), tw * 0.6);
    midc = mixf(midc, hexf(0x7A4F8E), tw * 0.75);
    hor = mixf(hor, hexf(0xF2895C), tw * 0.9);
    RGBf grey = mixf(hexf(0x0D121B), hexf(0x8C99A7), dn);
    top = mixf(top, grey, cl * 0.75); midc = mixf(midc, grey, cl * 0.7); hor = mixf(hor, mixf(grey, hexf(0xFFFFFF), 0.12 * dn), cl * 0.6);
    [CATransaction begin];
    [CATransaction setAnimationDuration:animated ? 2.0 : 0];
    _sky.colors = @[(id)colf(top).CGColor, (id)colf(midc).CGColor, (id)colf(hor).CGColor];
    _stars.opacity = (1 - dn) * (1 - cl * 0.9);
    // sun and moon ride an arc from the left horizon to the right one
    CGFloat horizon = S.size.height * 0.62, arc = S.size.height * 0.48;
    BOOL sunUp = st > -0.05 && st < 1.05;
    CGFloat sx = S.size.width * (0.08 + 0.84 * st), sy = horizon - sin(M_PI * MAX(0, MIN(1, st))) * arc;
    _sun.position = CGPointMake(sx, sy);
    _sun.opacity = sunUp ? (1 - cl * 0.85) : 0;
    BOOL moonUp = nt >= 0;
    CGFloat mx = S.size.width * (0.08 + 0.84 * MAX(0, nt)), my = horizon - sin(M_PI * MAX(0, MIN(1, nt))) * arc * 0.9;
    _moon.position = CGPointMake(mx, my);
    _moon.opacity = moonUp ? (1 - cl * 0.8) : 0;
    _flash.backgroundColor = colf(mixf(hexf(0xDDE6FF), hexf(0xFFFFFF), dn)).CGColor;
    [CATransaction commit];
    double phase = HLMoonPhase(now);
    if (fabs(phase - _moonPhase) > 0.01 || !_moon.contents) { _moonPhase = phase; [self drawMoon]; }
    NSString *ck = [NSString stringWithFormat:@"%d-%.1f-%.1f", code, dn, tw];
    if (![ck isEqualToString:_cloudKey]) { _cloudKey = ck; [self buildClouds:code dayness:dn twilight:tw]; }
    NSString *hk = [NSString stringWithFormat:@"%.1f-%.1f-%d", dn, tw, isSnow(code)];
    if (![hk isEqualToString:_hillKey]) { _hillKey = hk; [self drawHills:dn twilight:tw snow:isSnow(code)]; }
    if (code != _code) { _code = code; [self runningChanged]; }
}
- (void)drawMoon {
    double p = _moonPhase;
    _moon.contents = (id)HLImage(CGSizeMake(120, 120), NO, ^(CGContextRef c, CGSize s) {
        CGRect d = CGRectMake(38, 38, 44, 44);
        CGContextSaveGState(c);
        CGContextSetShadowWithColor(c, CGSizeZero, 24, [UIColor colorWithRed:0.85 green:0.9 blue:1 alpha:0.6].CGColor);
        CGContextSetRGBFillColor(c, 0.96, 0.95, 0.9, 1);
        CGContextFillEllipseInRect(c, d);
        CGContextRestoreGState(c);
        CGContextSetRGBFillColor(c, 0.82, 0.81, 0.76, 1);   // maria
        CGContextFillEllipseInRect(c, CGRectMake(48, 48, 12, 9));
        CGContextFillEllipseInRect(c, CGRectMake(62, 62, 9, 8));
        CGContextFillEllipseInRect(c, CGRectMake(55, 68, 6, 5));
        // the shadow: a disc sliding across (waxing lit on the right, waning on the left)
        CGFloat off = p < 0.5 ? -44 * (p * 2) : 44 * (2 - p * 2);
        CGContextSaveGState(c);
        CGContextAddEllipseInRect(c, d); CGContextClip(c);
        CGContextSetRGBFillColor(c, 0.03, 0.05, 0.11, 0.92);
        CGContextFillEllipseInRect(c, CGRectOffset(CGRectInset(d, -1, -1), off, 0));
        CGContextRestoreGState(c);
    }).CGImage;
}
- (UIImage *)cloudImage:(unsigned)seed w:(CGFloat)w tint:(UIColor *)tint shade:(UIColor *)shade {
    CGFloat h = w * 0.42;
    return HLImage(CGSizeMake(w, h), NO, ^(CGContextRef c, CGSize s) {
        unsigned sd = seed;
        // puffs: soft discs, lighter on top
        for (int pass = 0; pass < 2; pass++) {
            unsigned k = sd;
            for (int i = 0; i < 14; i++) {
                CGFloat r = s.height * (0.22 + 0.22 * wf(&k));
                CGFloat x = s.width * (0.12 + 0.76 * wf(&k)), y = s.height * (0.55 + 0.12 * wf(&k)) - (pass ? r * 0.25 : 0);
                CGFloat cx = fabs(x - s.width / 2) / (s.width / 2);
                r *= 1 - 0.45 * cx;
                CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
                UIColor *col = pass ? tint : shade;
                CGFloat cr, cg, cb, ca; [col getRed:&cr green:&cg blue:&cb alpha:&ca];
                CGFloat comps[] = {cr, cg, cb, ca, cr, cg, cb, ca * 0.6, cr, cg, cb, 0};
                CGFloat locs[] = {0, 0.6, 1};
                CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 3);
                CGContextDrawRadialGradient(c, g, CGPointMake(x, y), 0, CGPointMake(x, y), r, 0);
                CGGradientRelease(g); CGColorSpaceRelease(cs);
            }
        }
    });
}
- (void)buildClouds:(int)code dayness:(CGFloat)dn twilight:(CGFloat)tw {
    for (CALayer *l in [_clouds.sublayers copy]) [l removeFromSuperlayer];
    CGRect S = self.screen;
    CGFloat cl = cloudiness(code);
    int n = (int)round(cl * 10) + (code == 0 ? 1 : 0);
    BOOL stormy = isRain(code) || isSnow(code) || code >= 95;
    RGBf lit = mixf(hexf(0x2A3350), hexf(0xFFFFFF), dn);
    lit = mixf(lit, hexf(0xFFB59A), tw * 0.7);
    if (stormy) lit = mixf(lit, hexf(0x6E7884), 0.55 * dn + 0.2);
    RGBf sh = mixf(lit, hexf(0x1A2030), stormy ? 0.55 : 0.3);
    UIColor *tint = [colf(lit) colorWithAlphaComponent:0.92], *shade = [colf(sh) colorWithAlphaComponent:0.9];
    unsigned seed = 900;
    NSMutableArray *imgs = [NSMutableArray array];
    for (int k = 0; k < 3; k++) [imgs addObject:[self cloudImage:31 + k * 17 w:260 + k * 60 tint:tint shade:shade]];
    for (int i = 0; i < n; i++) {
        UIImage *img = imgs[i % 3];
        CGFloat scale = 0.7 + wf(&seed) * 0.9, w = img.size.width * scale, h = img.size.height * scale;
        CGFloat y = S.size.height * (0.05 + 0.42 * wf(&seed));
        CALayer *l = HLImageLayer(img, CGRectMake(wf(&seed) * S.size.width - w / 2, y, w, h));
        l.opacity = 0.75 + 0.25 * wf(&seed);
        [_clouds addSublayer:l];
    }
    for (CALayer *l in [_fog.sublayers copy]) [l removeFromSuperlayer];
    if (code == 45 || code == 48) {
        for (int i = 0; i < 3; i++) {
            CAGradientLayer *f = [CAGradientLayer layer];
            f.frame = CGRectMake(-200, S.size.height * (0.38 + i * 0.12), S.size.width + 400, 160);
            UIColor *fc = colf(mixf(hexf(0x3A4252), hexf(0xE6ECF2), dn));
            f.colors = @[(id)[fc colorWithAlphaComponent:0].CGColor, (id)[fc colorWithAlphaComponent:0.55].CGColor,
                         (id)[fc colorWithAlphaComponent:0].CGColor];
            [_fog addSublayer:f];
        }
    }
    [self animateClouds];
}
- (void)animateClouds {
    CGRect S = self.screen;
    unsigned seed = 77;
    for (CALayer *l in _clouds.sublayers) {
        [l removeAllAnimations];
        if (!self.running) continue;
        CGFloat w = l.bounds.size.width, dur = 160 + wf(&seed) * 160;
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.x"];
        a.fromValue = @(-w / 2); a.toValue = @(S.size.width + w / 2);
        a.duration = dur; a.repeatCount = HUGE_VALF;
        // start each cloud where it was placed, so they don't all begin off-screen
        a.timeOffset = dur * MAX(0, MIN(1, (l.position.x + w / 2) / (S.size.width + w)));
        [l addAnimation:a forKey:@"drift"];
    }
    NSUInteger i = 0;
    for (CALayer *f in _fog.sublayers) {
        [f removeAllAnimations];
        if (self.running) [f addAnimation:HLAnim(@"position.x", @(f.position.x - 120), @(f.position.x + 120), 40 + i * 13, YES) forKey:@"fog"];
        i++;
    }
}
- (void)drawHills:(CGFloat)dn twilight:(CGFloat)tw snow:(BOOL)snow {
    CGRect S = self.screen;
    RGBf far = mixf(hexf(0x0B1222), hexf(0x7C9BB0), dn), near = mixf(hexf(0x060A12), hexf(0x4E6E57), dn);
    far = mixf(far, hexf(0x5B3B5E), tw * 0.5); near = mixf(near, hexf(0x2B2233), tw * 0.5);
    if (snow) { far = mixf(far, hexf(0xDCE6EE), 0.55 * dn + 0.15); near = mixf(near, hexf(0xE8EEF3), 0.6 * dn + 0.15); }
    BOOL night = dn < 0.3;
    _hills.contents = (id)HLImage(S.size, NO, ^(CGContextRef c, CGSize s) {
        for (int layer = 0; layer < 2; layer++) {
            unsigned sd = 21 + layer * 9;
            CGFloat base = s.height * (layer ? 0.70 : 0.62);
            UIBezierPath *p = [UIBezierPath bezierPath];
            [p moveToPoint:CGPointMake(0, s.height)];
            for (CGFloat x = 0; x <= s.width + 16; x += 16) {
                CGFloat y = base - 34 * sin(x / s.width * M_PI * (layer ? 2.3 : 1.4) + layer * 2) - 10 * wf(&sd) * layer;
                [p addLineToPoint:CGPointMake(x, y)];
            }
            [p addLineToPoint:CGPointMake(s.width, s.height)];
            [p closePath];
            [colf(layer ? near : far) setFill];
            [p fill];
        }
        // a few houses on the near hill, windows lit after dark
        unsigned sd = 3;
        for (int i = 0; i < 7; i++) {
            CGFloat x = 60 + wf(&sd) * (s.width - 120), w = 18 + wf(&sd) * 14, h = 12 + wf(&sd) * 10;
            CGFloat y = s.height * 0.70 - 34 * sin(x / s.width * M_PI * 2.3 + 2) - h + 4;
            [colf(mixf(near, hexf(0x000000), 0.25)) setFill];
            CGContextFillRect(c, CGRectMake(x, y, w, h));
            UIBezierPath *roof = [UIBezierPath bezierPath];
            [roof moveToPoint:CGPointMake(x - 3, y)]; [roof addLineToPoint:CGPointMake(x + w / 2, y - h * 0.6)];
            [roof addLineToPoint:CGPointMake(x + w + 3, y)]; [roof closePath]; [roof fill];
            if (night && wf(&sd) > 0.25) {
                CGContextSetRGBFillColor(c, 1, 0.82, 0.45, 0.95);
                CGContextFillRect(c, CGRectMake(x + w * 0.3, y + h * 0.35, 4, 4));
            }
        }
    }).CGImage;
}
- (void)runningChanged {
    int c = _code < 0 ? 0 : _code;
    _rain.birthRate = self.running && isRain(c) ? (c == 51 || c == 53 || c == 61 || c == 80 ? 0.6 : 1.2) : 0;
    _snow.birthRate = self.running && isSnow(c) ? (c == 75 || c == 86 ? 1.6 : 1) : 0;
    [self animateClouds];
    [_flash removeAllAnimations];
    if (self.running && c >= 95) {   // lightning: two quick flashes every ~17 s
        CAKeyframeAnimation *f = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        f.values = @[@0, @0, @0.75, @0.1, @0.55, @0];
        f.keyTimes = @[@0, @0.9, @0.905, @0.915, @0.925, @0.96];
        f.duration = 17; f.repeatCount = HUGE_VALF;
        [_flash addAnimation:f forKey:@"lightning"];
    }
}

#pragma mark data

- (HLGlassStyle *)glass {
    if (_dayness > 0.5)
        return [HLGlassStyle bg:HLHex(0xFFFFFF, 0.72) border:HLHex(0xFFFFFF, 0.6) text:HLHex(0x13202D, 1) sub:HLHex(0x4E5D6C, 1)
                          track:HLHex(0x13202D, 0.12) fill:HLHex(0x0A84FF, 1)];
    return [HLGlassStyle bg:HLHex(0x0A1020, 0.6) border:HLHex(0xFFFFFF, 0.12) text:HLHex(0xEEF2FA, 1) sub:HLHex(0x9AA6C0, 1)
                      track:HLHex(0xFFFFFF, 0.12) fill:HLHex(0x5AA2FF, 1)];
}
- (void)tick:(NSDate *)now {
    _clock.text = HLTimeString(now, @"h:mm");
    _date.text = HLTimeString(now, @"EEEE, MMMM d");
    NSTimeInterval t = [NSDate timeIntervalSinceReferenceDate];
    if (t - _lastSky > 60 && self.state) { _lastSky = t; [self updateSky:YES]; [self updateCards]; }
}
- (void)update:(NSDictionary *)s animated:(BOOL)animated {
    [super update:s animated:animated];
    NSDictionary *w = s[@"weather"];
    if ([w isKindOfClass:[NSDictionary class]])
        _weather.text = [NSString stringWithFormat:@"%@  %@ · %@", HLWeatherGlyph(w), HLWeatherLine(w), HLStr(w[@"place"])];
    NSDictionary *sum = s[@"summary"];
    _sumTitle.text = HLStr(sum[@"title"]);
    _sumLine.text = HLStr(sum[@"line"]);
    NSMutableArray *more = [NSMutableArray arrayWithArray:sum[@"more"] ?: @[]];
    if (HLNum(sum[@"extra"]) > 0) [more addObject:[NSString stringWithFormat:@"+%.0f more", HLNum(sum[@"extra"])]];
    _sumMore.text = [more componentsJoinedByString:@" · "];
    [self updateSky:animated && self.running];
    _lastSky = [NSDate timeIntervalSinceReferenceDate];
    [self updateCards];
}
- (void)updateCards {
    NSArray *hosts = HLHosts(self.state);
    HLGlassStyle *g = [self glass];
    for (NSUInteger i = 0; i < _cards.count; i++) {
        _cards[i].hidden = i >= hosts.count;
        if (i < hosts.count) [_cards[i] update:hosts[i] style:g animated:NO];
    }
    HLGlassChips(_chips, HLChips(self.state), g);
}
@end
