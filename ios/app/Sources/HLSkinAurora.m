// Aurora: a polar night over a mountain ridge. The northern lights drift, breathe and shimmer, and
// their colour is the lab's health: green when all is well, amber with warnings, red when something is
// down. Stars twinkle; translucent cards sit along the bottom so the sky stays the subject.
//
// The curtains are drawn once (per health colour) at half resolution and scaled up, which also softens
// them; Core Animation moves them, so the CPU is idle between data updates.
#import "HLSkin.h"
#import "HLViews.h"
#import <QuartzCore/QuartzCore.h>

static unsigned rnd(unsigned *seed) { *seed = *seed * 1103515245u + 12345u; return (*seed >> 16) & 0x7FFF; }
static CGFloat frand(unsigned *seed) { return rnd(seed) / 32767.0; }

@interface HLSkinAurora : HLSkin
@end

@implementation HLSkinAurora {
    CALayer *_sky, *_curtains, *_curtainsOld;
    NSMutableArray *_twinkles;
    NSString *_mood;                    // ok / warn / crit
    UILabel *_clock, *_date, *_weather, *_sumTitle, *_sumLine, *_sumMore;
    NSMutableArray<HLGlassCard *> *_cards;
    UIView *_chips;
}

#pragma mark art

// A curtain: vertical rays rising from a wavy base, bright at the bottom edge and fading upward.
- (UIImage *)curtainWidth:(CGFloat)w height:(CGFloat)h seed:(unsigned)seed low:(UIColor *)low high:(UIColor *)high {
    return HLImage(CGSizeMake(w, h), NO, ^(CGContextRef c, CGSize s) {
        unsigned sd = seed;
        CGFloat ph1 = frand(&sd) * 6.28, ph2 = frand(&sd) * 6.28, ph3 = frand(&sd) * 6.28;
        CGFloat lr, lg, lb, la, hr, hg, hb, ha;
        [low getRed:&lr green:&lg blue:&lb alpha:&la];
        [high getRed:&hr green:&hg blue:&hb alpha:&ha];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = {lr, lg, lb, 0,  lr, lg, lb, 0.85,  hr, hg, hb, 0.35,  hr, hg, hb, 0};
        CGFloat locs[] = {0, 0.08, 0.45, 1};
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 4);
        CGContextSetBlendMode(c, kCGBlendModeScreen);
        for (CGFloat x = 0; x < s.width; x += 1) {
            CGFloat t = x / s.width;
            // base line and ray height wander along the curtain
            CGFloat base = s.height * (0.72 + 0.12 * sin(t * 6.28 * 1.3 + ph1) + 0.05 * sin(t * 6.28 * 4.1 + ph2));
            CGFloat env = pow(sin(M_PI * t), 0.6);                                   // fade at both ends
            CGFloat flick = 0.55 + 0.45 * sin(t * 6.28 * 9.7 + ph3) * sin(t * 6.28 * 3.3 + ph1);
            CGFloat bright = env * (0.35 + 0.65 * flick) * (0.7 + 0.3 * frand(&sd));
            CGFloat top = base - s.height * (0.30 + 0.35 * flick * env);
            CGContextSaveGState(c);
            CGContextSetAlpha(c, MAX(0, MIN(1, bright)));
            CGContextClipToRect(c, CGRectMake(x, top, 1, base + 6 - top));
            CGContextDrawLinearGradient(c, g, CGPointMake(0, base + 6), CGPointMake(0, top), 0);
            CGContextRestoreGState(c);
        }
        CGGradientRelease(g);
        CGColorSpaceRelease(cs);
    });
}
- (NSArray *)colorsFor:(NSString *)mood {
    if ([mood isEqualToString:@"crit"]) return @[HLHex(0xFF3B47, 1), HLHex(0xB03CFF, 1), HLHex(0xFF6A3B, 1), HLHex(0xFF2E7A, 1)];
    if ([mood isEqualToString:@"warn"]) return @[HLHex(0xFFB347, 1), HLHex(0xFF5C8A, 1), HLHex(0x9DFF7A, 1), HLHex(0xC86BFF, 1)];
    return @[HLHex(0x3CFF9E, 1), HLHex(0x8A5CFF, 1), HLHex(0x3CE0FF, 1), HLHex(0x4FFFC0, 1)];
}
- (CALayer *)curtainsFor:(NSString *)mood {
    CGRect S = self.screen;
    NSArray *col = [self colorsFor:mood];
    CALayer *group = [CALayer layer];
    group.frame = S;
    // three curtains at different depths; drawn at half size, shown at full
    NSArray *spec = @[@[@0.0, @60, @1300, @1.0], @[@0.18, @200, @1200, @0.75], @[@-0.08, @20, @1400, @0.55]];
    for (NSUInteger i = 0; i < spec.count; i++) {
        CGFloat dy = [spec[i][0] doubleValue] * S.size.height, top = [spec[i][1] doubleValue], w = [spec[i][2] doubleValue];
        UIImage *img = [self curtainWidth:w / 2 height:200 seed:(unsigned)(7 + i * 31)
                                      low:col[i == 1 ? 2 : 0] high:col[i == 2 ? 3 : 1]];
        CALayer *l = HLImageLayer(img, CGRectMake((S.size.width - w) / 2, top + dy, w, 420));
        l.opacity = [spec[i][3] floatValue];
        [group addSublayer:l];
    }
    return group;
}
- (void)animateCurtains:(CALayer *)group {
    NSUInteger i = 0;
    for (CALayer *l in group.sublayers) {
        [l removeAllAnimations];
        if (!self.running) { i++; continue; }
        CGFloat dur = 23 + i * 7;
        CABasicAnimation *drift = HLAnim(@"position.x", @(l.position.x - 70 + i * 20), @(l.position.x + 70 - i * 15), dur, YES);
        CABasicAnimation *breathe = HLAnim(@"transform.scale.y", @0.88, @1.12, 11 + i * 3, YES);
        CABasicAnimation *glow = HLAnim(@"opacity", @(l.opacity * 0.55), @(l.opacity), 7 + i * 2.5, YES);
        CABasicAnimation *sway = HLAnim(@"transform.scale.x", @0.96, @1.05, 17 + i * 4, YES);
        drift.beginTime = breathe.beginTime = CACurrentMediaTime() - i * 3;
        [l addAnimation:drift forKey:@"drift"];
        [l addAnimation:breathe forKey:@"breathe"];
        [l addAnimation:glow forKey:@"glow"];
        [l addAnimation:sway forKey:@"sway"];
        i++;
    }
}
- (void)build {
    CGRect S = self.screen;
    unsigned seed = 2024;
    _sky = HLImageLayer(HLImage(S.size, YES, ^(CGContextRef c, CGSize s) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = {0.008, 0.016, 0.047, 1,  0.027, 0.07, 0.14, 1,  0.05, 0.13, 0.20, 1};
        CGFloat locs[] = {0, 0.55, 0.8};
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 3);
        CGContextDrawLinearGradient(c, g, CGPointZero, CGPointMake(0, s.height), kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(g); CGColorSpaceRelease(cs);
        unsigned sd = 99;
        for (int i = 0; i < 420; i++) {
            CGFloat x = frand(&sd) * s.width, y = frand(&sd) * s.height * 0.75, r = frand(&sd) < 0.92 ? 0.6 + frand(&sd) * 0.6 : 1.4;
            CGContextSetRGBFillColor(c, 0.85 + 0.15 * frand(&sd), 0.9, 1, 0.25 + 0.6 * frand(&sd) * (1 - y / s.height));
            CGContextFillEllipseInRect(c, CGRectMake(x, y, r * 2, r * 2));
        }
    }), S);
    [self.backdrop.layer addSublayer:_sky];
    _twinkles = [NSMutableArray array];
    UIImage *star = HLGlow(5, [UIColor colorWithRed:0.9 green:0.95 blue:1 alpha:1]);
    for (int i = 0; i < 26; i++) {
        CALayer *t = HLImageLayer(star, CGRectMake(frand(&seed) * S.size.width, frand(&seed) * S.size.height * 0.55, 10, 10));
        [self.backdrop.layer addSublayer:t];
        [_twinkles addObject:t];
    }
    _curtains = [CALayer layer];
    _curtains.frame = S;
    [self.backdrop.layer addSublayer:_curtains];
    // the ridge: two layers of mountains, the far one catching a little of the light
    CALayer *ridge = HLImageLayer(HLImage(S.size, NO, ^(CGContextRef c, CGSize s) {
        for (int layer = 0; layer < 2; layer++) {
            unsigned sd = 5 + layer * 17;
            CGFloat baseY = s.height * (layer ? 0.80 : 0.68), amp = layer ? 50 : 80;
            UIBezierPath *p = [UIBezierPath bezierPath];
            [p moveToPoint:CGPointMake(0, s.height)];
            CGFloat y = baseY;
            for (CGFloat x = 0; x <= s.width + 20; x += 18) {
                y += (frand(&sd) - 0.5) * 26 + (baseY - y) * 0.12;
                CGFloat peak = amp * pow(fabs(sin(x / s.width * M_PI * (layer ? 3.2 : 2.1) + layer)), 3);
                [p addLineToPoint:CGPointMake(x, y - peak)];
            }
            [p addLineToPoint:CGPointMake(s.width, s.height)];
            [p closePath];
            if (!layer) {
                CGContextSaveGState(c);
                CGContextSetShadowWithColor(c, CGSizeMake(0, -2), 6, [UIColor colorWithRed:0.3 green:1 blue:0.7 alpha:0.25].CGColor);
                [[UIColor colorWithRed:0.03 green:0.05 blue:0.09 alpha:1] setFill];
                [p fill];
                CGContextRestoreGState(c);
            } else {
                [[UIColor colorWithRed:0.012 green:0.02 blue:0.035 alpha:1] setFill];
                [p fill];
            }
        }
    }), S);
    [self.backdrop.layer addSublayer:ridge];

    _clock = [self lab]; _date = [self lab]; _weather = [self lab];
    _sumTitle = [self lab]; _sumLine = [self lab]; _sumMore = [self lab];
    for (UILabel *l in @[_sumTitle, _sumLine, _sumMore]) l.textAlignment = NSTextAlignmentRight;
    _sumMore.numberOfLines = 2;
    _clock.font = [HLTheme font:104 weight:300];
    _date.font = [HLTheme font:20 weight:500];
    _weather.font = [HLTheme font:20 weight:500];
    _sumTitle.font = [HLTheme font:26 weight:600];
    _sumLine.font = [HLTheme font:15 weight:400];
    _sumMore.font = [HLTheme font:15 weight:400];
    _clock.textColor = HLHex(0xF2F7FF, 1);
    _date.textColor = _sumLine.textColor = _sumMore.textColor = HLHex(0x9DB0CC, 1);
    _weather.textColor = _sumTitle.textColor = HLHex(0xE9F3FF, 1);
    for (UILabel *l in @[_clock, _sumTitle]) {
        l.layer.shadowColor = [UIColor blackColor].CGColor; l.layer.shadowOpacity = 0.5;
        l.layer.shadowRadius = 8; l.layer.shadowOffset = CGSizeZero;
    }
    _cards = [NSMutableArray array];
    __weak HLSkinAurora *weak = self;
    for (int i = 0; i < 4; i++) {
        HLGlassCard *c = [HLGlassCard new];
        c.onTap = ^(NSString *hid) { if (weak.onHost) weak.onHost(hid); };
        [self addSubview:c];
        [_cards addObject:c];
    }
    _chips = [UIView new];
    [self addSubview:_chips];
}
- (UILabel *)lab { UILabel *l = [UILabel new]; [self addSubview:l]; return l; }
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
- (HLGlassStyle *)glass {
    return [HLGlassStyle bg:HLHex(0x0A1424, 0.62) border:HLHex(0xFFFFFF, 0.12) text:HLHex(0xEEF5FF, 1) sub:HLHex(0x92A6C2, 1)
                      track:HLHex(0xFFFFFF, 0.12) fill:HLHex(0x4FEBB5, 1)];
}
- (void)tick:(NSDate *)now {
    _clock.text = HLTimeString(now, @"h:mm");
    _date.text = HLTimeString(now, @"EEEE, MMMM d");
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
    NSArray *hosts = HLHosts(s);
    HLGlassStyle *g = [self glass];
    for (NSUInteger i = 0; i < _cards.count; i++) {
        _cards[i].hidden = i >= hosts.count;
        if (i < hosts.count) [_cards[i] update:hosts[i] style:g animated:animated];
    }
    HLGlassChips(_chips, HLChips(s), g);
    // the sky's colour is the lab's mood
    NSString *mood = [s[@"critical"] boolValue] ? @"crit" : [HLProblems(s) count] ? @"warn" : @"ok";
    if (HLDebug(@"mood")) mood = HLDebug(@"mood");
    if (![mood isEqualToString:_mood]) [self setMood:mood];
}
- (void)setMood:(NSString *)mood {
    BOOL first = _mood == nil;
    _mood = mood;
    CALayer *next = [self curtainsFor:mood];
    [self.backdrop.layer insertSublayer:next above:_curtains];
    CALayer *old = _curtains;
    _curtains = next;
    [self animateCurtains:next];
    if (first) { [old removeFromSuperlayer]; return; }
    next.opacity = 0;
    [CATransaction begin];
    [CATransaction setAnimationDuration:2.5];
    [CATransaction setCompletionBlock:^{ [old removeFromSuperlayer]; }];
    next.opacity = 1; old.opacity = 0;
    [CATransaction commit];
}
- (void)runningChanged {
    [self animateCurtains:_curtains];
    unsigned seed = 77;
    for (CALayer *t in _twinkles) {
        [t removeAllAnimations];
        if (!self.running) continue;
        CABasicAnimation *a = HLAnim(@"opacity", @0.05, @1, 1.5 + frand(&seed) * 3, YES);
        a.beginTime = CACurrentMediaTime() + frand(&seed) * 3;
        [t addAnimation:a forKey:@"twinkle"];
    }
}
@end
