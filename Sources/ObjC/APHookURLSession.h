// APHookURLSession.h — NSURLSession 系統層代理注入
// 功能：
//   +proxyDictionaryForConfig:   依 proxyURL 產生 CFNetwork 代理字典（SOCKS5 / HTTP CONNECT，含帳密）
//                                未啟用、網址無法解析或 bundle 模式非 proxy 時回 nil
//   +setCurrentBundleID:        指定用來判斷 per-app 模式的 bundle ID（nil = mainBundle）
//   +setCurrentConfig:          設定 swizzle 所用的設定（nil = 不注入）
//   +install                    swizzle NSURLSessionConfiguration 的 default / ephemeral 工廠方法（冪等）
#import <Foundation/Foundation.h>

@class APConfig;

@interface APHookURLSession : NSObject

+ (NSDictionary *)proxyDictionaryForConfig:(APConfig *)config;
+ (void)setCurrentBundleID:(NSString *)bundleID;
+ (void)setCurrentConfig:(APConfig *)config;
+ (void)install;

@end
