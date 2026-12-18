// ap_test.h — 極簡 C 斷言測試框架（C 與 ObjC 測試共用）
// 功能：
//   AP_TEST(fn)           定義一個測試函式
//   AP_RUN(fn)            執行一個測試並輸出 ok/FAIL
//   AP_ASSERT(cond)       斷言為真
//   AP_ASSERT_EQ(a, b)    斷言整數相等
//   AP_ASSERT_STR_EQ(a,b) 斷言 C 字串相等（任一方可为 NULL）
//   AP_ASSERT_NS_EQ(a,b)  斷言 NSString 與 C 字面值相等（僅 ObjC）
//   AP_SUMMARY()          於 main 結尾輸出統計並回傳結束碼
// 用法：每個 test_*.c 含 main，AP_RUN 各測試後 AP_SUMMARY()。
#ifndef AP_TEST_H
#define AP_TEST_H

#include <stdio.h>
#include <string.h>

static int ap_tests_run = 0, ap_tests_failed = 0, ap_cur_failed = 0;

#define AP_TEST(name) static void name(void)

#define AP_RUN(name)                                        \
    do {                                                    \
        ap_cur_failed = 0;                                  \
        ap_tests_run++;                                     \
        name();                                             \
        if (ap_cur_failed) {                                \
            ap_tests_failed++;                              \
            printf("FAIL  %s\n", #name);                    \
        } else {                                            \
            printf("ok    %s\n", #name);                    \
        }                                                   \
    } while (0)

#define AP_ASSERT(cond)                                                     \
    do {                                                                    \
        if (!(cond)) {                                                      \
            ap_cur_failed = 1;                                              \
            printf("  %s:%d: assert failed: %s\n", __FILE__, __LINE__, #cond); \
        }                                                                   \
    } while (0)

#define AP_ASSERT_EQ(actual, expected)                                          \
    do {                                                                        \
        long long ap_a = (long long)(actual), ap_e = (long long)(expected);    \
        if (ap_a != ap_e) {                                                     \
            ap_cur_failed = 1;                                                  \
            printf("  %s:%d: expected %lld, got %lld\n", __FILE__, __LINE__, ap_e, ap_a); \
        }                                                                       \
    } while (0)

#define AP_ASSERT_STR_EQ(actual, expected)                                   \
    do {                                                                     \
        const char *ap_a = (actual), *ap_e = (expected);                     \
        if (!ap_a || !ap_e || strcmp(ap_a, ap_e) != 0) {                     \
            ap_cur_failed = 1;                                               \
            printf("  %s:%d: expected \"%s\", got \"%s\"\n", __FILE__,       \
                   __LINE__, ap_e ? ap_e : "(null)", ap_a ? ap_a : "(null)"); \
        }                                                                    \
    } while (0)

#ifdef __OBJC__
#import <Foundation/Foundation.h>
#define AP_ASSERT_NS_EQ(actual, expected)                                                  \
    do {                                                                                   \
        NSString *ap_a = (actual);                                                         \
        const char *ap_e = (expected);                                                     \
        if (!ap_a || ![ap_a isEqualToString:@(ap_e)]) {                                    \
            ap_cur_failed = 1;                                                             \
            printf("  %s:%d: expected \"%s\", got \"%s\"\n", __FILE__, __LINE__, ap_e,              \
                   ap_a ? ap_a.UTF8String : "(null)");                                     \
        }                                                                                  \
    } while (0)
#endif

#define AP_SUMMARY()                                                          \
    do {                                                                      \
        printf("%d tests, %d failed\n", ap_tests_run, ap_tests_failed);       \
        return ap_tests_failed ? 1 : 0;                                       \
    } while (0)

#endif
