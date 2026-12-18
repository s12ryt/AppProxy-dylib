// APSocks5.c — SOCKS5 交握實作（R2 stub）
#include "APSocks5.h"

ap_socks5_err ap_socks5_handshake(int fd, const char *host, uint16_t port, const char *user, const char *pass,
                                  int timeout_ms) {
    (void)fd;
    (void)host;
    (void)port;
    (void)user;
    (void)pass;
    (void)timeout_ms;
    return AP_SOCKS5_ERR_IO;
}

const char *ap_socks5_strerror(ap_socks5_err err) {
    (void)err;
    return "";
}
