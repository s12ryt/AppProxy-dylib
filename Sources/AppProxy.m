// AppProxy.m — AppProxy.dylib 入口
// 功能：
//   ap_entry（constructor）—— dylib 載入時執行；角色判定與攔截安裝於後續輪次加入
#import <Foundation/Foundation.h>

__attribute__((constructor)) static void ap_entry(void) {
    NSLog(@"[AppProxy] loaded");
}
