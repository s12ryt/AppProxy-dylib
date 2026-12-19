// APNetIO.c — socket 讀寫工具實作（POSIX）
// 功能：
//   ap_io_connect      getaddrinfo → non-blocking connect + poll 逾時 → 還原 blocking；失敗路徑皆設明確 errno
//   ap_io_read         poll 等可讀後 recv，直到讀滿；被訊號打斷（EINTR）重試
//   ap_io_write        poll 等可寫後 send，直到寫滿；被訊號打斷（EINTR）重試
//   ap_io_read_until   逐 byte 讀到 needle（含），保證不會多讀
//   ap_base64_encode   標準 Base64（含 '=' 補位）
//   ap_base64_decode   Base64 解碼；接受 '+'/'-' 與 '/'/'_'，容忍 0–2 個 '=' 結尾
#include "APNetIO.h"

#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static int wait_ready(int fd, short events, int timeout_ms) {
    struct pollfd pfd = {fd, events, 0};
    int r;
    do {
        r = poll(&pfd, 1, timeout_ms);
    } while (r < 0 && errno == EINTR);
    return r > 0 ? 0 : -1;
}

int ap_io_connect(const char *host, uint16_t port, int timeout_ms) {
    struct addrinfo hints = {0}, *res = NULL;
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    char portstr[8];
    snprintf(portstr, sizeof portstr, "%u", (unsigned)port);
    if (getaddrinfo(host, portstr, &hints, &res) != 0) {
        errno = EHOSTUNREACH;
        return -1;
    }

    int fd = -1;
    for (struct addrinfo *ai = res; ai; ai = ai->ai_next) {
        fd = socket(ai->ai_family, ai->ai_socktype, ai->ai_protocol);
        if (fd < 0) continue;
        int flags = fcntl(fd, F_GETFL, 0);
        fcntl(fd, F_SETFL, flags | O_NONBLOCK);
        int rc = connect(fd, ai->ai_addr, ai->ai_addrlen);
        if (rc < 0 && errno != EINPROGRESS) {
            int err = errno;
            close(fd); // close 可能覆蓋 errno
            fd = -1;
            errno = err;
            continue;
        }
        if (rc < 0) {
            int err = 0;
            socklen_t len = sizeof err;
            if (wait_ready(fd, POLLOUT, timeout_ms) < 0) err = ETIMEDOUT;
            else if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &err, &len) < 0) err = ECONNREFUSED;
            if (err) {
                close(fd);
                fd = -1;
                errno = err;
                continue;
            }
        }
        fcntl(fd, F_SETFL, flags);
        break;
    }
    freeaddrinfo(res);
    if (fd < 0 && (!errno || errno == EINPROGRESS)) errno = ECONNREFUSED;
    return fd;
}

int ap_io_read(int fd, void *buf, size_t n, int timeout_ms) {
    size_t got = 0;
    while (got < n) {
        if (wait_ready(fd, POLLIN, timeout_ms) < 0) return -1;
        ssize_t r = recv(fd, (char *)buf + got, n - got, 0);
        if (r < 0 && errno == EINTR) continue;
        if (r <= 0) return -1;
        got += (size_t)r;
    }
    return 0;
}

int ap_io_write(int fd, const void *buf, size_t n, int timeout_ms) {
    size_t sent = 0;
    while (sent < n) {
        if (wait_ready(fd, POLLOUT, timeout_ms) < 0) return -1;
        ssize_t r = send(fd, (const char *)buf + sent, n - sent, 0);
        if (r < 0 && errno == EINTR) continue;
        if (r <= 0) return -1;
        sent += (size_t)r;
    }
    return 0;
}

int ap_io_read_until(int fd, char *buf, size_t cap, const char *needle, size_t *out_len, int timeout_ms) {
    size_t nlen = strlen(needle), len = 0;
    if (cap <= nlen) return -1;
    while (len < cap - 1) {
        if (ap_io_read(fd, buf + len, 1, timeout_ms) < 0) return -1;
        len++;
        if (len >= nlen && memcmp(buf + len - nlen, needle, nlen) == 0) {
            buf[len] = 0;
            *out_len = len;
            return 0;
        }
    }
    return -1;
}

int ap_base64_encode(const char *in, char *out, size_t out_size) {
    static const char tab[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    size_t len = in ? strlen(in) : 0, o = 0;
    if (!in || !out || out_size == 0) return -1;
    for (size_t i = 0; i < len; i += 3) { // 以長度判斷尾端：不可讀取終止字元之後的位元組
        if (o + 4 >= out_size) return -1;
        uint32_t v = (uint32_t)(uint8_t)in[i] << 16;
        if (i + 1 < len) v |= (uint32_t)(uint8_t)in[i + 1] << 8;
        if (i + 2 < len) v |= (uint32_t)(uint8_t)in[i + 2];
        out[o++] = tab[(v >> 18) & 63];
        out[o++] = tab[(v >> 12) & 63];
        out[o++] = i + 1 < len ? tab[(v >> 6) & 63] : '=';
        out[o++] = i + 2 < len ? tab[v & 63] : '=';
    }
    out[o] = 0;
    return 0;
}

static int b64_val(char c) {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+' || c == '-') return 62;
    if (c == '/' || c == '_') return 63;
    return -1;
}

int ap_base64_decode(const char *in, char *out, size_t out_size) {
    size_t len = in ? strlen(in) : 0;
    while (len && in[len - 1] == '=') len--;
    if (!out || len % 4 == 1) return -1;
    size_t n = len / 4 * 3 + (len % 4 ? len % 4 - 1 : 0);
    if (n + 1 > out_size) return -1;
    uint32_t v = 0;
    int bits = 0;
    size_t o = 0;
    for (size_t i = 0; i < len; i++) {
        int d = b64_val(in[i]);
        if (d < 0) return -1;
        v = v << 6 | (uint32_t)d;
        if ((bits += 6) >= 8) {
            bits -= 8;
            out[o++] = (char)((v >> bits) & 0xff);
        }
    }
    out[o] = 0;
    return (int)o;
}

