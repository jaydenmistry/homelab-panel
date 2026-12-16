// Talks to the panel API (server/): long-poll for changes, fetch state,
// host detail, alerts history, actions and settings. Posts HLStateChanged on new state.
#import <Foundation/Foundation.h>

extern NSString *const HLStateChanged;
extern NSString *const HLConnectionChanged;

typedef void (^HLJSONBlock)(id json, NSString *error);

@interface HLStore : NSObject
@property (nonatomic, readonly) NSDictionary *state;
@property (nonatomic, readonly) BOOL connected;
@property (nonatomic, readonly) NSDate *lastUpdate;
@property (nonatomic, copy) NSString *baseURL;

+ (instancetype)shared;
- (void)start;
- (void)setServer:(NSString *)url;            // homelab://server?url=... (saved in NSUserDefaults)
- (void)refreshNow:(void (^)(void))done;      // pull-to-refresh: /api/refresh
- (void)get:(NSString *)path done:(HLJSONBlock)done;
- (void)post:(NSString *)path body:(NSDictionary *)body done:(HLJSONBlock)done;
@end
