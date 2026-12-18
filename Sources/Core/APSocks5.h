// APSocks5.h — SOCKS5 交握（RFC 1928 / RFC 1929）
// 功能：
//   ap_socks5_err / ap_socks5_handshake   在已連線的 fd 上完成 SOCKS5 CONNECT 交握
//   ap_socks5_strerror                    錯誤碼轉字串
#ifndef AP_SOCKS5_H
#define AP_SOCKS5_H

#include <stdint.h>

typedef enum {
    AP_SOCKS5_OK = 0,
    AP_SOCKS5_ERR_IO = -1,
    AP_SOCKS5_ERR_METHOD = -2, // 伺服器拒絕所有提供的驗證方式
    AP_SOCKS5_ERR_AUTH = -3,   // 帳密錯誤或伺服器要求帳密但未提供
    AP_SOCKS5_ERR_REPLY = -4,  // CONNECT 回覆非成功
} ap_socks5_err;

// host 可為 IPv4 / IPv6 字串或網域；user 為空字串時不送帳密
ap_socks5_err ap_socks5_handshake(int fd, const char *host, uint16_t port, const char *user, const char *pass,
                                  int timeout_ms);
const char *ap_socks5_strerror(ap_socks5_err err);

#endif
