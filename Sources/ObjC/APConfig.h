// APConfig.h — 設定模型（AppProxy.json）
// 功能：
//   APModeProxy / APModeDirect / APModeDefault、APDNSLocal / APDNSFakeIP / APDNSAuto   常數
//   +configPathBesideImage                 設定檔路徑（與 dylib 同目錄的 AppProxy.json）
//   +loadFromPath: / -saveToPath:          載入（缺檔 / 壞 JSON / 缺欄位皆容錯）/ 原子儲存
//   -proxyURLParsed:                       以 APProxyURL 解析 proxyURL
//   -effectiveModeForBundleID:             依 apps 覆寫與 defaultMode 得出 proxy / direct
//   -shouldProxyBundleID:host:             是否走代理（已啟用 + 模式為 proxy + host 未略過）
//   -remoteDNS                             是否由代理端解析（dnsMode=fakeip，或 auto 且 URL 為 socks5h）
//   -bypassText / -setBypassText:          略過清單的換行文字版（設定頁編輯用）
#import <Foundation/Foundation.h>
#include "APProxyURL.h"

extern NSString *const APModeProxy;
extern NSString *const APModeDirect;
extern NSString *const APModeDefault;
extern NSString *const APDNSLocal;
extern NSString *const APDNSFakeIP;
extern NSString *const APDNSAuto;

@interface APConfig : NSObject

@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, copy) NSString *proxyURL;
@property (nonatomic, copy) NSString *dnsMode;
@property (nonatomic, copy) NSArray<NSString *> *bypass;
@property (nonatomic, copy) NSString *defaultMode;
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *apps; // bundleId → APMode

+ (NSString *)configPathBesideImage;
+ (instancetype)loadFromPath:(NSString *)path;
- (BOOL)saveToPath:(NSString *)path;
- (BOOL)proxyURLParsed:(ap_proxy_url *)out;
- (NSString *)effectiveModeForBundleID:(NSString *)bundleID;
- (BOOL)shouldProxyBundleID:(NSString *)bundleID host:(NSString *)host;
- (BOOL)remoteDNS;
- (NSString *)bypassText;
- (void)setBypassText:(NSString *)text;

@end
