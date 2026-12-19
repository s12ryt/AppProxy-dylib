// APHookURLSession.m — NSURLSession 系統層代理注入實作
// 功能：
//   current_config / current_bundle_id   os_unfair_lock 保護的設定讀取（bundle ID 未設時取 mainBundle）
//   +proxyDictionaryForConfig:            解析 proxyURL → 組 CFNetwork 代理字典（SOCKS5 或 HTTP，含帳密）
//   ap_swizzled_configuration             工廠方法替身：依目前設定注入代理字典後回傳；前 3 次注入記 log
//   +install                              以 method_setImplementation 取代 default / ephemeral 工廠（dispatch_once）
#import "APHookURLSession.h"

#import "APConfig.h"
#import "APLog.h"

#import <objc/runtime.h>
#import <os/lock.h>
#import <CFNetwork/CFNetwork.h>

#include <stdatomic.h>

#define KEY(cf) (__bridge NSString *)(cf)

// CFNetwork 的 HTTP 代理鍵（kCFStreamPropertyHTTPProxyHost 等）自 macOS 10.11 標為 deprecated，
// 但仍是 connectionProxyDictionary 規定的鍵；此處以等值字串引用，其值由 test_hooks_urlsession 以常數對照
#define AP_HTTPProxyHost @"HTTPProxy"
#define AP_HTTPProxyPort @"HTTPPort"
#define AP_HTTPSProxyHost @"HTTPSProxy"
#define AP_HTTPSProxyPort @"HTTPSPort"

static os_unfair_lock sLock = OS_UNFAIR_LOCK_INIT;
static __strong APConfig *sConfig;
static NSString *sBundleID;

static APConfig *current_config(void) {
    os_unfair_lock_lock(&sLock);
    APConfig *c = sConfig;
    os_unfair_lock_unlock(&sLock);
    return c;
}

static NSString *current_bundle_id(void) {
    os_unfair_lock_lock(&sLock);
    NSString *b = sBundleID;
    os_unfair_lock_unlock(&sLock);
    return b ?: NSBundle.mainBundle.bundleIdentifier;
}

static NSURLSessionConfiguration *(*s_orig_default)(id, SEL);
static NSURLSessionConfiguration *(*s_orig_ephemeral)(id, SEL);

static _Atomic int sInjectLogs;

static NSURLSessionConfiguration *ap_swizzled_configuration(id cls, SEL cmd) {
    NSURLSessionConfiguration *c = cmd == @selector(defaultSessionConfiguration) ? s_orig_default(cls, cmd)
                                                                                 : s_orig_ephemeral(cls, cmd);
    APConfig *cfg = current_config();
    NSDictionary *proxy = [APHookURLSession proxyDictionaryForConfig:cfg];
    if (proxy) {
        c.connectionProxyDictionary = proxy;
        if (atomic_fetch_add(&sInjectLogs, 1) < 3) APLog(@"urlsession: proxy injected %@", cfg.proxyURL);
    }
    return c;
}

@implementation APHookURLSession

+ (NSDictionary *)proxyDictionaryForConfig:(APConfig *)config {
    ap_proxy_url u;
    if (!config || !config.enabled || ![config proxyURLParsed:&u]) return nil;
    if ([[config effectiveModeForBundleID:current_bundle_id()] isEqualToString:APModeDirect]) return nil;

    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    NSString *host = [NSString stringWithUTF8String:u.host];
    NSNumber *port = @(u.port);
    d[KEY(kCFProxyTypeKey)] = u.scheme == AP_PROXY_SOCKS5 ? (__bridge NSString *)kCFProxyTypeSOCKS
                                                         : (__bridge NSString *)kCFProxyTypeHTTP;
    if (u.scheme == AP_PROXY_SOCKS5) {
        d[KEY(kCFStreamPropertySOCKSProxyHost)] = host;
        d[KEY(kCFStreamPropertySOCKSProxyPort)] = port;
        d[KEY(kCFStreamPropertySOCKSVersion)] = (__bridge NSString *)kCFStreamSocketSOCKSVersion5;
        if (u.user[0]) {
            d[KEY(kCFStreamPropertySOCKSUser)] = [NSString stringWithUTF8String:u.user];
            d[KEY(kCFStreamPropertySOCKSPassword)] = [NSString stringWithUTF8String:u.pass];
        }
    } else {
        d[AP_HTTPProxyHost] = host;
        d[AP_HTTPProxyPort] = port;
        d[AP_HTTPSProxyHost] = host;
        d[AP_HTTPSProxyPort] = port;
        if (u.user[0]) {
            d[KEY(kCFProxyUsernameKey)] = [NSString stringWithUTF8String:u.user];
            d[KEY(kCFProxyPasswordKey)] = [NSString stringWithUTF8String:u.pass];
        }
    }
    return d;
}

+ (void)setCurrentBundleID:(NSString *)bundleID {
    os_unfair_lock_lock(&sLock);
    sBundleID = bundleID;
    os_unfair_lock_unlock(&sLock);
}

+ (void)setCurrentConfig:(APConfig *)config {
    os_unfair_lock_lock(&sLock);
    sConfig = config;
    os_unfair_lock_unlock(&sLock);
}

+ (void)install {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class cls = [NSURLSessionConfiguration class];
        Method m = class_getClassMethod(cls, @selector(defaultSessionConfiguration));
        s_orig_default = (NSURLSessionConfiguration *(*)(id, SEL))(void *)method_getImplementation(m);
        method_setImplementation(m, (IMP)ap_swizzled_configuration);
        m = class_getClassMethod(cls, @selector(ephemeralSessionConfiguration));
        s_orig_ephemeral = (NSURLSessionConfiguration *(*)(id, SEL))(void *)method_getImplementation(m);
        method_setImplementation(m, (IMP)ap_swizzled_configuration);
    });
}

@end
