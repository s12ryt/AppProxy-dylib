// APEntry.h — dylib 入口流程
// 功能：
//   APEntryIsGuestProcess()     有 CFFIXED_USER_HOME 即 LC guest app 行程（LC 自身 UI 行程沒有）
//   APEntryLoadConfigAtPath:    設定檔存在才載入，缺檔回 nil
//   APEntryInstallConfig        套用設定並安裝 URLSession / socket 攔截（nil = 全部放行）
//   APEntryStart()              constructor 進入點：guest 載設定裝攔截；LC 行程交給 APEntryInstallUI
//   APEntryInstallUI            弱符號，由 Sources/iOS/APUIEntry.m 提供強定義；不存在時略過
#import <Foundation/Foundation.h>

@class APConfig;

extern void APEntryInstallUI(void) __attribute__((weak_import));

BOOL APEntryIsGuestProcess(void);
APConfig *APEntryLoadConfigAtPath(NSString *path);
void APEntryInstallConfig(APConfig *config);
void APEntryStart(void);
