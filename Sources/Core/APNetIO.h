// APNetIO.h — 帶逾時的 socket 讀寫工具（POSIX）
// 功能：
//   ap_io_connect      以逾時連線至 host:port，回傳 fd；失敗回 -1 並設 errno（EHOSTUNREACH 無法解析 / ETIMEDOUT 逾時 / 其餘為連線錯誤）
//   ap_io_read         讀滿 n bytes
//   ap_io_write        寫滿 n bytes
//   ap_io_read_until   逐 byte 讀到 needle（含）為止，不會多讀；out_len 含 needle
//   ap_base64_encode   Base64 編碼；out_size 不足回 -1
//   ap_base64_decode   Base64 解碼（標準與 URL-safe 字母表皆可）；回傳位元組數，非法輸入或 out_size 不足回 -1
#ifndef AP_NET_IO_H
#define AP_NET_IO_H

#include <stddef.h>
#include <stdint.h>

int ap_io_connect(const char *host, uint16_t port, int timeout_ms);
int ap_io_read(int fd, void *buf, size_t n, int timeout_ms);
int ap_io_write(int fd, const void *buf, size_t n, int timeout_ms);
int ap_io_read_until(int fd, char *buf, size_t cap, const char *needle, size_t *out_len, int timeout_ms);
int ap_base64_encode(const char *in, char *out, size_t out_size);
int ap_base64_decode(const char *in, char *out, size_t out_size);

#endif
