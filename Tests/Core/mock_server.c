// mock_server.c — 測試用 mock 代理伺服器實作
// 功能：
//   read_full / send_all / accept_one / echo_loop  帶逾時的讀寫、accept 與 echo 工具
//   mock_server_listen                             在 127.0.0.1 隨機埠監聽
//   socks5_handle                                  SOCKS5 交握腳本（記錄 method/帳密/目標；force_rep 模擬失敗）
//   http_handle                                    HTTP CONNECT 交握腳本（記錄完整請求；force_status/after_ok 模擬情境）
//   mock_socks5_serve / mock_http_serve            在新執行緒服務一個連線
#include "mock_server.h"

#include <arpa/inet.h>
#include <ctype.h>
#include <netinet/in.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

#define MOCK_TIMEOUT_SEC 5

// ---- 讀寫工具 ----
static int read_full(int fd, void *buf, size_t n) {
    size_t got = 0;
    while (got < n) {
        ssize_t r = recv(fd, (char *)buf + got, n - got, 0);
        if (r <= 0) return -1;
        got += (size_t)r;
    }
    return 0;
}

static int send_all(int fd, const void *buf, size_t n) {
    size_t sent = 0;
    while (sent < n) {
        ssize_t r = send(fd, (const char *)buf + sent, n - sent, 0);
        if (r <= 0) return -1;
        sent += (size_t)r;
    }
    return 0;
}

// 等待連線最多 MOCK_TIMEOUT_SEC 秒；沒人連進來回 -1，避免測試在 pthread_join 永久卡住
static int accept_one(int listen_fd) {
    struct pollfd pfd = {listen_fd, POLLIN, 0};
    if (poll(&pfd, 1, MOCK_TIMEOUT_SEC * 1000) <= 0) return -1;
    int fd = accept(listen_fd, NULL, NULL);
    if (fd < 0) return -1;
    struct timeval tv = {MOCK_TIMEOUT_SEC, 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
    return fd;
}

static void echo_loop(int fd) {
    char buf[1024];
    ssize_t r;
    while ((r = recv(fd, buf, sizeof buf, 0)) > 0) {
        if (send_all(fd, buf, (size_t)r) < 0) break;
    }
    close(fd);
}

// ---- 監聽 ----
int mock_server_listen(uint16_t *out_port) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    struct sockaddr_in addr = {0};
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t len = sizeof addr;
    if (bind(fd, (struct sockaddr *)&addr, len) < 0 || listen(fd, 1) < 0 ||
        getsockname(fd, (struct sockaddr *)&addr, &len) < 0) {
        close(fd);
        return -1;
    }
    *out_port = ntohs(addr.sin_port);
    return fd;
}

// ---- SOCKS5 ----
static void socks5_handle(int fd, mock_record *rec) {
    uint8_t hdr[2];
    if (read_full(fd, hdr, 2) < 0 || hdr[0] != 5 || hdr[1] == 0 || hdr[1] > 16) goto out;
    rec->methods_count = hdr[1];
    if (read_full(fd, rec->methods_seen, hdr[1]) < 0) goto out;

    bool has_noauth = false, has_userpass = false;
    for (int i = 0; i < rec->methods_count; i++) {
        has_noauth |= rec->methods_seen[i] == 0;
        has_userpass |= rec->methods_seen[i] == 2;
    }
    uint8_t choice = rec->require_auth ? (has_userpass ? 2 : 0xFF) : (has_noauth ? 0 : 0xFF);
    rec->method_chosen = choice;
    uint8_t reply[2] = {5, choice};
    if (send_all(fd, reply, 2) < 0 || choice == 0xFF) goto out;

    if (choice == 2) {
        uint8_t v, l;
        if (read_full(fd, &v, 1) < 0 || v != 1) goto out;
        if (read_full(fd, &l, 1) < 0 || l >= sizeof rec->auth_user) goto out;
        if (read_full(fd, rec->auth_user, l) < 0) goto out;
        rec->auth_user[l] = 0;
        if (read_full(fd, &l, 1) < 0 || l >= sizeof rec->auth_pass) goto out;
        if (read_full(fd, rec->auth_pass, l) < 0) goto out;
        rec->auth_pass[l] = 0;
        bool match = strcmp(rec->auth_user, rec->user) == 0 && strcmp(rec->auth_pass, rec->pass) == 0;
        uint8_t auth_reply[2] = {1, match ? 0 : 1};
        if (send_all(fd, auth_reply, 2) < 0 || !match) goto out;
    }

    uint8_t req[4];
    if (read_full(fd, req, 4) < 0 || req[0] != 5 || req[1] != 1) goto out;
    rec->atyp = req[3];
    if (req[3] == 1) {
        uint8_t a[4];
        if (read_full(fd, a, 4) < 0) goto out;
        inet_ntop(AF_INET, a, rec->target_host, sizeof rec->target_host);
    } else if (req[3] == 4) {
        uint8_t a[16];
        if (read_full(fd, a, 16) < 0) goto out;
        inet_ntop(AF_INET6, a, rec->target_host, sizeof rec->target_host);
    } else if (req[3] == 3) {
        uint8_t l;
        if (read_full(fd, &l, 1) < 0 || read_full(fd, rec->target_host, l) < 0) goto out;
        rec->target_host[l] = 0;
    } else {
        goto out;
    }
    uint8_t p[2];
    if (read_full(fd, p, 2) < 0) goto out;
    rec->target_port = (uint16_t)((p[0] << 8) | p[1]);

    uint8_t ok[10] = {5, 0, 0, 1, 0, 0, 0, 0, 0, 0};
    ok[1] = rec->force_rep;
    if (send_all(fd, ok, sizeof ok) < 0) goto out;
    rec->ok = rec->force_rep == 0;
out:
    echo_loop(fd);
}

// ---- HTTP CONNECT ----
static void base64(const char *in, char *out, size_t out_size) {
    static const char tab[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    size_t len = in ? strlen(in) : 0, o = 0;
    for (size_t i = 0; i < len && o + 4 < out_size; i += 3) { // 以長度判斷尾端，不讀終止字元之後的位元組
        uint32_t v = (uint8_t)in[i] << 16;
        if (i + 1 < len) v |= (uint8_t)in[i + 1] << 8;
        if (i + 2 < len) v |= (uint8_t)in[i + 2];
        out[o++] = tab[(v >> 18) & 63];
        out[o++] = tab[(v >> 12) & 63];
        out[o++] = i + 1 < len ? tab[(v >> 6) & 63] : '=';
        out[o++] = i + 2 < len ? tab[v & 63] : '=';
    }
    out[o] = 0;
}

static bool ci_prefix(const char *s, const char *prefix) {
    size_t n = strlen(prefix);
    for (size_t i = 0; i < n; i++) {
        if (tolower((unsigned char)s[i]) != tolower((unsigned char)prefix[i])) return false;
    }
    return true;
}

static bool header_value(const char *headers, const char *name, char *out, size_t out_size) {
    size_t nlen = strlen(name);
    for (const char *p = headers; *p; p++) {
        if ((p == headers || p[-1] == '\n') && ci_prefix(p, name)) {
            p += nlen;
            p++;
            while (*p == ' ' || *p == '\t') p++;
            size_t i = 0;
            while (p[i] && p[i] != '\r' && i < out_size - 1) i++;
            memcpy(out, p, i);
            out[i] = 0;
            return true;
        }
    }
    return false;
}

static void http_handle(int fd, mock_record *rec) {
    static const char end[4] = {'\r', '\n', '\r', '\n'};
    char buf[4096];
    size_t len = 0;
    while (len < sizeof buf - 1) {
        ssize_t r = recv(fd, buf + len, 1, 0);
        if (r <= 0) goto out;
        len += (size_t)r;
        if (len >= 4 && memcmp(buf + len - 4, end, 4) == 0) break;
    }
    buf[len] = 0;
    snprintf(rec->raw_request, sizeof rec->raw_request, "%s", buf);

    char *eol = strchr(buf, '\r');
    if (!eol) goto out;
    size_t rl = (size_t)(eol - buf);
    if (rl >= sizeof rec->request_line) rl = sizeof rec->request_line - 1;
    memcpy(rec->request_line, buf, rl);
    rec->request_line[rl] = 0;

    bool auth_ok = true;
    char got[512] = "";
    header_value(eol + 2, "Proxy-Authorization", got, sizeof got);
    snprintf(rec->auth_header, sizeof rec->auth_header, "%s", got);
    if (rec->require_auth) {
        char expected[600], raw[256], b64[360];
        snprintf(raw, sizeof raw, "%s:%s", rec->user, rec->pass);
        base64(raw, b64, sizeof b64);
        snprintf(expected, sizeof expected, "Basic %s", b64);
        auth_ok = strcmp(got, expected) == 0;
    }
    char resp[1024];
    if (!auth_ok) {
        snprintf(resp, sizeof resp, "HTTP/1.1 407 Proxy Authentication Required\r\nContent-Length: 0\r\n\r\n");
    } else if (rec->force_status) {
        snprintf(resp, sizeof resp, "%s\r\nContent-Length: 0\r\n\r\n", rec->force_status);
    } else {
        snprintf(resp, sizeof resp, "HTTP/1.1 200 Connection established\r\n\r\n%s", rec->after_ok ? rec->after_ok : "");
    }
    if (send_all(fd, resp, strlen(resp)) < 0) goto out;
    rec->ok = auth_ok && !rec->force_status;
out:
    echo_loop(fd);
}

// ---- 執行緒包裝 ----
typedef struct {
    int fd;
    mock_record *rec;
    void (*handle)(int, mock_record *);
} serve_ctx;

static void *serve_thread(void *arg) {
    serve_ctx *ctx = arg;
    int fd = accept_one(ctx->fd);
    if (fd >= 0) ctx->handle(fd, ctx->rec);
    free(ctx);
    return NULL;
}

static pthread_t serve(int listen_fd, mock_record *rec, void (*handle)(int, mock_record *)) {
    serve_ctx *ctx = calloc(1, sizeof *ctx);
    ctx->fd = listen_fd;
    ctx->rec = rec;
    ctx->handle = handle;
    pthread_t t;
    pthread_create(&t, NULL, serve_thread, ctx);
    return t;
}

pthread_t mock_socks5_serve(int listen_fd, mock_record *rec) { return serve(listen_fd, rec, socks5_handle); }
pthread_t mock_http_serve(int listen_fd, mock_record *rec) { return serve(listen_fd, rec, http_handle); }
