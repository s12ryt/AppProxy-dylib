// APSettingsViewController.m — 設定頁（InsetGrouped 表格）
// 功能：
//   1. -initWithConfig:                     保留設定、掃描 LC app 清單、導覽列「關閉 / 儲存」
//   2. APAppDirectories                      LC app 安裝目錄：Documents/Applications + 各 app group 的 LiveContainer/Applications
//   3. 表格資料來源                          第一區：啟用、代理 URL、DNS 解析、預設模式、略過清單；第二區：每個 App 一列顯示模式
//   4. 控制項 target / action                switch、segmented、文字欄變更即寫回 config
//   5. -tableView:didSelectRow:             略過清單 push 編輯器；App 列循環 跟隨預設 → 代理 → 直連
//   6. -ap_close / -ap_save / -ap_alert    關閉頁面；儲存到 dylib 旁的 AppProxy.json（啟用時先驗證代理 URL；失敗以警示告知）
//   7. 模式 / DNS 對照                       APModeTitle、APDNSIndex、APDNSMode；第二區 footer 顯示版本（AP_VERSION）
#import "APSettingsViewController.h"
#ifndef AP_VERSION
#define AP_VERSION "dev"
#endif
#import "APAppList.h"
#import "APBypassEditorViewController.h"
#import "APConfig.h"
#import "APLog.h"

typedef NS_ENUM(NSInteger, APSettingsRow) { APRowEnabled, APRowProxyURL, APRowDNS, APRowDefaultMode, APRowBypass };

static NSString *APModeTitle(NSString *mode) {
    return [mode isEqualToString:APModeProxy] ? @"代理" : [mode isEqualToString:APModeDirect] ? @"直連" : @"跟隨預設";
}

static NSInteger APDNSIndex(NSString *mode) {
    return [mode isEqualToString:APDNSLocal] ? 0 : [mode isEqualToString:APDNSFakeIP] ? 1 : 2;
}

static NSString *APDNSMode(NSInteger index) {
    return (@[APDNSLocal, APDNSFakeIP, APDNSAuto])[index];
}

static NSArray<NSString *> *APAppDirectories(void) {
    NSMutableArray<NSString *> *dirs = [NSMutableArray array];
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    if (docs) [dirs addObject:[docs stringByAppendingPathComponent:@"Applications"]];
    for (NSString *group in @[@"group.com.rileytestut.AltStore", @"group.com.SideStore.SideStore"]) {
        NSURL *container = [NSFileManager.defaultManager containerURLForSecurityApplicationGroupIdentifier:group];
        if (container) [dirs addObject:[container URLByAppendingPathComponent:@"LiveContainer/Applications"].path];
    }
    return dirs;
}

@interface APSettingsViewController () <UITextFieldDelegate>
@property (nonatomic, strong) APConfig *config;
@property (nonatomic, copy) NSArray<APAppListItem *> *apps;
@end

@implementation APSettingsViewController

- (instancetype)initWithConfig:(APConfig *)config {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _config = config ?: [[APConfig alloc] init];
        _apps = [APAppList scanDirectories:APAppDirectories()];
        self.title = @"AppProxy";
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(ap_close)];
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(ap_save)];
        self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    }
    return self;
}

#pragma mark - 控制項事件

- (void)ap_enabledChanged:(UISwitch *)sender { self.config.enabled = sender.on; }
- (void)ap_proxyURLChanged:(UITextField *)sender { self.config.proxyURL = sender.text; }
- (void)ap_dnsChanged:(UISegmentedControl *)sender { self.config.dnsMode = APDNSMode(sender.selectedSegmentIndex); }
- (void)ap_defaultModeChanged:(UISegmentedControl *)sender { self.config.defaultMode = sender.selectedSegmentIndex == 1 ? APModeDirect : APModeProxy; }
- (BOOL)textFieldShouldReturn:(UITextField *)textField { [textField resignFirstResponder]; return YES; }

#pragma mark - 關閉 / 儲存

- (void)ap_close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)ap_alert:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)ap_save {
    ap_proxy_url u;
    if (self.config.enabled && ![self.config proxyURLParsed:&u]) {
        [self ap_alert:@"請填入正確的代理伺服器 URL" message:@"範例：socks5://user:pass@host:port（也接受 socks://、socks5h://、http://）"];
        return;
    }
    NSString *path = [APConfig configPathBesideImage];
    APLog(@"settings: save enabled=%d proxy=%@ dns=%@ apps=%lu → %@", self.config.enabled, self.config.proxyURL, self.config.dnsMode, (unsigned long)self.config.apps.count, path);
    if ([self.config saveToPath:path]) {
        [self dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    [self ap_alert:@"無法寫入設定" message:path];
}

#pragma mark - 表格資料來源

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    (void)tableView;
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    return section == 0 ? (NSInteger)(APRowBypass + 1) : (NSInteger)(self.apps.count ?: 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    (void)tableView;
    return section == 0 ? @"一般設定" : @"個別 App";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView;
    return section == 0 ? @"儲存後重新開啟 App 生效。未列出的 App 跟隨預設模式。" : [NSString stringWithFormat:@"AppProxy v%s", AP_VERSION];
}

- (UISegmentedControl *)ap_segmented:(NSArray<NSString *> *)titles index:(NSInteger)index action:(SEL)action {
    UISegmentedControl *control = [[UISegmentedControl alloc] initWithItems:titles];
    control.selectedSegmentIndex = index;
    [control addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    return control;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"cell"];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.detailTextLabel.text = nil;

    if (indexPath.section == 1) {
        APAppListItem *item = self.apps.count ? self.apps[indexPath.row] : nil;
        cell.textLabel.text = item.displayName ?: @"未找到 App";
        cell.detailTextLabel.text = item ? APModeTitle(self.config.apps[item.bundleID] ?: APModeDefault) : nil;
        cell.selectionStyle = item ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
        return cell;
    }
    switch (indexPath.row) {
        case APRowEnabled: {
            cell.textLabel.text = @"啟用代理";
            UISwitch *control = [[UISwitch alloc] init];
            control.on = self.config.enabled;
            [control addTarget:self action:@selector(ap_enabledChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = control;
            break;
        }
        case APRowProxyURL: {
            cell.textLabel.text = @"代理伺服器";
            UITextField *control = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 220, 34)];
            control.text = self.config.proxyURL;
            control.placeholder = @"socks5://user:pass@127.0.0.1:1080";
            control.keyboardType = UIKeyboardTypeURL;
            control.autocorrectionType = UITextAutocorrectionTypeNo;
            control.autocapitalizationType = UITextAutocapitalizationTypeNone;
            control.returnKeyType = UIReturnKeyDone;
            control.textAlignment = NSTextAlignmentRight;
            control.delegate = self;
            [control addTarget:self action:@selector(ap_proxyURLChanged:) forControlEvents:UIControlEventEditingChanged];
            cell.accessoryView = control;
            break;
        }
        case APRowDNS: {
            cell.textLabel.text = @"DNS 解析";
            cell.accessoryView = [self ap_segmented:@[@"本地", @"Fake-IP", @"自動"] index:APDNSIndex(self.config.dnsMode) action:@selector(ap_dnsChanged:)];
            break;
        }
        case APRowDefaultMode: {
            cell.textLabel.text = @"預設模式";
            cell.accessoryView = [self ap_segmented:@[@"代理", @"直連"] index:[self.config.defaultMode isEqualToString:APModeDirect] ? 1 : 0 action:@selector(ap_defaultModeChanged:)];
            break;
        }
        case APRowBypass: {
            cell.textLabel.text = @"略過清單";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu 筆", (unsigned long)self.config.bypass.count];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            break;
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if (indexPath.row == APRowBypass) [self.navigationController pushViewController:[[APBypassEditorViewController alloc] initWithConfig:self.config] animated:YES];
        return;
    }
    APAppListItem *item = self.apps.count ? self.apps[indexPath.row] : nil;
    if (!item) return;
    NSString *current = self.config.apps[item.bundleID] ?: APModeDefault;
    NSString *next = [current isEqualToString:APModeDefault] ? APModeProxy : [current isEqualToString:APModeProxy] ? APModeDirect : APModeDefault;
    NSMutableDictionary *apps = [self.config.apps mutableCopy];
    if ([next isEqualToString:APModeDefault]) [apps removeObjectForKey:item.bundleID]; else apps[item.bundleID] = next;
    self.config.apps = apps;
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}

@end
