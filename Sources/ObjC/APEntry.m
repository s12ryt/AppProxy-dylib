// APEntry.m — dylib 入口流程實作
// 功能：
//   APEntryIsGuestProcess        有 CFFIXED_USER_HOME 即 LC guest app 行程
//   APEntryLoadConfigAtPath:     設定檔存在才載入，否則回 nil
//   APEntryInstallConfig         套用設定並安裝 URLSession / socket 攔截
//   APEntryStart                 constructor 進入點：guest 裝攔截、LC 行程裝 UI
//   APEntryInstallUI             弱定義（空），iOS UI 層的強定義會覆蓋
#import "APEntry.h"

#import "APConfig.h"
#import "APHookSocket.h"
#import "APHookURLSession.h"

#include <stdlib.h>

BOOL APEntryIsGuestProcess(void) {
    return getenv("CFFIXED_USER_HOME") != NULL;
}

APConfig *APEntryLoadConfigAtPath(NSString *path) {
    return [NSFileManager.defaultManager fileExistsAtPath:path] ? [APConfig loadFromPath:path] : nil;
}

void APEntryInstallConfig(APConfig *config) {
    NSString *bundleID = NSBundle.mainBundle.bundleIdentifier;
    [APHookURLSession setCurrentConfig:config];
    [APHookURLSession setCurrentBundleID:bundleID];
    [APHookSocket setCurrentConfig:config];
    [APHookSocket setCurrentBundleID:bundleID];
    [APHookURLSession install];
    [APHookSocket install];
}

void APEntryStart(void) {
    if (APEntryIsGuestProcess()) {
        APEntryInstallConfig(APEntryLoadConfigAtPath([APConfig configPathBesideImage]));
    } else {
        APEntryInstallUI();
    }
}

__attribute__((weak)) void APEntryInstallUI(void) {}
