// APEntry.m — dylib 入口流程實作
// 功能：
//   APEntryIsGuestProcess        有 CFFIXED_USER_HOME 且不同於 LC_HOME_PATH 即 LC guest app 行程（LC 主行程的家目錄必等於 LC_HOME_PATH）
//   APEntryLoadConfigAtPath:     設定檔存在才載入，否則回 nil
//   APEntryInstallConfig         套用設定並安裝 URLSession / socket 攔截；啟用但代理 URL 無效時在 log 標示
//   APEntryStart                 constructor 進入點：記錄 bundle / 環境變數診斷 log；guest 載設定裝攔截，非 guest 不做事
#import "APEntry.h"

#import "APConfig.h"
#import "APHookSocket.h"
#import "APHookURLSession.h"
#import "APLog.h"

#include <stdlib.h>
#include <string.h>

BOOL APEntryIsGuestProcess(void) {
    const char *cf = getenv("CFFIXED_USER_HOME"), *lcHome = getenv("LC_HOME_PATH");
    return cf && (!lcHome || strcmp(cf, lcHome) != 0); // LC 主行程即使帶 CFFIXED_USER_HOME 也等於自身家目錄
}

APConfig *APEntryLoadConfigAtPath(NSString *path) {
    return [NSFileManager.defaultManager fileExistsAtPath:path] ? [APConfig loadFromPath:path] : nil;
}

void APEntryInstallConfig(APConfig *config) {
    NSString *bundleID = NSBundle.mainBundle.bundleIdentifier;
    APLog(@"hooks: bundle=%@ enabled=%d proxy=%@ dns=%@", bundleID, config.enabled, config.proxyURL, config.dnsMode);
    ap_proxy_url u;
    if (config.enabled && ![config proxyURLParsed:&u]) {
        APLog(@"config: invalid proxy URL (need socks5:// socks5h:// socks:// or http://user:pass@host:port)");
    }
    [APHookURLSession setCurrentConfig:config];
    [APHookURLSession setCurrentBundleID:bundleID];
    [APHookSocket setCurrentConfig:config];
    [APHookSocket setCurrentBundleID:bundleID];
    [APHookURLSession install];
    [APHookSocket install];
}

void APEntryStart(void) {
    BOOL guest = APEntryIsGuestProcess();
    NSString *path = [APConfig configPathBesideImage];
    APLog(@"loaded: bundle=%@ guest=%d config=%@", NSBundle.mainBundle.bundleIdentifier, guest, path);
    APLog(@"env: HOME=%s CFFIXED_USER_HOME=%s LC_HOME_PATH=%s", getenv("HOME") ?: "-", getenv("CFFIXED_USER_HOME") ?: "-",
          getenv("LC_HOME_PATH") ?: "-");
    if (!guest) return;
    APConfig *config = APEntryLoadConfigAtPath(path);
    APLog(@"config %@: %@", config ? @"loaded" : @"missing, pass-through", path);
    APEntryInstallConfig(config);
}
