// APHookURLSession.m — NSURLSession 系統層代理注入實作（RED stub）
// 功能：
//   +proxyDictionaryForConfig:   尚未實作：一律回 nil
//   +install                    尚未實作：不 swizzle
#import "APHookURLSession.h"

@implementation APHookURLSession

+ (NSDictionary *)proxyDictionaryForConfig:(APConfig *)config {
    return nil;
}

+ (void)setCurrentBundleID:(NSString *)bundleID {}

+ (void)setCurrentConfig:(APConfig *)config {}

+ (void)install {}

@end
