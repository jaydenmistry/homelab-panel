#import "HLSkin.h"
#import "HLViews.h"
#import <QuartzCore/QuartzCore.h>

#pragma mark - helpers

NSArray *HLHosts(NSDictionary *s) {
    NSArray *h = [s[@"hosts"] isKindOfClass:[NSArray class]] ? s[@"hosts"] : @[];
    return h.count > 4 ? [h subarrayWithRange:NSMakeRange(0, 4)] : h;
}
NSArray *HLChips(NSDictionary *s) { return [s[@"chips"] isKindOfClass:[NSArray class]] ? s[@"chips"] : @[]; }

NSString *HLHostStatus(NSDictionary *h) {
    int crit = (int)HLNum(h[@"critical"]), warn = (int)HLNum(h[@"warnings"]);
    if (![h[@"reachable"] boolValue]) return @"Unreachable";
    if (crit) return [NSString stringWithFormat:@"%d critical", crit];
    if (warn) return [NSString stringWithFormat:@"%d warning%@", warn, warn > 1 ? @"s" : @""];
    return @"Healthy";
}
HLState HLHostState(NSDictionary *h) { return [HLTheme stateFrom:HLStr(h[@"state"])]; }

NSString *HLThird(NSDictionary *h, double *pct, NSString **label) {
    if (h[@"temp_c"] && h[@"temp_c"] != [NSNull null]) {
        if (pct) *pct = HLNum(h[@"temp_c"]);
        if (label) *label = @"Temp";
        return [NSString stringWithFormat:@"%.0f°F", HLNum(h[@"temp_c"]) * 9 / 5 + 32];
    }
    if (pct) *pct = HLNum(h[@"disk"]);
    if (label) *label = @"Disk";
    return [NSString stringWithFormat:@"%.0f%%", HLNum(h[@"disk"])];
}
NSString *HLUptime(double s) { return [NSString stringWithFormat:@"%dd %dh", (int)(s / 86400), (int)fmod(s, 86400) / 3600]; }

NSString *HLWeatherGlyph(NSDictionary *w) {
    if (![w isKindOfClass:[NSDictionary class]]) return @"";
    int c = (int)HLNum(w[@"code"]);
    BOOL day = HLNum(w[@"is_day"]) == 1;
    if (c == 0) return day ? @"☀️" : @"🌙";
    if (c <= 2) return day ? @"⛅️" : @"☁️";
    if (c == 3) return @"☁️";
    if (c == 45 || c == 48) return @"🌫";
    if ((c >= 71 && c <= 77) || c == 85 || c == 86) return @"🌨";
    if (c >= 95) return @"⛈";
    if (c >= 51) return @"🌧";
    return @"";
}
NSString *HLWeatherLine(NSDictionary *w) {
    if (![w isKindOfClass:[NSDictionary class]]) return @"";
    return [NSString stringWithFormat:@"%.0f°F · %@", HLNum(w[@"temp_f"]), HLStr(w[@"text"])];
}
NSArray<NSString *> *HLProblems(NSDictionary *s) {
    NSArray *al = [s[@"alerts"] isKindOfClass:[NSArray class]] ? s[@"alerts"] : @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *a in al) [out addObject:HLStr(a[@"text"])];
    return out;
}
NSDictionary *HLBattery(NSDictionary *d) { return [d[@"battery"] isKindOfClass:[NSDictionary class]] ? d[@"battery"] : nil; }

NSString *HLTimeString(NSDate *d, NSString *format) {
    static NSMutableDictionary *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSDateFormatter *f = cache[format];
    if (!f) { f = [NSDateFormatter new]; f.dateFormat = format; cache[format] = f; }
    return [f stringFromDate:d];
}
double HLMoonPhase(NSDate *d) {
    // days since a known new moon (2000-01-06 18:14 UTC) modulo the synodic month
    double days = ([d timeIntervalSince1970] - 947182440.0) / 86400.0;
    double p = fmod(days, 29.530588853) / 29.530588853;
    return p < 0 ? p + 1 : p;
}

NSString *HLDebug(NSString *key) {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"debug"];
    id v = d[key];
    return [v isKindOfClass:[NSString class]] && [v length] ? v : nil;
}

UIImage *HLImage(CGSize size, BOOL opaque, void (^draw)(CGContextRef, CGSize)) {
    UIGraphicsBeginImageContextWithOptions(size, opaque, 1);
    draw(UIGraphicsGetCurrentContext(), size);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}
UIImage *HLGlow(CGFloat r, UIColor *color) {
    return HLImage(CGSizeMake(2 * r, 2 * r), NO, ^(CGContextRef c, CGSize s) {
        CGFloat comp[4];
        if (![color getRed:&comp[0] green:&comp[1] blue:&comp[2] alpha:&comp[3]]) { comp[0] = comp[1] = comp[2] = 1; comp[3] = 1; }
        CGFloat stops[] = {comp[0], comp[1], comp[2], comp[3], comp[0], comp[1], comp[2], comp[3] * 0.35,
                           comp[0], comp[1], comp[2], 0};
        CGFloat locs[] = {0, 0.35, 1};
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, stops, locs, 3);
        CGContextDrawRadialGradient(c, g, CGPointMake(r, r), 0, CGPointMake(r, r), r, 0);
        CGGradientRelease(g); CGColorSpaceRelease(cs);
    });
}
CALayer *HLImageLayer(UIImage *img, CGRect frame) {
    CALayer *l = [CALayer layer];
    l.contents = (id)img.CGImage;
    l.frame = frame;
    return l;
}
CABasicAnimation *HLAnim(NSString *keyPath, id from, id to, CFTimeInterval dur, BOOL autoreverse) {
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:keyPath];
    a.fromValue = from; a.toValue = to; a.duration = dur;
    a.autoreverses = autoreverse;
    a.repeatCount = HUGE_VALF;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    a.removedOnCompletion = NO;
    return a;
}

#pragma mark - base

@implementation HLSkin {
    CGRect _screen;
}

+ (NSArray *)styles { return @[@"classic", @"cluster", @"departures", @"aurora", @"rack", @"window", @"pixel", @"bedside"]; }
+ (NSString *)titleForStyle:(NSString *)s {
    NSDictionary *t = @{@"classic": @"Classic", @"cluster": @"Instrument Cluster", @"departures": @"Departure Board",
                        @"aurora": @"Aurora", @"rack": @"Server Rack", @"window": @"Live Window", @"pixel": @"Pixel Art",
                        @"bedside": @"Bedside"};
    return t[s] ?: s;
}
+ (NSString *)blurbForStyle:(NSString *)s {
    NSDictionary *t = @{@"classic": @"Cards, light or dark",
                        @"cluster": @"Gauges and warning lights",
                        @"departures": @"Split-flap board",
                        @"aurora": @"Northern lights by health",
                        @"rack": @"Faceplates and blinking LEDs",
                        @"window": @"The real sky and weather",
                        @"pixel": @"Little server characters",
                        @"bedside": @"Dim red, quiet at night"};
    return t[s] ?: @"";
}
+ (HLSkin *)skinForStyle:(NSString *)style frame:(CGRect)frame screen:(CGRect)screen {
    NSDictionary *cls = @{@"classic": @"HLSkinClassic", @"cluster": @"HLSkinCluster", @"departures": @"HLSkinBoard",
                          @"aurora": @"HLSkinAurora", @"rack": @"HLSkinRack", @"window": @"HLSkinWindow",
                          @"pixel": @"HLSkinPixel", @"bedside": @"HLSkinBedside"};
    Class c = NSClassFromString(cls[style] ?: @"HLSkinClassic") ?: NSClassFromString(@"HLSkinClassic");
    HLSkin *s = [[c alloc] initWithFrame:frame];
    s->_style = [cls objectForKey:style] ? style : @"classic";
    s->_screen = screen;
    s->_backdrop = [[UIView alloc] initWithFrame:screen];
    s->_backdrop.userInteractionEnabled = NO;
    s->_backdrop.clipsToBounds = YES;
    s.backgroundColor = [UIColor clearColor];
    [s build];
    return s;
}
- (CGRect)screen { return _screen; }
- (BOOL)autoHideBar { return NO; }
- (void)build {}
- (void)update:(NSDictionary *)state animated:(BOOL)animated { _state = state; }
- (void)tick:(NSDate *)now {}
- (void)restyle {}
- (void)setRunning:(BOOL)running {
    if (running == _running) return;
    _running = running;
    [self runningChanged];
}
- (void)runningChanged {}
@end

#pragma mark - classic

// The original overview: Home-app clock, summary on the right, four cards, chips.
@interface HLSkinClassic : HLSkin
@end

@implementation HLSkinClassic {
    CAGradientLayer *_gradient;
    UILabel *_clock, *_date, *_weather, *_sumTitle, *_sumLine, *_sumMore;
    NSMutableArray<HLCardView *> *_cards;
    UIView *_chips;
    NSString *_lastDay;
}
- (UILabel *)label { UILabel *l = [UILabel new]; [self addSubview:l]; return l; }
- (void)build {
    _gradient = [CAGradientLayer layer];
    _gradient.startPoint = CGPointMake(0, 0);
    _gradient.endPoint = CGPointMake(1, 1);
    _gradient.frame = self.backdrop.bounds;
    [self.backdrop.layer addSublayer:_gradient];
    _clock = [self label]; _date = [self label]; _weather = [self label];
    _sumTitle = [self label]; _sumLine = [self label]; _sumMore = [self label];
    for (UILabel *l in @[_sumTitle, _sumLine, _sumMore]) l.textAlignment = NSTextAlignmentRight;
    _sumMore.numberOfLines = 2;
    _cards = [NSMutableArray array];
    __weak HLSkinClassic *weak = self;
    for (int i = 0; i < 4; i++) {
        HLCardView *c = [HLCardView new];
        c.onTap = ^(NSString *hid) { if (weak.onHost) weak.onHost(hid); };
        [self addSubview:c];
        [_cards addObject:c];
    }
    _chips = [UIView new];
    [self addSubview:_chips];
    [self restyle];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, p = 32;
    _clock.frame = CGRectMake(p, 14, 520, 92);
    _date.frame = CGRectMake(p + 2, 104, 420, 22);
    _weather.frame = CGRectMake(p + 2, 128, 420, 22);
    _sumTitle.frame = CGRectMake(W - p - 560, 30, 560, 30);
    _sumLine.frame = CGRectMake(W - p - 560, 66, 560, 20);
    _sumMore.frame = CGRectMake(W - p - 560, 88, 560, 40);
    CGFloat gap = 18, cw = (W - 2 * p - gap) / 2, ch = 218, top = 162;
    for (NSUInteger i = 0; i < _cards.count; i++)
        _cards[i].frame = CGRectMake(p + (i % 2) * (cw + gap), top + (i / 2) * (ch + gap), cw, ch);
    _chips.frame = CGRectMake(p, top + 2 * (ch + gap), W - 2 * p, 40);
    [self layoutChips];
}
- (void)restyle {
    _gradient.colors = @[(id)[HLTheme bgTop].CGColor, (id)[HLTheme bg].CGColor, (id)[HLTheme bgBottom].CGColor];
    _gradient.locations = @[@0, @0.5, @1];
    self.backdrop.backgroundColor = [HLTheme bg];
    _date.font = [HLTheme font:18 weight:500]; _date.textColor = [HLTheme sub];
    _weather.font = [HLTheme font:18 weight:500]; _weather.textColor = [HLTheme text];
    _sumTitle.font = [HLTheme font:26 weight:600]; _sumTitle.textColor = [HLTheme text];
    _sumLine.font = [HLTheme font:15 weight:400]; _sumLine.textColor = [HLTheme sub];
    _sumMore.font = [HLTheme font:15 weight:400]; _sumMore.textColor = [HLTheme sub];
    for (HLCardView *c in _cards) [c restyle];
    if (self.state) [self buildChips:HLChips(self.state)];
    _lastDay = nil;
    [self tick:[NSDate date]];
}
- (void)tick:(NSDate *)now {
    // Home-app style: semibold, proportional digits (so "1"s sit tight), slightly tightened,
    // colons raised to sit centered between the digits, then dimmer seconds and a small AM/PM.
    CGFloat big = 80, small = 36;
    UIFont *bigF = [HLTheme font:big weight:600], *smallF = [HLTheme font:small weight:600];
    UIFont *apF = [HLTheme font:26 weight:600];
    UIColor *main = [HLTheme text], *dim = [HLTheme sub];
    NSMutableAttributedString *t = [NSMutableAttributedString new];
    // kern applies after EVERY character of a run, so `gap` (space after the run) goes on its last char only
    void (^add)(NSString *, UIFont *, UIColor *, CGFloat, CGFloat, CGFloat) =
        ^(NSString *str, UIFont *f, UIColor *c, CGFloat kern, CGFloat gap, CGFloat lift) {
        for (NSUInteger i = 0; i < str.length; i++) {
            BOOL last = i + 1 == str.length;
            [t appendAttributedString:[[NSAttributedString alloc] initWithString:[str substringWithRange:NSMakeRange(i, 1)]
                attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: c,
                             NSKernAttributeName: @(last ? gap : kern), NSBaselineOffsetAttributeName: @(lift)}]];
        }
    };
    add(HLTimeString(now, @"h"), bigF, main, -1.5, -1, 0);
    add(@":", bigF, main, 0, -1, big * 0.07);
    add(HLTimeString(now, @"mm"), bigF, main, -1.5, 3, 0);
    add(@":", smallF, dim, 0, 0, small * 0.07);
    add(HLTimeString(now, @"ss"), smallF, dim, -0.5, 7, 0);
    add(HLTimeString(now, @"a"), apF, dim, 0, 0, 0);
    _clock.attributedText = t;
    NSString *d = HLTimeString(now, @"EEEE, MMMM d");
    if (![d isEqualToString:_lastDay]) { _lastDay = d; _date.text = d; }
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
    for (NSUInteger i = 0; i < _cards.count; i++) {
        _cards[i].hidden = i >= hosts.count;
        if (i >= hosts.count) continue;
        _cards[i].hostId = HLStr(hosts[i][@"id"]);
        [_cards[i] update:hosts[i] animated:animated];
    }
    [self buildChips:HLChips(s)];
}
- (void)buildChips:(NSArray *)chips {
    for (UIView *v in [_chips.subviews copy]) [v removeFromSuperview];
    for (NSDictionary *c in chips) {
        UIView *chip = [UIView new];
        chip.backgroundColor = [HLTheme card];
        chip.layer.cornerRadius = 15;
        HLDot *d = [HLDot dotWithColor:[HLTheme colorFor:[HLTheme stateFrom:HLStr(c[@"state"])]] size:8];
        UILabel *l = [UILabel new];
        l.text = HLStr(c[@"label"]);
        l.font = [HLTheme font:14 weight:500];
        l.textColor = [HLTheme text];
        CGSize s = [l sizeThatFits:CGSizeMake(400, 20)];
        CGFloat bx = 0;
        if (HLBattery(c)) {
            HLBatteryView *b = [HLBatteryView battery];
            [b setInfo:HLBattery(c)];
            bx = [HLBatteryView widthPlugged:b.plugged] + 6;
            b.frame = CGRectMake(28, 12, bx - 6, 12);
            [chip addSubview:b];
        }
        chip.frame = CGRectMake(0, 0, s.width + 40 + bx, 36);
        d.center = CGPointMake(17, 18);
        l.frame = CGRectMake(27 + bx, 0, s.width + 2, 36);
        [chip addSubview:d];
        [chip addSubview:l];
        [_chips addSubview:chip];
    }
    [self layoutChips];
}
- (void)layoutChips {
    CGFloat x = 0;
    for (UIView *c in _chips.subviews) {
        c.frame = CGRectMake(x, 0, c.frame.size.width, c.frame.size.height);
        x += c.frame.size.width + 10;
    }
}
@end

#pragma mark - glass card + chips (aurora, window)

@implementation HLGlassStyle
+ (instancetype)bg:(UIColor *)bg border:(UIColor *)border text:(UIColor *)text sub:(UIColor *)sub
             track:(UIColor *)track fill:(UIColor *)fill {
    HLGlassStyle *s = [HLGlassStyle new];
    s.bg = bg; s.border = border; s.text = text; s.sub = sub; s.track = track; s.fill = fill;
    return s;
}
@end

@implementation HLGlassCard {
    UILabel *_title, *_sub, *_status, *_foot, *_names[3], *_vals[3];
    UIView *_dot, *_tracks[3], *_fills[3];
    HLBatteryView *_batt;
    double _pcts[3];
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.layer.cornerRadius = 18;
        self.layer.borderWidth = 1;
        _title = [UILabel new]; _sub = [UILabel new]; _status = [UILabel new]; _foot = [UILabel new];
        _dot = [UIView new]; _dot.layer.cornerRadius = 4;
        _batt = [HLBatteryView battery]; _batt.hidden = YES;
        for (UIView *v in @[_title, _sub, _status, _foot, _dot, _batt]) [self addSubview:v];
        for (int i = 0; i < 3; i++) {
            _names[i] = [UILabel new]; _vals[i] = [UILabel new]; _tracks[i] = [UIView new]; _fills[i] = [UIView new];
            _vals[i].textAlignment = NSTextAlignmentRight;
            _tracks[i].layer.cornerRadius = 2.5; _fills[i].layer.cornerRadius = 2.5;
            [_tracks[i] addSubview:_fills[i]];
            for (UIView *v in @[_names[i], _vals[i], _tracks[i]]) [self addSubview:v];
        }
        _status.textAlignment = NSTextAlignmentRight;
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap)]];
    }
    return self;
}
- (void)tap {
    [UIView animateWithDuration:0.1 animations:^{ self.transform = CGAffineTransformMakeScale(0.97, 0.97); }
                     completion:^(BOOL d) {
        [UIView animateWithDuration:0.15 animations:^{ self.transform = CGAffineTransformIdentity; }];
        if (self.onTap && self.hostId) self.onTap(self.hostId);
    }];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, p = 16;
    _title.frame = CGRectMake(p, 12, w - 2 * p, 24);
    CGSize ss = [_sub sizeThatFits:CGSizeMake(w, 16)];
    _sub.frame = CGRectMake(p, 36, MIN(ss.width, w - 2 * p - (_batt.hidden ? 0 : 40)), 16);
    if (!_batt.hidden) _batt.frame = CGRectMake(CGRectGetMaxX(_sub.frame) + 6, 38, [HLBatteryView widthPlugged:_batt.plugged], 12);
    CGSize st = [_status sizeThatFits:CGSizeMake(w, 16)];
    _status.frame = CGRectMake(w - p - st.width, 16, st.width, 16);
    _dot.frame = CGRectMake(w - p - st.width - 13, 20, 8, 8);
    for (int i = 0; i < 3; i++) {
        CGFloat y = 64 + i * 26;
        _names[i].frame = CGRectMake(p, y, 44, 18);
        _vals[i].frame = CGRectMake(w - p - 54, y, 54, 18);
        _tracks[i].frame = CGRectMake(p + 46, y + 7, w - 2 * p - 46 - 60, 5);
        _fills[i].frame = CGRectMake(0, 0, MAX(4, _tracks[i].bounds.size.width * MIN(100, _pcts[i]) / 100), 5);
    }
    _foot.frame = CGRectMake(p, self.bounds.size.height - 28, w - 2 * p, 16);
}
- (void)update:(NSDictionary *)h style:(HLGlassStyle *)st animated:(BOOL)animated {
    self.hostId = HLStr(h[@"id"]);
    HLState state = HLHostState(h);
    self.backgroundColor = st.bg;
    UIColor *sc = [HLTheme colorFor:state];
    self.layer.borderColor = (state == HLStateWarn || state == HLStateCrit ? [sc colorWithAlphaComponent:0.7] : st.border).CGColor;
    _title.font = [HLTheme font:20 weight:600]; _title.textColor = st.text; _title.text = HLStr(h[@"title"]);
    _sub.font = [HLTheme font:13 weight:400]; _sub.textColor = st.sub; _sub.text = HLStr(h[@"subtitle"]);
    _status.font = [HLTheme font:13 weight:600];
    _status.textColor = state == HLStateOK ? st.sub : sc;
    _status.text = HLHostStatus(h);
    _dot.backgroundColor = sc;
    NSDictionary *b = HLBattery(h);
    _batt.hidden = b == nil;
    if (b) { _batt.ink = st.text; [_batt setInfo:b]; }
    NSString *tl; double tp;
    NSString *tv = HLThird(h, &tp, &tl);
    NSArray *names = @[@"CPU", @"RAM", tl];
    _pcts[0] = HLNum(h[@"cpu"]); _pcts[1] = HLNum(h[@"ram"]); _pcts[2] = tp;
    NSArray *vals = @[[NSString stringWithFormat:@"%.0f%%", _pcts[0]], [NSString stringWithFormat:@"%.0f%%", _pcts[1]], tv];
    for (int i = 0; i < 3; i++) {
        _names[i].text = names[i]; _names[i].font = [HLTheme font:13 weight:500]; _names[i].textColor = st.sub;
        _vals[i].text = vals[i]; _vals[i].font = [HLTheme numFont:14 weight:600]; _vals[i].textColor = st.text;
        _tracks[i].backgroundColor = st.track;
        _fills[i].backgroundColor = _pcts[i] > 85 ? [HLTheme crit] : _pcts[i] > 70 ? [HLTheme warn] : st.fill;
    }
    _foot.font = [HLTheme font:12 weight:500]; _foot.textColor = st.sub;
    _foot.text = [NSString stringWithFormat:@"up %@  ·  %d/%d apps  ·  %@", HLUptime(HLNum(h[@"uptime_s"])),
                  (int)HLNum(h[@"apps_running"]), (int)HLNum(h[@"apps_total"]), HLStr(h[@"tailscale"])];
    if (animated) [UIView animateWithDuration:0.8 animations:^{ [self layoutSubviews]; }];
    else [self setNeedsLayout];
}
@end

void HLGlassChips(UIView *row, NSArray *chips, HLGlassStyle *st) {
    for (UIView *v in [row.subviews copy]) [v removeFromSuperview];
    CGFloat x = 0;
    for (NSDictionary *c in chips) {
        UIView *chip = [UIView new];
        chip.backgroundColor = st.bg;
        chip.layer.cornerRadius = 15;
        chip.layer.borderWidth = 1; chip.layer.borderColor = st.border.CGColor;
        UIView *d = [[UIView alloc] initWithFrame:CGRectMake(13, 14, 8, 8)];
        d.layer.cornerRadius = 4;
        d.backgroundColor = [HLTheme colorFor:[HLTheme stateFrom:HLStr(c[@"state"])]];
        [chip addSubview:d];
        CGFloat bx = 27;
        if (HLBattery(c)) {
            HLBatteryView *b = [HLBatteryView battery];
            b.ink = st.text;
            [b setInfo:HLBattery(c)];
            b.frame = CGRectMake(bx, 12, [HLBatteryView widthPlugged:b.plugged], 12);
            [chip addSubview:b];
            bx += b.frame.size.width + 6;
        }
        UILabel *l = [UILabel new];
        l.text = HLStr(c[@"label"]); l.font = [HLTheme font:13 weight:500]; l.textColor = st.text;
        CGSize s = [l sizeThatFits:CGSizeMake(400, 20)];
        l.frame = CGRectMake(bx, 0, s.width + 1, 36);
        [chip addSubview:l];
        chip.frame = CGRectMake(x, 0, bx + s.width + 14, 36);
        [row addSubview:chip];
        x += chip.frame.size.width + 8;
    }
}
