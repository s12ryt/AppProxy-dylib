// APEntry.m — dylib 入口流程實作
// 功能：
//   APEntryIsGuestProcess        有 CFFIXED_USER_HOME 即 LC guest app 行程
//   APEntryLoadConfigAtPath:     設定檔存在才載入，否則回 nil
//   APEntryInstallConfig         套用設定並安裝 URLSession / socket 攔截
//   APEntryStart                 constructor 進入點：guest 載設定裝攔截，每步寫診斷 log；非 guest 不做事
#import "APEntry.h"

#import "APConfig.h"
#import "APHookSocket.h"
#import "APHookURLSession.h"
#import "APLog.h"

#include <stdlib.h>

BOOL APEntryIsGuestProcess(void) {
    return getenv("CFFIXED_USER_HOME") != NULL;
}

APConfig *APEntryLoadConfigAtPath(NSString *path) {
    return [NSFileManager.defaultManager fileExistsAtPath:path] ? [APConfig loadFromPath:path] : nil;
}

void APEntryInstallConfig(APConfig *config) {
    NSString *bundleID = NSBundle.mainBundle.bundleIdentifier;
    APLog(@"hooks: bundle=%@ enabled=%d proxy=%@ dns=%@", bundleID, config.enabled, config.proxyURL, config.dnsMode);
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
    if (!guest) return;
    APConfig *config = APEntryLoadConfigAtPath(path);
    APLog(@"config %@: %@", config ? @"loaded" : @"missing, pass-through", path);
    APEntryInstallConfig(config);
}
