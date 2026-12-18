#import "HLRootVC.h"
#import "HLAppDelegate.h"
#import "HLStore.h"
#import "HLTheme.h"
#import "HLViews.h"
#import <QuartzCore/QuartzCore.h>

typedef NS_ENUM(NSInteger, HLSheet) { HLSheetNone, HLSheetHost, HLSheetAlerts, HLSheetActions, HLSheetSettings };

static const CGFloat kBarH = 64;

@implementation HLRootVC {
    CAGradientLayer *_gradient;
    UIScrollView *_overview;
    UILabel *_clock, *_date, *_weather, *_sumTitle, *_sumLine, *_sumMore, *_pullLabel, *_offline;
    UIActivityIndicatorView *_spinner;
    NSMutableArray<HLCardView *> *_cards;
    UIView *_chips;
    BOOL _refreshing;

    UIVisualEffectView *_bar;
    NSMutableArray<UIButton *> *_tabs;
    UILabel *_badge;

    UIView *_sheet;               // container that slides up
    UIScrollView *_sheetScroll;
    HLSheet _sheetKind;
    NSString *_hostId;
    UIView *_hostDots;

    UIView *_takeover;
    UILabel *_toTitle, *_toSince, *_toList;
    NSMutableSet *_acked, *_lastCrit;
    NSTimeInterval _lastChime;

    NSDictionary *_actions;
    NSMutableDictionary *_pending;   // action key -> result dict
    NSTimer *_sheetTimer;
    NSString *_lastMinute;
    BOOL _firstRender;
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }

- (void)viewDidLoad {
    [super viewDidLoad];
    _cards = [NSMutableArray array];
    _tabs = [NSMutableArray array];
    _acked = [NSMutableSet set];
    _lastCrit = [NSMutableSet set];
    _pending = [NSMutableDictionary dictionary];
    _firstRender = YES;
    [self buildOverview];
    [self buildBar];
    [self buildSheet];
    [self buildTakeover];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(stateChanged)
                                                 name:HLStateChanged object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(connectionChanged)
                                                 name:HLConnectionChanged object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(openPath:) name:@"HLOpen" object:nil];
    [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(tick) userInfo:nil repeats:YES];
    [NSTimer scheduledTimerWithTimeInterval:10 target:self selector:@selector(idleCheck) userInfo:nil repeats:YES];
    [NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(remindCheck) userInfo:nil repeats:YES];
    [self tick];
    [self restyle];
}

#pragma mark - building

- (UILabel *)label:(UIView *)parent {
    UILabel *l = [UILabel new];
    [parent addSubview:l];
    return l;
}

- (void)buildOverview {
    _gradient = [CAGradientLayer layer];
    _gradient.startPoint = CGPointMake(0, 0);
    _gradient.endPoint = CGPointMake(1, 1);
    [self.view.layer addSublayer:_gradient];

    _overview = [UIScrollView new];
    _overview.alwaysBounceVertical = YES;
    _overview.showsVerticalScrollIndicator = NO;
    _overview.delegate = self;
    [self.view addSubview:_overview];

    _pullLabel = [self label:_overview];
    _pullLabel.textAlignment = NSTextAlignmentCenter;
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    [_overview addSubview:_spinner];

    _clock = [self label:_overview];
    _date = [self label:_overview];
    _weather = [self label:_overview];
    _sumTitle = [self label:_overview];
    _sumLine = [self label:_overview];
    _sumMore = [self label:_overview];
    for (UILabel *l in @[_sumTitle, _sumLine, _sumMore]) l.textAlignment = NSTextAlignmentRight;
    _sumMore.numberOfLines = 2;

    __weak HLRootVC *weak = self;
    for (int i = 0; i < 4; i++) {
        HLCardView *c = [HLCardView new];
        c.onTap = ^(NSString *hid) { [weak openHost:hid]; };
        [_overview addSubview:c];
        [_cards addObject:c];
    }
    _chips = [UIView new];
    [_overview addSubview:_chips];

    _offline = [self label:self.view];
    _offline.textAlignment = NSTextAlignmentCenter;
    _offline.hidden = YES;
}

- (void)buildBar {
    _bar = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleExtraLight]];
    [self.view addSubview:_bar];
    NSArray *titles = @[@"Overview", @"Alerts", @"Actions", @"Settings"];
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.tag = i;
        [b addTarget:self action:@selector(tabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_bar.contentView addSubview:b];
        [_tabs addObject:b];
    }
    _badge = [UILabel new];
    _badge.textAlignment = NSTextAlignmentCenter;
    _badge.textColor = [UIColor whiteColor];
    _badge.layer.cornerRadius = 11;
    _badge.clipsToBounds = YES;
    [_bar.contentView addSubview:_badge];
}

- (void)buildSheet {
    _sheet = [UIView new];
    _sheet.hidden = YES;
    [self.view insertSubview:_sheet belowSubview:_bar];
    _sheetScroll = [UIScrollView new];
    _sheetScroll.alwaysBounceVertical = YES;
    _sheetScroll.delegate = self;
    [_sheet addSubview:_sheetScroll];
    UISwipeGestureRecognizer *l = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipeHost:)];
    l.direction = UISwipeGestureRecognizerDirectionLeft;
    UISwipeGestureRecognizer *r = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipeHost:)];
    r.direction = UISwipeGestureRecognizerDirectionRight;
    [_sheet addGestureRecognizer:l];
    [_sheet addGestureRecognizer:r];
}

- (void)buildTakeover {
    _takeover = [UIView new];
    _takeover.backgroundColor = [UIColor colorWithRed:0.78 green:0.16 blue:0.16 alpha:1];
    _takeover.hidden = YES;
    [self.view addSubview:_takeover];
    _toTitle = [self label:_takeover];
    _toTitle.textColor = [UIColor whiteColor];
    _toSince = [self label:_takeover];
    _toSince.textColor = [UIColor colorWithWhite:1 alpha:0.8];
    _toList = [self label:_takeover];
    _toList.textColor = [UIColor whiteColor];
    _toList.numberOfLines = 0;
    __weak HLRootVC *weak = self;
    HLButton *ack = [HLButton pill:@"Acknowledge" color:[UIColor whiteColor] action:^(HLButton *b) { [weak acknowledge]; }];
    [ack setTitleColor:[UIColor colorWithRed:0.78 green:0.16 blue:0.16 alpha:1] forState:UIControlStateNormal];
    ack.titleLabel.font = [HLTheme font:20 weight:600];
    ack.frame = CGRectMake(0, 0, 190, 52);
    ack.layer.cornerRadius = 26;
    ack.tag = 99;
    [_takeover addSubview:ack];
}

#pragma mark - layout + style

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat W = b.size.width, H = b.size.height, p = 32;
    _gradient.frame = b;
    _overview.frame = CGRectMake(0, 0, W, H - kBarH);
    _overview.contentSize = CGSizeMake(W, H - kBarH + 1);
    _pullLabel.frame = CGRectMake(0, -44, W, 24);
    _spinner.center = CGPointMake(W / 2, -30);

    _clock.frame = CGRectMake(p, 14, 520, 92);
    _date.frame = CGRectMake(p + 2, 104, 420, 22);
    _weather.frame = CGRectMake(p + 2, 128, 420, 22);
    _sumTitle.frame = CGRectMake(W - p - 560, 30, 560, 30);
    _sumLine.frame = CGRectMake(W - p - 560, 66, 560, 20);
    _sumMore.frame = CGRectMake(W - p - 560, 88, 560, 40);

    CGFloat gap = 18, cw = (W - 2 * p - gap) / 2, ch = 218, top = 162;
    for (NSUInteger i = 0; i < _cards.count; i++) {
        _cards[i].frame = CGRectMake(p + (i % 2) * (cw + gap), top + (i / 2) * (ch + gap), cw, ch);
    }
    _chips.frame = CGRectMake(p, top + 2 * (ch + gap), W - 2 * p, 40);
    [self layoutChips];

    _bar.frame = CGRectMake(0, H - kBarH, W, kBarH);
    CGFloat tw = 160, tx = (W - tw * _tabs.count) / 2;
    for (UIButton *t in _tabs) t.frame = CGRectMake(tx + t.tag * tw, 0, tw, kBarH);
    _offline.frame = CGRectMake(0, H - kBarH - 26, W, 20);

    _sheet.frame = CGRectMake(0, 0, W, H - kBarH);
    _sheetScroll.frame = _sheet.bounds;

    _takeover.frame = b;
    _toTitle.frame = CGRectMake(64, 80, W - 128, 56);
    _toSince.frame = CGRectMake(66, 140, W - 128, 24);
    CGSize ls = [_toList sizeThatFits:CGSizeMake(W - 140, H)];
    _toList.frame = CGRectMake(70, 190, W - 140, ls.height);
    [_takeover viewWithTag:99].frame = CGRectMake(64, H - 64 - 52, 190, 52);
    [self layoutBadge];
}

- (void)layoutBadge {
    UIButton *alerts = _tabs[1];
    CGSize ts = [alerts.titleLabel sizeThatFits:CGSizeMake(200, 30)];
    CGSize bs = [_badge sizeThatFits:CGSizeMake(60, 22)];
    CGFloat bw = MAX(22, bs.width + 12);
    _badge.frame = CGRectMake(CGRectGetMidX(alerts.frame) + ts.width / 2 + 6, (kBarH - 22) / 2, bw, 22);
}

- (void)restyle {
    BOOL dark = [HLTheme dark];
    self.view.backgroundColor = [HLTheme bg];
    _gradient.colors = @[(id)[HLTheme bgTop].CGColor, (id)[HLTheme bg].CGColor, (id)[HLTheme bgBottom].CGColor];
    _gradient.locations = @[@0, @0.5, @1];
    _lastMinute = nil; [self tick];   // re-color the clock
    _date.font = [HLTheme font:18 weight:500]; _date.textColor = [HLTheme sub];
    _weather.font = [HLTheme font:18 weight:500]; _weather.textColor = [HLTheme text];
    _sumTitle.font = [HLTheme font:26 weight:600]; _sumTitle.textColor = [HLTheme text];
    _sumLine.font = [HLTheme font:15 weight:400]; _sumLine.textColor = [HLTheme sub];
    _sumMore.font = [HLTheme font:15 weight:400]; _sumMore.textColor = [HLTheme sub];
    _pullLabel.font = [HLTheme font:14 weight:500]; _pullLabel.textColor = [HLTheme sub];
    _spinner.activityIndicatorViewStyle = dark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray;
    _offline.font = [HLTheme font:13 weight:500]; _offline.textColor = [HLTheme warnText];
    _bar.effect = [UIBlurEffect effectWithStyle:dark ? UIBlurEffectStyleDark : UIBlurEffectStyleExtraLight];
    for (UIButton *t in _tabs) {
        t.titleLabel.font = [HLTheme font:16 weight:600];
        BOOL on = (t.tag == 0 && _sheetKind == HLSheetNone) || (t.tag == 0 && _sheetKind == HLSheetHost)
               || (t.tag == 1 && _sheetKind == HLSheetAlerts) || (t.tag == 2 && _sheetKind == HLSheetActions)
               || (t.tag == 3 && _sheetKind == HLSheetSettings);
        [t setTitleColor:on ? [HLTheme accent] : [HLTheme sub] forState:UIControlStateNormal];
    }
    _badge.font = [HLTheme font:13 weight:700];
    _sheet.backgroundColor = [HLTheme bg];
    _sheetScroll.indicatorStyle = dark ? UIScrollViewIndicatorStyleWhite : UIScrollViewIndicatorStyleBlack;
    _toTitle.font = [HLTheme font:46 weight:700];
    _toSince.font = [HLTheme font:19 weight:500];
    for (HLCardView *c in _cards) [c restyle];
    [self setNeedsStatusBarAppearanceUpdate];
}

#pragma mark - clock

- (void)tick {
    NSDate *now = [NSDate date];
    static NSDateFormatter *h, *m, *sec, *ap, *day;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        h = [NSDateFormatter new]; h.dateFormat = @"h";
        m = [NSDateFormatter new]; m.dateFormat = @"mm";
        sec = [NSDateFormatter new]; sec.dateFormat = @"ss";
        ap = [NSDateFormatter new]; ap.dateFormat = @"a";
        day = [NSDateFormatter new]; day.dateFormat = @"EEEE, MMMM d";
    });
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
    add([h stringFromDate:now], bigF, main, -1.5, -1, 0);
    add(@":", bigF, main, 0, -1, big * 0.07);
    add([m stringFromDate:now], bigF, main, -1.5, 3, 0);
    add(@":", smallF, dim, 0, 0, small * 0.07);
    add([sec stringFromDate:now], smallF, dim, -0.5, 7, 0);
    add([ap stringFromDate:now], apF, dim, 0, 0, 0);
    _clock.attributedText = t;

    NSString *d = [day stringFromDate:now];
    if (![d isEqualToString:_lastMinute]) { _lastMinute = d; _date.text = d; }
}

#pragma mark - state

- (void)connectionChanged {
    BOOL ok = [HLStore shared].connected;
    _offline.hidden = ok;
    _offline.text = @"Can't reach the server · showing the last data · retrying";
}

- (void)stateChanged {
    NSDictionary *s = [HLStore shared].state;
    if (!s) return;
    BOOL dark = [HLStr(s[@"theme"]) isEqualToString:@"dark"];
    BOOL themeChanged = dark != [HLTheme dark];
    [HLTheme setDark:dark];
    if (themeChanged || _firstRender) {
        [UIView transitionWithView:self.view duration:themeChanged && !_firstRender ? 0.6 : 0
                           options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{ [self restyle]; } completion:nil];
    }
    // header
    NSDictionary *w = s[@"weather"];
    if ([w isKindOfClass:[NSDictionary class]]) {
        _weather.text = [NSString stringWithFormat:@"%@  %.0f°F · %@ · %@", [self weatherGlyph:w], HLNum(w[@"temp_f"]),
                         HLStr(w[@"text"]), HLStr(w[@"place"])];
    }
    NSDictionary *sum = s[@"summary"];
    _sumTitle.text = HLStr(sum[@"title"]);
    _sumLine.text = HLStr(sum[@"line"]);
    NSMutableArray *more = [NSMutableArray arrayWithArray:sum[@"more"] ?: @[]];
    if (HLNum(sum[@"extra"]) > 0) [more addObject:[NSString stringWithFormat:@"+%.0f more", HLNum(sum[@"extra"])]];
    _sumMore.text = [more componentsJoinedByString:@" · "];
    // cards
    NSArray *hosts = s[@"hosts"];
    for (NSUInteger i = 0; i < _cards.count && i < hosts.count; i++) {
        _cards[i].hostId = HLStr(hosts[i][@"id"]);
        [_cards[i] update:hosts[i] animated:!_firstRender];
    }
    [self buildChips:s[@"chips"]];
    // badge
    NSArray *alerts = s[@"alerts"];
    _badge.hidden = alerts.count == 0;
    _badge.text = [NSString stringWithFormat:@"%lu", (unsigned long)alerts.count];
    _badge.backgroundColor = [s[@"critical"] boolValue] ? [HLTheme crit] : [HLTheme warn];
    [self layoutBadge];
    [self checkCritical:alerts];
    [self applyBrightness];
    if (_sheetKind == HLSheetSettings) [self renderSettings];
    if (_sheetKind == HLSheetAlerts && themeChanged) [self loadAlerts];
    _firstRender = NO;
}

- (NSString *)weatherGlyph:(NSDictionary *)w {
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
        if ([c[@"battery"] isKindOfClass:[NSDictionary class]]) {
            HLBatteryView *b = [HLBatteryView battery];
            [b setInfo:c[@"battery"]];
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

#pragma mark - brightness

- (void)applyBrightness {
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) return;
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    double day = [d objectForKey:@"brightDay"] ? [d doubleForKey:@"brightDay"] : 0.70;
    double night = [d objectForKey:@"brightNight"] ? [d doubleForKey:@"brightNight"] : 0.25;
    double want = !_takeover.hidden ? 1.0 : ([HLTheme dark] ? night : day);
    if (fabs([UIScreen mainScreen].brightness - want) > 0.01) [UIScreen mainScreen].brightness = want;
}

#pragma mark - critical takeover + chime

- (void)checkCritical:(NSArray *)alerts {
    NSMutableSet *now = [NSMutableSet set];
    NSMutableArray *open = [NSMutableArray array];
    BOOL fresh = NO;
    NSString *since = nil;
    for (NSDictionary *a in alerts) {
        if (![HLStr(a[@"severity"]) isEqualToString:@"critical"]) continue;
        NSString *key = [NSString stringWithFormat:@"%@|%@", HLStr(a[@"name"]), HLStr(a[@"text"])];
        [now addObject:key];
        if (![_lastCrit containsObject:key]) fresh = YES;
        if (![_acked containsObject:key]) { [open addObject:HLStr(a[@"text"])]; if (!since) since = HLStr(a[@"since"]); }
    }
    [_acked intersectSet:now];          // resolved alerts forget their acknowledgement
    _lastCrit = now;
    if (open.count) {
        _toTitle.text = open.count == 1 ? @"Something is down" : [NSString stringWithFormat:@"%lu things are down", (unsigned long)open.count];
        _toSince.text = [NSString stringWithFormat:@"Since %@", HLClock(since)];
        NSMutableArray *lines = [NSMutableArray array];
        for (NSString *t in open) [lines addObject:[@"•  " stringByAppendingString:t]];
        NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
        ps.paragraphSpacing = 14;
        _toList.attributedText = [[NSAttributedString alloc] initWithString:[lines componentsJoinedByString:@"\n"]
            attributes:@{NSFontAttributeName: [HLTheme font:27 weight:500], NSForegroundColorAttributeName: [UIColor whiteColor],
                         NSParagraphStyleAttributeName: ps}];
        if (_takeover.hidden) {
            _takeover.alpha = 0; _takeover.hidden = NO;
            [UIView animateWithDuration:0.35 animations:^{ self->_takeover.alpha = 1; }];
        }
        [self.view setNeedsLayout];
        if (fresh) [self chime];
    } else if (!_takeover.hidden) {
        [UIView animateWithDuration:0.35 animations:^{ self->_takeover.alpha = 0; }
                         completion:^(BOOL d) { self->_takeover.hidden = YES; [self applyBrightness]; }];
    }
}

- (void)acknowledge {
    [_acked unionSet:_lastCrit];
    [UIView animateWithDuration:0.3 animations:^{ self->_takeover.alpha = 0; }
                     completion:^(BOOL d) { self->_takeover.hidden = YES; [self applyBrightness]; }];
}

- (BOOL)chimeAllowed {
    NSDictionary *s = [HLStore shared].state;
    if ([s[@"settings"][@"mute"] boolValue]) return NO;
    NSArray *hours = s[@"chime_hours"];
    NSInteger from = hours.count == 2 ? [hours[0] integerValue] : 8, to = hours.count == 2 ? [hours[1] integerValue] : 23;
    NSInteger h = [[NSCalendar currentCalendar] component:NSCalendarUnitHour fromDate:[NSDate date]];
    return h >= from && h < to;
}
- (void)chime {
    if (![self chimeAllowed]) return;
    _lastChime = [NSDate timeIntervalSinceReferenceDate];
    [HLChime play];
}
- (void)remindCheck {   // every 15 min while an unacknowledged critical is on screen
    if (!_takeover.hidden && [NSDate timeIntervalSinceReferenceDate] - _lastChime > 900) [self chime];
}

#pragma mark - idle auto-return

- (void)idleCheck {
    HLWindow *w = (HLWindow *)self.view.window;
    if (![w isKindOfClass:[HLWindow class]]) return;
    if (_sheetKind != HLSheetNone && [NSDate timeIntervalSinceReferenceDate] - w.lastTouch > 120) [self closeSheet];
}

#pragma mark - scrolling: pull to refresh, swipe down to close

- (void)scrollViewDidScroll:(UIScrollView *)sv {
    if (sv == _overview && !_refreshing) {
        _pullLabel.text = sv.contentOffset.y < -80 ? @"Release to refresh" : @"Pull to refresh";
        _pullLabel.alpha = MIN(1, -sv.contentOffset.y / 80);
    }
}
- (void)scrollViewDidEndDragging:(UIScrollView *)sv willDecelerate:(BOOL)d {
    if (sv == _overview && sv.contentOffset.y < -80 && !_refreshing) {
        _refreshing = YES;
        _pullLabel.text = @"";
        [_spinner startAnimating];
        [UIView animateWithDuration:0.2 animations:^{ sv.contentInset = UIEdgeInsetsMake(60, 0, 0, 0); }];
        [[HLStore shared] refreshNow:^{
            [self->_spinner stopAnimating];
            [UIView animateWithDuration:0.3 animations:^{ sv.contentInset = UIEdgeInsetsZero; }
                             completion:^(BOOL f) { self->_refreshing = NO; }];
        }];
    }
    if (sv == _sheetScroll && sv.contentOffset.y < -90) [self closeSheet];
}

#pragma mark - tabs + sheets

- (void)tabTapped:(UIButton *)b {
    switch (b.tag) {
        case 0: [self closeSheet]; break;
        case 1: [self openSheet:HLSheetAlerts]; break;
        case 2: [self openSheet:HLSheetActions]; break;
        default: [self openSheet:HLSheetSettings]; break;
    }
}

- (void)openSheet:(HLSheet)kind {
    BOOL wasOpen = _sheetKind != HLSheetNone;
    _sheetKind = kind;
    [_sheetTimer invalidate]; _sheetTimer = nil;
    [self restyle];
    _sheetScroll.contentOffset = CGPointZero;
    [_hostDots removeFromSuperview]; _hostDots = nil;
    if (kind == HLSheetAlerts) [self loadAlerts];
    if (kind == HLSheetActions) {
        [self loadActions];
        _sheetTimer = [NSTimer scheduledTimerWithTimeInterval:15 target:self selector:@selector(loadActions) userInfo:nil repeats:YES];
    }
    if (kind == HLSheetSettings) [self renderSettings];
    if (kind == HLSheetHost) [self loadHost];
    if (!wasOpen) {
        CGRect f = _sheet.frame;
        _sheet.hidden = NO;
        _sheet.frame = CGRectOffset(f, 0, f.size.height);
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0
                            options:0 animations:^{ self->_sheet.frame = f; } completion:nil];
    }
}

- (void)closeSheet {
    if (_sheetKind == HLSheetNone) return;
    _sheetKind = HLSheetNone;
    [_sheetTimer invalidate]; _sheetTimer = nil;
    [self restyle];
    CGRect f = _sheet.frame;
    [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self->_sheet.frame = CGRectOffset(f, 0, f.size.height);
    } completion:^(BOOL d) { self->_sheet.hidden = YES; self->_sheet.frame = f; }];
}

- (HLList *)newList {
    return [[HLList alloc] initWithScrollView:_sheetScroll width:_sheetScroll.bounds.size.width top:34];
}

- (UIButton *)doneButton {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setTitle:@"Done" forState:UIControlStateNormal];
    [b setTitleColor:[HLTheme accent] forState:UIControlStateNormal];
    b.titleLabel.font = [HLTheme font:18 weight:600];
    b.frame = CGRectMake(_sheetScroll.bounds.size.width - 40 - 70, 38, 70, 36);
    b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
    [b addTarget:self action:@selector(closeSheet) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)openPath:(NSNotification *)n {
    HLWindow *w = (HLWindow *)self.view.window;   // a deep link counts as activity (else auto-return closes it)
    if ([w isKindOfClass:[HLWindow class]]) w.lastTouch = [NSDate timeIntervalSinceReferenceDate];
    NSArray *p = [[n.object description] componentsSeparatedByString:@"/"];   // "", "host", "nas"
    NSString *what = p.count > 1 ? p[1] : @"";
    if ([what isEqualToString:@"alerts"]) [self openSheet:HLSheetAlerts];
    else if ([what isEqualToString:@"actions"]) [self openSheet:HLSheetActions];
    else if ([what isEqualToString:@"settings"]) [self openSheet:HLSheetSettings];
    else if ([what isEqualToString:@"host"] && p.count > 2) [self openHost:p[2]];
    else [self closeSheet];
}

#pragma mark - host page

- (void)openHost:(NSString *)hid {
    _hostId = hid;
    [self openSheet:HLSheetHost];
}

- (void)swipeHost:(UISwipeGestureRecognizer *)g {
    if (_sheetKind != HLSheetHost) return;
    NSArray *hosts = [HLStore shared].state[@"hosts"];
    NSUInteger i = 0;
    for (NSUInteger k = 0; k < hosts.count; k++) if ([HLStr(hosts[k][@"id"]) isEqualToString:_hostId]) i = k;
    BOOL next = g.direction == UISwipeGestureRecognizerDirectionLeft;
    if (hosts.count == 0) return;
    i = next ? (i + 1) % hosts.count : (i + hosts.count - 1) % hosts.count;
    _hostId = HLStr(hosts[i][@"id"]);
    CATransition *t = [CATransition animation];
    t.type = kCATransitionPush;
    t.subtype = next ? kCATransitionFromRight : kCATransitionFromLeft;
    t.duration = 0.3;
    t.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_sheetScroll.layer addAnimation:t forKey:@"push"];
    _sheetScroll.contentOffset = CGPointZero;
    [self loadHost];
}

- (void)loadHost {
    NSString *hid = _hostId;
    [[HLStore shared] get:[@"/api/host/" stringByAppendingString:hid] done:^(id d, NSString *err) {
        if (self->_sheetKind != HLSheetHost || ![hid isEqualToString:self->_hostId]) return;
        if (!d) { HLList *L = [self newList]; [L title:hid]; [L note:err color:[HLTheme warnText]]; [L finish]; return; }
        [self renderHost:d];
    }];
}

- (void)renderHost:(NSDictionary *)d {
    HLList *L = [self newList];
    [L title:HLStr(d[@"id"])];
    [_sheetScroll addSubview:[self doneButton]];
    [self addHostDots];

    NSArray *alerts = d[@"alerts"];
    if (alerts.count) {
        [L section:@"Issues"];
        for (NSDictionary *a in alerts)
            [L row:HLStr(a[@"text"]) right:HLAgo(HLStr(a[@"since"])) detail:nil
               dot:[HLTheme colorFor:[HLTheme stateFrom:HLStr(a[@"severity"])]] accessory:nil];
    }
    [L section:@"Storage"];
    for (NSDictionary *x in d[@"disks"]) {
        [L row:HLStr(x[@"mount"]) right:[NSString stringWithFormat:@"%.0f%% of %.0f GB%@", HLNum(x[@"used_pct"]),
                                          HLNum(x[@"size_gb"]), [x[@"readonly"] boolValue] ? @" · READ-ONLY" : @""]];
    }
    NSArray *smart = d[@"smart"];
    if (smart.count) {
        [L section:@"Drive health"];
        for (NSDictionary *x in smart) {
            NSMutableArray *bad = [NSMutableArray array];
            NSDictionary *b = x[@"bad"];
            for (NSString *k in b) [bad addObject:[NSString stringWithFormat:@"%@ %@", [k stringByReplacingOccurrencesOfString:@"_" withString:@" "], b[k]]];
            NSString *name = [[HLStr(x[@"device"]) stringByReplacingOccurrencesOfString:@"_" withString:@" "]
                              stringByReplacingOccurrencesOfString:@"-0:0" withString:@""];
            for (NSString *pre in @[@"ata-", @"usb-", @"nvme-"]) if ([name hasPrefix:pre]) name = [name substringFromIndex:pre.length];
            NSString *t = x[@"temp_c"] != [NSNull null] && x[@"temp_c"] ? [NSString stringWithFormat:@" · %.0f°F", HLNum(x[@"temp_c"]) * 9 / 5 + 32] : @"";
            NSString *status = bad.count ? [bad componentsJoinedByString:@", "] : ([x[@"passed"] boolValue] ? @"Healthy" : @"FAILING");
            UIColor *c = bad.count ? [HLTheme warnText] : ([x[@"passed"] boolValue] ? [HLTheme sub] : [HLTheme crit]);
            NSMutableAttributedString *r = [[NSMutableAttributedString alloc] initWithString:status attributes:@{
                NSFontAttributeName: [HLTheme font:16 weight:bad.count ? 500 : 400], NSForegroundColorAttributeName: c}];
            [r appendAttributedString:[[NSAttributedString alloc] initWithString:t attributes:@{
                NSFontAttributeName: [HLTheme font:16 weight:400], NSForegroundColorAttributeName: [HLTheme sub]}]];
            [L row:name rightAttributed:r detail:nil dot:nil accessory:nil];
        }
    }
    NSDictionary *m = d[@"monitors"];
    NSDictionary *bat = [d[@"battery"] isKindOfClass:[NSDictionary class]] ? d[@"battery"] : nil;
    if (bat) {
        [L section:@"Battery"];
        NSString *st = HLStr(bat[@"status"]);
        [L row:@"Charge" right:[NSString stringWithFormat:@"%.0f%% · %@", HLNum(bat[@"level"]),
            st.length ? st : ([bat[@"plugged"] boolValue] ? @"On power" : @"On battery")]];
        if (bat[@"health"] && bat[@"health"] != [NSNull null])
            [L row:@"Health" right:[NSString stringWithFormat:@"%.0f%% of design", HLNum(bat[@"health"])]];
        if (bat[@"cycles"] && bat[@"cycles"] != [NSNull null])
            [L row:@"Cycles" right:[NSString stringWithFormat:@"%.0f", HLNum(bat[@"cycles"])]];
    }
    [L section:@"Monitors"];
    NSArray *down = m[@"down"];
    [L row:[NSString stringWithFormat:@"%.0f of %.0f up", HLNum(m[@"up"]), HLNum(m[@"total"])] right:nil
    detail:down.count ? [down componentsJoinedByString:@", "] : nil
       dot:down.count ? [HLTheme warn] : [HLTheme ok] accessory:nil];
    NSArray *backups = d[@"backups"];
    if (backups.count) {
        [L section:@"Backups"];
        for (NSDictionary *x in backups)
            [L row:HLStr(x[@"job"]) right:[NSString stringWithFormat:@"%.1f h ago", HLNum(x[@"age_h"])] detail:nil
               dot:HLNum(x[@"age_h"]) > 26 ? [HLTheme warn] : [HLTheme ok] accessory:nil];
    }
    [L section:@"System"];
    [L row:@"Kernel" right:HLStr(d[@"kernel"])];
    [L row:@"Updates" right:[NSString stringWithFormat:@"%.0f pending%@", HLNum(d[@"apt_upgradable"]),
                             [d[@"reboot_required"] boolValue] ? @" · reboot needed" : @""]];
    NSArray *cs = d[@"containers"];
    [L section:[NSString stringWithFormat:@"Apps (%lu)", (unsigned long)cs.count]];
    for (NSDictionary *c in cs) {
        BOOL bad = [HLStr(c[@"health"]) isEqualToString:@"unhealthy"];
        [L row:HLStr(c[@"name"]) right:[c[@"running"] boolValue]
               ? [NSString stringWithFormat:@"%.1f%% · %.0f MB", HLNum(c[@"cpu"]), HLNum(c[@"mem_mb"])] : @"stopped"
        detail:nil dot:bad ? [HLTheme crit] : nil accessory:nil];
    }
    [L section:@"Hardware"];
    for (NSArray *row in d[@"hardware"]) if (row.count == 2) [L row:HLStr(row[0]) right:HLStr(row[1])];
    [L finish];
}

- (void)addHostDots {   // page dots under the title showing which host this is
    NSArray *hosts = [HLStore shared].state[@"hosts"];
    _hostDots = [UIView new];
    CGFloat x = 0;
    for (NSDictionary *h in hosts) {
        BOOL on = [HLStr(h[@"id"]) isEqualToString:_hostId];
        HLDot *d = [HLDot dotWithColor:on ? [HLTheme text] : [HLTheme track] size:8];
        d.frame = CGRectMake(x, 0, 8, 8);
        [_hostDots addSubview:d];
        x += 16;
    }
    _hostDots.frame = CGRectMake((_sheetScroll.bounds.size.width - x) / 2, 54, x, 8);
    [_sheetScroll addSubview:_hostDots];
}

#pragma mark - alerts sheet

- (void)loadAlerts {
    [[HLStore shared] get:@"/api/history" done:^(id d, NSString *err) {
        if (self->_sheetKind != HLSheetAlerts) return;
        HLList *L = [self newList];
        [L title:@"Alerts"];
        if (!d) { [L note:err color:[HLTheme warnText]]; [L finish]; return; }
        [L section:@"Now"];
        NSArray *active = d[@"active"];
        if (!active.count) [L row:@"Nothing needs attention" right:nil detail:nil dot:[HLTheme ok] accessory:nil];
        for (NSDictionary *a in active)
            [L row:HLStr(a[@"text"]) right:[@"since " stringByAppendingString:HLAgo(HLStr(a[@"since"]))] detail:nil
               dot:[HLTheme colorFor:[HLTheme stateFrom:HLStr(a[@"severity"])]] accessory:nil];
        [L section:@"History"];
        NSArray *hist = d[@"history"];
        if (!hist.count) [L row:@"No changes recorded yet" right:nil];
        for (NSDictionary *e in hist) {
            BOOL fixed = [HLStr(e[@"event"]) isEqualToString:@"resolved"];
            [L row:HLStr(e[@"text"]) right:[NSString stringWithFormat:@"%@ %@", fixed ? @"fixed" : @"started", HLAgo(HLStr(e[@"ts"]))]
            detail:nil dot:fixed ? [HLTheme ok] : [HLTheme colorFor:[HLTheme stateFrom:HLStr(e[@"severity"])]] accessory:nil];
        }
        [L finish];
    }];
}

#pragma mark - actions sheet

- (void)loadActions {
    [[HLStore shared] get:@"/api/actions" done:^(id d, NSString *err) {
        if (self->_sheetKind != HLSheetActions) return;
        if (d) self->_actions = d;
        [self renderActions:err];
    }];
}

- (NSString *)statusFor:(NSString *)key {
    NSDictionary *p = _pending[key];
    if (!p) return nil;
    NSString *st = HLStr(p[@"status"]);
    if ([st isEqualToString:@"ok"]) return [@"✓ " stringByAppendingString:HLStr(p[@"output"]).length ? HLStr(p[@"output"]) : @"done"];
    if ([st isEqualToString:@"failed"]) return [@"✕ " stringByAppendingString:HLStr(p[@"output"]).length ? HLStr(p[@"output"]) : @"failed"];
    return @"Running…";
}

- (UIView *)actionButton:(NSString *)key title:(NSString *)title color:(UIColor *)c body:(NSDictionary *)body
                 confirm:(NSString *)q detail:(NSString *)qd {
    BOOL can = [_actions[@"can_act"] boolValue] && [_actions[@"runner"] boolValue]
            && ![HLStr(_pending[key][@"status"]) isEqualToString:@"running"];
    __weak HLRootVC *weak = self;
    HLButton *b = [HLButton pill:title color:can ? c : [HLTheme sub] action:^(HLButton *btn) {
        if (!can) return;
        UIAlertController *a = [UIAlertController alertControllerWithTitle:q message:qd
                                                            preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [a addAction:[UIAlertAction actionWithTitle:title style:c == [HLTheme crit] ? UIAlertActionStyleDestructive
                                                                                     : UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *x) { [weak runAction:key body:body]; }]];
        [weak presentViewController:a animated:YES completion:nil];
    }];
    return b;
}

- (void)runAction:(NSString *)key body:(NSDictionary *)body {
    _pending[key] = @{@"status": @"running"};
    [self renderActions:nil];
    [[HLStore shared] post:@"/api/action" body:body done:^(id d, NSString *err) {
        if (!d) { self->_pending[key] = @{@"status": @"failed", @"output": err ?: @"failed"}; [self renderActions:nil]; return; }
        [self pollAction:key id:HLStr(d[@"id"]) tries:0];
    }];
}

- (void)pollAction:(NSString *)key id:(NSString *)rid tries:(int)n {
    [[HLStore shared] get:[@"/api/action/" stringByAppendingString:rid] done:^(id d, NSString *err) {
        NSString *st = HLStr(d[@"status"]);
        if ([st isEqualToString:@"ok"] || [st isEqualToString:@"failed"]) {
            self->_pending[key] = d;
            [self loadActions];
            return;
        }
        if (n < 900) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            [self pollAction:key id:rid tries:n + 1];
        });
    }];
}

- (void)renderActions:(NSString *)err {
    CGPoint off = _sheetScroll.contentOffset;
    HLList *L = [self newList];
    [L title:@"Actions"];
    if (err) [L note:err color:[HLTheme warnText]];
    NSDictionary *A = _actions;
    if (!A) { [L finish]; return; }
    if (![A[@"can_act"] boolValue]) [L note:@"Only the panel iPad can run actions." color:[HLTheme warnText]];
    else if (![A[@"runner"] boolValue]) [L note:@"The action runner on the server isn't running." color:[HLTheme warnText]];

    int ph = (int)HLNum(A[@"piholes"]), pm = HLNum(A[@"pause_min"]) > 0 ? (int)HLNum(A[@"pause_min"]) : 5;
    NSString *which = ph > 1 ? [NSString stringWithFormat:@"all %d Pi-holes", ph] : @"Pi-hole";
    if (ph > 0) {
        [L section:@"Pi-hole"];
        [L row:[NSString stringWithFormat:@"Pause blocking%@ for %d min", ph > 1 ? [NSString stringWithFormat:@" on all %d", ph] : @"", pm]
         right:nil detail:[self statusFor:@"pihole-pause"] dot:nil
     accessory:[self actionButton:@"pihole-pause" title:@"Pause" color:[HLTheme accent] body:@{@"action": @"pihole-pause"}
                          confirm:[NSString stringWithFormat:@"Pause %@?", which]
                           detail:[NSString stringWithFormat:@"Ads and trackers won't be blocked for %d minutes.", pm]]];
        [L row:@"Resume blocking now" right:nil detail:[self statusFor:@"pihole-resume"] dot:nil
     accessory:[self actionButton:@"pihole-resume" title:@"Resume" color:[HLTheme accent] body:@{@"action": @"pihole-resume"}
                          confirm:@"Resume blocking?" detail:[NSString stringWithFormat:@"Turns blocking back on for %@ now.", which]]];
    }

    [L section:@"Run now"];
    for (NSDictionary *j in A[@"jobs"]) {
        NSString *key = [@"run:" stringByAppendingString:HLStr(j[@"id"])];
        [L row:HLStr(j[@"label"]) right:nil detail:[self statusFor:key] dot:nil
     accessory:[self actionButton:key title:@"Run" color:[HLTheme accent] body:@{@"action": @"run", @"job": HLStr(j[@"id"])}
                          confirm:[NSString stringWithFormat:@"Run %@?", HLStr(j[@"label"])]
                           detail:@"Runs the same script cron runs on its schedule."]];
    }

    [L section:@"Unhealthy apps"];
    NSArray *rs = A[@"restarts"];
    for (NSDictionary *r in rs) {
        NSString *host = HLStr(r[@"host"]), *name = HLStr(r[@"name"]);
        NSString *key = [NSString stringWithFormat:@"restart:%@:%@", host, name];
        [L row:[NSString stringWithFormat:@"%@ on %@", name, host] right:nil detail:[self statusFor:key] dot:[HLTheme crit]
     accessory:[self actionButton:key title:@"Restart" color:[HLTheme crit]
                             body:@{@"action": @"restart", @"host": host, @"name": name}
                          confirm:[NSString stringWithFormat:@"Restart %@?", name]
                           detail:[NSString stringWithFormat:@"On %@. Only goes ahead while it's still unhealthy.", host]]];
    }
    NSMutableArray *off2 = [NSMutableArray array];
    NSDictionary *rh = A[@"restart_hosts"];
    for (NSString *h in rh) if (![rh[h] boolValue]) [off2 addObject:h];
    if (!rs.count) [L row:@"No unhealthy apps" right:nil detail:nil dot:[HLTheme ok] accessory:nil];
    if (off2.count) [L row:[@"Not checked: " stringByAppendingString:[off2 componentsJoinedByString:@", "]] right:nil
                    detail:@"Restart access isn't working on this host right now." dot:[HLTheme sub] accessory:nil];

    [L section:@"Recent"];
    NSArray *recent = A[@"recent"];
    if (!recent.count) [L row:@"Nothing run yet" right:nil];
    for (NSDictionary *e in recent)
        [L row:HLStr(e[@"what"]) right:HLAgo(HLStr(e[@"ts"])) detail:nil
           dot:[HLStr(e[@"status"]) isEqualToString:@"ok"] ? [HLTheme ok] : [HLTheme crit] accessory:nil];
    [L finish];
    _sheetScroll.contentOffset = CGPointMake(0, MIN(off.y, MAX(0, _sheetScroll.contentSize.height - _sheetScroll.bounds.size.height)));
}

#pragma mark - settings sheet

- (void)renderSettings {
    NSDictionary *s = [HLStore shared].state;
    NSDictionary *st = s[@"settings"];
    CGPoint off = _sheetScroll.contentOffset;
    HLList *L = [self newList];
    [L title:@"Settings"];

    [L section:@"Appearance"];
    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"Auto", @"Light", @"Dark"]];
    NSString *theme = HLStr(st[@"theme"]);
    seg.selectedSegmentIndex = [theme isEqualToString:@"light"] ? 1 : [theme isEqualToString:@"dark"] ? 2 : 0;
    seg.tintColor = [HLTheme accent];
    [seg setTitleTextAttributes:@{NSFontAttributeName: [HLTheme font:15 weight:500]} forState:UIControlStateNormal];
    seg.frame = CGRectMake(0, 0, 240, 32);
    [seg addTarget:self action:@selector(themeChanged:) forControlEvents:UIControlEventValueChanged];
    NSDictionary *sun = s[@"sun"];
    [L row:@"Theme" right:nil detail:[theme isEqualToString:@"auto"] || !theme.length
        ? [NSString stringWithFormat:@"Light from sunrise (%@) to sunset (%@) in %@", HLClock(HLStr(sun[@"rise"])),
           HLClock(HLStr(sun[@"set"])), HLStr(s[@"weather"][@"place"]).length ? HLStr(s[@"weather"][@"place"]) : @"your location"] : nil
       dot:nil accessory:seg];

    [L section:@"Brightness"];
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    UISlider *day = [self slider:[d objectForKey:@"brightDay"] ? [d doubleForKey:@"brightDay"] : 0.70 tag:1];
    UISlider *night = [self slider:[d objectForKey:@"brightNight"] ? [d doubleForKey:@"brightNight"] : 0.25 tag:2];
    [L row:@"Light theme" right:nil detail:nil dot:nil accessory:day];
    [L row:@"Dark theme" right:nil detail:@"Critical alerts always go to full brightness." dot:nil accessory:night];

    [L section:@"Sound"];
    UISwitch *sw = [UISwitch new];
    sw.on = ![st[@"mute"] boolValue];
    sw.onTintColor = [HLTheme ok];
    [sw addTarget:self action:@selector(muteChanged:) forControlEvents:UIControlEventValueChanged];
    NSArray *hours = s[@"chime_hours"];
    [L row:@"Critical-alert chime" right:nil
    detail:[NSString stringWithFormat:@"Only between %@:00 and %@:00; repeats every 15 minutes until acknowledged.",
            hours.count == 2 ? hours[0] : @8, hours.count == 2 ? hours[1] : @23]
       dot:nil accessory:sw];
    [L row:@"Test chime" right:nil detail:nil dot:nil
 accessory:[HLButton pill:@"Play" color:[HLTheme accent] action:^(HLButton *b) { [HLChime play]; }]];

    [L section:@"About"];
    HLStore *store = [HLStore shared];
    [L row:@"Server" right:store.baseURL];
    [L row:@"Connection" right:store.connected ? @"Live" : @"Offline, retrying"];
    [L row:@"Data updated" right:HLClock(HLStr(s[@"generated_at"]))];
    [L row:@"App version" right:[[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"]];
    [L finish];
    _sheetScroll.contentOffset = off;
}

- (UISlider *)slider:(double)v tag:(NSInteger)tag {
    UISlider *s = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 300, 34)];
    s.minimumValue = 0.05; s.maximumValue = 1.0; s.value = v; s.tag = tag;
    s.minimumTrackTintColor = [HLTheme accent];
    [s addTarget:self action:@selector(sliderMoved:) forControlEvents:UIControlEventValueChanged];
    return s;
}
- (void)sliderMoved:(UISlider *)s {
    [[NSUserDefaults standardUserDefaults] setDouble:s.value forKey:s.tag == 1 ? @"brightDay" : @"brightNight"];
    // preview the one being edited if it matches the current theme, otherwise apply normally
    if ((s.tag == 1) != [HLTheme dark]) [UIScreen mainScreen].brightness = s.value;
    else [self applyBrightness];
}
- (void)themeChanged:(UISegmentedControl *)seg {
    NSString *t = @[@"auto", @"light", @"dark"][seg.selectedSegmentIndex];
    [[HLStore shared] post:@"/api/settings" body:@{@"theme": t} done:^(id d, NSString *e) { [[HLStore shared] refreshNow:nil]; }];
}
- (void)muteChanged:(UISwitch *)sw {
    [[HLStore shared] post:@"/api/settings" body:@{@"mute": @(!sw.on)} done:^(id d, NSString *e) { [[HLStore shared] refreshNow:nil]; }];
}
@end
