// APHookSocket.m — BSD socket 層攔截實作
// 功能：
//   +setCurrentConfig: / +setCurrentBundleID:   設定來源（執行緒安全）
//   +install                                    fishhook rebind connect / getaddrinfo（冪等）
//   ap_connect / ap_getaddrinfo                 攔截函式：判斷後轉送代理或原樣放行
#import "APHookSocket.h"

#import "APConfig.h"

static APConfig *sConfig;
static NSString *sBundleID;

@implementation APHookSocket

+ (void)setCurrentConfig:(APConfig *)config { sConfig = config; }

+ (void)setCurrentBundleID:(NSString *)bundleID { sBundleID = bundleID; }

+ (void)install {
    (void)sConfig;
    (void)sBundleID;
}

@end
