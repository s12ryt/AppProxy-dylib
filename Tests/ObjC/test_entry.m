// test_entry.m — APEntry 入口流程測試（R6）
// 案例：guest 判定依 CFFIXED_USER_HOME / 缺檔回 nil / 解析 JSON 欄位 / nil 設定時 URLSession 不注入且 socket 直連 /
//      套用設定後 URLSession 含代理字典且 connect 經 mock SOCKS5 轉送 / 非 guest 行程啟動時不載入 dylib 旁的設定 /
//      CFFIXED_USER_HOME 等於 LC_HOME_PATH 視為 LC 主行程而非 guest / 啟動時 log 記錄環境變數供診斷 /
//      套用設定時代理 URL 無效會在 log 標示 / 套用設定的 log 含 fixup 模式與 ElleKit 可用性
#import <CFNetwork/CFNetwork.h>
#import <Foundation/Foundation.h>

#import "APEntry.h"
#import "APLog.h"
#include "ap_hook_util.h"
#include "ap_test.h"
#include "mock_server.h"

#define KEY(cf) (__bridge NSString *)(cf)

static NSString *write_json(NSDictionary *dict) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ap_entry_test.json"];
    [[NSJSONSerialization dataWithJSONObject:dict options:0 error:nil] writeToFile:path atomically:YES];
    return path;
}

AP_TEST(guest_detection_follows_env) {
    unsetenv("CFFIXED_USER_HOME");
    AP_ASSERT(!APEntryIsGuestProcess());
    setenv("CFFIXED_USER_HOME", "/tmp/guest", 1);
    AP_ASSERT(APEntryIsGuestProcess());
    unsetenv("CFFIXED_USER_HOME");
}

AP_TEST(guest_detection_uses_lc_home) {
    setenv("CFFIXED_USER_HOME", "/tmp/lc_home", 1);
    setenv("LC_HOME_PATH", "/tmp/lc_home", 1);
    AP_ASSERT(!APEntryIsGuestProcess()); // LC 主行程即使帶 CFFIXED_USER_HOME 也等於自身家目錄
    setenv("CFFIXED_USER_HOME", "/tmp/guest_container", 1);
    AP_ASSERT(APEntryIsGuestProcess()); // guest 的家目錄必不同於 LC 的家目錄
    unsetenv("LC_HOME_PATH");
    AP_ASSERT(APEntryIsGuestProcess()); // 無 LC_HOME_PATH（非 LC 環境）時只看 CFFIXED_USER_HOME
    unsetenv("CFFIXED_USER_HOME");
}

AP_TEST(load_config_missing_file_is_nil) {
    AP_ASSERT(APEntryLoadConfigAtPath(@"/nonexistent/AppProxy.json") == nil);
}

AP_TEST(load_config_parses_json) {
    NSString *path = write_json(@{
        @"enabled" : @YES,
        @"proxyURL" : @"socks5://127.0.0.1:1080",
        @"dnsMode" : @"fakeip",
        @"bypass" : @[@"*.local"],
    });
    APConfig *c = APEntryLoadConfigAtPath(path);
    AP_ASSERT(c != nil);
    AP_ASSERT(c.enabled);
    AP_ASSERT_NS_EQ(c.proxyURL, "socks5://127.0.0.1:1080");
    AP_ASSERT_NS_EQ(c.dnsMode, "fakeip");
    AP_ASSERT_EQ(c.bypass.count, 1);
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
}

AP_TEST(install_nil_config_passthrough) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    APEntryInstallConfig(nil);
    ap_connect_listener_directly(port, 1); // 無設定：直連監聽埠成功，未經代理
    close(lfd);
    NSDictionary *d = [NSURLSessionConfiguration defaultSessionConfiguration].connectionProxyDictionary;
    AP_ASSERT(d[KEY(kCFStreamPropertySOCKSProxyHost)] == nil);
}

AP_TEST(install_config_wires_urlsession_and_socket) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    NSString *path = write_json(@{@"enabled" : @YES, @"proxyURL" : ap_socks_url(port, nil), @"dnsMode" : @"local"});
    APEntryInstallConfig(APEntryLoadConfigAtPath(path));
    NSDictionary *d = [NSURLSessionConfiguration defaultSessionConfiguration].connectionProxyDictionary;
    AP_ASSERT_NS_EQ(d[KEY(kCFStreamPropertySOCKSProxyHost)], "127.0.0.1");
    AP_ASSERT_EQ([d[KEY(kCFStreamPropertySOCKSProxyPort)] intValue], port);
    int fd = ap_connect_target();
    AP_ASSERT(fd >= 0);
    if (fd >= 0) {
        AP_ASSERT(ap_echo_roundtrip(fd) == 0);
        close(fd);
    }
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_STR_EQ(rec.target_host, "127.0.0.1");
    AP_ASSERT_EQ(rec.target_port, kAPTargetPort);
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
}

AP_TEST(start_without_guest_env_installs_nothing) {
    APEntryInstallConfig(nil);
    NSString *path = [APConfig configPathBesideImage];
    [[NSJSONSerialization dataWithJSONObject:@{@"enabled" : @YES, @"proxyURL" : @"socks5://127.0.0.1:1"} options:0 error:nil]
        writeToFile:path atomically:YES];
    unsetenv("CFFIXED_USER_HOME");
    APEntryStart();
    NSDictionary *d = [NSURLSessionConfiguration defaultSessionConfiguration].connectionProxyDictionary;
    AP_ASSERT(d[KEY(kCFStreamPropertySOCKSProxyHost)] == nil);
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
}

AP_TEST(start_logs_environment) {
    NSString *log = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ap_entry_env.log"];
    APLogSetPath(log);
    setenv("LC_HOME_PATH", "/tmp/lc_home", 1);
    APEntryStart(); // 非 guest：只記錄，不安裝任何攔截
    NSString *text = [NSString stringWithContentsOfFile:log encoding:NSUTF8StringEncoding error:nil];
    AP_ASSERT([text containsString:@"guest=0"]);
    AP_ASSERT([text containsString:@"LC_HOME_PATH=/tmp/lc_home"]);
    AP_ASSERT([text containsString:@"CFFIXED_USER_HOME="]);
    unsetenv("LC_HOME_PATH");
    APLogSetPath(nil);
    [[NSFileManager defaultManager] removeItemAtPath:log error:nil];
}

AP_TEST(install_flags_invalid_proxy_url) {
    NSString *log = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ap_entry_badurl.log"];
    APLogSetPath(log);
    APConfig *c = [[APConfig alloc] init];
    c.enabled = YES;
    c.proxyURL = @"ftp://127.0.0.1:1";
    APEntryInstallConfig(c);
    APEntryInstallConfig([[APConfig alloc] init]); // 還原為未啟用，避免影響後續案例
    NSString *text = [NSString stringWithContentsOfFile:log encoding:NSUTF8StringEncoding error:nil];
    AP_ASSERT([text containsString:@"invalid proxy URL"]);
    APLogSetPath(nil);
    [[NSFileManager defaultManager] removeItemAtPath:log error:nil];
}

AP_TEST(install_logs_environment) {
    ap_log_begin();
    APEntryInstallConfig(ap_cfg(@"socks5://127.0.0.1:1", APDNSLocal));
    NSString *log = ap_log_end();
    AP_ASSERT([log containsString:@"chained="]);
    AP_ASSERT([log containsString:@"ellekit="]);
    APEntryInstallConfig([[APConfig alloc] init]); // 還原為未啟用，避免影響後續案例
}

int main(void) {
    AP_RUN(guest_detection_follows_env);
    AP_RUN(guest_detection_uses_lc_home);
    AP_RUN(load_config_missing_file_is_nil);
    AP_RUN(load_config_parses_json);
    AP_RUN(install_nil_config_passthrough);
    AP_RUN(install_config_wires_urlsession_and_socket);
    AP_RUN(start_without_guest_env_installs_nothing);
    AP_RUN(start_logs_environment);
    AP_RUN(install_flags_invalid_proxy_url);
    AP_RUN(install_logs_environment);
    AP_SUMMARY();
}
