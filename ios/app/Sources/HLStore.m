#import "HLStore.h"
#import <UIKit/UIKit.h>

#ifndef PANEL_URL
#define PANEL_URL "http://192.168.1.50:8099"   // set at build time: PANEL_URL=... ./build.sh
#endif

NSString *const HLStateChanged = @"HLStateChanged";
NSString *const HLConnectionChanged = @"HLConnectionChanged";

static NSString *sstr(id v) { return [v isKindOfClass:[NSString class]] ? v : @""; }

@interface HLStore ()
@property (nonatomic, readwrite) NSDictionary *state;
@property (nonatomic, readwrite) BOOL connected;
@property (nonatomic, readwrite) NSDate *lastUpdate;
@property (nonatomic) NSURLSession *session;      // short requests
@property (nonatomic) NSURLSession *longSession;  // the long-poll
@property (nonatomic) BOOL polling;
@end

@implementation HLStore

+ (instancetype)shared {
    static HLStore *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [HLStore new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _baseURL = [[NSUserDefaults standardUserDefaults] stringForKey:@"baseURL"] ?: @PANEL_URL;
        NSURLSessionConfiguration *c = [NSURLSessionConfiguration defaultSessionConfiguration];
        c.timeoutIntervalForRequest = 20;
        c.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        c.URLCache = nil;
        _session = [NSURLSession sessionWithConfiguration:c];
        NSURLSessionConfiguration *l = [NSURLSessionConfiguration defaultSessionConfiguration];
        l.timeoutIntervalForRequest = 45;
        l.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        l.URLCache = nil;
        _longSession = [NSURLSession sessionWithConfiguration:l];
    }
    return self;
}

- (void)setServer:(NSString *)url {
    if (![url hasPrefix:@"http://"] && ![url hasPrefix:@"https://"]) return;
    while ([url hasSuffix:@"/"]) url = [url substringToIndex:url.length - 1];
    self.baseURL = url;
    [[NSUserDefaults standardUserDefaults] setObject:url forKey:@"baseURL"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    self.state = nil;
    [self fetchState];
}

- (void)start {
    [self fetchState];
    if (!self.polling) { self.polling = YES; [self longPoll]; }
    // safety net: full refresh every 60 s even if the long-poll stalls
    [NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(fetchState) userInfo:nil repeats:YES];
}

- (NSURL *)url:(NSString *)path {
    return [NSURL URLWithString:[self.baseURL stringByAppendingString:path]];
}

- (void)setConnectedFlag:(BOOL)c {
    if (c == self.connected) return;
    self.connected = c;
    [[NSNotificationCenter defaultCenter] postNotificationName:HLConnectionChanged object:self];
}

- (void)run:(NSURLRequest *)req session:(NSURLSession *)s done:(HLJSONBlock)done {
    [[s dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)resp statusCode] : 0;
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *msg = nil;
        if (err) msg = err.localizedDescription;
        else if (code < 200 || code >= 300) {
            msg = [json isKindOfClass:[NSDictionary class]] && json[@"error"] ? json[@"error"]
                : [NSString stringWithFormat:@"HTTP %ld", (long)code];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) [self setConnectedFlag:NO];
            else [self setConnectedFlag:YES];
            if (done) done(msg ? nil : json, msg);
        });
    }] resume];
}

- (void)get:(NSString *)path done:(HLJSONBlock)done {
    [self run:[NSURLRequest requestWithURL:[self url:path]] session:self.session done:done];
}

- (void)post:(NSString *)path body:(NSDictionary *)body done:(HLJSONBlock)done {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[self url:path]];
    r.HTTPMethod = @"POST";
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:body ?: @{} options:0 error:nil];
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [r setValue:@"1" forHTTPHeaderField:@"X-Panel"];
    [self run:r session:self.session done:done];
}

- (void)apply:(id)json {
    if (![json isKindOfClass:[NSDictionary class]] || !json[@"hosts"]) return;
    self.state = json;
    self.lastUpdate = [NSDate date];
    [[NSNotificationCenter defaultCenter] postNotificationName:HLStateChanged object:self];
}

- (void)fetchState {
    [self get:@"/api/state" done:^(id json, NSString *e) { if (json) [self apply:json]; }];
}

- (void)refreshNow:(void (^)(void))done {
    [self get:@"/api/refresh" done:^(id json, NSString *e) {
        if (json) [self apply:json];
        if (done) done();
    }];
}

- (void)longPoll {
    NSString *v = sstr(self.state[@"v"]);
    NSString *path = [NSString stringWithFormat:@"/api/events?v=%@", v];
    __weak HLStore *weak = self;
    [self run:[NSURLRequest requestWithURL:[self url:path]] session:self.longSession done:^(id json, NSString *e) {
        HLStore *s = weak;
        if (!s) return;
        if (json && ![sstr(json[@"v"]) isEqualToString:sstr(s.state[@"v"])]) [s fetchState];
        // back off when the server is unreachable; otherwise go straight back to waiting
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((e ? 10.0 : 0.3) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [s longPoll]; });
    }];
}
@end
