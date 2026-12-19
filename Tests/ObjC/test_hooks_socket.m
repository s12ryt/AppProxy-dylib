// test_hooks_socket.m — APHookSocket 攔截測試（R5）
// 案例：SOCKS5 轉送 / HTTP CONNECT 轉送 / SOCKS5 帳密 / bypass 直連 / 未啟用直連 / AF_UNIX 放行 /
//      代理端點不重複轉送 / fake-IP 模式 getaddrinfo 回 fake 並以網域交握 / local 模式不改寫解析 /
//      代理無法連線時回 -1 並保留 errno
#import <Foundation/Foundation.h>

#import <arpa/inet.h>
#import <errno.h>
#import <netdb.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <sys/un.h>
#import <unistd.h>

#import "APConfig.h"
#import "APHookSocket.h"
#include "APFakeIP.h"
#include "ap_test.h"
#include "mock_server.h"

static const uint16_t kTargetPort = 45678; // 攔截後送給代理的目標埠（不會真的直連）

static APConfig *cfg(NSString *url, NSString *dns) {
    APConfig *c = [APConfig new];
    c.enabled = YES;
    c.proxyURL = url;
    c.dnsMode = dns;
    return c;
}

static void use(APConfig *c) {
    [APHookSocket setCurrentConfig:c];
    [APHookSocket setCurrentBundleID:@"com.test.app"];
    [APHookSocket install];
}

static NSString *socksURL(uint16_t port, NSString *cred) {
    return [NSString stringWithFormat:@"socks5://%@127.0.0.1:%d", cred ?: @"", port];
}

static int connect_ipv4(int fd, const char *ip, uint16_t port) {
    struct sockaddr_in a = {.sin_len = sizeof a, .sin_family = AF_INET, .sin_port = htons(port)};
    inet_pton(AF_INET, ip, &a.sin_addr);
    return connect(fd, (struct sockaddr *)&a, sizeof a);
}

// 建立 socket 並對 127.0.0.1:kTargetPort 連線；成功回 fd，失敗保留 errno 回 -1
static int connect_target(void) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    if (connect_ipv4(fd, "127.0.0.1", kTargetPort) != 0) {
        int e = errno;
        close(fd);
        errno = e;
        return -1;
    }
    return fd;
}

static int echo_roundtrip(int fd) {
    const char msg[] = "ping";
    char buf[sizeof msg];
    if (send(fd, msg, sizeof msg - 1, 0) != sizeof msg - 1) return -1;
    return recv(fd, buf, sizeof msg - 1, 0) == sizeof msg - 1 && memcmp(buf, msg, sizeof msg - 1) == 0 ? 0 : -1;
}

// 直接對監聽中的 mock socket 連線（進 backlog），用來證明流量未經代理
static void connect_listener_directly(uint16_t port, int expect_ok) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    AP_ASSERT_EQ(connect_ipv4(fd, "127.0.0.1", port) == 0, expect_ok);
    close(fd);
}

AP_TEST(socks5_target_relayed_through_proxy) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(cfg(socksURL(port, nil), APDNSLocal));
    int fd = connect_target();
    AP_ASSERT(fd >= 0);
    if (fd >= 0) {
        AP_ASSERT(echo_roundtrip(fd) == 0);
        close(fd);
    }
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    AP_ASSERT_EQ(rec.atyp, 1);
    AP_ASSERT_STR_EQ(rec.target_host, "127.0.0.1");
    AP_ASSERT_EQ(rec.target_port, kTargetPort);
}

AP_TEST(http_target_relayed_through_proxy) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_http_serve(lfd, &rec);
    use(cfg([NSString stringWithFormat:@"http://127.0.0.1:%d", port], APDNSLocal));
    int fd = connect_target();
    AP_ASSERT(fd >= 0);
    if (fd >= 0) {
        AP_ASSERT(echo_roundtrip(fd) == 0);
        close(fd);
    }
    pthread_join(th, NULL);
    close(lfd);
    AP_ASSERT(rec.ok);
    char expect[64];
    snprintf(expect, sizeof expect, "CONNECT 127.0.0.1:%d HTTP/1.1", kTargetPort);
    AP_ASSERT_STR_EQ(rec.request_line, expect);
}

AP_TEST(socks5_credentials_forwarded) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {.require_auth = true, .user = "u", .pass = "p"};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(cfg(socksURL(port, @"u:p@"), APDNSLocal));
    int fd = connect_target();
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
    APConfig *c = cfg(@"socks5://127.0.0.1:1", APDNSLocal); // 代理位址故意無效
    c.bypass = @[@"127.0.0.1"];
    use(c);
    connect_listener_directly(port, 1);
    close(lfd);
}

AP_TEST(disabled_config_connects_directly) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    APConfig *c = cfg(@"socks5://127.0.0.1:1", APDNSLocal);
    c.enabled = NO;
    use(c);
    connect_listener_directly(port, 1);
    close(lfd);
}

AP_TEST(unix_socket_passes_through) {
    use(cfg(@"socks5://127.0.0.1:1", APDNSLocal));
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
    use(cfg(socksURL(port, nil), APDNSLocal));
    connect_listener_directly(port, 1); // 直接連代理本身：須原樣放行，不可再送交握
    close(lfd);
}

AP_TEST(fakeip_mode_sends_domain_via_proxy) {
    uint16_t port;
    int lfd = mock_server_listen(&port);
    mock_record rec = {0};
    pthread_t th = mock_socks5_serve(lfd, &rec);
    use(cfg(socksURL(port, nil), APDNSFakeIP));
    struct addrinfo hints = {.ai_family = AF_INET, .ai_socktype = SOCK_STREAM}, *res = NULL;
    AP_ASSERT_EQ(getaddrinfo("example.com", "80", &hints, &res), 0);
    AP_ASSERT(res != NULL);
    if (res) {
        AP_ASSERT_EQ(res->ai_family, AF_INET);
        struct sockaddr_in *sa = (struct sockaddr_in *)res->ai_addr;
        AP_ASSERT(ap_fakeip_is_fake(sa->sin_addr.s_addr));
        int fd = socket(AF_INET, SOCK_STREAM, 0);
        AP_ASSERT(connect(fd, res->ai_addr, res->ai_addrlen) == 0);
        if (fd >= 0) {
            AP_ASSERT(echo_roundtrip(fd) == 0);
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
    use(cfg(socksURL(port, nil), APDNSLocal));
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

AP_TEST(unreachable_proxy_fails_with_errno) {
    struct sockaddr_in a = {.sin_len = sizeof a, .sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    socklen_t al = sizeof a;
    int probe = socket(AF_INET, SOCK_STREAM, 0);
    AP_ASSERT(bind(probe, (struct sockaddr *)&a, sizeof a) == 0);
    getsockname(probe, (struct sockaddr *)&a, &al);
    close(probe); // 埠號釋出後無人監聽
    use(cfg(socksURL(ntohs(a.sin_port), nil), APDNSLocal));
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    errno = 0;
    AP_ASSERT_EQ(connect_ipv4(fd, "127.0.0.1", kTargetPort), -1);
    AP_ASSERT_EQ(errno, ECONNREFUSED);
    close(fd);
}

int main(void) {
    AP_RUN(socks5_target_relayed_through_proxy);
    AP_RUN(http_target_relayed_through_proxy);
    AP_RUN(socks5_credentials_forwarded);
    AP_RUN(bypassed_host_connects_directly);
    AP_RUN(disabled_config_connects_directly);
    AP_RUN(unix_socket_passes_through);
    AP_RUN(proxy_endpoint_is_not_reproxied);
    AP_RUN(fakeip_mode_sends_domain_via_proxy);
    AP_RUN(local_mode_leaves_getaddrinfo_alone);
    AP_RUN(unreachable_proxy_fails_with_errno);
    AP_SUMMARY();
}
