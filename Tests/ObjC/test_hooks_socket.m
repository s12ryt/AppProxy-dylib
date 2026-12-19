// test_hooks_socket.m — APHookSocket 攔截測試（R5/R6）
// 案例：SOCKS5 轉送 / HTTP CONNECT 轉送 / SOCKS5 帳密 / bypass 直連 / 未啟用直連 / AF_UNIX 放行 /
//      代理端點不重複轉送 / fake-IP 模式 getaddrinfo 回 fake 並以網域交握 / local 模式不改寫解析 /
//      fake-IP 模式 UDP 查詢不改寫 / 代理無法連線時回 -1 並保留 errno / UDP socket 的 connect 原樣放行 /
//      轉送成功與失敗都寫診斷 log / ElleKit 可用時經 MSHookFunction 掛 connect 與 getaddrinfo（須為第一個案例） /
//      代理以網域名稱指定時連到代理本身不重複轉送 / fake-IP 模式不偽造代理主機 / 無效 fd 回 EBADF /
//      非 TCP 的 getaddrinfo 不回假 IP / 轉送保留 fd 旗標與 TCP 選項
#import <Foundation/Foundation.h>

#import <dlfcn.h>
#import <errno.h>
#import <fcntl.h>
#import <netdb.h>
#import <netinet/in.h>
#import <netinet/tcp.h>
#import <sys/socket.h>
#import <sys/un.h>
#import <unistd.h>

#import "APHookSocket.h"
#include "APFakeIP.h"
#include "ap_hook_util.h"
#include "ap_test.h"
#include "fishhook.h"
#include "mock_server.h"

static int gMSHookCalls;
void MSHookFunction(void *symbol, void *replace, void **result) { // 模擬 ElleKit：記錄呼叫，並以 fishhook 單符號 rebind 真正掛上
    gMSHookCalls++;
    struct rebinding rb = {symbol == dlsym(RTLD_DEFAULT, "connect") ? "connect" : "getaddrinfo", replace, result};
    rebind_symbols(&rb, 1);
}

static void use(APConfig *c) {
    [APHookSocket setCurrentConfig:c];
    [APHookSocket setCurrentBundleID:@"com.test.app"];
    [APHookSocket install];
}

AP_TEST(ellekit_path_hooks_via_MSHookFunction) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(ap_cfg(ap_socks_url(port, nil), APDNSLocal)); // 第一次 install：MSHookFunction 符號存在 → 不得走 fishhook 批次 rebind
    AP_ASSERT_EQ(gMSHookCalls, 2);
    int fd = ap_connect_target();
    AP_ASSERT(fd >= 0);
    if (fd >= 0) {
        AP_ASSERT(ap_echo_roundtrip(fd) == 0);
        close(fd);
    }
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
}

AP_TEST(proxy_host_by_name_is_not_reproxied) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    use(ap_cfg([NSString stringWithFormat:@"socks5://localhost:%d", port], APDNSLocal)); // 代理以網域名稱指定
    ap_connect_listener_directly(port, 1); // CFNetwork 連到代理本身的真實 IP 時不得再被轉送
    close(lfd);
}

AP_TEST(fakeip_mode_does_not_fake_the_proxy_host) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(ap_cfg([NSString stringWithFormat:@"socks5://localhost:%d", port], APDNSFakeIP));
    struct addrinfo hints = {.ai_family = AF_INET, .ai_socktype = SOCK_STREAM}, *res = NULL;
    AP_ASSERT_EQ(getaddrinfo("localhost", "80", &hints, &res), 0); // 解析代理主機必須拿到真實位址
    AP_ASSERT(res && !ap_fakeip_is_fake(((struct sockaddr_in *)res->ai_addr)->sin_addr.s_addr));
    if (res) freeaddrinfo(res);
    int fd = ap_connect_target(); // 其他目標仍走 fake-IP → 代理
    AP_ASSERT(fd >= 0);
    if (fd >= 0) {
        AP_ASSERT(ap_echo_roundtrip(fd) == 0);
        close(fd);
    }
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
}

AP_TEST(invalid_fd_returns_ebadf) {
    use(ap_cfg(@"socks5://127.0.0.1:1", APDNSLocal)); // 無人聆聽：若仍嘗試轉送會回 ECONNREFUSED
    struct sockaddr_in sa = {.sin_len = sizeof sa, .sin_family = AF_INET, .sin_port = htons(80)};
    sa.sin_addr.s_addr = htonl(0x08080808);
    errno = 0;
    AP_ASSERT_EQ(connect(-1, (struct sockaddr *)&sa, sizeof sa), -1);
    AP_ASSERT_EQ(errno, EBADF);
}

AP_TEST(fakeip_mode_leaves_non_tcp_queries_alone) {
    use(ap_cfg(ap_socks_url(1080, nil), APDNSFakeIP));
    struct addrinfo hints = {.ai_family = AF_INET, .ai_socktype = SOCK_RAW}, *res = NULL;
    getaddrinfo("example.com", "80", &hints, &res); // fake-IP 隧道只承載 TCP：SOCK_RAW 等查詢不得拿到假位址
    AP_ASSERT(res == NULL || !ap_fakeip_is_fake(((struct sockaddr_in *)res->ai_addr)->sin_addr.s_addr));
    if (res) freeaddrinfo(res);
}

AP_TEST(relay_preserves_fd_flags_and_tcp_options) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(ap_cfg(ap_socks_url(port, nil), APDNSLocal));
    int fd = socket(AF_INET, SOCK_STREAM, 0), one = 1;
    fcntl(fd, F_SETFD, FD_CLOEXEC);
    setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
    setsockopt(fd, SOL_SOCKET, SO_KEEPALIVE, &one, sizeof one);
    AP_ASSERT_EQ(ap_connect_ipv4(fd, "127.0.0.1", kAPTargetPort), 0);
    AP_ASSERT(fcntl(fd, F_GETFD) & FD_CLOEXEC); // dup2 會清掉 close-on-exec
    int nodelay = 0, keepalive = 0;
    socklen_t ol = sizeof nodelay;
    AP_ASSERT_EQ(getsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &nodelay, &ol), 0);
    AP_ASSERT_EQ(getsockopt(fd, SOL_SOCKET, SO_KEEPALIVE, &keepalive, &ol), 0);
    AP_ASSERT_EQ(nodelay, 1);
    AP_ASSERT_EQ(keepalive, 1);
    AP_ASSERT(ap_echo_roundtrip(fd) == 0);
    close(fd);
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
}

AP_TEST(socks5_target_relayed_through_proxy) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(ap_cfg(ap_socks_url(port, nil), APDNSLocal));
    int fd = ap_connect_target();
    AP_ASSERT(fd >= 0);
    if (fd >= 0) {
        AP_ASSERT(ap_echo_roundtrip(fd) == 0);
        close(fd);
    }
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_EQ(rec.atyp, 1);
    AP_ASSERT_STR_EQ(rec.target_host, "127.0.0.1");
    AP_ASSERT_EQ(rec.target_port, kAPTargetPort);
}

AP_TEST(http_target_relayed_through_proxy) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_http_serve(lfd, &rec);
    use(ap_cfg([NSString stringWithFormat:@"http://127.0.0.1:%d", port], APDNSLocal));
    int fd = ap_connect_target();
    AP_ASSERT(fd >= 0);
    if (fd >= 0) {
        AP_ASSERT(ap_echo_roundtrip(fd) == 0);
        close(fd);
    }
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    char expect[64];
    snprintf(expect, sizeof expect, "CONNECT 127.0.0.1:%d HTTP/1.1", kAPTargetPort);
    AP_ASSERT_STR_EQ(rec.request_line, expect);
}

AP_TEST(socks5_credentials_forwarded) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.require_auth = true, .user = "u", .pass = "p"};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(ap_cfg(ap_socks_url(port, @"u:p@"), APDNSLocal));
    int fd = ap_connect_target();
    AP_ASSERT(fd >= 0);
    if (fd >= 0) close(fd);
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_EQ(rec.method_chosen, 2);
    AP_ASSERT_STR_EQ(rec.auth_user, "u");
    AP_ASSERT_STR_EQ(rec.auth_pass, "p");
}

AP_TEST(bypassed_host_connects_directly) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    APConfig *c = ap_cfg(@"socks5://127.0.0.1:1", APDNSLocal); // 代理位址故意無效
    c.bypass = @[@"127.0.0.1"];
    use(c);
    ap_connect_listener_directly(port, 1);
    close(lfd);
}

AP_TEST(disabled_config_connects_directly) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    APConfig *c = ap_cfg(@"socks5://127.0.0.1:1", APDNSLocal);
    c.enabled = NO;
    use(c);
    ap_connect_listener_directly(port, 1);
    close(lfd);
}

AP_TEST(unix_socket_passes_through) {
    use(ap_cfg(@"socks5://127.0.0.1:1", APDNSLocal));
    struct sockaddr_un a = {.sun_len = sizeof(struct sockaddr_un), .sun_family = AF_UNIX};
    snprintf(a.sun_path, sizeof a.sun_path, "%sap_unix_sock", NSTemporaryDirectory().UTF8String);
    unlink(a.sun_path);
    int srv = socket(AF_UNIX, SOCK_STREAM, 0), cli = socket(AF_UNIX, SOCK_STREAM, 0);
    AP_ASSERT(bind(srv, (struct sockaddr *)&a, sizeof a) == 0);
    AP_ASSERT(listen(srv, 1) == 0);
    AP_ASSERT(connect(cli, (struct sockaddr *)&a, sizeof a) == 0);
    close(cli);
    close(srv);
    unlink(a.sun_path);
}

AP_TEST(proxy_endpoint_is_not_reproxied) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    use(ap_cfg(ap_socks_url(port, nil), APDNSLocal));
    ap_connect_listener_directly(port, 1); // 直接連代理本身：須原樣放行，不可再送交握
    close(lfd);
}

AP_TEST(fakeip_mode_sends_domain_via_proxy) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(ap_cfg(ap_socks_url(port, nil), APDNSFakeIP));
    struct addrinfo hints = {.ai_family = AF_INET, .ai_socktype = SOCK_STREAM}, *res = NULL;
    AP_ASSERT_EQ(getaddrinfo("example.com", "80", &hints, &res), 0);
    AP_ASSERT(res != NULL);
    if (res) {
        AP_ASSERT_EQ(res->ai_family, AF_INET);
        struct sockaddr_in *sa = (struct sockaddr_in *)res->ai_addr;
        AP_ASSERT(ap_fakeip_is_fake(sa->sin_addr.s_addr));
        int fd = socket(res->ai_family, res->ai_socktype, res->ai_protocol);
        AP_ASSERT(connect(fd, res->ai_addr, res->ai_addrlen) == 0);
        if (fd >= 0) {
            AP_ASSERT(ap_echo_roundtrip(fd) == 0);
            close(fd);
        }
        freeaddrinfo(res);
    }
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_EQ(rec.atyp, 3);
    AP_ASSERT_STR_EQ(rec.target_host, "example.com");
    AP_ASSERT_EQ(rec.target_port, 80);
}

AP_TEST(local_mode_leaves_getaddrinfo_alone) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    use(ap_cfg(ap_socks_url(port, nil), APDNSLocal));
    struct addrinfo hints = {.ai_family = AF_INET, .ai_socktype = SOCK_STREAM}, *res = NULL;
    AP_ASSERT_EQ(getaddrinfo("localhost", "80", &hints, &res), 0);
    for (struct addrinfo *p = res; p; p = p->ai_next) {
        AP_ASSERT(!ap_fakeip_is_fake(((struct sockaddr_in *)p->ai_addr)->sin_addr.s_addr));
    }
    if (res) freeaddrinfo(res);
    AP_ASSERT_EQ(getaddrinfo("127.0.0.1", "80", &hints, &res), 0); // IP 字串在 fake-IP 模式下也不改寫
    if (res) {
        AP_ASSERT(!ap_fakeip_is_fake(((struct sockaddr_in *)res->ai_addr)->sin_addr.s_addr));
        freeaddrinfo(res);
    }
    close(lfd);
}

AP_TEST(fakeip_mode_leaves_udp_lookup_alone) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    use(ap_cfg(ap_socks_url(port, nil), APDNSFakeIP));
    struct addrinfo hints = {.ai_family = AF_INET, .ai_socktype = SOCK_DGRAM}, *res = NULL; // UDP 無法走 TCP 隧道
    AP_ASSERT_EQ(getaddrinfo("localhost", "53", &hints, &res), 0);
    for (struct addrinfo *p = res; p; p = p->ai_next) {
        AP_ASSERT(!ap_fakeip_is_fake(((struct sockaddr_in *)p->ai_addr)->sin_addr.s_addr));
    }
    if (res) freeaddrinfo(res);
    close(lfd);
}

AP_TEST(unreachable_proxy_fails_with_errno) {
    struct sockaddr_in a = {.sin_len = sizeof a, .sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    socklen_t al = sizeof a;
    int probe = socket(AF_INET, SOCK_STREAM, 0);
    AP_ASSERT(bind(probe, (struct sockaddr *)&a, sizeof a) == 0);
    getsockname(probe, (struct sockaddr *)&a, &al);
    close(probe); // 埠號釋出後無人監聽
    use(ap_cfg(ap_socks_url(ntohs(a.sin_port), nil), APDNSLocal));
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    errno = 0;
    AP_ASSERT_EQ(ap_connect_ipv4(fd, "127.0.0.1", kAPTargetPort), -1);
    AP_ASSERT_EQ(errno, ECONNREFUSED);
    close(fd);
}

AP_TEST(udp_socket_connect_passes_through) {
    struct sockaddr_in a = {.sin_len = sizeof a, .sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    socklen_t al = sizeof a;
    int probe = socket(AF_INET, SOCK_STREAM, 0);
    AP_ASSERT(bind(probe, (struct sockaddr *)&a, sizeof a) == 0);
    getsockname(probe, (struct sockaddr *)&a, &al);
    close(probe); // 代理位址故意無法連線：UDP connect 仍須成功，且不可被換成 TCP 隧道
    use(ap_cfg(ap_socks_url(ntohs(a.sin_port), nil), APDNSLocal));
    int fd = socket(AF_INET, SOCK_DGRAM, 0), type = 0;
    AP_ASSERT_EQ(ap_connect_ipv4(fd, "127.0.0.1", kAPTargetPort), 0);
    getsockopt(fd, SOL_SOCKET, SO_TYPE, &type, &al);
    AP_ASSERT_EQ(type, SOCK_DGRAM);
    close(fd);
}

AP_TEST(relay_is_logged) {
    ap_log_begin();
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(ap_cfg(ap_socks_url(port, nil), APDNSLocal));
    int fd = ap_connect_target();
    if (fd >= 0) close(fd);
    pthread_join(th, NULL);
    close(lfd);
    NSString *log = ap_log_end();
    AP_ASSERT([log containsString:@"socket: 127.0.0.1:45678"]);
    AP_ASSERT([log containsString:@"ok"]);
}

AP_TEST(failed_relay_is_logged) {
    ap_log_begin();
    struct sockaddr_in a = {.sin_len = sizeof a, .sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    socklen_t al = sizeof a;
    int probe = socket(AF_INET, SOCK_STREAM, 0);
    AP_ASSERT(bind(probe, (struct sockaddr *)&a, sizeof a) == 0);
    getsockname(probe, (struct sockaddr *)&a, &al);
    close(probe);
    use(ap_cfg(ap_socks_url(ntohs(a.sin_port), nil), APDNSLocal));
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    ap_connect_ipv4(fd, "127.0.0.1", kAPTargetPort);
    close(fd);
    NSString *log = ap_log_end();
    AP_ASSERT([log containsString:@"socket: 127.0.0.1:45678"]);
    AP_ASSERT([log containsString:@"failed"]);
}

int main(void) {
    AP_RUN(ellekit_path_hooks_via_MSHookFunction);
    AP_RUN(proxy_host_by_name_is_not_reproxied);
    AP_RUN(fakeip_mode_does_not_fake_the_proxy_host);
    AP_RUN(invalid_fd_returns_ebadf);
    AP_RUN(fakeip_mode_leaves_non_tcp_queries_alone);
    AP_RUN(relay_preserves_fd_flags_and_tcp_options);
    AP_RUN(socks5_target_relayed_through_proxy);
    AP_RUN(http_target_relayed_through_proxy);
    AP_RUN(socks5_credentials_forwarded);
    AP_RUN(bypassed_host_connects_directly);
    AP_RUN(disabled_config_connects_directly);
    AP_RUN(unix_socket_passes_through);
    AP_RUN(proxy_endpoint_is_not_reproxied);
    AP_RUN(fakeip_mode_sends_domain_via_proxy);
    AP_RUN(local_mode_leaves_getaddrinfo_alone);
    AP_RUN(fakeip_mode_leaves_udp_lookup_alone);
    AP_RUN(unreachable_proxy_fails_with_errno);
    AP_RUN(udp_socket_connect_passes_through);
    AP_RUN(relay_is_logged);
    AP_RUN(failed_relay_is_logged);
    AP_SUMMARY();
}
