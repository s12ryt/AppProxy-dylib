// APBypassEditorViewController.m — 略過清單編輯頁
// 功能：
//   1. -initWithConfig:        保留設定
//   2. -viewDidLoad            全區域 UITextView（等寬字體、關閉自動修正 / 自動大寫），貼齊 safe area 與鍵盤
//   3. -textViewDidChange:     即時寫回 config.bypassText（返回上一頁即生效於記憶體，仍需在設定頁按「儲存」）
#import "APBypassEditorViewController.h"
#import "APConfig.h"

@interface APBypassEditorViewController ()
@property (nonatomic, strong) APConfig *config;
@end

@implementation APBypassEditorViewController

- (instancetype)initWithConfig:(APConfig *)config {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _config = config;
        self.title = @"略過清單";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UITextView *textView = [[UITextView alloc] init];
    textView.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
    textView.autocorrectionType = UITextAutocorrectionTypeNo;
    textView.autocapitalizationType = UITextAutocapitalizationTypeNone;
    textView.keyboardType = UIKeyboardTypeURL;
    textView.text = self.config.bypassText;
    textView.delegate = self;
    textView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:textView];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [textView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [textView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [textView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [textView.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor],
    ]];
}

- (void)textViewDidChange:(UITextView *)textView {
    self.config.bypassText = textView.text;
}

@end
