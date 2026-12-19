// APHookURLSession.m — NSURLSession 系統層代理注入實作
// 功能：
//   +proxyDictionaryForConfig:   依 proxyURL 組 CFNetwork 代理字典
//   +install                    swizzle default / ephemeral SessionConfiguration
//   ap_swizzled_configuration   工廠方法替身：copy 原結果並注入代理字典
#import "APHookURLSession.h"

@implementation APHookURLSession

+ (NSDictionary *)proxyDictionaryForConfig:(APConfig *)config {
    return nil;
}

+ (void)setCurrentBundleID:(NSString *)bundleID {}

+ (void)setCurrentConfig:(APConfig *)config {}

+ (void)install {}

@end
