#import "HLViews.h"
#import <QuartzCore/QuartzCore.h>

#pragma mark - HLCountLabel

@implementation HLCountLabel {
    double _from, _to;
    CFTimeInterval _start;
    CADisplayLink *_link;
}
- (void)setValue:(double)v animated:(BOOL)animated {
    [_link invalidate]; _link = nil;
    if (!animated || fabs(v - _to) < 0.5) {
        _from = _to = v;
        [self show:v];
        return;
    }
    _from = _to; _to = v; _start = CACurrentMediaTime();
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    _link.frameInterval = 2;                      // 30 fps is plenty, saves the A5
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}
- (void)step:(CADisplayLink *)l {
    double t = MIN(1.0, (CACurrentMediaTime() - _start) / 0.7);
    double e = 1 - pow(1 - t, 3);                 // ease-out cubic
    [self show:_from + (_to - _from) * e];
    if (t >= 1) { [_link invalidate]; _link = nil; }
}
- (void)show:(double)v {
    self.text = [NSString stringWithFormat:@"%.0f%@", round(v), self.suffix ?: @""];
}
- (void)removeFromSuperview { [_link invalidate]; _link = nil; [super removeFromSuperview]; }
@end

#pragma mark - HLBatteryView

@implementation HLBatteryView {
    double _level;
}
+ (instancetype)battery {
    HLBatteryView *v = [[HLBatteryView alloc] initWithFrame:CGRectMake(0, 0, 25, 12)];
    v.opaque = NO; v.backgroundColor = [UIColor clearColor]; v.userInteractionEnabled = NO;
    v.contentMode = UIViewContentModeRedraw;
    return v;
}
+ (CGFloat)widthPlugged:(BOOL)plugged { return plugged ? 32 : 25; }
- (void)setInfo:(NSDictionary *)b {
    _level = MAX(0, MIN(100, HLNum(b[@"level"])));
    _plugged = [b[@"plugged"] boolValue];
    [self setNeedsDisplay];
}
- (void)drawRect:(CGRect)r {
    CGContextRef c = UIGraphicsGetCurrentContext();
    UIColor *ink = self.ink ?: [HLTheme text];
    UIColor *line = [ink colorWithAlphaComponent:0.4];
    [line setStroke];
    UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.5, 0.5, 21, 11) cornerRadius:3];
    body.lineWidth = 1; [body stroke];
    [line setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(22.5, 4, 1.8, 4) cornerRadius:0.9] fill];
    UIColor *fill = _level <= 10 ? [HLTheme crit] : _level <= 20 ? [HLTheme warn] : _plugged ? [HLTheme ok] : ink;
    [fill setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(2, 2, MAX(1, round(17 * _level / 100)), 8) cornerRadius:1.5] fill];
    if (_plugged) {
        CGContextMoveToPoint(c, 30.2, 0); CGContextAddLineToPoint(c, 26, 6.8); CGContextAddLineToPoint(c, 28.6, 6.8);
        CGContextAddLineToPoint(c, 27.6, 12); CGContextAddLineToPoint(c, 31.8, 5); CGContextAddLineToPoint(c, 29.2, 5);
        CGContextClosePath(c);
        CGContextSetFillColorWithColor(c, ink.CGColor);
        CGContextFillPath(c);
    }
}
@end

#pragma mark - HLDot

@implementation HLDot
+ (instancetype)dotWithColor:(UIColor *)c size:(CGFloat)s {
    HLDot *d = [[HLDot alloc] initWithFrame:CGRectMake(0, 0, s, s)];
    d.backgroundColor = c;
    d.layer.cornerRadius = s / 2;
    d.userInteractionEnabled = NO;
    return d;
}
@end

#pragma mark - HLBarRow

@implementation HLBarRow {
    UIView *_track, *_fill;
    double _pct;
    BOOL _na;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _name = [UILabel new];
        _value = [HLCountLabel new];
        _value.textAlignment = NSTextAlignmentRight;
        _track = [UIView new];
        _track.layer.cornerRadius = 4;
        _track.clipsToBounds = YES;
        _fill = [UIView new];
        _fill.layer.cornerRadius = 4;
        [_track addSubview:_fill];
        [self addSubview:_name]; [self addSubview:_track]; [self addSubview:_value];
        [self restyle];
    }
    return self;
}
- (void)restyle {
    _name.font = [HLTheme font:14 weight:500];
    _name.textColor = [HLTheme sub];
    _value.font = [HLTheme numFont:16 weight:600];
    _value.textColor = _na ? [HLTheme sub] : [HLTheme text];
    _track.backgroundColor = [HLTheme track];
    _fill.backgroundColor = _pct > 85 ? [HLTheme crit] : _pct > 70 ? [HLTheme warn] : [HLTheme accent];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _name.frame = CGRectMake(0, 0, 48, h);
    _value.frame = CGRectMake(w - 64, 0, 64, h);
    _track.frame = CGRectMake(54, (h - 8) / 2, w - 54 - 74, 8);
    _fill.frame = CGRectMake(0, 0, _na ? 0 : MAX(4, _track.bounds.size.width * MIN(100, _pct) / 100), 8);
}
- (void)setPercent:(double)pct display:(double)display suffix:(NSString *)suffix na:(BOOL)na animated:(BOOL)animated {
    _pct = pct; _na = na;
    _value.suffix = suffix;
    if (na) { [_value setValue:0 animated:NO]; _value.text = @"n/a"; }
    else [_value setValue:display animated:animated];
    [self restyle];
    if (animated) {
        [UIView animateWithDuration:0.8 delay:0 usingSpringWithDamping:1 initialSpringVelocity:0
                            options:UIViewAnimationOptionBeginFromCurrentState animations:^{ [self layoutSubviews]; }
                         completion:nil];
    } else [self setNeedsLayout];
}
@end

#pragma mark - HLCardView

@implementation HLCardView {
    UILabel *_title, *_subtitle, *_pillText, *_foot, *_battText;
    HLBatteryView *_batt;
    UIView *_pill;
    HLDot *_pillDot;
    HLBarRow *_cpu, *_ram, *_third;
    NSDictionary *_host;
    HLState _state;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.layer.cornerRadius = 22;
        self.layer.shadowOffset = CGSizeMake(0, 6);
        self.layer.shadowRadius = 14;
        _title = [UILabel new]; _subtitle = [UILabel new]; _foot = [UILabel new]; _battText = [UILabel new];
        _batt = [HLBatteryView battery]; _batt.hidden = _battText.hidden = YES;
        _pill = [UIView new]; _pill.layer.cornerRadius = 14;
        _pillDot = [HLDot dotWithColor:[HLTheme ok] size:8];
        _pillText = [UILabel new];
        [_pill addSubview:_pillDot]; [_pill addSubview:_pillText];
        _cpu = [HLBarRow new]; _ram = [HLBarRow new]; _third = [HLBarRow new];
        _cpu.name.text = @"CPU"; _ram.name.text = @"RAM";
        for (UIView *v in @[_title, _subtitle, _batt, _battText, _pill, _cpu, _ram, _third, _foot]) [self addSubview:v];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap)]];
        [self restyle];
    }
    return self;
}
- (void)tap {
    [UIView animateWithDuration:0.1 animations:^{ self.transform = CGAffineTransformMakeScale(0.97, 0.97); }
                     completion:^(BOOL d) {
        [UIView animateWithDuration:0.15 animations:^{ self.transform = CGAffineTransformIdentity; }];
        if (self.onTap) self.onTap(self.hostId);
    }];
}
- (void)restyle {
    self.backgroundColor = [HLTheme card];
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = [HLTheme dark] ? 0.35 : 0.07;
    self.layer.borderWidth = _state == HLStateOK || _state == HLStateUnknown ? 0 : 2;
    self.layer.borderColor = [[HLTheme colorFor:_state] colorWithAlphaComponent:[HLTheme dark] ? 0.55 : 0.45].CGColor;
    _title.font = [HLTheme font:23 weight:600]; _title.textColor = [HLTheme text];
    _subtitle.font = [HLTheme font:14 weight:400]; _subtitle.textColor = [HLTheme sub];
    _battText.font = _subtitle.font; _battText.textColor = [HLTheme sub];
    [_batt setNeedsDisplay];
    _foot.font = [HLTheme font:14 weight:500]; _foot.textColor = [HLTheme sub];
    _pill.backgroundColor = [HLTheme track];
    _pillText.font = [HLTheme font:14 weight:600];
    _pillText.textColor = _state == HLStateWarn ? [HLTheme warnText] : _state == HLStateCrit ? [HLTheme crit] : [HLTheme text];
    _pillDot.backgroundColor = [HLTheme colorFor:_state];
    [_cpu restyle]; [_ram restyle]; [_third restyle];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, p = 20;
    _title.frame = CGRectMake(p, 16, w - 2 * p - 150, 28);
    _subtitle.frame = CGRectMake(p, 44, w - 2 * p, 18);
    if (!_batt.hidden) {
        CGFloat sw = MIN([_subtitle sizeThatFits:CGSizeMake(w, 18)].width, w - 2 * p - 120), bw = [HLBatteryView widthPlugged:_batt.plugged];
        _subtitle.frame = CGRectMake(p, 44, sw + 1, 18);
        _batt.frame = CGRectMake(p + sw + 12, 47, bw, 12);
        _battText.frame = CGRectMake(p + sw + 12 + bw + 5, 44, 60, 18);
    }
    CGSize ps = [_pillText sizeThatFits:CGSizeMake(200, 20)];
    _pill.frame = CGRectMake(w - p - (ps.width + 34), 16, ps.width + 34, 28);
    _pillDot.frame = CGRectMake(12, 10, 8, 8);
    _pillText.frame = CGRectMake(26, 0, ps.width + 2, 28);
    CGFloat y = 76;
    for (HLBarRow *r in @[_cpu, _ram, _third]) { r.frame = CGRectMake(p, y, w - 2 * p, 30); y += 32; }
    _foot.frame = CGRectMake(p, h - 36, w - 2 * p, 20);
}
static NSString *uptime(double s) {
    return [NSString stringWithFormat:@"%dd %dh", (int)(s / 86400), (int)fmod(s, 86400) / 3600];
}
- (void)update:(NSDictionary *)h animated:(BOOL)animated {
    _host = h;
    BOOL reachable = [h[@"reachable"] boolValue];
    int crit = (int)HLNum(h[@"critical"]), warn = (int)HLNum(h[@"warnings"]);
    _state = [HLTheme stateFrom:HLStr(h[@"state"])];
    _title.text = HLStr(h[@"title"]);
    _subtitle.text = HLStr(h[@"subtitle"]);
    NSDictionary *b = [h[@"battery"] isKindOfClass:[NSDictionary class]] ? h[@"battery"] : nil;
    _batt.hidden = _battText.hidden = b == nil;
    if (b) { [_batt setInfo:b]; _battText.text = [NSString stringWithFormat:@"%.0f%%", HLNum(b[@"level"])]; }
    _pillText.text = !reachable ? @"Unreachable" : crit ? [NSString stringWithFormat:@"%d critical", crit]
                   : warn ? [NSString stringWithFormat:@"%d warning%@", warn, warn > 1 ? @"s" : @""] : @"Healthy";
    [_cpu setPercent:HLNum(h[@"cpu"]) display:HLNum(h[@"cpu"]) suffix:@"%" na:NO animated:animated];
    [_ram setPercent:HLNum(h[@"ram"]) display:HLNum(h[@"ram"]) suffix:@"%" na:NO animated:animated];
    if (h[@"temp_c"] && h[@"temp_c"] != [NSNull null]) {
        _third.name.text = @"Temp";
        [_third setPercent:HLNum(h[@"temp_c"]) display:HLNum(h[@"temp_c"]) * 9 / 5 + 32 suffix:@"°F" na:NO animated:animated];
    } else {
        _third.name.text = @"Disk";
        [_third setPercent:HLNum(h[@"disk"]) display:HLNum(h[@"disk"]) suffix:@"%" na:NO animated:animated];
    }
    _foot.text = [NSString stringWithFormat:@"up %@     %d/%d apps     %@", uptime(HLNum(h[@"uptime_s"])),
                  (int)HLNum(h[@"apps_running"]), (int)HLNum(h[@"apps_total"]), HLStr(h[@"tailscale"])];
    [self restyle];
    [self setNeedsLayout];
}
@end

#pragma mark - HLButton

@implementation HLButton
+ (instancetype)pill:(NSString *)title color:(UIColor *)c action:(void (^)(HLButton *))action {
    HLButton *b = [HLButton buttonWithType:UIButtonTypeCustom];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [b setTitleColor:[UIColor colorWithWhite:1 alpha:0.6] forState:UIControlStateHighlighted];
    b.titleLabel.font = [HLTheme font:16 weight:600];
    b.backgroundColor = c;
    b.layer.cornerRadius = 17;
    CGSize s = [b.titleLabel sizeThatFits:CGSizeMake(300, 34)];
    b.frame = CGRectMake(0, 0, s.width + 34, 34);
    b.action = action;
    [b addTarget:b action:@selector(fire) forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)fire { if (self.action) self.action(self); }
@end

#pragma mark - HLList

@implementation HLList {
    UIScrollView *_sv;
    CGFloat _w, _x;
    UIView *_group;
    NSMutableArray *_rows;
}
- (instancetype)initWithScrollView:(UIScrollView *)sv width:(CGFloat)w top:(CGFloat)top {
    if ((self = [super init])) {
        _sv = sv; _x = 40; _w = w - 80; _y = top;
        for (UIView *v in [sv.subviews copy]) if (![v isKindOfClass:[UIImageView class]]) [v removeFromSuperview];
        _rows = [NSMutableArray array];
    }
    return self;
}
- (void)title:(NSString *)t {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(_x, _y, _w - 120, 44)];
    l.text = t; l.font = [HLTheme font:36 weight:700]; l.textColor = [HLTheme text];
    [_sv addSubview:l];
    _y += 52;
}
- (void)closeGroup {
    if (!_group) return;
    CGFloat gy = 0;
    for (NSUInteger i = 0; i < _rows.count; i++) {
        UIView *r = _rows[i];
        r.frame = CGRectMake(0, gy, _w, r.frame.size.height);
        if (i + 1 < _rows.count) {
            UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(18, r.frame.size.height - 0.5, _w - 18, 0.5)];
            sep.backgroundColor = [HLTheme separator];
            [r addSubview:sep];
        }
        [_group addSubview:r];
        gy += r.frame.size.height;
    }
    _group.frame = CGRectMake(_x, _y, _w, gy);
    _y += gy;
    _group = nil;
    [_rows removeAllObjects];
}
- (void)section:(NSString *)t {
    [self closeGroup];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(_x + 16, _y + 18, _w - 32, 20)];
    l.text = [t uppercaseString]; l.font = [HLTheme font:13 weight:600]; l.textColor = [HLTheme sub];
    [_sv addSubview:l];
    _y += 44;
    _group = [UIView new];
    _group.backgroundColor = [HLTheme card];
    _group.layer.cornerRadius = 14;
    _group.clipsToBounds = YES;
    [_sv addSubview:_group];
}
- (UIView *)row:(NSString *)left right:(NSString *)right {
    return [self row:left right:right detail:nil dot:nil accessory:nil];
}
- (UIView *)row:(NSString *)left right:(NSString *)right detail:(NSString *)detail dot:(UIColor *)dot accessory:(UIView *)acc {
    NSAttributedString *r = right.length ? [[NSAttributedString alloc] initWithString:right attributes:@{
        NSFontAttributeName: [HLTheme font:16 weight:400], NSForegroundColorAttributeName: [HLTheme sub]}] : nil;
    return [self row:left rightAttributed:r detail:detail dot:dot accessory:acc];
}
- (UIView *)row:(NSString *)left rightAttributed:(NSAttributedString *)right detail:(NSString *)detail
            dot:(UIColor *)dot accessory:(UIView *)acc {
    if (!_group) [self section:@""];
    CGFloat lx = 18 + (dot ? 18 : 0), accW = acc ? acc.frame.size.width + 16 : 0;
    UIView *row = [UIView new];
    UILabel *l = [UILabel new];
    l.text = left; l.font = [HLTheme font:17 weight:400]; l.textColor = [HLTheme text];
    CGFloat rightW = 0;
    UILabel *r = nil;
    if (right.length) {
        r = [UILabel new];
        r.attributedText = right;
        r.textAlignment = NSTextAlignmentRight;
        r.lineBreakMode = NSLineBreakByTruncatingTail;
        rightW = MIN([r sizeThatFits:CGSizeMake(2000, 22)].width, _w * 0.6);
    }
    CGFloat leftW = _w - lx - 18 - rightW - accW - (r ? 12 : 0);
    l.frame = CGRectMake(lx, 13, leftW, 22);
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    [row addSubview:l];
    if (r) { r.frame = CGRectMake(_w - 18 - accW - rightW, 13, rightW, 22); [row addSubview:r]; }
    CGFloat h = 48;
    if (detail.length) {
        UILabel *d = [UILabel new];
        d.text = detail; d.font = [HLTheme font:14 weight:400]; d.textColor = [HLTheme sub]; d.numberOfLines = 0;
        CGSize ds = [d sizeThatFits:CGSizeMake(_w - lx - 18 - accW, 400)];
        d.frame = CGRectMake(lx, 37, _w - lx - 18 - accW, ds.height);
        [row addSubview:d];
        h = 37 + ds.height + 12;
    }
    if (dot) { HLDot *dv = [HLDot dotWithColor:dot size:9]; dv.center = CGPointMake(22, 24); [row addSubview:dv]; }
    if (acc) {
        acc.frame = CGRectMake(_w - 14 - acc.frame.size.width, (MAX(h, acc.frame.size.height + 14) - acc.frame.size.height) / 2,
                               acc.frame.size.width, acc.frame.size.height);
        h = MAX(h, acc.frame.size.height + 14);
        [row addSubview:acc];
    }
    row.frame = CGRectMake(0, 0, _w, h);
    [_rows addObject:row];
    return row;
}
- (void)custom:(UIView *)v {
    if (!_group) [self section:@""];
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _w, v.frame.size.height)];
    v.frame = CGRectMake(0, 0, _w, v.frame.size.height);
    [row addSubview:v];
    [_rows addObject:row];
}
- (CGFloat)width { return _w; }
- (void)note:(NSString *)t color:(UIColor *)c {
    [self closeGroup];
    UILabel *l = [UILabel new];
    l.text = t; l.font = [HLTheme font:15 weight:500]; l.textColor = c ?: [HLTheme sub]; l.numberOfLines = 0;
    CGSize s = [l sizeThatFits:CGSizeMake(_w - 32, 400)];
    l.frame = CGRectMake(_x + 16, _y + 8, _w - 32, s.height);
    [_sv addSubview:l];
    _y += s.height + 12;
}
- (void)finish {
    [self closeGroup];
    _sv.contentSize = CGSizeMake(_sv.bounds.size.width, _y + 40);
}
@end
