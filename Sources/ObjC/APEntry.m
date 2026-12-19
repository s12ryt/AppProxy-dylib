// APEntry.m — dylib 入口流程實作
// 功能：
//   APEntryIsGuestProcess        有 CFFIXED_USER_HOME 即 LC guest app 行程
//   APEntryLoadConfigAtPath:     設定檔存在才載入，否則回 nil
//   APEntryInstallConfig         套用設定並安裝 URLSession / socket 攔截
//   APEntryStart                 constructor 進入點：guest 裝攔截、LC 行程裝 UI
//   APEntryInstallUI             弱符號，由 iOS UI 層實作；不存在時略過
#import "APEntry.h"

#import "APConfig.h"

BOOL APEntryIsGuestProcess(void) {
    return NO;
}

APConfig *APEntryLoadConfigAtPath(NSString *path) {
    (void)path;
    return nil;
}

void APEntryInstallConfig(APConfig *config) {
    (void)config;
}

void APEntryStart(void) {
}
