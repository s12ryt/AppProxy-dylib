// APEntry.h — dylib 入口流程
// 功能：
//   APEntryIsGuestProcess()     有 CFFIXED_USER_HOME 即 LC guest app 行程（LC 自身 UI 行程沒有）
//   APEntryLoadConfigAtPath:    設定檔存在才載入，缺檔回 nil
//   APEntryInstallConfig        套用設定並安裝 URLSession / socket 攔截（nil = 全部放行）
//   APEntryStart()              constructor 進入點：guest 載設定裝攔截並寫診斷 log；非 guest 不做事
//   （LC 自身行程的浮動按鈕由 Sources/iOS/APUIEntry.m 自己的 constructor 負責）
#import <Foundation/Foundation.h>

@class APConfig;

BOOL APEntryIsGuestProcess(void);
APConfig *APEntryLoadConfigAtPath(NSString *path);
void APEntryInstallConfig(APConfig *config);
void APEntryStart(void);
