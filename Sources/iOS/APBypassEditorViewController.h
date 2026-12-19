// APBypassEditorViewController.h — 略過清單編輯頁（每行一條規則：網域、*.網域 或 CIDR）
// 功能：
//   -initWithConfig:   以既有設定建立，編輯文字即時寫回 config.bypassText
#import <UIKit/UIKit.h>
@class APConfig;

@interface APBypassEditorViewController : UIViewController <UITextViewDelegate>
- (instancetype)initWithConfig:(APConfig *)config;
@end
