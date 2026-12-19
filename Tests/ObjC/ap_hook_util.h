// ap_hook_util.h — 攔截層測試共用工具（Tests/ObjC）
// 功能：
//   kAPTargetPort                              攔截後送給代理的目標埠（不會真的直連）
//   ap_cfg(url, dns)                           建 enabled 的 APConfig
//   ap_socks_url(port, cred)                   組 socks5://[cred@]127.0.0.1:port
//   ap_connect_ipv4(fd, ip, port)              對 IPv4 位址連線
//   ap_connect_target()                        建 socket 並連 127.0.0.1:kAPTargetPort，成功回 fd
//   ap_echo_roundtrip(fd)                      送 "ping" 並驗證原樣回應
//   ap_connect_listener_directly(port, ok)     直連監聽埠並斷言結果，證明流量未經代理
//   ap_log_begin() / ap_log_end()            將診斷 log 導到暫存檔，結束時取回內容並還原路徑
//   AP_UTIL                                    static + unused：各測試只用到部分 helper
#pragma once

#import <Foundation/Foundation.h>

#import <arpa/inet.h>
#import <errno.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>
#include <string.h>

#import "APConfig.h"
#import "APLog.h"
#include "ap_test.h"

#define AP_UTIL static __attribute__((unused))

AP_UTIL const uint16_t kAPTargetPort = 45678;

AP_UTIL APConfig *ap_cfg(NSString *url, NSString *dns) {
    APConfig *c = [APConfig new];
    c.enabled = YES;
    c.proxyURL = url;
    c.dnsMode = dns;
    return c;
}

AP_UTIL NSString *ap_socks_url(uint16_t port, NSString *cred) {
    return [NSString stringWithFormat:@"socks5://%@127.0.0.1:%d", cred ?: @"", port];
}

AP_UTIL int ap_connect_ipv4(int fd, const char *ip, uint16_t port) {
    struct sockaddr_in a = {.sin_len = sizeof a, .sin_family = AF_INET, .sin_port = htons(port)};
    inet_pton(AF_INET, ip, &a.sin_addr);
    return connect(fd, (struct sockaddr *)&a, sizeof a);
}

AP_UTIL int ap_connect_target(void) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    if (ap_connect_ipv4(fd, "127.0.0.1", kAPTargetPort) != 0) {
        int e = errno;
        close(fd);
        errno = e;
        return -1;
    }
    return fd;
}

AP_UTIL int ap_echo_roundtrip(int fd) {
    const char msg[] = "ping";
    char buf[sizeof msg];
    if (send(fd, msg, sizeof msg - 1, 0) != sizeof msg - 1) return -1;
    return recv(fd, buf, sizeof msg - 1, 0) == sizeof msg - 1 && memcmp(buf, msg, sizeof msg - 1) == 0 ? 0 : -1;
}

AP_UTIL void ap_connect_listener_directly(uint16_t port, int expect_ok) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    AP_ASSERT_EQ(ap_connect_ipv4(fd, "127.0.0.1", port) == 0, expect_ok);
    close(fd);
}

AP_UTIL NSString *ap_log_begin(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ap_hook_test.log"];
    APLogSetPath(path);
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    return path;
}

AP_UTIL NSString *ap_log_end(void) {
    NSString *text = [NSString stringWithContentsOfFile:APLogPath() encoding:NSUTF8StringEncoding error:nil];
    APLogSetPath(nil);
    return text ?: @""; 
}
