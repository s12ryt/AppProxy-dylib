// APHookSocket.m — BSD socket 層攔截實作
// 功能：
//   current_config / current_bundle_id   os_unfair_lock 保護的設定讀取（bundle ID 未設時取 mainBundle）
//   ap_hook_via_ellekit                  有 MSHookFunction（LC 內建 ElleKit）時直接改 connect / getaddrinfo 函式本體，不受 chained fixups 影響
//   +install                             先走 ElleKit，不可用才 fishhook rebind（dispatch_once，冪等）；log 記錄採用路徑
//   ap_getaddrinfo                       remote DNS：網域 → fake-IP；IP 字串、UDP、非代理流量交原函式
//   ap_relay_connect                     連代理並交握；成功後以 dup2 讓呼叫者的 fd 接上隧道，失敗回 errno；前 20 次記 log
//   ap_connect                           connect 攔截入口：AF_INET 以外、非 TCP、不需代理或連到代理本身者原樣放行
#import "APHookSocket.h"

#import "APConfig.h"
#import "APLog.h"

#include "APFakeIP.h"
#include "APHTTPConnect.h"
#include "APNetIO.h"
#include "APSocks5.h"
#include "fishhook.h"

#import <os/lock.h>

#include <arpa/inet.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <unistd.h>

#define AP_HANDSHAKE_TIMEOUT_MS 10000
#define AP_FAKEIP_CAPACITY 1024

static os_unfair_lock sLock = OS_UNFAIR_LOCK_INIT;
static __strong APConfig *sConfig;
static NSString *sBundleID;
static ap_fakeip_t *sFakeIP;

static int (*orig_connect)(int, const struct sockaddr *, socklen_t);
static int (*orig_getaddrinfo)(const char *, const char *, const struct addrinfo *, struct addrinfo **);
static __thread int tInHook; // 連代理期間的巢狀 connect / getaddrinfo 一律放行

static APConfig *current_config(void) {
    os_unfair_lock_lock(&sLock);
    APConfig *c = sConfig;
    os_unfair_lock_unlock(&sLock);
    return c;
}

static NSString *current_bundle_id(void) {
    os_unfair_lock_lock(&sLock);
    NSString *b = sBundleID;
    os_unfair_lock_unlock(&sLock);
    return b ?: NSBundle.mainBundle.bundleIdentifier;
}

// 取出 IPv4 目標（network byte order）與埠；非 AF_INET 回 0
static int ap_ipv4_target(const struct sockaddr *sa, socklen_t len, uint32_t *ip, uint16_t *port) {
    if (!sa || sa->sa_family != AF_INET || len < sizeof(struct sockaddr_in)) return 0;
    const struct sockaddr_in *a = (const void *)sa;
    *ip = a->sin_addr.s_addr;
    *port = ntohs(a->sin_port);
    return 1;
}

static _Atomic int sRelayLogs;

static int ap_relay_connect(int fd, const ap_proxy_url *u, const char *host, uint16_t port) {
    tInHook = 1;
    int pfd = ap_io_connect(u->host, u->port, AP_HANDSHAKE_TIMEOUT_MS), rc = -1, err = ECONNREFUSED;
    if (pfd >= 0) {
        rc = u->scheme == AP_PROXY_SOCKS5
                 ? ap_socks5_handshake(pfd, host, port, u->user, u->pass, AP_HANDSHAKE_TIMEOUT_MS)
                 : ap_http_connect(pfd, host, port, u->user, u->pass, AP_HANDSHAKE_TIMEOUT_MS);
        if (rc == 0) {
            int flags = fcntl(fd, F_GETFL, 0);
            err = dup2(pfd, fd) < 0 ? EBADF : 0; // 呼叫者的 fd 改指向代理隧道
            if (!err && flags >= 0) fcntl(fd, F_SETFL, flags);
        } else if (rc == AP_SOCKS5_ERR_AUTH || rc == AP_HTTP_ERR_AUTH) {
            err = EACCES;
        }
        close(pfd);
    } else {
        err = errno ? errno : ECONNREFUSED; // 連不到代理：保留 ap_io_connect 設定的真實原因（稍後的 log I/O 會覆蓋 errno）
    }
    tInHook = 0;
    if (atomic_fetch_add(&sRelayLogs, 1) < 20) { // 限量：避免洗版
        if (rc == 0) APLog(@"socket: %s:%u → proxy ok", host, (unsigned)port);
        else APLog(@"socket: %s:%u → proxy failed rc=%d errno=%d", host, (unsigned)port, rc, err);
    }
    errno = err;
    return err ? -1 : 0;
}

static int ap_connect(int fd, const struct sockaddr *addr, socklen_t len) {
    APConfig *cfg = current_config();
    uint32_t ip;
    uint16_t port;
    if (tInHook || !cfg.enabled || !ap_ipv4_target(addr, len, &ip, &port)) return orig_connect(fd, addr, len);
    int type = 0;
    socklen_t tl = sizeof type;
    if (getsockopt(fd, SOL_SOCKET, SO_TYPE, &type, &tl) == 0 && type != SOCK_STREAM) return orig_connect(fd, addr, len); // 隧道只承載 TCP
    ap_proxy_url u;
    if (![cfg proxyURLParsed:&u]) return orig_connect(fd, addr, len);

    char host[256];
    if (ap_fakeip_is_fake(ip)) {
        const char *domain = [cfg remoteDNS] ? ap_fakeip_reverse(sFakeIP, ip) : NULL;
        if (!domain || snprintf(host, sizeof host, "%s", domain) >= (int)sizeof host) return orig_connect(fd, addr, len);
    } else {
        if (!inet_ntop(AF_INET, &ip, host, sizeof host)) return orig_connect(fd, addr, len);
        if (port == u.port && strcmp(host, u.host) == 0) return orig_connect(fd, addr, len); // 目標就是代理本身
    }
    if (![cfg shouldProxyBundleID:current_bundle_id() host:[NSString stringWithUTF8String:host]]) {
        return orig_connect(fd, addr, len);
    }
    return ap_relay_connect(fd, &u, host, port);
}

static int ap_getaddrinfo(const char *node, const char *service, const struct addrinfo *hints, struct addrinfo **res) {
    APConfig *cfg = current_config();
    struct in_addr literal;
    if (tInHook || !cfg.enabled || ![cfg remoteDNS] || !node || !res || !sFakeIP) goto original;
    if (strchr(node, ':') || inet_pton(AF_INET, node, &literal) == 1) goto original;
    if (hints && ((hints->ai_flags & AI_NUMERICHOST) || hints->ai_family == AF_INET6 || hints->ai_socktype == SOCK_DGRAM)) {
        goto original; // fake-IP 隧道只承載 TCP，UDP 查詢不能拿到假位址
    }

    char *end;
    long port = service ? strtol(service, &end, 10) : 0;
    if (service && (*end || port <= 0 || port > 65535)) goto original;
    if (![cfg shouldProxyBundleID:current_bundle_id() host:@(node)]) goto original;
    uint32_t ip;
    if (!ap_fakeip_lookup(sFakeIP, node, &ip)) goto original;

    struct addrinfo *ai = calloc(1, sizeof *ai);
    struct sockaddr_in *sa = calloc(1, sizeof *sa);
    if (!ai || !sa) {
        free(ai);
        free(sa);
        return EAI_MEMORY;
    }
    sa->sin_len = sizeof *sa, sa->sin_family = AF_INET, sa->sin_port = htons((uint16_t)port), sa->sin_addr.s_addr = ip;
    ai->ai_family = AF_INET;
    ai->ai_socktype = hints && hints->ai_socktype ? hints->ai_socktype : SOCK_STREAM;
    ai->ai_protocol = hints && hints->ai_protocol ? hints->ai_protocol : IPPROTO_TCP;
    ai->ai_addrlen = sizeof *sa, ai->ai_addr = (struct sockaddr *)sa;
    *res = ai;
    return 0;

original:
    return orig_getaddrinfo(node, service, hints, res);
}

@implementation APHookSocket

+ (void)setCurrentConfig:(APConfig *)config {
    os_unfair_lock_lock(&sLock);
    sConfig = config;
    os_unfair_lock_unlock(&sLock);
}

+ (void)setCurrentBundleID:(NSString *)bundleID {
    os_unfair_lock_lock(&sLock);
    sBundleID = bundleID;
    os_unfair_lock_unlock(&sLock);
}

static int ap_hook_via_ellekit(void) {
    void *(*ms)(void *, void *, void **) = (void *(*)(void *, void *, void **))dlsym(RTLD_DEFAULT, "MSHookFunction");
    void *c = ms ? dlsym(RTLD_DEFAULT, "connect") : NULL, *g = ms ? dlsym(RTLD_DEFAULT, "getaddrinfo") : NULL;
    if (!c || !g) return 0; // 兩者都備齊才掛：避免半套掛上後 fallback 造成雙重掛鉤
    ms(c, (void *)ap_connect, (void **)&orig_connect);
    ms(g, (void *)ap_getaddrinfo, (void **)&orig_getaddrinfo);
    return 1;
}

+ (void)install {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sFakeIP = ap_fakeip_create(AP_FAKEIP_CAPACITY);
        if (ap_hook_via_ellekit()) {
            APLog(@"hooks: socket via ellekit");
            return;
        }
        APLog(@"hooks: socket via fishhook");
        struct rebinding rb[2] = {
            {"connect", (void *)ap_connect, (void **)&orig_connect},
            {"getaddrinfo", (void *)ap_getaddrinfo, (void **)&orig_getaddrinfo},
        };
        rebind_symbols(rb, 2);
        if (!orig_connect) orig_connect = (int (*)(int, const struct sockaddr *, socklen_t))dlsym(RTLD_NEXT, "connect");
        if (!orig_getaddrinfo) {
            orig_getaddrinfo = (int (*)(const char *, const char *, const struct addrinfo *, struct addrinfo **))dlsym(
                RTLD_NEXT, "getaddrinfo");
        }
    });
}

@end
