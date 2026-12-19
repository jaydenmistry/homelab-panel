// Bedside: a dim red clock on black for the bedroom. Nothing else unless something needs attention;
// the tab bar fades away when nobody is touching the panel.
#import "HLSkin.h"
#import "HLViews.h"

@interface HLSkinBedside : HLSkin
@end

@implementation HLSkinBedside {
    UILabel *_clock, *_ampm, *_date, *_problem, *_more;
    UIView *_batts;
    NSString *_shown;
}
- (BOOL)autoHideBar { return YES; }
- (UILabel *)label { UILabel *l = [UILabel new]; l.textAlignment = NSTextAlignmentCenter; [self addSubview:l]; return l; }
- (void)build {
    self.backdrop.backgroundColor = [UIColor blackColor];
    _clock = [self label]; _ampm = [self label]; _date = [self label]; _problem = [self label]; _more = [self label];
    _ampm.textAlignment = NSTextAlignmentLeft;
    _batts = [UIView new];
    [self addSubview:_batts];
    _problem.userInteractionEnabled = YES;
    [_problem addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapProblem)]];
    [self restyle];
}
- (void)restyle {
    _clock.font = [HLTheme font:210 weight:300];
    _clock.textColor = [HLTheme text];
    _ampm.font = [HLTheme font:34 weight:400];
    _ampm.textColor = [HLTheme sub];
    _date.font = [HLTheme font:24 weight:400];
    _date.textColor = [HLTheme sub];
    _problem.font = [HLTheme font:24 weight:500];
    _problem.textColor = [HLTheme warn];
    _more.font = [HLTheme font:17 weight:400];
    _more.textColor = [HLTheme sub];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    CGSize cs = [_clock sizeThatFits:CGSizeMake(W, 260)];
    CGFloat cy = 150;
    _clock.frame = CGRectMake((W - cs.width) / 2 - 22, cy, cs.width, 230);
    _ampm.frame = CGRectMake(CGRectGetMaxX(_clock.frame) + 8, cy + 148, 80, 40);
    _date.frame = CGRectMake(0, cy + 238, W, 32);
    _problem.frame = CGRectMake(60, cy + 330, W - 120, 32);
    _more.frame = CGRectMake(60, cy + 366, W - 120, 24);
    CGFloat bw = 0;
    for (UIView *v in _batts.subviews) bw = MAX(bw, CGRectGetMaxX(v.frame));
    _batts.frame = CGRectMake((W - bw) / 2, self.bounds.size.height - 44, bw, 20);
}
- (void)tick:(NSDate *)now {
    NSString *t = HLTimeString(now, @"h:mm");
    if ([t isEqualToString:_shown]) return;
    _shown = t;
    _clock.text = t;
    _ampm.text = HLTimeString(now, @"a");
    NSDictionary *w = self.state[@"weather"];
    _date.text = [w isKindOfClass:[NSDictionary class]]
        ? [NSString stringWithFormat:@"%@  ·  %.0f°F", HLTimeString(now, @"EEEE, MMMM d"), HLNum(w[@"temp_f"])]
        : HLTimeString(now, @"EEEE, MMMM d");
    [self setNeedsLayout];
}
- (void)update:(NSDictionary *)s animated:(BOOL)animated {
    [super update:s animated:animated];
    NSArray *p = HLProblems(s);
    _problem.text = p.count ? p[0] : @"";
    _more.text = p.count > 1 ? [NSString stringWithFormat:@"and %lu more", (unsigned long)p.count - 1] : @"";
    _problem.textColor = [s[@"critical"] boolValue] ? [HLTheme crit] : [HLTheme warn];
    // battery-powered devices along the bottom, very dim
    for (UIView *v in [_batts.subviews copy]) [v removeFromSuperview];
    CGFloat x = 0;
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *h in HLHosts(s)) if (HLBattery(h)) [items addObject:@[HLStr(h[@"title"]), HLBattery(h)]];
    for (NSDictionary *c in HLChips(s)) if (HLBattery(c)) [items addObject:@[HLStr(c[@"label"]), HLBattery(c)]];
    for (NSArray *it in items) {
        NSString *name = it[0];
        NSRange sp = [name rangeOfString:@" " options:NSBackwardsSearch];   // "iPad 100%" -> "iPad"
        if (sp.location != NSNotFound && [name hasSuffix:@"%"]) name = [name substringToIndex:sp.location];
        HLBatteryView *b = [HLBatteryView battery];
        [b setInfo:it[1]];
        UILabel *l = [UILabel new];
        l.text = [NSString stringWithFormat:@"%@ %.0f%%", name, HLNum(it[1][@"level"])];
        l.font = [HLTheme font:14 weight:400]; l.textColor = [HLTheme sub];
        CGSize ls = [l sizeThatFits:CGSizeMake(300, 20)];
        b.frame = CGRectMake(x, 4, [HLBatteryView widthPlugged:b.plugged], 12);
        l.frame = CGRectMake(x + b.frame.size.width + 6, 0, ls.width, 20);
        b.alpha = l.alpha = 0.7;
        [_batts addSubview:b]; [_batts addSubview:l];
        x = CGRectGetMaxX(l.frame) + 28;
    }
    _shown = nil;
    [self tick:[NSDate date]];
}
- (void)tapProblem {
    NSArray *al = self.state[@"alerts"];
    NSString *host = al.count ? HLStr(al[0][@"host"]) : @"";
    if (host.length && self.onHost) self.onHost(host);
}
@end
