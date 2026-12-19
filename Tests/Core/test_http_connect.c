// test_http_connect.c — APHTTPConnect 交握測試（R2）
// 案例：無驗證 / Basic 驗證 / 407 / 非 2xx / IPv6 Host / 成功回覆後夾帶資料不被吞掉 / host 含控制字元拒絕並不送出
#include "APHTTPConnect.h"
#include "APNetIO.h"
#include "ap_test.h"
#include "mock_server.h"

#include <poll.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static int connect_mock(uint16_t port) { return ap_io_connect("127.0.0.1", port, 2000); }

static void echo_roundtrip(int fd, const char *msg) {
    size_t n = strlen(msg);
    char buf[64] = {0};
    AP_ASSERT_EQ(ap_io_write(fd, msg, n, 2000), 0);
    AP_ASSERT_EQ(ap_io_read(fd, buf, n, 2000), 0);
    AP_ASSERT_STR_EQ(buf, msg);
}

AP_TEST(no_auth_connect) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.user = "", .pass = ""};
    pthread_t t = mock_http_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_http_connect(fd, "example.com", 443, "", "", 2000), AP_HTTP_OK);
    echo_roundtrip(fd, "hi");
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_STR_EQ(rec.request_line, "CONNECT example.com:443 HTTP/1.1");
    AP_ASSERT_STR_EQ(rec.auth_header, "");
    AP_ASSERT(strstr(rec.raw_request, "\r\nHost: example.com:443\r\n") != NULL);
    AP_ASSERT(strstr(rec.raw_request, "Proxy-Authorization") == NULL);
}

AP_TEST(basic_auth) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.require_auth = true, .user = "user", .pass = "pass"};
    pthread_t t = mock_http_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_http_connect(fd, "example.com", 443, "user", "pass", 2000), AP_HTTP_OK);
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_STR_EQ(rec.auth_header, "Basic dXNlcjpwYXNz");
}

AP_TEST(auth_rejected) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.require_auth = true, .user = "user", .pass = "pass"};
    pthread_t t = mock_http_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_http_connect(fd, "example.com", 443, "user", "wrong", 2000), AP_HTTP_ERR_AUTH);
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(!rec.ok);
}

AP_TEST(non_2xx_status) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.user = "", .pass = "", .force_status = "HTTP/1.1 502 Bad Gateway"};
    pthread_t t = mock_http_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_http_connect(fd, "example.com", 443, "", "", 2000), AP_HTTP_ERR_STATUS);
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(!rec.ok);
}

AP_TEST(ipv6_host) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.user = "", .pass = ""};
    pthread_t t = mock_http_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_http_connect(fd, "::1", 443, "", "", 2000), AP_HTTP_OK);
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT_STR_EQ(rec.request_line, "CONNECT [::1]:443 HTTP/1.1");
    AP_ASSERT(strstr(rec.raw_request, "\r\nHost: [::1]:443\r\n") != NULL);
}

AP_TEST(piggybacked_data_preserved) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.user = "", .pass = "", .after_ok = "PIGGY"};
    pthread_t t = mock_http_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_http_connect(fd, "example.com", 443, "", "", 2000), AP_HTTP_OK);
    char buf[8] = {0};
    AP_ASSERT_EQ(ap_io_read(fd, buf, 5, 2000), 0);
    AP_ASSERT_STR_EQ(buf, "PIGGY");
    echo_roundtrip(fd, "go");
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
}

AP_TEST(strerror_nonempty) {
    AP_ASSERT(ap_http_strerror(AP_HTTP_OK)[0] != '\0');
    AP_ASSERT(ap_http_strerror(AP_HTTP_ERR_IO)[0] != '\0');
    AP_ASSERT(ap_http_strerror(AP_HTTP_ERR_STATUS)[0] != '\0');
    AP_ASSERT(ap_http_strerror(AP_HTTP_ERR_AUTH)[0] != '\0');
    AP_ASSERT(ap_http_strerror(AP_HTTP_ERR_FORMAT)[0] != '\0');
}

AP_TEST(host_with_control_chars_is_rejected) {
    int sv[2];
    AP_ASSERT_EQ(socketpair(AF_UNIX, SOCK_STREAM, 0, sv), 0);
    // host 來自 app 的 getaddrinfo（fake-IP 模式）：含 CR/LF 可注入 header，必須拒絕且一個位元組都不送
    AP_ASSERT_EQ(ap_http_connect(sv[0], "evil.com\r\nX-Injected: 1", 80, NULL, NULL, 100), AP_HTTP_ERR_FORMAT);
    struct pollfd pfd = {sv[1], POLLIN, 0};
    AP_ASSERT_EQ(poll(&pfd, 1, 100), 0);
    close(sv[0]);
    close(sv[1]);
}

int main(void) {
    AP_RUN(no_auth_connect);
    AP_RUN(basic_auth);
    AP_RUN(auth_rejected);
    AP_RUN(non_2xx_status);
    AP_RUN(ipv6_host);
    AP_RUN(piggybacked_data_preserved);
    AP_RUN(strerror_nonempty);
    AP_RUN(host_with_control_chars_is_rejected);
    AP_SUMMARY();
}
