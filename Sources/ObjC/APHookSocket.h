// APHooSocket.h — BSD socket 層攔截（fishhook）
// 功能：
//   +install                 rebind connect / getaddrinfo（冪等；需在建立任何連線前呼叫）
//   +setCurrentConfig:       設定來源（nil 或未啟用 = 全部原樣放行）
//   +setCurrentBundleID:     判斷 per-app 模式用的 bundle ID
@interface APHooSocket : NSObject

+ (void)setCurrentConfig:(APConfig *)config;
+ (void)setCurrentBundleID:(NSString *)bundleID;
+ (void)install;

@end
