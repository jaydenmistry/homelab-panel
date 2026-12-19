// Server rack: the lab as hardware in a rack. A display unit with a cyan VFD clock sits on top; each
// host is a 2U server with a power button, a green LCD showing its numbers, drive bays whose activity
// LEDs blink faster under real CPU load (a failing drive shows a solid fault light), a load bargraph
// and NIC lights; the chips are ports on a patch panel at the bottom.
//
// Faceplates are drawn once; LEDs are small layers whose blinking is a Core Animation keyframe loop.
#import "HLSkin.h"
#import "HLViews.h"
#import "HLDotFont.h"
#import <QuartzCore/QuartzCore.h>

static unsigned rs(unsigned *s) { *s = *s * 1103515245u + 12345u; return (*s >> 16) & 0x7FFF; }
static CGFloat rf(unsigned *s) { return rs(s) / 32767.0; }

static const CGFloat kRail = 44, kUnitH = 104, kTop = 112, kUnitGap = 6;

#pragma mark - art

static void screw(CGContextRef c, CGFloat x, CGFloat y) {
    CGRect r = CGRectMake(x - 5, y - 5, 10, 10);
    CGContextSetRGBFillColor(c, 0.62, 0.64, 0.68, 1); CGContextFillEllipseInRect(c, r);
    CGContextSetRGBFillColor(c, 0.35, 0.37, 0.40, 1); CGContextFillEllipseInRect(c, CGRectInset(r, 1.5, 1.5));
    CGContextSetRGBStrokeColor(c, 0.12, 0.12, 0.14, 1); CGContextSetLineWidth(c, 1.6);
    CGContextMoveToPoint(c, x - 3, y + 1.5); CGContextAddLineToPoint(c, x + 3, y - 1.5); CGContextStrokePath(c);
}
// brushed metal with a top highlight; tone 0 = black anodised, 1 = silver
static void brushed(CGContextRef c, CGRect r, CGFloat tone, unsigned seed) {
    CGFloat b = 0.13 + 0.30 * tone;
    CGContextSetRGBFillColor(c, b, b + 0.005, b + 0.015, 1);
    CGContextFillRect(c, r);
    for (CGFloat y = r.origin.y; y < CGRectGetMaxY(r); y += 1) {
        CGFloat v = (rf(&seed) - 0.5) * 0.06;
        CGContextSetRGBFillColor(c, 1, 1, 1, MAX(0, v));
        CGContextFillRect(c, CGRectMake(r.origin.x, y, r.size.width, 1));
        CGContextSetRGBFillColor(c, 0, 0, 0, MAX(0, -v));
        CGContextFillRect(c, CGRectMake(r.origin.x, y, r.size.width, 1));
    }
    CGContextSetRGBFillColor(c, 1, 1, 1, 0.10); CGContextFillRect(c, CGRectMake(r.origin.x, r.origin.y, r.size.width, 1));
    CGContextSetRGBFillColor(c, 0, 0, 0, 0.5); CGContextFillRect(c, CGRectMake(r.origin.x, CGRectGetMaxY(r) - 1, r.size.width, 1));
}
static void inset(CGContextRef c, CGRect r, CGFloat radius) {   // a recessed window
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:radius];
    CGContextSetRGBFillColor(c, 0.02, 0.02, 0.025, 1); [p fill];
    CGContextSetRGBStrokeColor(c, 1, 1, 1, 0.12); CGContextSetLineWidth(c, 1);
    CGContextMoveToPoint(c, r.origin.x + radius, CGRectGetMaxY(r) + 0.5); CGContextAddLineToPoint(c, CGRectGetMaxX(r) - radius, CGRectGetMaxY(r) + 0.5);
    CGContextStrokePath(c);
}

#pragma mark - LED

static CALayer *led(CALayer *parent, CGPoint p, CGFloat size, UIColor *c) {
    CALayer *g = HLImageLayer(HLGlow(size * 1.8, [c colorWithAlphaComponent:0.7]), CGRectMake(p.x - size * 1.8, p.y - size * 1.8, size * 3.6, size * 3.6));
    CALayer *d = [CALayer layer];
    d.frame = CGRectMake(size * 1.8 - size / 2, size * 1.8 - size / 2, size, size);
    d.cornerRadius = size / 2;
    d.backgroundColor = c.CGColor;
    d.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor; d.borderWidth = 0.5;
    [g addSublayer:d];
    [parent addSublayer:g];
    return g;
}
static void blink(CALayer *l, double rate, unsigned *seed) {   // rate: flickers per second
    NSMutableArray *v = [NSMutableArray array];
    int n = 24;
    for (int i = 0; i < n; i++) [v addObject:@(rf(seed) < 0.5 ? 1.0 : 0.15)];
    [v addObject:v[0]];
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    a.values = v;
    a.calculationMode = kCAAnimationDiscrete;
    a.duration = n / MAX(0.3, rate);
    a.repeatCount = HUGE_VALF;
    a.beginTime = CACurrentMediaTime() + rf(seed);
    [l addAnimation:a forKey:@"blink"];
}

#pragma mark - server unit

@interface HLRackUnit : UIView
@property (nonatomic, copy) NSString *hostId;
@property (nonatomic, copy) void (^onTap)(NSString *hostId);
- (instancetype)initWithFrame:(CGRect)f index:(int)i;
- (void)update:(NSDictionary *)h alerts:(NSArray *)alerts running:(BOOL)running;
@end

@implementation HLRackUnit {
    int _index;
    UILabel *_name, *_sub;
    HLBatteryView *_batt;
    CALayer *_lcd, *_power;
    NSMutableArray *_bayLeds, *_loadSegs, *_nicLeds;
    NSDictionary *_host;
    NSArray *_alerts;
}
- (instancetype)initWithFrame:(CGRect)f index:(int)i {
    if ((self = [super initWithFrame:f])) {
        _index = i;
        CGFloat w = f.size.width, h = f.size.height;
        CGFloat tone = i == 3 ? 0.85 : i == 1 ? 0.45 : 0.0;
        self.layer.contents = (id)HLImage(f.size, YES, ^(CGContextRef c, CGSize s) {
            brushed(c, CGRectMake(0, 0, w, h), tone, 11 + i * 7);
            // rack ears
            for (int side = 0; side < 2; side++) {
                CGFloat ex = side ? w - 30 : 0;
                CGContextSetRGBFillColor(c, 0, 0, 0, 0.25); CGContextFillRect(c, CGRectMake(ex, 0, 30, h));
                CGContextSetRGBFillColor(c, 1, 1, 1, 0.07); CGContextFillRect(c, CGRectMake(side ? ex : ex + 29, 0, 1, h));
                screw(c, ex + 15, 22); screw(c, ex + 15, h - 22);
            }
            // drive bays
            for (int b = 0; b < 4; b++) {
                CGRect r = CGRectMake(388 + b * 92, 14, 84, h - 28);
                inset(c, r, 3);
                CGRect tray = CGRectInset(r, 3, 3);
                CGContextSetRGBFillColor(c, 0.16 + tone * 0.25, 0.165 + tone * 0.25, 0.18 + tone * 0.25, 1);
                CGContextFillRect(c, tray);
                for (CGFloat y = tray.origin.y + 6; y < CGRectGetMaxY(tray) - 18; y += 5) {   // tray vents
                    CGContextSetRGBFillColor(c, 0, 0, 0, 0.55);
                    CGContextFillRect(c, CGRectMake(tray.origin.x + 8, y, tray.size.width - 16, 2));
                }
                CGContextSetRGBFillColor(c, 0.05, 0.05, 0.06, 1);   // handle
                CGContextFillRect(c, CGRectMake(tray.origin.x + 6, CGRectGetMaxY(tray) - 13, tray.size.width - 30, 8));
            }
            // vent grille on the right
            for (CGFloat y = 16; y < h - 16; y += 7) for (CGFloat x = 768; x < w - 46; x += 12) {
                [[UIColor colorWithWhite:0 alpha:0.75] setFill];
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x, y, 9, 4) cornerRadius:2] fill];
            }
            // LCD window and its bezel
            inset(c, CGRectMake(180, 16, 196, 54), 4);
            // power button
            CGContextSetRGBFillColor(c, 0.05, 0.05, 0.06, 1); CGContextFillEllipseInRect(c, CGRectMake(44, h / 2 - 14, 28, 28));
            CGContextSetRGBFillColor(c, 0.22, 0.23, 0.25, 1); CGContextFillEllipseInRect(c, CGRectMake(47, h / 2 - 11, 22, 22));
        }).CGImage;
        _name = [UILabel new]; _sub = [UILabel new];
        _name.font = [HLTheme font:19 weight:700];
        _name.textColor = tone > 0.6 ? HLHex(0x111316, 1) : HLHex(0xF0F2F5, 1);
        _sub.font = [HLTheme font:11 weight:500];
        _sub.textColor = tone > 0.6 ? HLHex(0x3A3E45, 1) : HLHex(0x9AA0A8, 1);
        _name.frame = CGRectMake(84, 20, 92, 22);
        _name.adjustsFontSizeToFitWidth = YES; _name.minimumScaleFactor = 0.6;
        _sub.frame = CGRectMake(84, 44, 96, 30);
        _sub.numberOfLines = 2;
        [self addSubview:_name]; [self addSubview:_sub];
        _batt = [HLBatteryView battery]; _batt.hidden = YES;
        [self addSubview:_batt];
        _lcd = [CALayer layer];
        _lcd.frame = CGRectMake(184, 20, 188, 46);
        _lcd.magnificationFilter = kCAFilterNearest;
        [self.layer addSublayer:_lcd];
        _bayLeds = [NSMutableArray array];
        for (int b = 0; b < 4; b++) [_bayLeds addObject:led(self.layer, CGPointMake(388 + b * 92 + 72, h - 23), 6, HLHex(0x2FE05B, 1))];
        // load bargraph: 10 segments, green to red
        _loadSegs = [NSMutableArray array];
        for (int k = 0; k < 10; k++) {
            CALayer *seg = [CALayer layer];
            seg.frame = CGRectMake(184 + k * 19, 76, 15, 10);
            seg.cornerRadius = 1.5;
            [self.layer addSublayer:seg];
            [_loadSegs addObject:seg];
        }
        _nicLeds = [NSMutableArray array];
        for (int k = 0; k < 2; k++) [_nicLeds addObject:led(self.layer, CGPointMake(w - 58 - k * 14, h - 14), 5, HLHex(0x2FE05B, 1))];
        _power = led(self.layer, CGPointMake(58, h / 2), 8, HLHex(0x2FE05B, 1));
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap)]];
    }
    return self;
}
- (void)tap { if (self.onTap && self.hostId) self.onTap(self.hostId); }
- (void)setLed:(CALayer *)g color:(UIColor *)c {
    g.contents = (id)HLGlow(g.bounds.size.width / 2, [c colorWithAlphaComponent:0.7]).CGImage;
    [g.sublayers.firstObject setBackgroundColor:c.CGColor];
}
- (void)update:(NSDictionary *)h alerts:(NSArray *)alerts running:(BOOL)running {
    _host = h; _alerts = alerts;
    self.hostId = HLStr(h[@"id"]);
    _name.text = HLStr(h[@"title"]);
    _sub.text = [HLStr(h[@"subtitle"]) stringByReplacingOccurrencesOfString:@" · " withString:@"\n"];
    NSDictionary *b = HLBattery(h);
    _batt.hidden = b == nil;
    if (b) { [_batt setInfo:b]; _batt.frame = CGRectMake(84, 78, [HLBatteryView widthPlugged:_batt.plugged], 12); }
    // LCD: yellow-green backlight with dark dots, two lines of 16 characters
    double cpu = HLNum(h[@"cpu"]), ram = HLNum(h[@"ram"]);
    NSString *third = [HLThird(h, NULL, NULL) stringByReplacingOccurrencesOfString:@"°" withString:@""];
    NSString *l1 = [NSString stringWithFormat:@"CPU%3.0f%% RAM%3.0f%%", cpu, ram];
    NSString *l2 = [NSString stringWithFormat:@"%-5@ UP %@", third, [HLUptime(HLNum(h[@"uptime_s"])) stringByReplacingOccurrencesOfString:@" " withString:@""]];
    if (![h[@"reachable"] boolValue]) { l1 = @"NO SIGNAL"; l2 = @"CHECK HOST"; }
    _lcd.contents = (id)HLImage(CGSizeMake(188, 46), YES, ^(CGContextRef c, CGSize s) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = {0.69, 0.80, 0.22, 1, 0.55, 0.66, 0.13, 1};
        CGFloat locs[] = {0, 1};
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 2);
        CGContextDrawLinearGradient(c, g, CGPointZero, CGPointMake(0, s.height), 0);
        CGGradientRelease(g); CGColorSpaceRelease(cs);
        UIColor *on = HLHex(0x16200A, 1), *off = HLHex(0x16200A, 0.08);
        NSString *a = [l1 length] > 16 ? [l1 substringToIndex:16] : l1, *bb = [l2 length] > 16 ? [l2 substringToIndex:16] : l2;
        [HLDotFont draw:[a stringByPaddingToLength:16 withString:@" " startingAtIndex:0] at:CGPointMake(4, 4) pitch:1.95 dot:1.6
                  shape:HLDotSquare on:on off:off context:c];
        [HLDotFont draw:[bb stringByPaddingToLength:16 withString:@" " startingAtIndex:0] at:CGPointMake(4, 26) pitch:1.95 dot:1.6
                  shape:HLDotSquare on:on off:off context:c];
    }).CGImage;
    // load bargraph
    int lit = (int)ceil(MIN(100, cpu) / 10 - 0.001);
    for (int k = 0; k < 10; k++) {
        UIColor *on = k >= 8 ? HLHex(0xFF3B30, 1) : k >= 6 ? HLHex(0xFFB000, 1) : HLHex(0x2FE05B, 1);
        [_loadSegs[k] setBackgroundColor:(k < MAX(1, lit) ? on : HLHex(0x000000, 0.55)).CGColor];
    }
    // power LED: state colour; blinks when something is critical
    HLState st = HLHostState(h);
    UIColor *pc = st == HLStateCrit ? HLHex(0xFF3B30, 1) : st == HLStateWarn ? HLHex(0xFFB000, 1) : HLHex(0x2FE05B, 1);
    [self setLed:_power color:pc];
    // drive bays: a SMART alert on this host puts a fault light on the first bay
    BOOL fault = NO, faultCrit = NO;
    for (NSDictionary *a in alerts) {
        if (![HLStr(a[@"host"]) isEqualToString:self.hostId]) continue;
        if ([HLStr(a[@"name"]) hasPrefix:@"Smart"] || [HLStr(a[@"text"]) rangeOfString:@"disk"].location != NSNotFound) {
            fault = YES; faultCrit = faultCrit || [HLStr(a[@"text"]) rangeOfString:@"failing"].location != NSNotFound;
        }
    }
    unsigned seed = 31 + _index * 101;
    for (int k = 0; k < 4; k++) {
        CALayer *l = _bayLeds[k];
        [l removeAllAnimations];
        BOOL isFault = fault && k == 0;
        [self setLed:l color:isFault ? (faultCrit ? HLHex(0xFF3B30, 1) : HLHex(0xFFB000, 1)) : HLHex(0x2FE05B, 1)];
        l.opacity = 1;
        if (running && ![h[@"reachable"] boolValue]) l.opacity = 0.1;
        else if (running && !isFault) blink(l, 0.6 + cpu / 6 + k * 0.4, &seed);
        else if (running && faultCrit) [l addAnimation:HLAnim(@"opacity", @1, @0.15, 0.5, YES) forKey:@"blink"];
    }
    [_power removeAllAnimations];
    if (running && st == HLStateCrit) [_power addAnimation:HLAnim(@"opacity", @1, @0.2, 0.6, YES) forKey:@"blink"];
    // NICs: link (tailscale direct/local = green, relayed = amber), activity flicker
    BOOL relayed = [HLStr(h[@"tailscale"]) isEqualToString:@"relayed"];
    [self setLed:_nicLeds[0] color:relayed ? HLHex(0xFFB000, 1) : HLHex(0x2FE05B, 1)];
    [self setLed:_nicLeds[1] color:HLHex(0xFFB000, 1)];
    [_nicLeds[1] removeAllAnimations];
    if (running) blink(_nicLeds[1], 3 + cpu / 4, &seed);
}
@end

#pragma mark - skin

@interface HLSkinRack : HLSkin
@end

@implementation HLSkinRack {
    NSMutableArray<HLRackUnit *> *_units;
    CALayer *_vfdClock, *_vfdDate, *_vfdSum, *_vfdLine;
    UIView *_patch;
    NSString *_lastClock;
}
- (void)build {
    CGRect S = self.screen;
    CGFloat W = S.size.width;
    // the rack: dark interior and two punched rails
    self.backdrop.layer.contents = (id)HLImage(S.size, YES, ^(CGContextRef c, CGSize s) {
        CGContextSetRGBFillColor(c, 0.035, 0.037, 0.042, 1); CGContextFillRect(c, CGRectMake(0, 0, s.width, s.height));
        for (int side = 0; side < 2; side++) {
            CGFloat x = side ? s.width - kRail : 0;
            brushed(c, CGRectMake(x, 0, kRail, s.height), 0.25, 3 + side);
            for (CGFloat y = 6; y < s.height; y += 14.8) {
                CGContextSetRGBFillColor(c, 0.01, 0.01, 0.012, 1);
                CGContextFillRect(c, CGRectMake(x + 17, y, 9, 9));
            }
        }
    }).CGImage;
    // display unit (top): two VFD windows
    UIView *top = [[UIView alloc] initWithFrame:CGRectMake(14, 8, W - 28, 96)];
    top.layer.contents = (id)HLImage(top.bounds.size, YES, ^(CGContextRef c, CGSize s) {
        brushed(c, CGRectMake(0, 0, s.width, s.height), 0.05, 77);
        for (int side = 0; side < 2; side++) { screw(c, side ? s.width - 15 : 15, 20); screw(c, side ? s.width - 15 : 15, s.height - 20); }
        inset(c, CGRectMake(40, 10, 470, s.height - 20), 6);
        inset(c, CGRectMake(526, 10, s.width - 566, s.height - 20), 6);
    }).CGImage;
    [self addSubview:top];
    _vfdClock = [CALayer layer]; _vfdDate = [CALayer layer]; _vfdSum = [CALayer layer]; _vfdLine = [CALayer layer];
    for (CALayer *l in @[_vfdClock, _vfdDate, _vfdSum, _vfdLine]) { l.anchorPoint = CGPointZero; [top.layer addSublayer:l]; }
    _vfdClock.position = CGPointMake(56, 18);
    _vfdDate.position = CGPointMake(56, 66);
    _vfdSum.position = CGPointMake(542, 22);
    _vfdLine.position = CGPointMake(542, 54);

    _units = [NSMutableArray array];
    __weak HLSkinRack *weak = self;
    for (int i = 0; i < 4; i++) {
        HLRackUnit *u = [[HLRackUnit alloc] initWithFrame:CGRectMake(14, kTop + i * (kUnitH + kUnitGap), W - 28, kUnitH) index:i];
        u.onTap = ^(NSString *hid) { if (weak.onHost) weak.onHost(hid); };
        [self addSubview:u];
        [_units addObject:u];
    }
    _patch = [[UIView alloc] initWithFrame:CGRectMake(14, kTop + 4 * (kUnitH + kUnitGap), W - 28, 96)];
    _patch.layer.contents = (id)HLImage(_patch.bounds.size, YES, ^(CGContextRef c, CGSize s) {
        brushed(c, CGRectMake(0, 0, s.width, s.height), 0.0, 55);
        for (int side = 0; side < 2; side++) { screw(c, side ? s.width - 15 : 15, 20); screw(c, side ? s.width - 15 : 15, s.height - 20); }
    }).CGImage;
    [self addSubview:_patch];
}
- (UIImage *)vfd:(NSString *)t pitch:(CGFloat)p color:(UIColor *)c {
    return [HLDotFont image:t pitch:p dot:p * 0.78 shape:HLDotRound on:c off:[c colorWithAlphaComponent:0.07]];
}
- (void)setVFD:(CALayer *)l image:(UIImage *)img glow:(UIColor *)c {
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    l.contents = (id)img.CGImage;
    l.bounds = CGRectMake(0, 0, img.size.width, img.size.height);
    l.shadowColor = c.CGColor; l.shadowOpacity = 0.7; l.shadowRadius = 4; l.shadowOffset = CGSizeZero;
    [CATransaction commit];
}
- (void)tick:(NSDate *)now {
    NSString *t = [HLTimeString(now, @"h:mm:ss a") uppercaseString];
    if ([t isEqualToString:_lastClock]) return;
    _lastClock = t;
    UIColor *cyan = HLHex(0x35E0FF, 1);
    [self setVFD:_vfdClock image:[self vfd:t pitch:5 color:cyan] glow:cyan];
    NSDictionary *w = self.state[@"weather"];
    NSString *d = [HLTimeString(now, @"EEE d MMM") uppercaseString];
    if ([w isKindOfClass:[NSDictionary class]]) d = [NSString stringWithFormat:@"%@  %.0f°F %@", d, HLNum(w[@"temp_f"]), [HLStr(w[@"text"]) uppercaseString]];
    [self setVFD:_vfdDate image:[self vfd:d pitch:2 color:[cyan colorWithAlphaComponent:0.85]] glow:cyan];
}
- (void)update:(NSDictionary *)s animated:(BOOL)animated {
    [super update:s animated:animated];
    NSArray *hosts = HLHosts(s);
    NSArray *alerts = [s[@"alerts"] isKindOfClass:[NSArray class]] ? s[@"alerts"] : @[];
    for (NSUInteger i = 0; i < _units.count; i++) {
        _units[i].hidden = i >= hosts.count;
        if (i < hosts.count) [_units[i] update:hosts[i] alerts:alerts running:self.running];
    }
    // summary VFD (amber when something needs attention)
    NSArray *p = HLProblems(s);
    UIColor *amber = HLHex(0xFFB000, 1), *cyan = HLHex(0x35E0FF, 1);
    UIColor *sc = [s[@"critical"] boolValue] ? HLHex(0xFF4A3D, 1) : p.count ? amber : cyan;
    NSString *title = p.count ? [p[0] uppercaseString] : @"ALL SYSTEMS NOMINAL";
    if (title.length > 26) title = [[title substringToIndex:25] stringByAppendingString:@"…"];
    title = [title stringByReplacingOccurrencesOfString:@"…" withString:@">"];
    [self setVFD:_vfdSum image:[self vfd:title pitch:2.6 color:sc] glow:sc];
    NSString *line = [HLStr(s[@"summary"][@"line"]) uppercaseString];
    line = [line stringByReplacingOccurrencesOfString:@" OF " withString:@"/"];
    line = [line stringByReplacingOccurrencesOfString:@"HOSTS ONLINE" withString:@"HOSTS"];
    line = [line stringByReplacingOccurrencesOfString:@"MONITORS UP" withString:@"MON"];
    if (p.count > 1) line = [NSString stringWithFormat:@"+%lu MORE · %@", (unsigned long)p.count - 1, line];
    if (line.length > 33) line = [line substringToIndex:33];
    [self setVFD:_vfdLine image:[self vfd:line pitch:2 color:[cyan colorWithAlphaComponent:0.85]] glow:cyan];
    _lastClock = nil;
    [self tick:[NSDate date]];
    [self buildPatch:HLChips(s)];
}
// patch panel: one port per chip, link LED above, a label strip below
- (void)buildPatch:(NSArray *)chips {
    for (UIView *v in [_patch.subviews copy]) [v removeFromSuperview];
    for (CALayer *l in [_patch.layer.sublayers copy]) [l removeFromSuperlayer];
    CGFloat x0 = 44, cw = (_patch.bounds.size.width - 88) / MAX(1, chips.count);
    unsigned seed = 5;
    for (NSUInteger i = 0; i < chips.count; i++) {
        NSDictionary *c = chips[i];
        CGFloat cx = x0 + cw * (i + 0.5);
        CALayer *port = HLImageLayer(HLImage(CGSizeMake(44, 34), NO, ^(CGContextRef g, CGSize s) {
            CGContextSetRGBFillColor(g, 0.01, 0.01, 0.012, 1);
            CGContextFillRect(g, CGRectMake(0, 0, 44, 34));
            CGContextSetRGBFillColor(g, 0.12, 0.12, 0.13, 1);
            CGContextFillRect(g, CGRectMake(4, 4, 36, 22));
            CGContextSetRGBFillColor(g, 0.01, 0.01, 0.012, 1);
            CGContextFillRect(g, CGRectMake(16, 26, 12, 6));
            CGContextSetRGBFillColor(g, 0.75, 0.6, 0.2, 1);
            for (int k = 0; k < 8; k++) CGContextFillRect(g, CGRectMake(8 + k * 3.7, 6, 1.6, 6));
        }), CGRectMake(cx - 22, 18, 44, 34));
        [_patch.layer addSublayer:port];
        HLState st = [HLTheme stateFrom:HLStr(c[@"state"])];
        UIColor *lc = st == HLStateCrit ? HLHex(0xFF3B30, 1) : st == HLStateWarn ? HLHex(0xFFB000, 1) : HLHex(0x2FE05B, 1);
        CALayer *l1 = led(_patch.layer, CGPointMake(cx - 15, 10), 5, lc);
        CALayer *l2 = led(_patch.layer, CGPointMake(cx + 15, 10), 5, HLHex(0xFFB000, 1));
        if (self.running && st == HLStateOK) blink(l2, 2 + rf(&seed) * 3, &seed);
        else if (self.running && st == HLStateCrit) [l1 addAnimation:HLAnim(@"opacity", @1, @0.15, 0.5, YES) forKey:@"b"];
        if (st != HLStateOK) l2.opacity = 0.12;
        // label strip like a printed tape
        UILabel *lab = [UILabel new];
        NSString *t = [[HLStr(c[@"label"]) componentsSeparatedByString:@" · "] firstObject];
        lab.text = [t uppercaseString];
        lab.font = [HLTheme face:@"Menlo-Bold" size:11 weight:600];
        lab.textColor = HLHex(0x15171A, 1);
        lab.backgroundColor = HLHex(0xE9E6DA, 1);
        lab.textAlignment = NSTextAlignmentCenter;
        CGFloat bw = 0;
        if (HLBattery(c)) {
            HLBatteryView *b = [HLBatteryView battery];
            [b setInfo:HLBattery(c)];
            bw = [HLBatteryView widthPlugged:b.plugged];
            b.frame = CGRectMake(cx - bw / 2, 76, bw, 12);
            [_patch addSubview:b];
        }
        CGSize ls = [lab sizeThatFits:CGSizeMake(cw, 16)];
        lab.frame = CGRectMake(cx - (ls.width + 12) / 2, 58, ls.width + 12, 16);
        [_patch addSubview:lab];
    }
}
- (void)runningChanged { if (self.state) [self update:self.state animated:NO]; }
@end
