// APSettingsViewController.h — 設定頁（由浮動按鈕開啟）
// 功能：
//   -initWithConfig:   以既有設定建立（nil 則用預設值），掃描 LC app 清單供逐 App 設定
#import <UIKit/UIKit.h>
@class APConfig;

NS_ASSUME_NONNULL_BEGIN

@interface APSettingsViewController : UITableViewController
- (instancetype)initWithConfig:(nullable APConfig *)config;
@end

NS_ASSUME_NONNULL_END
