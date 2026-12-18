// APSocks5.c — SOCKS5 交握實作（RFC 1928 / RFC 1929）
// 功能：
//   send_request          依 host 型別組 CONNECT 請求（ATYP 1=IPv4 3=網域 4=IPv6）
//   ap_socks5_handshake   greeting → （RFC1929 帳密）→ CONNECT → 消耗回覆
//   ap_socks5_strerror    錯誤碼轉字串
#include "APSocks5.h"

#include "APNetIO.h"

#include <arpa/inet.h>
#include <stdbool.h>
#include <string.h>

static int send_request(int fd, const char *host, uint16_t port, int timeout_ms) {
    uint8_t buf[4 + 1 + 255 + 2];
    size_t n = 0, l = strlen(host);
    buf[n++] = 5;
    buf[n++] = 1; // CONNECT
    buf[n++] = 0;
    struct in_addr a4;
    struct in6_addr a6;
    if (inet_pton(AF_INET, host, &a4) == 1) {
        buf[n++] = 1;
        memcpy(buf + n, &a4, 4);
        n += 4;
    } else if (inet_pton(AF_INET6, host, &a6) == 1) {
        buf[n++] = 4;
        memcpy(buf + n, &a6, 16);
        n += 16;
    } else {
        if (l == 0 || l > 255) return -1;
        buf[n++] = 3;
        buf[n++] = (uint8_t)l;
        memcpy(buf + n, host, l);
        n += l;
    }
    buf[n++] = (uint8_t)(port >> 8);
    buf[n++] = (uint8_t)(port & 0xFF);
    return ap_io_write(fd, buf, n, timeout_ms);
}

ap_socks5_err ap_socks5_handshake(int fd, const char *host, uint16_t port, const char *user, const char *pass,
                                  int timeout_ms) {
    bool has_creds = user && *user;
    uint8_t greet[4] = {5, 1, 0, 2};
    size_t greet_len = 3;
    if (has_creds) { // 同時提供 no-auth 與 userpass
        greet[1] = 2;
        greet_len = 4;
    }
    if (ap_io_write(fd, greet, greet_len, timeout_ms) < 0) return AP_SOCKS5_ERR_IO;

    uint8_t m[2];
    if (ap_io_read(fd, m, 2, timeout_ms) < 0) return AP_SOCKS5_ERR_IO;
    if (m[0] != 5 || m[1] == 0xFF || (m[1] != 0 && m[1] != 2)) return AP_SOCKS5_ERR_METHOD;

    if (m[1] == 2) {
        if (!has_creds) return AP_SOCKS5_ERR_AUTH;
        size_t ul = strlen(user), pl = strlen(pass ? pass : "");
        if (ul > 255 || pl > 255) return AP_SOCKS5_ERR_AUTH;
        uint8_t auth[515];
        size_t n = 0;
        auth[n++] = 1;
        auth[n++] = (uint8_t)ul;
        memcpy(auth + n, user, ul);
        n += ul;
        auth[n++] = (uint8_t)pl;
        memcpy(auth + n, pass ? pass : "", pl);
        n += pl;
        uint8_t st[2];
        if (ap_io_write(fd, auth, n, timeout_ms) < 0 || ap_io_read(fd, st, 2, timeout_ms) < 0) {
            return AP_SOCKS5_ERR_IO;
        }
        if (st[0] != 1 || st[1] != 0) return AP_SOCKS5_ERR_AUTH;
    }

    if (send_request(fd, host, port, timeout_ms) < 0) return AP_SOCKS5_ERR_IO;
    uint8_t rep[4];
    if (ap_io_read(fd, rep, 4, timeout_ms) < 0) return AP_SOCKS5_ERR_IO;
    if (rep[0] != 5) return AP_SOCKS5_ERR_REPLY;
    if (rep[1] != 0) return AP_SOCKS5_ERR_REPLY;

    uint8_t skip[258];
    size_t n;
    switch (rep[3]) {
        case 1: n = 4; break;
        case 4: n = 16; break;
        case 3:
            if (ap_io_read(fd, skip, 1, timeout_ms) < 0) return AP_SOCKS5_ERR_IO;
            n = skip[0];
            break;
        default: return AP_SOCKS5_ERR_REPLY;
    }
    if (ap_io_read(fd, skip, n + 2, timeout_ms) < 0) return AP_SOCKS5_ERR_IO;
    return AP_SOCKS5_OK;
}

const char *ap_socks5_strerror(ap_socks5_err err) {
    switch (err) {
        case AP_SOCKS5_OK: return "OK";
        case AP_SOCKS5_ERR_IO: return "SOCKS5 連線逾時或中斷";
        case AP_SOCKS5_ERR_METHOD: return "SOCKS5 伺服器拒絕所有驗證方式";
        case AP_SOCKS5_ERR_AUTH: return "SOCKS5 帳密錯誤或未提供";
        case AP_SOCKS5_ERR_REPLY: return "SOCKS5 CONNECT 回覆失敗";
    }
    return "未知錯誤";
}
