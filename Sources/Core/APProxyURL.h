// APProxyURL.h — 代理 URL 解析
// 格式：scheme://[user[:pass]@]host[:port][/]
// 功能：
//   ap_proxy_scheme / ap_url_err / ap_proxy_url   型別定義
//   ap_proxy_url_parse                            解析 URL（percent-decode 帳密、IPv6 以 [] 包住、預設埠）
//   ap_url_strerror                               錯誤碼轉人類可讀字串
#ifndef AP_PROXY_URL_H
#define AP_PROXY_URL_H

#include <stdint.h>

typedef enum { AP_PROXY_NONE = 0, AP_PROXY_HTTP, AP_PROXY_SOCKS5 } ap_proxy_scheme;

typedef enum {
    AP_URL_OK = 0,
    AP_URL_ERR_SYNTAX = -1,   // 缺 scheme、host、括號未閉合、含路徑等
    AP_URL_ERR_SCHEME = -2,   // 不支援的 scheme（https://、ftp:// …）
    AP_URL_ERR_PORT = -3,     // 埠為 0、>65535 或非數字
    AP_URL_ERR_TOO_LONG = -4, // host 或帳密超出緩衝區
    AP_URL_ERR_CRED = -5,     // 帳密格式錯誤（有 @ 但無使用者、percent-encoding 壞掉）
} ap_url_err;

#define AP_URL_HOST_MAX 256
#define AP_URL_CRED_MAX 128

typedef struct {
    ap_proxy_scheme scheme;
    char host[AP_URL_HOST_MAX];
    uint16_t port;
    char user[AP_URL_CRED_MAX]; // 已 percent-decode；無帳密為 ""
    char pass[AP_URL_CRED_MAX];
    int remote_dns;             // socks5h:// 為 1（要求代理端解析）
} ap_proxy_url;

ap_url_err ap_proxy_url_parse(const char *url, ap_proxy_url *out);
const char *ap_url_strerror(ap_url_err err);

#endif
