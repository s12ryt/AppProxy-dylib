// test_hooks_urlsession.m — APHookURLSession 測試（R5）
// 案例：SOCKS5 字典 / HTTP 字典含帳密 / HTTP 無帳密 / 未啟用或壞網址回 nil / bundle 模式 direct 回 nil
//      swizzle 後 default 與 ephemeral 含代理 / 未啟用或無設定時不注入 / 注入時寫診斷 log
#import <CFNetwork/CFNetwork.h>
#import <Foundation/Foundation.h>

#import "APConfig.h"
#import "APHookURLSession.h"
#include "ap_hook_util.h"
#include "ap_test.h"

#define KEY(cf) (__bridge NSString *)(cf)

// HTTP 代理鍵在 macOS 10.11 起標為 deprecated，但仍是 connectionProxyDictionary 規定的鍵；
// 此處只在取值時壓掉警告，測試本體用這些複本對照實作輸出
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static NSString *kHTTPHost, *kHTTPPort, *kHTTPSHost, *kHTTPSPort;
static void init_http_keys(void) {
    kHTTPHost = (__bridge NSString *)kCFStreamPropertyHTTPProxyHost;
    kHTTPPort = (__bridge NSString *)kCFStreamPropertyHTTPProxyPort;
    kHTTPSHost = (__bridge NSString *)kCFStreamPropertyHTTPSProxyHost;
    kHTTPSPort = (__bridge NSString *)kCFStreamPropertyHTTPSProxyPort;
}
#pragma clang diagnostic pop

static APConfig *cfg(BOOL enabled, NSString *url) {
    APConfig *c = [APConfig new];
    c.enabled = enabled;
    c.proxyURL = url;
    return c;
}

static NSDictionary *dict(BOOL enabled, NSString *url) {
    return [APHookURLSession proxyDictionaryForConfig:cfg(enabled, url)];
}

AP_TEST(socks5_dictionary) {
    NSDictionary *d = dict(YES, @"socks5://u:p@127.0.0.1:1080");
    AP_ASSERT(d != nil);
    AP_ASSERT([d[KEY(kCFProxyTypeKey)] isEqualToString:(__bridge NSString *)kCFProxyTypeSOCKS]);
    AP_ASSERT_NS_EQ(d[KEY(kCFStreamPropertySOCKSProxyHost)], "127.0.0.1");
    AP_ASSERT_EQ([d[KEY(kCFStreamPropertySOCKSProxyPort)] intValue], 1080);
    AP_ASSERT([d[KEY(kCFStreamPropertySOCKSVersion)] isEqualToString:(__bridge NSString *)kCFStreamSocketSOCKSVersion5]);
    AP_ASSERT_NS_EQ(d[KEY(kCFStreamPropertySOCKSUser)], "u");
    AP_ASSERT_NS_EQ(d[KEY(kCFStreamPropertySOCKSPassword)], "p");
}

AP_TEST(http_dictionary_with_auth) {
    NSDictionary *d = dict(YES, @"http://user:secret@127.0.0.1:8001");
    AP_ASSERT(d != nil);
    AP_ASSERT([d[KEY(kCFProxyTypeKey)] isEqualToString:(__bridge NSString *)kCFProxyTypeHTTP]);
    AP_ASSERT_NS_EQ(d[kHTTPHost], "127.0.0.1");
    AP_ASSERT_EQ([d[kHTTPPort] intValue], 8001);
    AP_ASSERT_NS_EQ(d[kHTTPSHost], "127.0.0.1");
    AP_ASSERT_EQ([d[kHTTPSPort] intValue], 8001);
    AP_ASSERT_NS_EQ(d[KEY(kCFProxyUsernameKey)], "user");
    AP_ASSERT_NS_EQ(d[KEY(kCFProxyPasswordKey)], "secret");
}

AP_TEST(http_dictionary_without_auth_has_no_credentials) {
    NSDictionary *d = dict(YES, @"http://127.0.0.1");
    AP_ASSERT(d != nil);
    AP_ASSERT_EQ([d[kHTTPPort] intValue], 80);
    AP_ASSERT(d[KEY(kCFProxyUsernameKey)] == nil);
    AP_ASSERT(d[KEY(kCFProxyPasswordKey)] == nil);
}

AP_TEST(disabled_or_bad_url_yields_nil) {
    AP_ASSERT(dict(NO, @"socks5://127.0.0.1:1080") == nil);
    AP_ASSERT(dict(YES, @"") == nil);
    AP_ASSERT(dict(YES, @"ftp://127.0.0.1:21") == nil);
    AP_ASSERT([APHookURLSession proxyDictionaryForConfig:nil] == nil);
}

AP_TEST(bundle_mode_direct_yields_nil) {
    APConfig *c = cfg(YES, @"socks5://127.0.0.1:1080");
    c.apps = @{@"direct.app" : APModeDirect, @"proxy.app" : APModeProxy};
    [APHookURLSession setCurrentBundleID:@"direct.app"];
    AP_ASSERT([APHookURLSession proxyDictionaryForConfig:c] == nil);
    [APHookURLSession setCurrentBundleID:@"proxy.app"];
    AP_ASSERT([APHookURLSession proxyDictionaryForConfig:c] != nil);
    [APHookURLSession setCurrentBundleID:nil];
}

AP_TEST(install_injects_into_default_configuration) {
    [APHookURLSession setCurrentConfig:cfg(YES, @"socks5://127.0.0.1:1080")];
    [APHookURLSession install];
    NSDictionary *d = [NSURLSessionConfiguration defaultSessionConfiguration].connectionProxyDictionary;
    AP_ASSERT(d != nil);
    AP_ASSERT_NS_EQ(d[KEY(kCFStreamPropertySOCKSProxyHost)], "127.0.0.1");
    AP_ASSERT_EQ([d[KEY(kCFStreamPropertySOCKSProxyPort)] intValue], 1080);
}

AP_TEST(install_injects_into_ephemeral_configuration) {
    [APHookURLSession install];
    NSDictionary *d = [NSURLSessionConfiguration ephemeralSessionConfiguration].connectionProxyDictionary;
    AP_ASSERT(d != nil);
    AP_ASSERT_NS_EQ(d[KEY(kCFStreamPropertySOCKSProxyHost)], "127.0.0.1");
}

AP_TEST(install_respects_disabled_and_nil_config) {
    [APHookURLSession install];
    [APHookURLSession setCurrentConfig:cfg(NO, @"socks5://127.0.0.1:1080")];
    NSDictionary *d = [NSURLSessionConfiguration defaultSessionConfiguration].connectionProxyDictionary;
    AP_ASSERT(d == nil || d[KEY(kCFStreamPropertySOCKSProxyHost)] == nil);
    [APHookURLSession setCurrentConfig:nil];
    d = [NSURLSessionConfiguration defaultSessionConfiguration].connectionProxyDictionary;
    AP_ASSERT(d == nil || d[KEY(kCFStreamPropertySOCKSProxyHost)] == nil);
}

AP_TEST(injection_is_logged) {
    ap_log_begin();
    [APHookURLSession setCurrentConfig:cfg(YES, @"socks5://127.0.0.1:1080")];
    (void)[NSURLSessionConfiguration defaultSessionConfiguration];
    NSString *log = ap_log_end();
    AP_ASSERT([log containsString:@"urlsession:"]);
    [APHookURLSession setCurrentConfig:nil];
}

int main(void) {
    init_http_keys();
    AP_RUN(socks5_dictionary);
    AP_RUN(http_dictionary_with_auth);
    AP_RUN(http_dictionary_without_auth_has_no_credentials);
    AP_RUN(disabled_or_bad_url_yields_nil);
    AP_RUN(bundle_mode_direct_yields_nil);
    AP_RUN(install_injects_into_default_configuration);
    AP_RUN(install_injects_into_ephemeral_configuration);
    AP_RUN(install_respects_disabled_and_nil_config);
    AP_RUN(injection_is_logged);
    AP_SUMMARY();
}
