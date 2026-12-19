// test_netio.c — APNetIO 連線層測試
// 案例：無法解析的主機名回 -1 並設 errno 為 EHOSTUNREACH（診斷 log 不可印到殘留 errno）
#include "APNetIO.h"

#include "ap_test.h"

#include <errno.h>

AP_TEST(unresolvable_host_sets_errno) {
    errno = 0;
    AP_ASSERT_EQ(ap_io_connect("nonexistent.invalid", 80, 1000), -1);
    AP_ASSERT_EQ(errno, EHOSTUNREACH);
}

int main(void) {
    AP_RUN(unresolvable_host_sets_errno);
    AP_SUMMARY();
}
