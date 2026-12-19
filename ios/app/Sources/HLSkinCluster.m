// Instrument cluster: the lab as a car dashboard. Each host is a gauge pod (CPU is the tachometer,
// with a redline), RAM and temperature/disk are segmented bars under it, the chips are tell-tale lights
// that come on amber or red, and the trip computer cycles through the alerts. On first show the needles
// do the classic self-test sweep.
#import "HLSkin.h"
#import "HLViews.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kStartDeg = -225, kSweepDeg = 270;    // 0 % at 7:30, 100 % at 4:30

static CGFloat rad(CGFloat deg) { return deg * M_PI / 180; }
static UIFont *din(CGFloat size) { return [HLTheme face:@"DINAlternate-Bold" size:size weight:700]; }
static UIFont *dinC(CGFloat size) { return [HLTheme face:@"DINCondensed-Bold" size:size weight:700]; }

#pragma mark - pod

@interface HLGaugePod : UIView
@property (nonatomic, copy) NSString *hostId;
@property (nonatomic, copy) void (^onTap)(NSString *hostId);
- (void)update:(NSDictionary *)h animated:(BOOL)animated;
- (void)sweep;
@end

@implementation HLGaugePod {
    CALayer *_glow, *_needle, *_cap;
    UILabel *_value, *_unit, *_name, *_status, *_odo;
    HLBatteryView *_batt;
    NSArray *_bars;             // two arrays of segment layers
    UILabel *_barLabel[2], *_barValue[2];
    double _cpu;
    HLState _state;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        CGFloat d = f.size.width, r = d / 2;
        _glow = HLImageLayer(HLGlow(r + 30, [UIColor whiteColor]), CGRectMake(-30, -30, d + 60, d + 60));
        _glow.opacity = 0;
        [self.layer addSublayer:_glow];
        [self.layer addSublayer:HLImageLayer([self face:d], CGRectMake(0, 0, d, d))];
        // needle: a tapered blade with a counterweight, pivoting at the centre
        CAShapeLayer *n = [CAShapeLayer layer];
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(-3.2, 0)]; [p addLineToPoint:CGPointMake(-1, -(r - 22))];
        [p addLineToPoint:CGPointMake(1, -(r - 22))]; [p addLineToPoint:CGPointMake(3.2, 0)];
        [p addLineToPoint:CGPointMake(2.2, 18)]; [p addLineToPoint:CGPointMake(-2.2, 18)]; [p closePath];
        n.path = p.CGPath;
        n.fillColor = HLHex(0xFF5A1F, 1).CGColor;
        n.shadowColor = HLHex(0xFF5A1F, 1).CGColor; n.shadowOpacity = 0.8; n.shadowRadius = 4; n.shadowOffset = CGSizeZero;
        n.shadowPath = p.CGPath;
        n.position = CGPointMake(r, r);
        n.bounds = CGRectZero;
        _needle = n;
        [self.layer addSublayer:n];
        CAShapeLayer *cap = [CAShapeLayer layer];
        cap.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(r - 11, r - 11, 22, 22)].CGPath;
        cap.fillColor = HLHex(0x1D2026, 1).CGColor;
        cap.strokeColor = HLHex(0x4A505A, 1).CGColor; cap.lineWidth = 1.5;
        [self.layer addSublayer:cap];
        _cap = cap;
        [self setAngle:0 animated:NO];

        _value = [self lab:din(34) color:HLHex(0xF4F6F8, 1) align:NSTextAlignmentCenter];
        _unit = [self lab:dinC(14) color:HLHex(0x7D8694, 1) align:NSTextAlignmentCenter];
        _unit.text = @"CPU %";
        _odo = [self lab:[HLTheme face:@"Menlo-Bold" size:12 weight:600] color:HLHex(0xCFD5DD, 1) align:NSTextAlignmentCenter];
        _odo.backgroundColor = HLHex(0x0B0C0E, 1);
        _odo.layer.borderColor = HLHex(0x30353D, 1).CGColor; _odo.layer.borderWidth = 1; _odo.layer.cornerRadius = 3;
        _odo.clipsToBounds = YES;
        _name = [self lab:dinC(26) color:HLHex(0xF4F6F8, 1) align:NSTextAlignmentCenter];
        _status = [self lab:dinC(15) color:HLHex(0x7D8694, 1) align:NSTextAlignmentCenter];
        _batt = [HLBatteryView battery]; _batt.hidden = YES;
        [self addSubview:_batt];
        _value.frame = CGRectMake(0, r + 18, d, 36);
        _unit.frame = CGRectMake(0, r + 52, d, 16);
        _odo.frame = CGRectMake(r - 46, r - 44, 92, 18);
        _name.frame = CGRectMake(0, d - 34, d, 28);
        _status.frame = CGRectMake(0, d + 2, d, 18);
        // RAM and temperature/disk: segmented bars under the pod, like a fuel gauge
        NSMutableArray *bars = [NSMutableArray array];
        for (int b = 0; b < 2; b++) {
            CGFloat y = d + 30 + b * 24;
            _barLabel[b] = [self lab:dinC(14) color:HLHex(0x7D8694, 1) align:NSTextAlignmentLeft];
            _barLabel[b].frame = CGRectMake(4, y - 1, 40, 16);
            _barValue[b] = [self lab:din(14) color:HLHex(0xE8ECF2, 1) align:NSTextAlignmentRight];
            _barValue[b].frame = CGRectMake(d - 56, y - 1, 52, 16);
            NSMutableArray *segs = [NSMutableArray array];
            CGFloat x0 = 44, w = d - 44 - 60, sw = (w - 9 * 3) / 10;
            for (int k = 0; k < 10; k++) {
                CALayer *s = [CALayer layer];
                s.frame = CGRectMake(x0 + k * (sw + 3), y + 2, sw, 10);
                s.cornerRadius = 1.5;
                s.backgroundColor = HLHex(0x252A31, 1).CGColor;
                [self.layer addSublayer:s];
                [segs addObject:s];
            }
            [bars addObject:segs];
        }
        _bars = bars;
        [self.layer addSublayer:_needle];   // over the labels, like a real needle
        [self.layer addSublayer:_cap];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap)]];
    }
    return self;
}
- (UILabel *)lab:(UIFont *)f color:(UIColor *)c align:(NSTextAlignment)a {
    UILabel *l = [UILabel new]; l.font = f; l.textColor = c; l.textAlignment = a;
    [self addSubview:l];
    return l;
}
- (void)tap { if (self.onTap && self.hostId) self.onTap(self.hostId); }

// The dial: bezel, face, ticks, numbers and the redline, drawn once.
- (UIImage *)face:(CGFloat)d {
    return HLImage(CGSizeMake(d, d), NO, ^(CGContextRef c, CGSize s) {
        CGFloat r = d / 2;
        CGPoint o = CGPointMake(r, r);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        // bezel: a brushed ring, light at the top
        CGFloat bz[] = {0.42, 0.44, 0.48, 1, 0.10, 0.11, 0.13, 1, 0.30, 0.32, 0.35, 1};
        CGFloat bl[] = {0, 0.55, 1};
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, bz, bl, 3);
        CGContextSaveGState(c);
        CGContextAddEllipseInRect(c, CGRectMake(0, 0, d, d));
        CGContextClip(c);
        CGContextDrawLinearGradient(c, g, CGPointMake(0, 0), CGPointMake(0, d), 0);
        CGContextRestoreGState(c);
        CGGradientRelease(g);
        // face
        CGFloat fc[] = {0.10, 0.11, 0.13, 1, 0.02, 0.02, 0.03, 1};
        CGFloat fl[] = {0, 1};
        g = CGGradientCreateWithColorComponents(cs, fc, fl, 2);
        CGContextSaveGState(c);
        CGContextAddEllipseInRect(c, CGRectMake(5, 5, d - 10, d - 10));
        CGContextClip(c);
        CGContextDrawRadialGradient(c, g, CGPointMake(r, r * 0.8), 0, o, r, kCGGradientDrawsAfterEndLocation);
        CGContextRestoreGState(c);
        CGGradientRelease(g);
        CGColorSpaceRelease(cs);
        // redline band 85-100 %
        CGContextSetStrokeColorWithColor(c, HLHex(0xE0261B, 1).CGColor);
        CGContextSetLineWidth(c, 7);
        CGContextAddArc(c, r, r, r - 17, rad(kStartDeg + kSweepDeg * 0.85), rad(kStartDeg + kSweepDeg), 0);
        CGContextStrokePath(c);
        // ticks every 2.5 %, longer every 10 %
        for (int i = 0; i <= 40; i++) {
            CGFloat a = rad(kStartDeg + kSweepDeg * i / 40.0);
            BOOL major = i % 4 == 0, mid = i % 2 == 0;
            CGFloat r1 = r - 13, r2 = r1 - (major ? 14 : mid ? 8 : 5);
            CGContextSetStrokeColorWithColor(c, (i >= 34 ? HLHex(0xFF5A4E, 1) : HLHex(0xE6E9EE, major ? 1 : 0.6)).CGColor);
            CGContextSetLineWidth(c, major ? 2.5 : 1.2);
            CGContextMoveToPoint(c, r + cos(a) * r1, r + sin(a) * r1);
            CGContextAddLineToPoint(c, r + cos(a) * r2, r + sin(a) * r2);
            CGContextStrokePath(c);
        }
        // numbers 0..10 (x10 %)
        UIFont *f = din(15);
        for (int i = 0; i <= 10; i += 2) {
            CGFloat a = rad(kStartDeg + kSweepDeg * i / 10.0), rr = r - 42;
            NSString *t = [NSString stringWithFormat:@"%d", i * 10];
            NSDictionary *at = @{NSFontAttributeName: f, NSForegroundColorAttributeName: i >= 9 ? HLHex(0xFF5A4E, 1) : HLHex(0xC9CED6, 1)};
            CGSize ts = [t sizeWithAttributes:at];
            [t drawAtPoint:CGPointMake(r + cos(a) * rr - ts.width / 2, r + sin(a) * rr - ts.height / 2 + 1) withAttributes:at];
        }
    });
}
- (void)setAngle:(double)pct animated:(BOOL)animated {
    CGFloat a = rad(kStartDeg + 90 + kSweepDeg * MAX(0, MIN(100, pct)) / 100.0);
    CATransform3D to = CATransform3DMakeRotation(a, 0, 0, 1);
    if (animated) {
        CABasicAnimation *an = [CABasicAnimation animationWithKeyPath:@"transform"];
        CALayer *now = _needle.presentationLayer ?: _needle;
        an.fromValue = [NSValue valueWithCATransform3D:now.transform];
        an.toValue = [NSValue valueWithCATransform3D:to];
        an.duration = 0.9;
        an.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :1.25 :0.4 :1];   // slight overshoot
        [_needle addAnimation:an forKey:@"move"];
    }
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _needle.transform = to;
    [CATransaction commit];
}
- (void)sweep {   // self-test: to the stop and back
    CGFloat a0 = rad(kStartDeg + 90), a1 = rad(kStartDeg + 90 + kSweepDeg), a2 = rad(kStartDeg + 90 + kSweepDeg * MIN(100, _cpu) / 100);
    CAKeyframeAnimation *k = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    k.values = @[@(a0), @(a1), @(a2)];
    k.keyTimes = @[@0, @0.45, @1];
    k.duration = 1.6;
    k.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
                          [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
    [_needle addAnimation:k forKey:@"sweep"];
}
- (void)setBar:(int)b pct:(double)pct label:(NSString *)label value:(NSString *)value {
    _barLabel[b].text = label;
    _barValue[b].text = value;
    NSArray *segs = _bars[b];
    int lit = (int)ceil(MAX(0, MIN(100, pct)) / 10.0 - 0.001);
    for (int k = 0; k < 10; k++) {
        UIColor *on = k >= 9 ? HLHex(0xFF3B30, 1) : k >= 7 ? HLHex(0xFFB020, 1) : HLHex(0xE8ECF2, 1);
        [segs[k] setBackgroundColor:(k < lit ? on : HLHex(0x252A31, 1)).CGColor];
    }
}
- (void)update:(NSDictionary *)h animated:(BOOL)animated {
    self.hostId = HLStr(h[@"id"]);
    _cpu = HLNum(h[@"cpu"]);
    [self setAngle:_cpu animated:animated];
    _value.text = [NSString stringWithFormat:@"%.0f", _cpu];
    _name.text = [HLStr(h[@"title"]) uppercaseString];
    _status.text = [HLHostStatus(h) uppercaseString];
    _state = HLHostState(h);
    UIColor *sc = _state == HLStateCrit ? HLHex(0xFF3B30, 1) : _state == HLStateWarn ? HLHex(0xFFB020, 1) : HLHex(0x34D27B, 1);
    _status.textColor = sc;
    _odo.text = [NSString stringWithFormat:@"UP %@", [HLUptime(HLNum(h[@"uptime_s"])) uppercaseString]];
    [self setBar:0 pct:HLNum(h[@"ram"]) label:@"RAM" value:[NSString stringWithFormat:@"%.0f%%", HLNum(h[@"ram"])]];
    double tp; NSString *tl;
    NSString *tv = HLThird(h, &tp, &tl);
    if ([tl isEqualToString:@"Temp"]) tp = MAX(0, MIN(100, (tp - 25) / 0.75));   // 25-100 °C across the bar
    [self setBar:1 pct:tp label:[tl uppercaseString] value:tv];
    // the pod glows amber or red when the host needs attention
    [_glow removeAllAnimations];
    if (_state == HLStateOK || _state == HLStateUnknown) _glow.opacity = 0;
    else {
        _glow.contents = (id)HLGlow(self.bounds.size.width / 2 + 30, [sc colorWithAlphaComponent:0.55]).CGImage;
        _glow.opacity = 1;
        if (_state == HLStateCrit) [_glow addAnimation:HLAnim(@"opacity", @1, @0.25, 0.8, YES) forKey:@"pulse"];
    }
    NSDictionary *b = HLBattery(h);
    _batt.hidden = b == nil;
    if (b) {
        [_batt setInfo:b];
        CGFloat bw = [HLBatteryView widthPlugged:_batt.plugged];
        _batt.frame = CGRectMake((self.bounds.size.width - bw) / 2, self.bounds.size.width / 2 - 66, bw, 12);
    }
}
@end

#pragma mark - tell-tale icons

static UIBezierPath *iconPath(NSString *kind, CGFloat s) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat m = s / 2;
    if ([kind isEqualToString:@"internet"]) {          // globe
        [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(3, 3, s - 6, s - 6)]];
        [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(m - s * 0.18, 3, s * 0.36, s - 6)]];
        [p moveToPoint:CGPointMake(5, m)]; [p addLineToPoint:CGPointMake(s - 5, m)];
        [p moveToPoint:CGPointMake(7, m - s * 0.2)]; [p addLineToPoint:CGPointMake(s - 7, m - s * 0.2)];
        [p moveToPoint:CGPointMake(7, m + s * 0.2)]; [p addLineToPoint:CGPointMake(s - 7, m + s * 0.2)];
    } else if ([kind isEqualToString:@"vpn"]) {        // padlock
        [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.18, s * 0.45, s * 0.64, s * 0.48) cornerRadius:3]];
        [p moveToPoint:CGPointMake(s * 0.32, s * 0.45)];
        [p addArcWithCenter:CGPointMake(m, s * 0.34) radius:s * 0.18 startAngle:M_PI endAngle:0 clockwise:YES];
        [p addLineToPoint:CGPointMake(s * 0.68, s * 0.45)];
        [p moveToPoint:CGPointMake(m, s * 0.62)]; [p addLineToPoint:CGPointMake(m, s * 0.76)];
    } else if ([kind isEqualToString:@"dns"]) {        // shield
        [p moveToPoint:CGPointMake(m, 3)];
        [p addLineToPoint:CGPointMake(s - 5, s * 0.2)];
        [p addQuadCurveToPoint:CGPointMake(m, s - 3) controlPoint:CGPointMake(s - 5, s * 0.78)];
        [p addQuadCurveToPoint:CGPointMake(5, s * 0.2) controlPoint:CGPointMake(5, s * 0.78)];
        [p closePath];
        [p moveToPoint:CGPointMake(s * 0.34, s * 0.5)]; [p addLineToPoint:CGPointMake(s * 0.46, s * 0.62)];
        [p addLineToPoint:CGPointMake(s * 0.68, s * 0.38)];
    } else if ([kind isEqualToString:@"tailscale"]) {  // two chain links
        [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(3, s * 0.36, s * 0.52, s * 0.28) cornerRadius:s * 0.14]];
        [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.45, s * 0.36, s * 0.52, s * 0.28) cornerRadius:s * 0.14]];
    } else if ([kind isEqualToString:@"backups"]) {    // drum
        CGFloat w = s - 10, eh = s * 0.22;
        [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(5, 4, w, eh)]];
        [p moveToPoint:CGPointMake(5, 4 + eh / 2)]; [p addLineToPoint:CGPointMake(5, s - 4 - eh / 2)];
        [p moveToPoint:CGPointMake(s - 5, 4 + eh / 2)]; [p addLineToPoint:CGPointMake(s - 5, s - 4 - eh / 2)];
        [p moveToPoint:CGPointMake(5, s - 4 - eh / 2)];
        [p addArcWithCenter:CGPointMake(m, s - 4 - eh / 2) radius:w / 2 startAngle:M_PI endAngle:0 clockwise:NO];
        [p moveToPoint:CGPointMake(5, m)];
        [p addArcWithCenter:CGPointMake(m, m) radius:w / 2 startAngle:M_PI endAngle:0 clockwise:NO];
    } else if ([kind isEqualToString:@"battery"]) {
        [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(3, s * 0.3, s - 10, s * 0.4) cornerRadius:3]];
        [p appendPath:[UIBezierPath bezierPathWithRect:CGRectMake(s - 6, s * 0.42, 3, s * 0.16)]];
        [p moveToPoint:CGPointMake(s * 0.52, s * 0.34)]; [p addLineToPoint:CGPointMake(s * 0.38, s * 0.52)];
        [p addLineToPoint:CGPointMake(s * 0.5, s * 0.52)]; [p addLineToPoint:CGPointMake(s * 0.42, s * 0.68)];
    } else {                                           // generic: (!)
        [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(4, 4, s - 8, s - 8)]];
        [p moveToPoint:CGPointMake(m, s * 0.28)]; [p addLineToPoint:CGPointMake(m, s * 0.58)];
        [p moveToPoint:CGPointMake(m, s * 0.68)]; [p addLineToPoint:CGPointMake(m, s * 0.72)];
    }
    p.lineWidth = 2.4;
    p.lineCapStyle = kCGLineCapRound;
    p.lineJoinStyle = kCGLineJoinRound;
    return p;
}
static NSString *iconKind(NSDictionary *chip) {
    NSString *i = HLStr(chip[@"id"]);
    if (HLBattery(chip) || [i hasPrefix:@"battery"]) return @"battery";
    for (NSString *k in @[@"internet", @"vpn", @"dns", @"tailscale", @"backups"]) if ([i isEqualToString:k]) return k;
    return @"other";
}
static UIImage *iconImage(NSString *kind, UIColor *c) {
    static NSMutableDictionary *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSString *key = [kind stringByAppendingString:c.description];
    if (cache[key]) return cache[key];
    UIImage *img = HLImage(CGSizeMake(34, 34), NO, ^(CGContextRef ctx, CGSize s) {
        [c setStroke];
        [iconPath(kind, 34) stroke];
    });
    cache[key] = img;
    return img;
}

#pragma mark - skin

@interface HLSkinCluster : HLSkin
@end

@implementation HLSkinCluster {
    NSMutableArray<HLGaugePod *> *_pods;
    UILabel *_clock, *_ampm, *_date, *_outside, *_outsideLbl, *_trip, *_tripCount, *_tripIcon, *_battLbl;
    UIView *_lights, *_tripPanel;
    NSArray *_problems;
    NSInteger _tripIndex, _tripTick;
    BOOL _swept;
    CALayer *_battFill;
}
- (UILabel *)lab:(UIFont *)f color:(UIColor *)c align:(NSTextAlignment)a parent:(UIView *)v {
    UILabel *l = [UILabel new]; l.font = f; l.textColor = c; l.textAlignment = a;
    [v addSubview:l];
    return l;
}
- (void)build {
    CGRect S = self.screen;
    self.backdrop.layer.contents = (id)HLImage(S.size, YES, ^(CGContextRef c, CGSize s) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat col[] = {0.11, 0.12, 0.14, 1, 0.02, 0.02, 0.03, 1};
        CGFloat loc[] = {0, 1};
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, col, loc, 2);
        CGContextDrawRadialGradient(c, g, CGPointMake(s.width / 2, s.height * 0.35), 0, CGPointMake(s.width / 2, s.height * 0.35),
                                    s.width * 0.75, kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(g); CGColorSpaceRelease(cs);
        // carbon-fibre weave, very faint
        for (CGFloat y = 0; y < s.height; y += 6) for (CGFloat x = 0; x < s.width; x += 6) {
            BOOL odd = ((int)(x / 6) + (int)(y / 6)) % 2;
            CGContextSetRGBFillColor(c, 1, 1, 1, odd ? 0.018 : 0.0);
            CGContextFillRect(c, CGRectMake(x, y, odd ? 6 : 3, odd ? 3 : 6));
        }
    }).CGImage;

    CGFloat W = self.bounds.size.width, d = 222, gap = (W - 4 * d) / 5;
    _pods = [NSMutableArray array];
    __weak HLSkinCluster *weak = self;
    for (int i = 0; i < 4; i++) {
        HLGaugePod *p = [[HLGaugePod alloc] initWithFrame:CGRectMake(gap + i * (d + gap), 134, d, d)];
        p.onTap = ^(NSString *hid) { if (weak.onHost) weak.onHost(hid); };
        [self addSubview:p];
        [_pods addObject:p];
    }
    // top: outside temperature, clock, battery
    _outsideLbl = [self lab:dinC(15) color:HLHex(0x7D8694, 1) align:NSTextAlignmentLeft parent:self];
    _outsideLbl.frame = CGRectMake(36, 30, 300, 18);
    _outside = [self lab:din(30) color:HLHex(0xEEF1F5, 1) align:NSTextAlignmentLeft parent:self];
    _outside.frame = CGRectMake(36, 48, 360, 36);
    _clock = [self lab:din(64) color:HLHex(0xF4F6F8, 1) align:NSTextAlignmentCenter parent:self];
    _ampm = [self lab:din(20) color:HLHex(0x7D8694, 1) align:NSTextAlignmentLeft parent:self];
    _date = [self lab:dinC(18) color:HLHex(0x7D8694, 1) align:NSTextAlignmentCenter parent:self];
    _date.frame = CGRectMake(0, 92, W, 22);
    _battLbl = [self lab:dinC(15) color:HLHex(0x7D8694, 1) align:NSTextAlignmentRight parent:self];
    _battLbl.frame = CGRectMake(W - 336, 30, 300, 18);
    UIView *bb = [[UIView alloc] initWithFrame:CGRectMake(W - 36 - 150, 56, 150, 22)];
    bb.layer.borderColor = HLHex(0x4A505A, 1).CGColor; bb.layer.borderWidth = 1.5; bb.layer.cornerRadius = 4;
    [self addSubview:bb];
    _battFill = [CALayer layer];
    _battFill.frame = CGRectMake(3, 3, 0, 16);
    _battFill.cornerRadius = 2;
    [bb.layer addSublayer:_battFill];

    // tell-tale lights
    _lights = [[UIView alloc] initWithFrame:CGRectMake(36, 484, W - 72, 74)];
    _lights.backgroundColor = HLHex(0x0B0C0E, 0.9);
    _lights.layer.cornerRadius = 14;
    _lights.layer.borderColor = HLHex(0x23272E, 1).CGColor; _lights.layer.borderWidth = 1;
    [self addSubview:_lights];
    // trip computer
    _tripPanel = [[UIView alloc] initWithFrame:CGRectMake(150, 584, W - 300, 70)];
    CAGradientLayer *tg = [CAGradientLayer layer];
    tg.frame = _tripPanel.bounds;
    tg.colors = @[(id)HLHex(0x15181D, 1).CGColor, (id)HLHex(0x0A0B0D, 1).CGColor];
    tg.cornerRadius = 12;
    tg.borderColor = HLHex(0x2A2F37, 1).CGColor; tg.borderWidth = 1;
    [_tripPanel.layer addSublayer:tg];
    [self addSubview:_tripPanel];
    _tripIcon = [self lab:din(30) color:HLHex(0xFFB020, 1) align:NSTextAlignmentCenter parent:_tripPanel];
    _tripIcon.frame = CGRectMake(14, 14, 44, 42);
    _trip = [self lab:dinC(28) color:HLHex(0xF4F6F8, 1) align:NSTextAlignmentLeft parent:_tripPanel];
    _trip.frame = CGRectMake(66, 12, _tripPanel.bounds.size.width - 66 - 70, 30);
    _trip.adjustsFontSizeToFitWidth = YES; _trip.minimumScaleFactor = 0.7;
    _tripCount = [self lab:dinC(16) color:HLHex(0x7D8694, 1) align:NSTextAlignmentLeft parent:_tripPanel];
    _tripCount.frame = CGRectMake(66, 42, _tripPanel.bounds.size.width - 90, 18);
}
- (void)tick:(NSDate *)now {
    _clock.text = HLTimeString(now, @"h:mm");
    CGSize cs = [_clock sizeThatFits:CGSizeMake(400, 80)];
    _clock.frame = CGRectMake((self.bounds.size.width - cs.width) / 2, 18, cs.width, 74);
    _ampm.text = HLTimeString(now, @"a");
    _ampm.frame = CGRectMake(CGRectGetMaxX(_clock.frame) + 6, 60, 60, 24);
    _date.text = [HLTimeString(now, @"EEEE  ·  MMMM d") uppercaseString];
    // the trip computer shows each alert for 4 s
    if (_problems.count > 1 && self.running && ++_tripTick % 4 == 0) {
        _tripIndex = (_tripIndex + 1) % (NSInteger)_problems.count;
        [UIView transitionWithView:_tripPanel duration:0.35 options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{ [self showTrip]; } completion:nil];
    }
}
- (void)showTrip {
    BOOL crit = [self.state[@"critical"] boolValue];
    if (!_problems.count) {
        _tripIcon.text = @"✓"; _tripIcon.textColor = HLHex(0x34D27B, 1);
        _trip.text = @"ALL SYSTEMS NORMAL";
        _tripCount.text = [HLStr(self.state[@"summary"][@"line"]) uppercaseString];
        return;
    }
    if (_tripIndex >= (NSInteger)_problems.count) _tripIndex = 0;
    _tripIcon.text = @"⚠︎"; _tripIcon.textColor = crit ? HLHex(0xFF3B30, 1) : HLHex(0xFFB020, 1);
    _trip.text = [_problems[_tripIndex] uppercaseString];
    _tripCount.text = [[NSString stringWithFormat:@"%ld of %lu  ·  %@", (long)_tripIndex + 1, (unsigned long)_problems.count,
                        HLStr(self.state[@"summary"][@"line"])] uppercaseString];
}
- (void)update:(NSDictionary *)s animated:(BOOL)animated {
    [super update:s animated:animated];
    NSArray *hosts = HLHosts(s);
    for (NSUInteger i = 0; i < _pods.count; i++) {
        _pods[i].hidden = i >= hosts.count;
        if (i < hosts.count) [_pods[i] update:hosts[i] animated:animated && self.running];
    }
    if (!_swept && self.running) { _swept = YES; for (HLGaugePod *p in _pods) [p sweep]; }
    NSDictionary *w = s[@"weather"];
    _outsideLbl.text = [NSString stringWithFormat:@"OUTSIDE  ·  %@", [HLStr(w[@"place"]) uppercaseString]];
    _outside.text = [w isKindOfClass:[NSDictionary class]]
        ? [NSString stringWithFormat:@"%.0f°F  %@", HLNum(w[@"temp_f"]), [HLStr(w[@"text"]) uppercaseString]] : @"";
    // the panel's own battery, like an EV range gauge
    NSDictionary *pb = nil; NSString *pname = @"";
    for (NSDictionary *c in HLChips(s)) if (HLBattery(c)) { pb = HLBattery(c); pname = [[HLStr(c[@"label"]) componentsSeparatedByString:@" "] firstObject]; break; }
    _battLbl.text = pb ? [NSString stringWithFormat:@"%@ BATTERY  %.0f%%%@", [pname uppercaseString], HLNum(pb[@"level"]),
                          [pb[@"plugged"] boolValue] ? @"  ⚡︎" : @""] : @"";
    double lv = pb ? HLNum(pb[@"level"]) : 0;
    _battFill.frame = CGRectMake(3, 3, 144 * lv / 100, 16);
    _battFill.backgroundColor = (lv <= 10 ? HLHex(0xFF3B30, 1) : lv <= 20 ? HLHex(0xFFB020, 1) : HLHex(0x34D27B, 1)).CGColor;
    _battFill.superlayer.hidden = pb == nil;
    [self buildLights:HLChips(s)];
    _problems = HLProblems(s);
    [self showTrip];
}
- (void)buildLights:(NSArray *)chips {
    for (UIView *v in [_lights.subviews copy]) [v removeFromSuperview];
    CGFloat n = MAX(1, chips.count), cw = _lights.bounds.size.width / n;
    for (NSUInteger i = 0; i < chips.count; i++) {
        NSDictionary *c = chips[i];
        HLState st = [HLTheme stateFrom:HLStr(c[@"state"])];
        UIColor *col = st == HLStateCrit ? HLHex(0xFF3B30, 1) : st == HLStateWarn ? HLHex(0xFFB020, 1) : HLHex(0x3A4049, 1);
        UIView *cell = [[UIView alloc] initWithFrame:CGRectMake(i * cw, 0, cw, _lights.bounds.size.height)];
        if (st == HLStateWarn || st == HLStateCrit) {
            CALayer *g = HLImageLayer(HLGlow(30, [col colorWithAlphaComponent:0.6]), CGRectMake(cw / 2 - 30, 4, 60, 60));
            [cell.layer addSublayer:g];
            if (st == HLStateCrit && self.running) [g addAnimation:HLAnim(@"opacity", @1, @0.2, 0.6, YES) forKey:@"blink"];
        }
        CALayer *ic = HLImageLayer(iconImage(iconKind(c), col), CGRectMake(cw / 2 - 17, 10, 34, 34));
        [cell.layer addSublayer:ic];
        UILabel *l = [UILabel new];
        NSString *t = [[HLStr(c[@"label"]) componentsSeparatedByString:@" · "] firstObject];
        l.text = [t uppercaseString];
        l.font = dinC(14);
        l.textColor = st == HLStateOK ? HLHex(0x6B7380, 1) : col;
        l.textAlignment = NSTextAlignmentCenter;
        l.frame = CGRectMake(0, 48, cw, 18);
        [cell addSubview:l];
        [_lights addSubview:cell];
    }
}
- (void)runningChanged {
    if (self.running && self.state) [self buildLights:HLChips(self.state)];
}
@end
