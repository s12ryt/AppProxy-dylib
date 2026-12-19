// AppProxy.m — AppProxy.dylib 入口
// 功能：
//   ap_entry（constructor）—— dylib 載入時呼叫 APEntryStart()：guest 行程裝網路攔截、LC 行程裝 UI
#import <Foundation/Foundation.h>

#import "APEntry.h"

__attribute__((constructor)) static void ap_entry(void) {
    APEntryStart();
}
