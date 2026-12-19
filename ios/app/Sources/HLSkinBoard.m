// Departure board: a split-flap board. Hosts are departures ("ON TIME" / "DELAYED" / "CANCELLED"),
// the chips are services, and the alerts scroll past on an amber dot-matrix notice ticker.
//
// Each character cell is one layer showing a pre-drawn flap image. When a character changes, the cell
// spins through a few letters on its way: the old top half falls (rotating about the split line) and
// the new bottom half lands. Glyph images are drawn once per character/colour and shared by every cell.
#import "HLSkin.h"
#import "HLViews.h"
#import "HLDotFont.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const kWheel = @" ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.:-/%°+&'×<>";
static const CGFloat kStep = 0.07;          // seconds per flap

#pragma mark - glyph art

static UIFont *boardFont(CGFloat size) { return [HLTheme face:@"DINCondensed-Bold" size:size weight:700]; }

static UIImage *flapImage(unichar ch, CGSize sz, UIColor *color) {
    static NSMutableDictionary *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSString *key = [NSString stringWithFormat:@"%C|%.0fx%.0f|%@", ch, sz.width, sz.height, color.description];
    UIImage *img = cache[key];
    if (img) return img;
    img = HLImage(sz, NO, ^(CGContextRef c, CGSize s) {
        CGFloat h2 = s.height / 2;
        UIBezierPath *top = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, s.width, h2 - 0.5)
                                                  byRoundingCorners:UIRectCornerTopLeft | UIRectCornerTopRight cornerRadii:CGSizeMake(2.5, 2.5)];
        UIBezierPath *bot = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, h2 + 0.5, s.width, h2 - 0.5)
                                                  byRoundingCorners:UIRectCornerBottomLeft | UIRectCornerBottomRight cornerRadii:CGSizeMake(2.5, 2.5)];
        [HLHex(0x222224, 1) setFill]; [top fill];
        [HLHex(0x1A1A1C, 1) setFill]; [bot fill];
        if (ch != ' ') {
            UIFont *f = boardFont(s.height * 0.86);
            NSString *str = [NSString stringWithCharacters:&ch length:1];
            NSDictionary *a = @{NSFontAttributeName: f, NSForegroundColorAttributeName: color};
            CGSize ts = [str sizeWithAttributes:a];
            // DIN Condensed sits high in its line box; nudge it down to centre the caps
            [str drawAtPoint:CGPointMake((s.width - ts.width) / 2, (s.height - ts.height) / 2 + s.height * 0.09) withAttributes:a];
        }
        // the split line and its hinge pins
        [HLHex(0x050505, 1) setFill];
        CGContextFillRect(c, CGRectMake(0, h2 - 0.5, s.width, 1));
        [HLHex(0x3A3A3C, 1) setFill];
        CGContextFillRect(c, CGRectMake(0, h2 - 1.5, 1.5, 3));
        CGContextFillRect(c, CGRectMake(s.width - 1.5, h2 - 1.5, 1.5, 3));
    });
    cache[key] = img;
    return img;
}

#pragma mark - one cell

@interface HLFlapCell : CALayer
@property (nonatomic) unichar ch;
@property (nonatomic, strong) UIColor *color;
- (void)show:(unichar)ch color:(UIColor *)color animated:(BOOL)animated delay:(CFTimeInterval)delay;
@end

@implementation HLFlapCell {
    CALayer *_top, *_bottom;
    NSInteger _gen;              // bumps when a new target arrives, so an old spin stops
    unichar _target;
    UIColor *_targetColor;
}
- (instancetype)init {
    if ((self = [super init])) {
        _ch = _target = ' ';
        _color = _targetColor = [UIColor whiteColor];
        _top = [CALayer layer]; _bottom = [CALayer layer];
        _top.contentsRect = CGRectMake(0, 0, 1, 0.5);
        _bottom.contentsRect = CGRectMake(0, 0.5, 1, 0.5);
        for (CALayer *l in @[_top, _bottom]) { l.actions = @{@"contents": [NSNull null]}; [self addSublayer:l]; }
        CATransform3D p = CATransform3DIdentity; p.m34 = -1.0 / 400;
        self.sublayerTransform = p;
        self.actions = @{@"sublayers": [NSNull null]};
    }
    return self;
}
- (void)layoutSublayers {
    CGSize s = self.bounds.size;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _top.frame = CGRectMake(0, 0, s.width, s.height / 2);
    _bottom.frame = CGRectMake(0, s.height / 2, s.width, s.height / 2);
    if (!_top.contents) [self setImage:flapImage(_ch, s, _color)];
    [CATransaction commit];
}
- (void)setImage:(UIImage *)img { _top.contents = _bottom.contents = (id)img.CGImage; }
- (void)show:(unichar)ch color:(UIColor *)color animated:(BOOL)animated delay:(CFTimeInterval)delay {
    if (ch == _target && [color isEqual:_targetColor]) return;   // already showing it, or spinning toward it
    _target = ch; _targetColor = color;
    _gen++;
    NSInteger gen = _gen;
    CGSize s = self.bounds.size;
    if (!animated || s.width < 1) {
        _ch = ch; _color = color;
        [CATransaction begin]; [CATransaction setDisableActions:YES];
        [self setImage:flapImage(ch, s, color)];
        [CATransaction commit];
        return;
    }
    // spin through the letters just before the target on the wheel (at most 4 flaps)
    NSMutableArray *path = [NSMutableArray array];
    NSInteger from = [kWheel rangeOfString:[NSString stringWithCharacters:&_ch length:1]].location;
    NSInteger to = [kWheel rangeOfString:[NSString stringWithCharacters:&ch length:1]].location;
    if (from != NSNotFound && to != NSNotFound && from != to) {
        NSInteger n = ((to - from) + (NSInteger)kWheel.length) % (NSInteger)kWheel.length;
        for (NSInteger k = MAX(1, n - 3); k < n; k++) [path addObject:@([kWheel characterAtIndex:(from + k) % kWheel.length])];
    }
    [path addObject:@(ch)];
    UIColor *old = _color;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self flipThrough:path index:0 gen:gen oldColor:old newColor:color];
    });
}
- (void)flipThrough:(NSArray *)path index:(NSUInteger)i gen:(NSInteger)gen oldColor:(UIColor *)oc newColor:(UIColor *)nc {
    if (gen != _gen || i >= path.count) return;
    unichar next = [path[i] unsignedShortValue];
    BOOL last = i + 1 == path.count;
    CGSize s = self.bounds.size;
    UIImage *oldImg = flapImage(_ch, s, oc), *newImg = flapImage(next, s, last ? nc : oc);
    _ch = next;
    if (last) _color = nc;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    // the top half now shows the new letter; a flap with the old top half falls over it
    _top.contents = (id)newImg.CGImage;
    CALayer *fall = [CALayer layer];
    fall.contents = (id)oldImg.CGImage;
    fall.contentsRect = CGRectMake(0, 0, 1, 0.5);
    fall.anchorPoint = CGPointMake(0.5, 1);
    fall.frame = CGRectMake(0, 0, s.width, s.height / 2);
    fall.doubleSided = NO;
    [self addSublayer:fall];
    // ...and the new bottom half lands over the old one
    CALayer *land = [CALayer layer];
    land.contents = (id)newImg.CGImage;
    land.contentsRect = CGRectMake(0, 0.5, 1, 0.5);
    land.anchorPoint = CGPointMake(0.5, 0);
    land.frame = CGRectMake(0, s.height / 2, s.width, s.height / 2);
    land.transform = CATransform3DMakeRotation(M_PI_2, 1, 0, 0);
    [self addSublayer:land];
    [CATransaction commit];

    [CATransaction begin];
    [CATransaction setCompletionBlock:^{
        [CATransaction begin]; [CATransaction setDisableActions:YES];
        self->_bottom.contents = (id)newImg.CGImage;
        [fall removeFromSuperlayer]; [land removeFromSuperlayer];
        [CATransaction commit];
        [self flipThrough:path index:i + 1 gen:gen oldColor:oc newColor:nc];
    }];
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.x"];
    a.fromValue = @0; a.toValue = @(-M_PI_2); a.duration = kStep / 2;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
    a.fillMode = kCAFillModeForwards; a.removedOnCompletion = NO;
    [fall addAnimation:a forKey:@"fall"];
    CABasicAnimation *b = [CABasicAnimation animationWithKeyPath:@"transform.rotation.x"];
    b.fromValue = @(M_PI_2); b.toValue = @0; b.duration = kStep / 2;
    b.beginTime = CACurrentMediaTime() + kStep / 2;
    b.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    b.fillMode = kCAFillModeBoth; b.removedOnCompletion = NO;
    [land addAnimation:b forKey:@"land"];
    [CATransaction commit];
}
@end

#pragma mark - a run of cells

@interface HLFlapRow : NSObject
@property (nonatomic, readonly) NSArray<HLFlapCell *> *cells;
@property (nonatomic) CGRect frame;
+ (instancetype)rowIn:(CALayer *)parent at:(CGPoint)p count:(NSUInteger)n cell:(CGSize)cell gap:(CGFloat)gap;
- (void)setText:(NSString *)t color:(UIColor *)c align:(NSTextAlignment)align animated:(BOOL)animated delay:(CFTimeInterval)d;
@end

@implementation HLFlapRow
+ (instancetype)rowIn:(CALayer *)parent at:(CGPoint)p count:(NSUInteger)n cell:(CGSize)cell gap:(CGFloat)gap {
    HLFlapRow *r = [HLFlapRow new];
    NSMutableArray *cells = [NSMutableArray array];
    for (NSUInteger i = 0; i < n; i++) {
        HLFlapCell *c = [HLFlapCell layer];
        c.frame = CGRectMake(p.x + i * (cell.width + gap), p.y, cell.width, cell.height);
        [parent addSublayer:c];
        [cells addObject:c];
    }
    r->_cells = cells;
    r.frame = CGRectMake(p.x, p.y, n * (cell.width + gap) - gap, cell.height);
    return r;
}
- (void)setText:(NSString *)t color:(UIColor *)c align:(NSTextAlignment)align animated:(BOOL)animated delay:(CFTimeInterval)d {
    t = [t uppercaseString];
    NSUInteger n = _cells.count;
    if (t.length > n) t = [t substringToIndex:n];
    NSUInteger pad = align == NSTextAlignmentRight ? n - t.length : 0;
    for (NSUInteger i = 0; i < n; i++) {
        unichar ch = (i >= pad && i - pad < t.length) ? [t characterAtIndex:i - pad] : ' ';
        if ([kWheel rangeOfString:[NSString stringWithCharacters:&ch length:1]].location == NSNotFound) ch = ' ';
        [_cells[i] show:ch color:c animated:animated delay:d + i * 0.025];
    }
}
@end

#pragma mark - the board

@interface HLSkinBoard : HLSkin
@end

@implementation HLSkinBoard {
    UILabel *_title, *_sub, *_foot;
    NSArray *_hostRows;          // per host: @[plat, dest, via, cpu, ram, third, remarks]
    NSArray *_svcRows;           // per service: @[name, status]
    HLFlapRow *_hh, *_mm, *_ss;
    CALayer *_board, *_tickerClip, *_ticker;
    NSString *_tickerText;
    NSMutableArray *_battLayers;   // HLBatteryViews
    NSArray *_hostIds;
    BOOL _shown;
}

static const CGFloat kX = 28, kRowY = 150, kRowH = 48, kSvcY = 400;
static const CGFloat kCW = 17, kCG = 2, kColGap = 16;
static const NSUInteger kHostCols[] = {2, 10, 10, 4, 4, 5, 10};
static const NSUInteger kSvcCols[] = {12, 9};

- (UILabel *)label:(CGFloat)size color:(UIColor *)c {
    UILabel *l = [UILabel new];
    l.font = boardFont(size); l.textColor = c;
    [self addSubview:l];
    return l;
}
- (CGFloat)colX:(const NSUInteger *)cols index:(NSUInteger)k start:(CGFloat)x {
    for (NSUInteger i = 0; i < k; i++) x += cols[i] * (kCW + kCG) - kCG + kColGap;
    return x;
}
- (void)build {
    UIColor *yellow = HLHex(0xFFCC00, 1), *gray = HLHex(0xA9A79F, 1);
    self.backdrop.backgroundColor = HLHex(0x0B0B0C, 1);
    CAGradientLayer *g = [CAGradientLayer layer];
    g.frame = self.backdrop.bounds;
    g.colors = @[(id)HLHex(0x151516, 1).CGColor, (id)HLHex(0x0A0A0B, 1).CGColor];
    [self.backdrop.layer addSublayer:g];
    _board = [CALayer layer];
    _board.frame = self.bounds;
    [self.layer addSublayer:_board];

    _title = [self label:46 color:yellow];
    _title.text = @"DEPARTURES";
    _title.frame = CGRectMake(kX, 18, 400, 50);
    _sub = [self label:20 color:gray];
    _sub.frame = CGRectMake(kX, 68, 640, 24);
    _foot = [self label:18 color:gray];
    _foot.frame = CGRectMake(kX, 640, 968, 24);

    // clock: HH:MM in big flaps, seconds in small ones
    CGSize big = CGSizeMake(42, 62), small = CGSizeMake(26, 38);
    CGFloat right = self.bounds.size.width - kX;
    CGFloat sx = right - 2 * small.width - 3;
    _ss = [HLFlapRow rowIn:_board at:CGPointMake(sx, 18 + big.height - small.height) count:2 cell:small gap:3];
    CGFloat mx = sx - 14 - 2 * big.width - 3;
    _mm = [HLFlapRow rowIn:_board at:CGPointMake(mx, 18) count:2 cell:big gap:3];
    CGFloat hx = mx - 22 - 2 * big.width - 3;
    _hh = [HLFlapRow rowIn:_board at:CGPointMake(hx, 18) count:2 cell:big gap:3];
    UILabel *colon = [self label:52 color:yellow];
    colon.text = @":"; colon.textAlignment = NSTextAlignmentCenter;
    colon.frame = CGRectMake(hx + 2 * big.width + 3, 22, 22, 62);

    [self rule:108];
    // host table
    NSArray *heads = @[@"PL", @"DESTINATION", @"VIA", @"CPU", @"RAM", @"TEMP/DISK", @"REMARKS"];
    for (NSUInteger k = 0; k < heads.count; k++) {
        UILabel *h = [self label:16 color:yellow];
        h.text = heads[k];
        h.frame = CGRectMake([self colX:kHostCols index:k start:kX], 118, 200, 20);
    }
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger r = 0; r < 4; r++) {
        NSMutableArray *cols = [NSMutableArray array];
        for (NSUInteger k = 0; k < 7; k++)
            [cols addObject:[HLFlapRow rowIn:_board at:CGPointMake([self colX:kHostCols index:k start:kX], kRowY + r * kRowH)
                                       count:kHostCols[k] cell:CGSizeMake(kCW, 34) gap:kCG]];
        [rows addObject:cols];
    }
    _hostRows = rows;

    [self rule:kSvcY - 34];
    CGFloat colW = [self colX:kSvcCols index:2 start:0] - kColGap;
    for (int side = 0; side < 2; side++) {
        UILabel *a = [self label:16 color:yellow], *b = [self label:16 color:yellow];
        CGFloat x0 = kX + side * (colW + 60);
        a.text = @"SERVICE"; b.text = @"STATUS";
        a.frame = CGRectMake(x0, kSvcY - 26, 200, 20);
        b.frame = CGRectMake([self colX:kSvcCols index:1 start:x0], kSvcY - 26, 200, 20);
    }
    NSMutableArray *svcs = [NSMutableArray array];
    for (NSUInteger i = 0; i < 6; i++) {
        CGFloat x0 = kX + (i / 3) * (colW + 60), y = kSvcY + (i % 3) * kRowH;
        [svcs addObject:@[[HLFlapRow rowIn:_board at:CGPointMake(x0, y) count:kSvcCols[0] cell:CGSizeMake(kCW, 34) gap:kCG],
                          [HLFlapRow rowIn:_board at:CGPointMake([self colX:kSvcCols index:1 start:x0], y) count:kSvcCols[1]
                                       cell:CGSizeMake(kCW, 34) gap:kCG]]];
    }
    _svcRows = svcs;

    // notice ticker: amber dot matrix behind a little "NOTICE" plate
    CGFloat ty = 562, th = 7 * 5 + 16;
    CALayer *panel = [CALayer layer];
    panel.frame = CGRectMake(kX, ty, self.bounds.size.width - 2 * kX, th);
    panel.backgroundColor = HLHex(0x070605, 1).CGColor;
    panel.cornerRadius = 4;
    panel.borderColor = HLHex(0x2A2A2C, 1).CGColor; panel.borderWidth = 1;
    [_board addSublayer:panel];
    UILabel *plate = [self label:18 color:HLHex(0x0B0B0C, 1)];
    plate.text = @"NOTICE"; plate.textAlignment = NSTextAlignmentCenter;
    plate.backgroundColor = yellow;
    plate.frame = CGRectMake(kX + 8, ty + 12, 84, th - 24);
    _tickerClip = [CALayer layer];
    _tickerClip.frame = CGRectMake(kX + 104, ty + 8, panel.frame.size.width - 112, 7 * 5);
    _tickerClip.masksToBounds = YES;
    // unlit dots across the whole window, like a real LED sign
    UIImage *off = HLImage(CGSizeMake(_tickerClip.bounds.size.width, 35), NO, ^(CGContextRef c, CGSize s) {
        [HLHex(0x2A1B06, 1) setFill];
        for (CGFloat x = 0; x < s.width; x += 5) for (CGFloat y = 0; y < 35; y += 5) CGContextFillEllipseInRect(c, CGRectMake(x + 0.5, y + 0.5, 4, 4));
    });
    CALayer *offL = HLImageLayer(off, _tickerClip.bounds);
    [_tickerClip addSublayer:offL];
    _ticker = [CALayer layer];
    [_tickerClip addSublayer:_ticker];
    [_board addSublayer:_tickerClip];

    _battLayers = [NSMutableArray array];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap:)]];
}
- (void)rule:(CGFloat)y {
    CALayer *l = [CALayer layer];
    l.frame = CGRectMake(kX, y, self.bounds.size.width - 2 * kX, 1);
    l.backgroundColor = HLHex(0x2C2C2E, 1).CGColor;
    [_board addSublayer:l];
}

- (void)tick:(NSDate *)now {
    BOOL anim = self.running && _shown;
    UIColor *w = HLHex(0xF2F1EC, 1);
    [_hh setText:HLTimeString(now, @"HH") color:w align:NSTextAlignmentRight animated:anim delay:0];
    [_mm setText:HLTimeString(now, @"mm") color:w align:NSTextAlignmentRight animated:anim delay:0];
    [_ss setText:HLTimeString(now, @"ss") color:HLHex(0xFFCC00, 1) align:NSTextAlignmentRight animated:anim delay:0];
    NSDictionary *wx = self.state[@"weather"];
    NSString *d = [HLTimeString(now, @"EEEE d MMMM") uppercaseString];
    if ([wx isKindOfClass:[NSDictionary class]])
        d = [NSString stringWithFormat:@"%@   ·   %.0f°F %@   ·   %@", d, HLNum(wx[@"temp_f"]), [HLStr(wx[@"text"]) uppercaseString],
             [HLStr(wx[@"place"]) uppercaseString]];
    if (![_sub.text isEqualToString:d]) _sub.text = d;
}

static NSString *via(NSDictionary *h) {
    NSString *s = [[HLStr(h[@"subtitle"]) componentsSeparatedByString:@" · "] firstObject];
    s = [s uppercaseString];
    if (s.length > 10) s = [[s componentsSeparatedByString:@" "] lastObject];
    return s;
}
static NSString *pct(double v) { return [NSString stringWithFormat:@"%.0f%%", v]; }

- (void)update:(NSDictionary *)s animated:(BOOL)animated {
    [super update:s animated:animated];
    BOOL anim = self.running;
    UIColor *w = HLHex(0xF2F1EC, 1), *amber = HLHex(0xFFB020, 1), *red = HLHex(0xFF4A3D, 1), *green = HLHex(0x7BE38E, 1);
    NSArray *hosts = HLHosts(s);
    NSMutableArray *ids = [NSMutableArray array];
    for (UIView *b in _battLayers) [b removeFromSuperview];
    [_battLayers removeAllObjects];
    for (NSUInteger r = 0; r < 4; r++) {
        NSArray *cols = _hostRows[r];
        NSDictionary *h = r < hosts.count ? hosts[r] : nil;
        [ids addObject:h ? HLStr(h[@"id"]) : @""];
        NSString *remark = @""; UIColor *rc = w;
        if (h) {
            HLState st = HLHostState(h);
            if (![h[@"reachable"] boolValue]) { remark = @"CANCELLED"; rc = red; }
            else if (st == HLStateCrit) { remark = @"DISRUPTED"; rc = red; }
            else if (st == HLStateWarn) { remark = [NSString stringWithFormat:@"DELAYED %d", (int)HLNum(h[@"warnings"])]; rc = amber; }
            else { remark = @"ON TIME"; rc = green; }
        }
        NSString *third = h ? HLThird(h, NULL, NULL) : @"";
        NSArray *vals = h ? @[[NSString stringWithFormat:@"%lu", (unsigned long)r + 1], HLStr(h[@"title"]), via(h),
                              pct(HLNum(h[@"cpu"])), pct(HLNum(h[@"ram"])), third, remark]
                          : @[@"", @"", @"", @"", @"", @"", @""];
        for (NSUInteger k = 0; k < 7; k++) {
            BOOL num = k == 0 || (k >= 3 && k <= 5);
            [cols[k] setText:vals[k] color:k == 6 ? rc : (k == 0 ? HLHex(0xFFCC00, 1) : w)
                       align:num ? NSTextAlignmentRight : NSTextAlignmentLeft animated:anim delay:k * 0.06 + r * 0.05];
        }
        if (h && HLBattery(h)) [self addBattery:HLBattery(h) at:CGPointMake(CGRectGetMaxX([cols[6] frame]) + 8, kRowY + r * kRowH + 11)];
    }
    _hostIds = ids;
    NSArray *chips = HLChips(s);
    for (NSUInteger i = 0; i < _svcRows.count; i++) {
        NSDictionary *c = i < chips.count ? chips[i] : nil;
        NSString *label = c ? [[HLStr(c[@"label"]) componentsSeparatedByString:@" · "] firstObject] : @"";
        if (c && HLBattery(c)) {   // "iPad 100%": the percentage goes in the status column
            NSRange sp = [label rangeOfString:@" " options:NSBackwardsSearch];
            if (sp.location != NSNotFound && [label hasSuffix:@"%"]) label = [label substringToIndex:sp.location];
        }
        HLState st = c ? [HLTheme stateFrom:HLStr(c[@"state"])] : HLStateUnknown;
        NSString *status = !c ? @"" : st == HLStateOK ? @"ON TIME" : st == HLStateWarn ? @"DELAYED" : st == HLStateCrit ? @"CANCELLED" : @"NO INFO";
        UIColor *sc = st == HLStateOK ? green : st == HLStateWarn ? amber : st == HLStateCrit ? red : w;
        if (c && HLBattery(c) && st == HLStateOK) status = pct(HLNum(HLBattery(c)[@"level"]));
        [_svcRows[i][0] setText:label color:w align:NSTextAlignmentLeft animated:anim delay:0.4 + i * 0.05];
        [_svcRows[i][1] setText:status color:sc align:NSTextAlignmentLeft animated:anim delay:0.5 + i * 0.05];
        if (c && HLBattery(c)) {
            HLFlapRow *nameRow = _svcRows[i][0];
            [self addBattery:HLBattery(c) at:CGPointMake(nameRow.frame.origin.x + (label.length + 1) * (kCW + kCG), nameRow.frame.origin.y + 11)];
        }
    }
    NSArray *p = HLProblems(s);
    NSString *notice = p.count ? [@"SERVICE NOTICE:  " stringByAppendingString:[[p componentsJoinedByString:@"   +++   "] uppercaseString]]
                               : @"GOOD SERVICE ON ALL LINES   +++   HAVE A PLEASANT DAY";
    [self setTicker:notice];
    _foot.text = [[NSString stringWithFormat:@"%@   ·   BOARD UPDATED %@", HLStr(s[@"summary"][@"line"]),
                   HLClock(HLStr(s[@"generated_at"]))] uppercaseString];
    _shown = YES;
}
- (void)addBattery:(NSDictionary *)b at:(CGPoint)p {
    HLBatteryView *v = [HLBatteryView battery];
    [v setInfo:b];
    v.frame = CGRectMake(p.x, p.y, [HLBatteryView widthPlugged:v.plugged], 12);
    v.tintColor = nil;
    [self addSubview:v];
    [_battLayers addObject:v];
}
- (void)setTicker:(NSString *)text {
    if ([text isEqualToString:_tickerText]) return;
    _tickerText = text;
    UIImage *img = [HLDotFont image:text pitch:5 dot:4 shape:HLDotRound on:HLHex(0xFFB000, 1) off:nil];
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _ticker.contents = (id)img.CGImage;
    _ticker.anchorPoint = CGPointZero;
    _ticker.frame = CGRectMake(0, 0, img.size.width, img.size.height);
    [CATransaction commit];
    [self runningChanged];
}
- (void)runningChanged {
    [_ticker removeAllAnimations];
    CGFloat w = _ticker.bounds.size.width, win = _tickerClip.bounds.size.width;
    if (!self.running || w < 1) { _ticker.position = CGPointMake(12, 0); return; }
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.x"];
    a.fromValue = @(win); a.toValue = @(-w);
    a.duration = (w + win) / 70.0;          // 70 px/s
    a.repeatCount = HUGE_VALF;
    [_ticker addAnimation:a forKey:@"scroll"];
}
- (void)tap:(UITapGestureRecognizer *)g {
    CGPoint p = [g locationInView:self];
    for (NSUInteger r = 0; r < _hostIds.count; r++) {
        CGRect row = CGRectMake(0, kRowY + r * kRowH - 5, self.bounds.size.width, kRowH);
        if (CGRectContainsPoint(row, p) && [_hostIds[r] length] && self.onHost) { self.onHost(_hostIds[r]); return; }
    }
}
@end
