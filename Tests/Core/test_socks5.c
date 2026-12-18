// test_socks5.c — APSocks5 交握測試（R2）
// 案例：無驗證 / 帳密驗證 / IPv6 與網域目標 / 伺服器拒絕 method / 密碼錯誤 / 回覆失敗 / 連線被拒
#include "APNetIO.h"
#include "APSocks5.h"
#include "ap_test.h"
#include "mock_server.h"

#include <string.h>
#include <unistd.h>

static int connect_mock(uint16_t port) { return ap_io_connect("127.0.0.1", port, 2000); }

static void echo_roundtrip(int fd, const char *msg) {
    size_t n = strlen(msg);
    char buf[64] = {0};
    AP_ASSERT_EQ(ap_io_write(fd, msg, n, 2000), 0);
    AP_ASSERT_EQ(ap_io_read(fd, buf, n, 2000), 0);
    AP_ASSERT_STR_EQ(buf, msg);
}

AP_TEST(no_auth_ipv4_target) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.user = "", .pass = ""};
    pthread_t t = mock_socks5_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_socks5_handshake(fd, "93.184.216.34", 443, "", "", 2000), AP_SOCKS5_OK);
    echo_roundtrip(fd, "hi");
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_EQ(rec.method_chosen, 0);
    AP_ASSERT_EQ(rec.methods_count, 1);
    AP_ASSERT_EQ(rec.atyp, 1);
    AP_ASSERT_STR_EQ(rec.target_host, "93.184.216.34");
    AP_ASSERT_EQ(rec.target_port, 443);
}

AP_TEST(userpass_ipv6_target) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.require_auth = true, .user = "u", .pass = "p"};
    pthread_t t = mock_socks5_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_socks5_handshake(fd, "::1", 8443, "u", "p", 2000), AP_SOCKS5_OK);
    echo_roundtrip(fd, "ok");
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_EQ(rec.method_chosen, 2);
    AP_ASSERT_EQ(rec.methods_count, 2);
    AP_ASSERT_STR_EQ(rec.auth_user, "u");
    AP_ASSERT_STR_EQ(rec.auth_pass, "p");
    AP_ASSERT_EQ(rec.atyp, 4);
    AP_ASSERT_STR_EQ(rec.target_host, "::1");
    AP_ASSERT_EQ(rec.target_port, 8443);
}

AP_TEST(domain_target) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.user = "", .pass = ""};
    pthread_t t = mock_socks5_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_socks5_handshake(fd, "example.com", 80, "", "", 2000), AP_SOCKS5_OK);
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_EQ(rec.atyp, 3);
    AP_ASSERT_STR_EQ(rec.target_host, "example.com");
    AP_ASSERT_EQ(rec.target_port, 80);
}

AP_TEST(method_rejected_when_server_requires_auth) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.require_auth = true, .user = "u", .pass = "p"};
    pthread_t t = mock_socks5_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_socks5_handshake(fd, "example.com", 443, "", "", 2000), AP_SOCKS5_ERR_METHOD);
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(!rec.ok);
    AP_ASSERT_EQ(rec.method_chosen, 0xFF);
}

AP_TEST(wrong_password) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.require_auth = true, .user = "u", .pass = "p"};
    pthread_t t = mock_socks5_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_socks5_handshake(fd, "example.com", 443, "u", "x", 2000), AP_SOCKS5_ERR_AUTH);
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
    AP_ASSERT(!rec.ok);
}

AP_TEST(reply_failure) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.user = "", .pass = "", .force_rep = 5};
    pthread_t t = mock_socks5_serve(lfd, &rec);
    int fd = connect_mock(port);
    AP_ASSERT(fd >= 0);
    if (fd < 0) return;
    AP_ASSERT_EQ(ap_socks5_handshake(fd, "example.com", 443, "", "", 2000), AP_SOCKS5_ERR_REPLY);
    close(fd);
    pthread_join(t, NULL);
    close(lfd);
}

AP_TEST(connect_refused) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    close(lfd);
    AP_ASSERT(ap_io_connect("127.0.0.1", port, 500) < 0);
}

AP_TEST(strerror_nonempty) {
    AP_ASSERT(ap_socks5_strerror(AP_SOCKS5_OK)[0] != '\0');
    AP_ASSERT(ap_socks5_strerror(AP_SOCKS5_ERR_IO)[0] != '\0');
    AP_ASSERT(ap_socks5_strerror(AP_SOCKS5_ERR_METHOD)[0] != '\0');
    AP_ASSERT(ap_socks5_strerror(AP_SOCKS5_ERR_AUTH)[0] != '\0');
    AP_ASSERT(ap_socks5_strerror(AP_SOCKS5_ERR_REPLY)[0] != '\0');
}

int main(void) {
    AP_RUN(no_auth_ipv4_target);
    AP_RUN(userpass_ipv6_target);
    AP_RUN(domain_target);
    AP_RUN(method_rejected_when_server_requires_auth);
    AP_RUN(wrong_password);
    AP_RUN(reply_failure);
    AP_RUN(connect_refused);
    AP_RUN(strerror_nonempty);
    AP_SUMMARY();
}
