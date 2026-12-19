// AppProxy.m — AppProxy.dylib 入口
// 功能：
//   ap_entry（constructor）—— dylib 載入時呼叫 APEntryStart()：guest 行程裝網路攔截（LC 行程的 UI 由 APUIEntry.m 自帶 constructor）
#import <Foundation/Foundation.h>

#import "APEntry.h"

__attribute__((constructor)) static void ap_entry(void) {
    APEntryStart();
}
