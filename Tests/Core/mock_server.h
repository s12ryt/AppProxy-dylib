// mock_server.h — 測試用 mock 代理伺服器（SOCKS5 / HTTP CONNECT）
// 功能：
//   mock_record                 記錄伺服器觀察到的交握內容
//   mock_server_listen          在 127.0.0.1 隨機埠監聽，回傳 listening fd 與埠號
//   mock_socks5_serve           新執行緒：跑 SOCKS5 流程後 echo，回傳 pthread_t
//   mock_http_serve             新執行緒：跑 HTTP CONNECT 流程後 echo，回傳 pthread_t
#ifndef MOCK_SERVER_H
#define MOCK_SERVER_H

#include <stdbool.h>
#include <pthread.h>
#include <stdint.h>

typedef struct {
    // 設定
    bool require_auth;
    const char *user;
    const char *pass;
    // 觀察
    uint8_t methods_seen[16];
    int methods_count;
    uint8_t method_chosen;
    char auth_user[64];
    char auth_pass[64];
    uint8_t atyp; // 1=IPv4 3=domain 4=IPv6
    char target_host[256];
    uint16_t target_port;
    char request_line[256];
    char auth_header[512];
    bool ok; // 協定流程完整且驗證通過
} mock_record;

int mock_server_listen(uint16_t *out_port);
pthread_t mock_socks5_serve(int listen_fd, mock_record *rec);
pthread_t mock_http_serve(int listen_fd, mock_record *rec);

#endif
