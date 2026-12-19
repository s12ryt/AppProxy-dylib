// APConfig.m — 設定模型實作
// 功能：
//   ap_string / ap_bool                      自 JSON 取值並做型別檢查
//   +configPathBesideImage                    dladdr 取自身路徑 → 同目錄 AppProxy.json
//   +loadFromPath:                            缺檔 / 壞 JSON / 缺欄位 → 保持預設值
//   -saveToPath:                              apps 展開為 {mode:…} 後原子寫入
//   -setBypass: / -setRules                   同步重建 APRule 規則清單
//   -proxyURLParsed: / -effectiveModeForBundleID: / -shouldProxyBundleID:host: / -remoteDNS
//   -bypassText / -setBypassText:           略過清單 ⇄ 換行文字
#import "APConfig.h"

#include "APRule.h"

#include <dlfcn.h>

NSString *const APModeProxy = @"proxy";
NSString *const APModeDirect = @"direct";
NSString *const APModeDefault = @"default";
NSString *const APDNSLocal = @"local";
NSString *const APDNSFakeIP = @"fakeip";
NSString *const APDNSAuto = @"auto";

static void APConfigAnchor(void) {}

static NSString *ap_string(id v) { return [v isKindOfClass:[NSString class]] ? v : nil; }

static BOOL ap_bool(id v, BOOL fallback) { return [v isKindOfClass:[NSNumber class]] ? [v boolValue] : fallback; }

@interface APConfig ()
@property (nonatomic) ap_rule_list_t *rules;
@end

@implementation APConfig

- (instancetype)init {
    if ((self = [super init])) {
        _enabled = NO;
        _proxyURL = @"";
        _dnsMode = APDNSAuto;
        _bypass = @[];
        _defaultMode = APModeProxy;
        _apps = @{};
    }
    return self;
}

- (void)dealloc {
    ap_rule_free(_rules);
}

- (void)setBypass:(NSArray<NSString *> *)bypass {
    _bypass = [bypass copy];
    ap_rule_free(_rules);
    _rules = NULL;
    if (_bypass.count == 0) return;
    const char **pats = calloc(_bypass.count, sizeof *pats);
    NSUInteger n = 0;
    for (NSString *s in _bypass) {
        if ([s isKindOfClass:[NSString class]] && s.length) pats[n++] = s.UTF8String;
    }
    _rules = ap_rule_parse(pats, (int)n);
    free(pats);
}

#pragma mark - 路徑與載入 / 儲存

+ (NSString *)configPathBesideImage {
    Dl_info info;
    if (dladdr((const void *)&APConfigAnchor, &info) && info.dli_fname) {
        return [[@(info.dli_fname) stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"AppProxy.json"];
    }
    return @"AppProxy.json";
}

+ (instancetype)loadFromPath:(NSString *)path {
    APConfig *c = [[self alloc] init];
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return c;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![obj isKindOfClass:[NSDictionary class]]) return c;
    NSDictionary *d = obj;

    c.enabled = ap_bool(d[@"enabled"], NO);
    if (ap_string(d[@"proxyURL"])) c.proxyURL = ap_string(d[@"proxyURL"]);
    if (ap_string(d[@"dnsMode"])) c.dnsMode = ap_string(d[@"dnsMode"]);
    if (ap_string(d[@"defaultMode"])) c.defaultMode = ap_string(d[@"defaultMode"]);
    if ([d[@"bypass"] isKindOfClass:[NSArray class]]) {
        NSMutableArray *bypass = [NSMutableArray array];
        for (id v in (NSArray *)d[@"bypass"]) {
            if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) [bypass addObject:v];
        }
        c.bypass = bypass;
    }
    NSMutableDictionary *apps = [NSMutableDictionary dictionary];
    if ([d[@"apps"] isKindOfClass:[NSDictionary class]]) {
        for (NSString *bid in (NSDictionary *)d[@"apps"]) {
            id v = ((NSDictionary *)d[@"apps"])[bid];
            if (ap_string(v)) {
                apps[bid] = ap_string(v);
            } else if ([v isKindOfClass:[NSDictionary class]] && ap_string(v[@"mode"])) {
                apps[bid] = ap_string(v[@"mode"]);
            }
        }
    }
    c.apps = apps;
    return c;
}

- (BOOL)saveToPath:(NSString *)path {
    NSMutableDictionary *appsOut = [NSMutableDictionary dictionary];
    for (NSString *bid in self.apps) appsOut[bid] = @{@"mode": self.apps[bid] ?: APModeDefault};
    NSDictionary *d = @{
        @"version" : @1,
        @"enabled" : @(self.enabled),
        @"proxyURL" : self.proxyURL ?: @"",
        @"dnsMode" : self.dnsMode ?: APDNSAuto,
        @"bypass" : self.bypass ?: @[],
        @"defaultMode" : self.defaultMode ?: APModeProxy,
        @"apps" : appsOut,
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:d
                                                  options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                                    error:NULL];
    return data && [data writeToFile:path options:NSDataWritingAtomic error:NULL];
}

#pragma mark - 判斷

- (BOOL)proxyURLParsed:(ap_proxy_url *)out {
    return ap_proxy_url_parse(self.proxyURL.UTF8String ?: "", out) == AP_URL_OK;
}

- (NSString *)effectiveModeForBundleID:(NSString *)bundleID {
    NSString *mode = bundleID ? self.apps[bundleID] : nil;
    if (![mode isKindOfClass:[NSString class]] || [mode isEqualToString:APModeDefault]) mode = self.defaultMode;
    return [mode isEqualToString:APModeDirect] ? APModeDirect : APModeProxy;
}

- (BOOL)shouldProxyBundleID:(NSString *)bundleID host:(NSString *)host {
    if (!self.enabled || ![[self effectiveModeForBundleID:bundleID] isEqualToString:APModeProxy]) return NO;
    if (host.length == 0) return YES;
    return ap_rule_match(_rules, host.UTF8String) == 0;
}

- (BOOL)remoteDNS {
    if ([self.dnsMode isEqualToString:APDNSLocal]) return NO;
    if ([self.dnsMode isEqualToString:APDNSFakeIP]) return YES;
    ap_proxy_url u;
    return [self proxyURLParsed:&u] && u.remote_dns;
}

#pragma mark - 略過清單文字

- (NSString *)bypassText {
    return [self.bypass componentsJoinedByString:@"\n"];
}

- (void)setBypassText:(NSString *)text {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSString *t = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length) [lines addObject:t];
    }
    self.bypass = lines;
}

@end
