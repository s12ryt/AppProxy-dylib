// APConfig.m — 設定模型實作（R4 stub：全部回預設值 / NO）
#import "APConfig.h"

NSString *const APModeProxy = @"proxy";
NSString *const APModeDirect = @"direct";
NSString *const APModeDefault = @"default";
NSString *const APDNSLocal = @"local";
NSString *const APDNSFakeIP = @"fakeip";
NSString *const APDNSAuto = @"auto";

@implementation APConfig

- (instancetype)init {
    if ((self = [super init])) {
        _proxyURL = @"";
        _dnsMode = APDNSAuto;
        _bypass = @[];
        _defaultMode = APModeProxy;
        _apps = @{};
    }
    return self;
}

+ (NSString *)configPathBesideImage { return @"AppProxy.json"; }

+ (instancetype)loadFromPath:(NSString *)path {
    (void)path;
    return [[self alloc] init];
}

- (BOOL)saveToPath:(NSString *)path {
    (void)path;
    return NO;
}

- (BOOL)proxyURLParsed:(ap_proxy_url *)out {
    (void)out;
    return NO;
}

- (NSString *)effectiveModeForBundleID:(NSString *)bundleID {
    (void)bundleID;
    return APModeProxy;
}

- (BOOL)shouldProxyBundleID:(NSString *)bundleID host:(NSString *)host {
    (void)bundleID;
    (void)host;
    return NO;
}

- (BOOL)remoteDNS { return NO; }

@end
