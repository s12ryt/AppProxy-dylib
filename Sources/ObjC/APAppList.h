// APAppList.h — 掃描 LiveContainer 內安裝的 app 清單（供設定頁逐 app 設定模式）
// 功能：
//   APAppListItem                          bundleID + displayName
//   +scanDirectories:                      掃各目錄下 *.app 的 Info.plist，依 displayName 排序、同 bundleID 去重
#import <Foundation/Foundation.h>

@interface APAppListItem : NSObject
@property (nonatomic, copy, readonly) NSString *bundleID;
@property (nonatomic, copy, readonly) NSString *displayName;
@end

@interface APAppList : NSObject
+ (NSArray<APAppListItem *> *)scanDirectories:(NSArray<NSString *> *)directories;
@end
