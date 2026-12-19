// APAppList.m — app 清單掃描實作
// 功能：
//   +scanDirectories:                      依序掃 *.app → 讀 Info.plist → 建item → 依 displayName 排序（去重：先掃到的優先）
#import "APAppList.h"

@implementation APAppListItem
@end

@implementation APAppList

+ (NSArray<APAppListItem *> *)scanDirectories:(NSArray<NSString *> *)directories {
    return @[];
}

@end
