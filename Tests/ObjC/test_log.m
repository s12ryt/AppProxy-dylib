// test_log.m — APLog 診斷 log 測試
// 案例：預設路徑為穩定物件 / 寫入建檔並含訊息 / 多次寫入依序追加 / 超過上限時重新開檔 / 多執行緒寫入不遺失
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

#import "APLog.h"
#include "ap_test.h"

static NSString *logPath(void) { return [NSTemporaryDirectory() stringByAppendingPathComponent:@"ap_log_test.log"]; }
static NSString *contents(void) { return [NSString stringWithContentsOfFile:logPath() encoding:NSUTF8StringEncoding error:nil]; }

AP_TEST(path_is_stable_without_explicit_path) {
    APLogSetPath(nil);
    AP_ASSERT(APLogPath() == APLogPath()); // 預設路徑每次都是新物件時，對它 @synchronized 形同沒有鎖
}

AP_TEST(write_creates_file_with_message) {
    APLogSetPath(logPath());
    APLog(@"hello %d", 42);
    AP_ASSERT([NSFileManager.defaultManager fileExistsAtPath:logPath()]);
    AP_ASSERT([contents() hasSuffix:@"hello 42\n"]);
}

AP_TEST(appends_lines_in_order) {
    APLogSetPath(logPath());
    APLog(@"first");
    APLog(@"second");
    NSString *s = contents();
    AP_ASSERT([s hasSuffix:@"second\n"]);
    AP_ASSERT([s rangeOfString:@"first\n"].location < [s rangeOfString:@"second\n"].location);
}

AP_TEST(oversize_log_is_restarted) {
    APLogSetPath(logPath());
    for (int i = 0; i < 2000; i++) APLog(@"0123456789012345678901234567890123456789");
    unsigned long long size = [[NSFileManager.defaultManager attributesOfItemAtPath:logPath() error:nil] fileSize];
    AP_ASSERT(size > 0 && size < 65536);
    AP_ASSERT([contents() hasSuffix:@"0123456789012345678901234567890123456789\n"]);
}

AP_TEST(concurrent_writes_are_not_lost) {
    APLogSetPath(logPath());
    [[NSFileManager defaultManager] removeItemAtPath:logPath() error:nil];
    dispatch_apply(8, DISPATCH_APPLY_AUTO, ^(size_t t) {
        for (int i = 0; i < 50; i++) APLog(@"thread%zu line%d", t, i);
    });
    AP_ASSERT_EQ([[contents() componentsSeparatedByString:@"\n"] count], 401); // 400 行 + 結尾換行後的空字串
}

int main(void) {
    unlink(logPath().fileSystemRepresentation);
    AP_RUN(path_is_stable_without_explicit_path);
    AP_RUN(write_creates_file_with_message);
    AP_RUN(appends_lines_in_order);
    AP_RUN(oversize_log_is_restarted);
    AP_RUN(concurrent_writes_are_not_lost);
    unlink(logPath().fileSystemRepresentation);
    AP_SUMMARY();
}
