// APHookSocket.m — BSD socket 層攔截實作（RED stub）
// 功能：
//   +setCurrentConfig: / +setCurrentBundleID:   設定來源
//   +install                                    尚未實作：不 rebind 任何符號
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
