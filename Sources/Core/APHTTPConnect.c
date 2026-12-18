// APHTTPConnect.c — HTTP CONNECT 交握實作（R2 stub）
#include "APHTTPConnect.h"

ap_http_err ap_http_connect(int fd, const char *host, uint16_t port, const char *user, const char *pass,
                            int timeout_ms) {
    (void)fd;
    (void)host;
    (void)port;
    (void)user;
    (void)pass;
    (void)timeout_ms;
    return AP_HTTP_ERR_IO;
}

const char *ap_http_strerror(ap_http_err err) {
    (void)err;
    return "";
}
