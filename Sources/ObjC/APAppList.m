// APAppList.m — app 清單掃描實作
// 功能：
//   -initWithBundleID:displayName:          建 item
//   +scanDirectories:                      依序掃 *.app → 讀 Info.plist → 建item → 依 displayName 排序（去重：先掃到的優先）
#import "APAppList.h"

@interface APAppListItem ()
@property (nonatomic, copy, readwrite) NSString *bundleID;
@property (nonatomic, copy, readwrite) NSString *displayName;
- (instancetype)initWithBundleID:(NSString *)bundleID displayName:(NSString *)displayName;
@end

@implementation APAppListItem

- (instancetype)initWithBundleID:(NSString *)bundleID displayName:(NSString *)displayName {
    if ((self = [super init])) {
        _bundleID = [bundleID copy];
        _displayName = [displayName copy];
    }
    return self;
}

@end

@implementation APAppList

+ (NSArray<APAppListItem *> *)scanDirectories:(NSArray<NSString *> *)directories {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableDictionary<NSString *, APAppListItem *> *items = [NSMutableDictionary dictionary];
    for (NSString *dir in directories) {
        for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:NULL]) {
            if (![name hasSuffix:@".app"]) continue;
            NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:
                                   [[dir stringByAppendingPathComponent:name] stringByAppendingPathComponent:@"Info.plist"]];
            NSString *bid = plist[@"CFBundleIdentifier"];
            if (![bid isKindOfClass:NSString.class] || bid.length == 0 || items[bid]) continue;
            NSString *display = plist[@"CFBundleDisplayName"] ?: plist[@"CFBundleName"] ?: plist[@"CFBundleExecutable"];
            if (![display isKindOfClass:NSString.class] || display.length == 0) display = bid;
            items[bid] = [[APAppListItem alloc] initWithBundleID:bid displayName:display];
        }
    }
    return [items.allValues sortedArrayUsingComparator:^NSComparisonResult(APAppListItem *a, APAppListItem *b) {
        NSComparisonResult r = [a.displayName compare:b.displayName];
        return r == NSOrderedSame ? [a.bundleID compare:b.bundleID] : r;
    }];
}

@end
