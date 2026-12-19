// test_app_list.m — APAppList app 清單掃描測試（R7）
// 案例：依顯示名排序掃描 / CFBundleName fallback / 跳過壞 app 與非 app / 多目錄合併去重 / 目錄不存在
#import "APAppList.h"
#import "ap_test.h"

static NSString *root;

static NSString *make_app(NSString *dir, NSString *name, NSDictionary *plist) {
    NSString *app = [dir stringByAppendingPathComponent:name];
    [[NSFileManager defaultManager] createDirectoryAtPath:app withIntermediateDirectories:YES attributes:nil error:NULL];
    if (plist) [plist writeToFile:[app stringByAppendingPathComponent:@"Info.plist"] atomically:YES];
    return app;
}

static NSString *display(NSArray<APAppListItem *> *items, NSString *bundleID) {
    for (APAppListItem *i in items) if ([i.bundleID isEqualToString:bundleID]) return i.displayName;
    return nil;
}

AP_TEST(scans_apps_sorted_by_display_name) {
    NSString *dir = [root stringByAppendingPathComponent:@"Applications"];
    make_app(dir, @"Beta.app", @{@"CFBundleIdentifier" : @"com.b", @"CFBundleDisplayName" : @"Beta App"});
    make_app(dir, @"Alpha.app", @{@"CFBundleIdentifier" : @"com.a", @"CFBundleDisplayName" : @"Alpha App"});
    NSArray<APAppListItem *> *items = [APAppList scanDirectories:@[dir]];
    AP_ASSERT_EQ(items.count, 2);
    if (items.count == 2) {
        AP_ASSERT_NS_EQ(items[0].bundleID, "com.a");
        AP_ASSERT_NS_EQ(items[0].displayName, "Alpha App");
        AP_ASSERT_NS_EQ(items[1].bundleID, "com.b");
    }
}

AP_TEST(display_name_falls_back_to_bundle_name) {
    NSString *dir = [root stringByAppendingPathComponent:@"Fallback"];
    make_app(dir, @"Bar.app", @{@"CFBundleIdentifier" : @"com.bar", @"CFBundleName" : @"Bar"});
    NSArray<APAppListItem *> *items = [APAppList scanDirectories:@[dir]];
    AP_ASSERT_EQ(items.count, 1);
    AP_ASSERT_NS_EQ(display(items, @"com.bar"), "Bar");
}

AP_TEST(skips_broken_apps_and_non_app_files) {
    NSString *dir = [root stringByAppendingPathComponent:@"Broken"];
    make_app(dir, @"Broken.app", nil);
    make_app(dir, @"NoId.app", @{@"CFBundleName" : @"X"});
    [@"hi" writeToFile:[dir stringByAppendingPathComponent:@"note.txt"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    AP_ASSERT_EQ([APAppList scanDirectories:@[dir]].count, 0);
}

AP_TEST(merges_directories_and_dedups_by_bundle_id) {
    NSString *d1 = [root stringByAppendingPathComponent:@"M1"];
    NSString *d2 = [root stringByAppendingPathComponent:@"M2"];
    make_app(d1, @"Dup.app", @{@"CFBundleIdentifier" : @"com.dup", @"CFBundleDisplayName" : @"First"});
    make_app(d2, @"Dup.app", @{@"CFBundleIdentifier" : @"com.dup", @"CFBundleDisplayName" : @"Second"});
    make_app(d2, @"New.app", @{@"CFBundleIdentifier" : @"com.new", @"CFBundleDisplayName" : @"New"});
    NSArray<APAppListItem *> *items = [APAppList scanDirectories:@[d1, d2]];
    AP_ASSERT_EQ(items.count, 2);
    AP_ASSERT_NS_EQ(display(items, @"com.dup"), "First");
    AP_ASSERT_NS_EQ(display(items, @"com.new"), "New");
}

AP_TEST(missing_directory_yields_empty) {
    AP_ASSERT_EQ([APAppList scanDirectories:@[[root stringByAppendingPathComponent:@"nope"]]].count, 0);
    AP_ASSERT_EQ([APAppList scanDirectories:@[]].count, 0);
}

int main(void) {
    @autoreleasepool {
        root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ap_app_list_test"];
        [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
        AP_RUN(scans_apps_sorted_by_display_name);
        AP_RUN(display_name_falls_back_to_bundle_name);
        AP_RUN(skips_broken_apps_and_non_app_files);
        AP_RUN(merges_directories_and_dedups_by_bundle_id);
        AP_RUN(missing_directory_yields_empty);
        [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
        AP_SUMMARY();
    }
}
