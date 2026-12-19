// test_config.m — APConfig 設定模型測試（R4）
// 案例：缺檔預設 / 有效 JSON / 壞 JSON / 缺欄位 / 儲存往返 / 有效模式 / URL 解析 / bypass / remoteDNS / bypassText / socks:// 別名
#import "APConfig.h"
#import "ap_test.h"

static NSString *write_json(NSString *name, NSString *json) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:name];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    if (json) [json writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    return path;
}

AP_TEST(defaults_when_file_missing) {
    APConfig *c = [APConfig loadFromPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"ap_no_such.json"]];
    AP_ASSERT(c != nil);
    AP_ASSERT_EQ(c.enabled, 0);
    AP_ASSERT_NS_EQ(c.proxyURL, "");
    AP_ASSERT_NS_EQ(c.dnsMode, "auto");
    AP_ASSERT_NS_EQ(c.defaultMode, "proxy");
    AP_ASSERT_EQ(c.bypass.count, 0);
    AP_ASSERT_EQ(c.apps.count, 0);
}

AP_TEST(loads_valid_json) {
    NSString *path = write_json(@"ap_valid.json", @"{\"version\":1,\"enabled\":true,\"proxyURL\":\"socks5://u:p@127.0.0.1:1080\","
                                                  "\"dnsMode\":\"fakeip\",\"bypass\":[\"*.apple.com\",\"10.0.0.0/8\"],"
                                                  "\"defaultMode\":\"direct\",\"apps\":{\"a.x\":{\"mode\":\"proxy\"},\"b.y\":{\"mode\":\"default\"}}}");
    APConfig *c = [APConfig loadFromPath:path];
    AP_ASSERT_EQ(c.enabled, 1);
    AP_ASSERT_NS_EQ(c.proxyURL, "socks5://u:p@127.0.0.1:1080");
    AP_ASSERT_NS_EQ(c.dnsMode, "fakeip");
    AP_ASSERT_EQ(c.bypass.count, 2);
    AP_ASSERT(c.bypass.count > 1);
    if (c.bypass.count > 1) AP_ASSERT_NS_EQ(c.bypass[1], "10.0.0.0/8");
    AP_ASSERT_NS_EQ(c.defaultMode, "direct");
    AP_ASSERT_NS_EQ(c.apps[@"a.x"], "proxy");
    AP_ASSERT_NS_EQ(c.apps[@"b.y"], "default");
}

AP_TEST(bad_json_falls_back_to_defaults) {
    APConfig *c = [APConfig loadFromPath:write_json(@"ap_bad.json", @"{not json")];
    AP_ASSERT_EQ(c.enabled, 0);
    AP_ASSERT_NS_EQ(c.proxyURL, "");
    AP_ASSERT_NS_EQ(c.defaultMode, "proxy");
    c = [APConfig loadFromPath:write_json(@"ap_arr.json", @"[1,2]")];
    AP_ASSERT(c != nil);
    AP_ASSERT_EQ(c.apps.count, 0);
}

AP_TEST(partial_json_uses_defaults_for_missing_fields) {
    APConfig *c = [APConfig loadFromPath:write_json(@"ap_partial.json", @"{\"enabled\":true,\"apps\":{\"a\":\"direct\",\"b\":5}}")];
    AP_ASSERT_EQ(c.enabled, 1);
    AP_ASSERT_NS_EQ(c.proxyURL, "");
    AP_ASSERT_NS_EQ(c.dnsMode, "auto");
    AP_ASSERT_NS_EQ(c.apps[@"a"], "direct");
    AP_ASSERT(c.apps[@"b"] == nil);
}

AP_TEST(save_roundtrip) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ap_roundtrip.json"];
    APConfig *c = [[APConfig alloc] init];
    c.enabled = YES;
    c.proxyURL = @"http://user:pass@127.0.0.1:8001";
    c.dnsMode = APDNSLocal;
    c.bypass = @[@"*.apple.com"];
    c.defaultMode = APModeProxy;
    c.apps = @{@"com.x": APModeDirect, @"com.y": APModeDefault};
    AP_ASSERT_EQ([c saveToPath:path], 1);
    APConfig *r = [APConfig loadFromPath:path];
    AP_ASSERT_EQ(r.enabled, 1);
    AP_ASSERT_NS_EQ(r.proxyURL, "http://user:pass@127.0.0.1:8001");
    AP_ASSERT_NS_EQ(r.dnsMode, "local");
    AP_ASSERT_EQ(r.bypass.count, 1);
    AP_ASSERT_NS_EQ(r.apps[@"com.x"], "direct");
    AP_ASSERT_NS_EQ(r.apps[@"com.y"], "default");
}

AP_TEST(effective_mode) {
    APConfig *c = [[APConfig alloc] init];
    c.apps = @{@"a": APModeDirect, @"b": APModeProxy, @"d": APModeDefault};
    AP_ASSERT_NS_EQ([c effectiveModeForBundleID:@"a"], "direct");
    AP_ASSERT_NS_EQ([c effectiveModeForBundleID:@"b"], "proxy");
    AP_ASSERT_NS_EQ([c effectiveModeForBundleID:@"d"], "proxy");
    AP_ASSERT_NS_EQ([c effectiveModeForBundleID:@"zzz"], "proxy");
    AP_ASSERT_NS_EQ([c effectiveModeForBundleID:nil], "proxy");
    c.defaultMode = APModeDirect;
    AP_ASSERT_NS_EQ([c effectiveModeForBundleID:@"d"], "direct");
    AP_ASSERT_NS_EQ([c effectiveModeForBundleID:@"zzz"], "direct");
    AP_ASSERT_NS_EQ([c effectiveModeForBundleID:@"b"], "proxy");
}

AP_TEST(proxy_url_parse) {
    APConfig *c = [[APConfig alloc] init];
    ap_proxy_url u;
    AP_ASSERT_EQ([c proxyURLParsed:&u], 0);
    c.proxyURL = @"http://user:pass@127.0.0.1:8001";
    AP_ASSERT_EQ([c proxyURLParsed:&u], 1);
    AP_ASSERT_EQ(u.scheme, AP_PROXY_HTTP);
    AP_ASSERT_EQ(u.port, 8001);
    AP_ASSERT_STR_EQ(u.user, "user");
    c.proxyURL = @"https://127.0.0.1:443";
    AP_ASSERT_EQ([c proxyURLParsed:&u], 0);
}

AP_TEST(should_proxy_respects_enabled_mode_and_bypass) {
    APConfig *c = [[APConfig alloc] init];
    c.proxyURL = @"socks5://127.0.0.1:1080";
    c.bypass = @[@"*.apple.com", @"10.0.0.0/8"];
    c.apps = @{@"direct.app": APModeDirect};
    AP_ASSERT_EQ([c shouldProxyBundleID:@"x" host:@"google.com"], 0); // 未啟用
    c.enabled = YES;
    AP_ASSERT_EQ([c shouldProxyBundleID:@"x" host:@"google.com"], 1);
    AP_ASSERT_EQ([c shouldProxyBundleID:@"x" host:@"www.apple.com"], 0);
    AP_ASSERT_EQ([c shouldProxyBundleID:@"x" host:@"10.1.2.3"], 0);
    AP_ASSERT_EQ([c shouldProxyBundleID:@"x" host:nil], 1);
    AP_ASSERT_EQ([c shouldProxyBundleID:@"direct.app" host:@"google.com"], 0);
}

AP_TEST(remote_dns) {
    APConfig *c = [[APConfig alloc] init];
    c.proxyURL = @"socks5://127.0.0.1:1080";
    AP_ASSERT_EQ(c.remoteDNS, 0);
    c.proxyURL = @"socks5h://127.0.0.1:1080";
    AP_ASSERT_EQ(c.remoteDNS, 1);
    c.dnsMode = APDNSLocal;
    AP_ASSERT_EQ(c.remoteDNS, 0);
    c.proxyURL = @"http://127.0.0.1:8080";
    c.dnsMode = APDNSFakeIP;
    AP_ASSERT_EQ(c.remoteDNS, 1);
}

AP_TEST(bypass_text_roundtrip) {
    APConfig *c = [[APConfig alloc] init];
    c.bypassText = @"*.apple.com\n\n  10.0.0.0/8  \nlocalhost";
    AP_ASSERT_EQ(c.bypass.count, 3);
    AP_ASSERT_NS_EQ(c.bypass[1], "10.0.0.0/8");
    AP_ASSERT_NS_EQ(c.bypassText, "*.apple.com\n10.0.0.0/8\nlocalhost");
}

AP_TEST(bypass_text_empty_clears) {
    APConfig *c = [[APConfig alloc] init];
    c.bypass = @[@"x.com"];
    c.bypassText = @" \n\n\t";
    AP_ASSERT_EQ(c.bypass.count, 0);
    AP_ASSERT_NS_EQ(c.bypassText, "");
    c.bypassText = nil;
    AP_ASSERT_EQ(c.bypass.count, 0);
}

AP_TEST(socks_alias_url_parses) {
    APConfig *c = [[APConfig alloc] init];
    c.proxyURL = @"socks://MGI2ZjI1ZGI6OTJmMTg0NTI2N2Qx@35.209.193.201:23959";
    ap_proxy_url u;
    AP_ASSERT_EQ([c proxyURLParsed:&u], 1);
    AP_ASSERT_EQ(u.scheme, AP_PROXY_SOCKS5);
    AP_ASSERT_STR_EQ(u.user, "0b6f25db");
    AP_ASSERT_STR_EQ(u.pass, "92f1845267d1");
    c.proxyURL = @"ftp://127.0.0.1:1";
    AP_ASSERT_EQ([c proxyURLParsed:&u], 0);
}

AP_TEST(config_path_ends_with_json) {
    AP_ASSERT([[[APConfig configPathBesideImage] lastPathComponent] isEqualToString:@"AppProxy.json"]);
}

int main(void) {
    @autoreleasepool {
        AP_RUN(defaults_when_file_missing);
        AP_RUN(loads_valid_json);
        AP_RUN(bad_json_falls_back_to_defaults);
        AP_RUN(partial_json_uses_defaults_for_missing_fields);
        AP_RUN(save_roundtrip);
        AP_RUN(effective_mode);
        AP_RUN(proxy_url_parse);
        AP_RUN(should_proxy_respects_enabled_mode_and_bypass);
        AP_RUN(remote_dns);
        AP_RUN(bypass_text_roundtrip);
        AP_RUN(bypass_text_empty_clears);
        AP_RUN(config_path_ends_with_json);
        AP_RUN(socks_alias_url_parses);
        AP_SUMMARY();
    }
}
