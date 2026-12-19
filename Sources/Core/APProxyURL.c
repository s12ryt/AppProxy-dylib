// APProxyURL.c — 代理 URL 解析實作
// 功能：
//   kSchemes              支援的 scheme 表（http / socks5 / socks5h / socks 別名）與預設埠
//   hex_val               十六進位字元轉值
//   percent_decode        原地 percent-decode；格式壞掉回 -1
//   try_base64_userinfo   無密碼的 userinfo 若是 base64(user:pass)（機場分享連結格式）則原地解開；回 1 表示已解開
//   ap_proxy_url_parse    解析流程：scheme → authority（帳密@host[:port]）→ 埠
//   ap_url_strerror       錯誤碼轉字串
#include "APProxyURL.h"

#include "APNetIO.h"
#include <string.h>

typedef struct {
    const char *prefix;
    ap_proxy_scheme scheme;
    uint16_t default_port;
    int remote_dns;
} scheme_info;

static const scheme_info kSchemes[] = {
    {"http://", AP_PROXY_HTTP, 80, 0},
    {"socks5://", AP_PROXY_SOCKS5, 1080, 0},
    {"socks5h://", AP_PROXY_SOCKS5, 1080, 1},
    {"socks://", AP_PROXY_SOCKS5, 1080, 0},
};

static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static int percent_decode(char *s, size_t len) {
    size_t o = 0;
    for (size_t i = 0; i < len; i++) {
        if (s[i] == '%') {
            if (i + 2 >= len) return -1;
            int h = hex_val(s[i + 1]), l = hex_val(s[i + 2]);
            if (h < 0 || l < 0) return -1;
            s[o++] = (char)((h << 4) | l);
            i += 2;
        } else {
            s[o++] = s[i];
        }
    }
    s[o] = 0;
    return 0;
}

static int try_base64_userinfo(char *auth) {
    char decoded[AP_URL_CRED_MAX * 2];
    int n = ap_base64_decode(auth, decoded, sizeof decoded);
    if (n <= 0) return 0;
    char *split = memchr(decoded, ':', (size_t)n);
    if (!split || split == decoded || split + 1 >= decoded + n) return 0; // 必須是 user:pass
    for (int i = 0; i < n; i++) { // 依解碼長度逐 byte 檢查：含控制字元（含 NUL）的內容不是帳密
        if ((unsigned char)decoded[i] <= ' ' || (unsigned char)decoded[i] > 0x7e) return 0;
    }
    memmove(auth, decoded, (size_t)n), auth[n] = 0;
    return 1;
}

ap_url_err ap_proxy_url_parse(const char *url, ap_proxy_url *out) {
    memset(out, 0, sizeof *out);
    if (!url || !*url) return AP_URL_ERR_SYNTAX;
    for (const char *p = url; *p; p++) {
        if ((unsigned char)*p <= ' ') return AP_URL_ERR_SYNTAX;
    }

    const scheme_info *info = NULL;
    for (size_t i = 0; i < sizeof kSchemes / sizeof kSchemes[0]; i++) {
        if (strncmp(url, kSchemes[i].prefix, strlen(kSchemes[i].prefix)) == 0) {
            info = &kSchemes[i];
            break;
        }
    }
    if (!info) return strstr(url, "://") ? AP_URL_ERR_SCHEME : AP_URL_ERR_SYNTAX;
    const char *rest = url + strlen(info->prefix);
    out->scheme = info->scheme;
    out->port = info->default_port;
    out->remote_dns = info->remote_dns;

    // authority 之後只容許結尾的 '/'
    const char *slash = strchr(rest, '/');
    size_t auth_len = slash ? (size_t)(slash - rest) : strlen(rest);
    if (slash && slash[1]) return AP_URL_ERR_SYNTAX;
    if (memchr(rest, '?', auth_len) || memchr(rest, '#', auth_len)) return AP_URL_ERR_SYNTAX;

    char auth[AP_URL_CRED_MAX * 4 + AP_URL_HOST_MAX + 16];
    if (auth_len >= sizeof auth) return AP_URL_ERR_TOO_LONG;
    memcpy(auth, rest, auth_len);
    auth[auth_len] = 0;

    char *hostpart = auth;
    char *at = strrchr(auth, '@');
    if (at) {
        *at = 0;
        if (percent_decode(auth, strlen(auth)) < 0) return AP_URL_ERR_CRED;
        if (!strchr(auth, ':')) try_base64_userinfo(auth);
        char *colon = strchr(auth, ':');
        if (colon) *colon = 0;
        if (!*auth) return AP_URL_ERR_CRED;
        if (strlen(auth) >= AP_URL_CRED_MAX) return AP_URL_ERR_TOO_LONG;
        strcpy(out->user, auth);
        if (colon) {
            if (strlen(colon + 1) >= AP_URL_CRED_MAX) return AP_URL_ERR_TOO_LONG;
            strcpy(out->pass, colon + 1);
        }
        hostpart = at + 1;
    }
    if (!*hostpart) return AP_URL_ERR_SYNTAX;

    const char *port_str = NULL;
    size_t n;
    if (*hostpart == '[') {
        const char *close = strchr(hostpart, ']');
        if (!close) return AP_URL_ERR_SYNTAX;
        n = (size_t)(close - hostpart - 1);
        if (close[1] == ':') port_str = close + 2;
        else if (close[1]) return AP_URL_ERR_SYNTAX;
        hostpart++;
    } else {
        const char *colon = strchr(hostpart, ':');
        if (colon) {
            if (strchr(colon + 1, ':')) return AP_URL_ERR_SYNTAX;
            port_str = colon + 1;
        }
        n = port_str ? (size_t)(colon - hostpart) : strlen(hostpart);
    }
    if (!n) return AP_URL_ERR_SYNTAX;
    if (n >= AP_URL_HOST_MAX) return AP_URL_ERR_TOO_LONG;
    memcpy(out->host, hostpart, n);
    out->host[n] = 0;

    if (port_str) {
        unsigned long v = 0;
        if (!*port_str) return AP_URL_ERR_PORT;
        for (const char *p = port_str; *p; p++) {
            if (*p < '0' || *p > '9') return AP_URL_ERR_PORT;
            v = v * 10 + (unsigned long)(*p - '0');
            if (v > 65535) return AP_URL_ERR_PORT;
        }
        if (v == 0) return AP_URL_ERR_PORT;
        out->port = (uint16_t)v;
    }
    return AP_URL_OK;
}

const char *ap_url_strerror(ap_url_err err) {
    switch (err) {
        case AP_URL_OK: return "OK";
        case AP_URL_ERR_SYNTAX: return "URL 語法錯誤";
        case AP_URL_ERR_SCHEME: return "不支援的 scheme（僅 http / socks5 / socks5h / socks）";
        case AP_URL_ERR_PORT: return "埠號無效";
        case AP_URL_ERR_TOO_LONG: return "URL 過長";
        case AP_URL_ERR_CRED: return "帳密格式錯誤";
    }
    return "未知錯誤";
}
