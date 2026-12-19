// APUIEntry.m — LC 主行程 UI 入口（強定義，覆蓋 APEntry.m 的弱定義 APEntryInstallUI）
// 功能：
//   1. APEntryInstallUI                  監聽啟動 / Scene 啟用通知，冪等確保浮動按鈕在 key window 上
//   2. ap_key_window / ap_find_button    取前景 key window；依 tag 尋找既有浮鈕
//   3. APFloatingButton                  44pt 圓鈕：可拖曳（夾在 safe area 內、位置存 NSUserDefaults）、點擊開設定頁
//   4. ap_present_settings               從最頂層 VC present 設定導覽控制器（已開啟則略過）
#import <UIKit/UIKit.h>
#import "APConfig.h"
#import "APEntry.h"
#import "APSettingsViewController.h"

static const NSInteger kAPButtonTag = 0x4150;
static const CGFloat kAPButtonSize = 44;
static NSString * const kAPButtonPosKey = @"APFloatingButtonPos";

#pragma mark - 視窗與設定頁

static UIWindow *ap_key_window(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        if (windowScene.activationState == UISceneActivationStateForegroundActive && windowScene.keyWindow) return windowScene.keyWindow;
    }
    return nil;
}

static UIView *ap_find_button(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            UIView *button = [window viewWithTag:kAPButtonTag];
            if (button) return button;
        }
    }
    return nil;
}

static void ap_present_settings(void) {
    UIWindow *window = ap_key_window();
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (top.isBeingPresented || top.isBeingDismissed) return;
    UINavigationController *nav = [top isKindOfClass:UINavigationController.class] ? (UINavigationController *)top : nil;
    if ([nav.topViewController isKindOfClass:APSettingsViewController.class]) return;
    APSettingsViewController *settings = [[APSettingsViewController alloc] initWithConfig:[APConfig loadFromPath:[APConfig configPathBesideImage]]];
    [top presentViewController:[[UINavigationController alloc] initWithRootViewController:settings] animated:YES completion:nil];
}

#pragma mark - 位置

static CGPoint ap_clamp_center(CGPoint center, CGRect bounds, UIEdgeInsets safe) {
    CGFloat half = kAPButtonSize / 2;
    center.x = MIN(MAX(center.x, safe.left + half), CGRectGetWidth(bounds) - safe.right - half);
    center.y = MIN(MAX(center.y, safe.top + half), CGRectGetHeight(bounds) - safe.bottom - half);
    return center;
}

static CGPoint ap_default_center(CGRect bounds, UIEdgeInsets safe) {
    return ap_clamp_center(CGPointMake(CGRectGetMaxX(bounds) - safe.right - 16 - kAPButtonSize / 2,
                                       CGRectGetMaxY(bounds) - safe.bottom - 100 - kAPButtonSize / 2), bounds, safe);
}

#pragma mark - 浮動按鈕

@interface APFloatingButton : UIButton
@property (nonatomic) CGPoint panOrigin;
@end

@implementation APFloatingButton

- (instancetype)init {
    if ((self = [super initWithFrame:CGRectMake(0, 0, kAPButtonSize, kAPButtonSize)])) {
        UIButtonConfiguration *style = [UIButtonConfiguration filledButtonConfiguration];
        style.image = [[UIImage systemImageNamed:@"network"] imageWithConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium]];
        style.baseBackgroundColor = UIColor.systemBlueColor;
        style.baseForegroundColor = UIColor.whiteColor;
        style.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        self.configuration = style;
        self.tag = kAPButtonTag;
        self.accessibilityIdentifier = @"APFloatingButton";
        self.accessibilityLabel = @"AppProxy 設定";
        [self addTarget:self action:@selector(ap_tapped) forControlEvents:UIControlEventTouchUpInside];
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(ap_pan:)]];
    }
    return self;
}

- (void)ap_tapped {
    ap_present_settings();
}

- (void)ap_pan:(UIPanGestureRecognizer *)pan {
    UIView *root = self.superview;
    if (!root) return;
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            self.panOrigin = self.center;
            break;
        case UIGestureRecognizerStateChanged: {
            CGPoint shift = [pan translationInView:root];
            self.center = ap_clamp_center(CGPointMake(self.panOrigin.x + shift.x, self.panOrigin.y + shift.y), root.bounds, root.safeAreaInsets);
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
            [[NSUserDefaults standardUserDefaults] setObject:NSStringFromCGPoint(self.center) forKey:kAPButtonPosKey];
            break;
        default:
            break;
    }
}

@end

#pragma mark - 入口

static void ap_ensure_button(void) {
    if (ap_find_button()) return;
    UIWindow *window = ap_key_window();
    if (!window) return;
    APFloatingButton *button = [[APFloatingButton alloc] init];
    [window addSubview:button];
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kAPButtonPosKey];
    CGPoint center = saved ? CGPointFromString(saved) : ap_default_center(window.bounds, window.safeAreaInsets);
    button.center = ap_clamp_center(center, window.bounds, window.safeAreaInsets);
}

void APEntryInstallUI(void) {
    if (!NSClassFromString(@"UIApplication")) return;
    void (^ensure)(NSNotification *) = ^(NSNotification *note) {
        (void)note;
        dispatch_async(dispatch_get_main_queue(), ^{ ap_ensure_button(); });
    };
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:ensure];
    [center addObserverForName:UISceneDidActivateNotification object:nil queue:nil usingBlock:ensure];
    dispatch_async(dispatch_get_main_queue(), ^{ ap_ensure_button(); });
}
