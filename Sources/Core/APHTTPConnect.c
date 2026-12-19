// APHTTPConnect.c — HTTP CONNECT 交握實作
// 功能：
//   appendf / append_host  帶上限的請求組裝（IPv6 host 自動加 []）
//   ap_http_connect        host 含非可列印 ASCII 字元（CR/LF 可注入 header）直接拒絕；
//                     組 CONNECT 請求（Host / Proxy-Connection / 選擇性 Proxy-Authorization: Basic）
//                     → 讀到 \r\n\r\n → 依狀態碼回傳結果
//   ap_http_strerror  錯誤碼轉字串
#include "APHTTPConnect.h"

#include "APNetIO.h"

#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define AP_HTTP_REQ_MAX 1024
#define AP_HTTP_RESP_MAX 8192

// 固定上限的格式化附加；n 超界時不再寫入，只累計長度供呼叫端檢查
static size_t appendf(char *buf, size_t n, const char *fmt, ...) {
    if (n >= AP_HTTP_REQ_MAX) return n;
    va_list ap;
    va_start(ap, fmt);
    n += (size_t)vsnprintf(buf + n, AP_HTTP_REQ_MAX - n, fmt, ap);
    va_end(ap);
    return n;
}

static size_t append_host(char *buf, size_t n, const char *host, uint16_t port) {
    if (strchr(host, ':')) return appendf(buf, n, "[%s]:%u", host, (unsigned)port);
    return appendf(buf, n, "%s:%u", host, (unsigned)port);
}

ap_http_err ap_http_connect(int fd, const char *host, uint16_t port, const char *user, const char *pass,
                            int timeout_ms) {
    if (!host || !*host) return AP_HTTP_ERR_FORMAT;
    for (const unsigned char *p = (const unsigned char *)host; *p; p++) {
        if (*p <= ' ' || *p > 0x7e) return AP_HTTP_ERR_FORMAT; // host 來自 app：擋 CR/LF 等 header 注入
    }
    char req[AP_HTTP_REQ_MAX];
    size_t n = appendf(req, 0, "CONNECT ");
    n = append_host(req, n, host, port);
    n = appendf(req, n, " HTTP/1.1\r\nHost: ");
    n = append_host(req, n, host, port);
    n = appendf(req, n, "\r\nProxy-Connection: Keep-Alive\r\n");
    if (user && *user) {
        char raw[512], b64[720];
        snprintf(raw, sizeof raw, "%s:%s", user, pass ? pass : "");
        if (ap_base64_encode(raw, b64, sizeof b64) < 0) return AP_HTTP_ERR_FORMAT;
        n = appendf(req, n, "Proxy-Authorization: Basic %s\r\n", b64);
    }
    n = appendf(req, n, "\r\n");
    if (n >= sizeof req) return AP_HTTP_ERR_FORMAT;

    if (ap_io_write(fd, req, n, timeout_ms) < 0) return AP_HTTP_ERR_IO;
    char resp[AP_HTTP_RESP_MAX];
    size_t len;
    if (ap_io_read_until(fd, resp, sizeof resp, "\r\n\r\n", &len, timeout_ms) < 0) return AP_HTTP_ERR_IO;
    resp[len] = 0;

    if (strncmp(resp, "HTTP/", 5) != 0) return AP_HTTP_ERR_STATUS;
    const char *sp = strchr(resp, ' ');
    int status = sp ? atoi(sp + 1) : 0;
    if (status == 407) return AP_HTTP_ERR_AUTH;
    if (status < 200 || status >= 300) return AP_HTTP_ERR_STATUS;
    return AP_HTTP_OK;
}

const char *ap_http_strerror(ap_http_err err) {
    switch (err) {
        case AP_HTTP_OK: return "OK";
        case AP_HTTP_ERR_IO: return "HTTP 代理連線逾時或中斷";
        case AP_HTTP_ERR_STATUS: return "HTTP 代理回覆非 2xx";
        case AP_HTTP_ERR_AUTH: return "HTTP 代理驗證失敗（407）";
        case AP_HTTP_ERR_FORMAT: return "HTTP CONNECT 請求過長";
    }
    return "未知錯誤";
}
