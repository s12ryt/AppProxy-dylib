// APNetIO.c — socket 讀寫工具實作（R2 stub）
#include "APNetIO.h"

int ap_io_connect(const char *host, uint16_t port, int timeout_ms) {
    (void)host;
    (void)port;
    (void)timeout_ms;
    return -1;
}

int ap_io_read(int fd, void *buf, size_t n, int timeout_ms) {
    (void)fd;
    (void)buf;
    (void)n;
    (void)timeout_ms;
    return -1;
}

int ap_io_write(int fd, const void *buf, size_t n, int timeout_ms) {
    (void)fd;
    (void)buf;
    (void)n;
    (void)timeout_ms;
    return -1;
}

int ap_io_read_until(int fd, char *buf, size_t cap, const char *needle, size_t *out_len, int timeout_ms) {
    (void)fd;
    (void)buf;
    (void)cap;
    (void)needle;
    (void)out_len;
    (void)timeout_ms;
    return -1;
}

int ap_base64_encode(const char *in, char *out, size_t out_size) {
    (void)in;
    (void)out;
    (void)out_size;
    return -1;
}
