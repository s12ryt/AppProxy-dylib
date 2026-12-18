// APProxyURL.c — 代理 URL 解析實作（R1 stub：尚未實作）
#include "APProxyURL.h"

ap_url_err ap_proxy_url_parse(const char *url, ap_proxy_url *out) {
    (void)url;
    (void)out;
    return AP_URL_ERR_SYNTAX;
}

const char *ap_url_strerror(ap_url_err err) {
    (void)err;
    return "";
}
