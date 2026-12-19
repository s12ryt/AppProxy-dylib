// test_netio.c — APNetIO 連線層測試
// 案例：無法解析的主機名回 -1 並設 errno 為 EHOSTUNREACH（診斷 log 不可印到殘留 errno） /
//      讀取被訊號打斷（EINTR）後繼續等到資料
#include "APNetIO.h"

#include "ap_test.h"

#include <errno.h>
#include <pthread.h>
#include <signal.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

AP_TEST(unresolvable_host_sets_errno) {
    errno = 0;
    AP_ASSERT_EQ(ap_io_connect("nonexistent.invalid", 80, 1000), -1);
    AP_ASSERT_EQ(errno, EHOSTUNREACH);
}

static void nop(int sig) { (void)sig; }

static void *write_later(void *arg) { // 300ms 後才寫入：期間的 SIGALRM 會打斷阻塞中的 recv
    usleep(300 * 1000);
    ssize_t r = write((int)(intptr_t)arg, "ok", 2);
    (void)r;
    return NULL;
}

AP_TEST(read_retries_after_eintr) {
    int sv[2];
    AP_ASSERT_EQ(socketpair(AF_UNIX, SOCK_STREAM, 0, sv), 0);
    struct sigaction sa = {0}, old;
    sa.sa_handler = nop; // 不設 SA_RESTART，poll / recv 才會回 EINTR
    sigaction(SIGALRM, &sa, &old);
    struct itimerval it = {{0, 0}, {0, 50 * 1000}};
    setitimer(ITIMER_REAL, &it, NULL);
    pthread_t th;
    pthread_create(&th, NULL, write_later, (void *)(intptr_t)sv[1]);
    char buf[3] = {0};
    int rc = ap_io_read(sv[0], buf, 2, 2000);
    pthread_join(th, NULL);
    it.it_value.tv_usec = 0;
    setitimer(ITIMER_REAL, &it, NULL);
    sigaction(SIGALRM, &old, NULL);
    close(sv[0]);
    close(sv[1]);
    AP_ASSERT_EQ(rc, 0);
    AP_ASSERT_STR_EQ(buf, "ok");
}

int main(void) {
    AP_RUN(unresolvable_host_sets_errno);
    AP_RUN(read_retries_after_eintr);
    AP_SUMMARY();
}
