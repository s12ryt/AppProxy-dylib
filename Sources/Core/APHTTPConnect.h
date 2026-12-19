// APHTTPConnect.h — HTTP CONNECT 交握（含 Proxy Basic 驗證）
// 功能：
//   ap_http_err / ap_http_connect   在已連線的 fd 上送 CONNECT 並讀到 header 結尾
//   ap_http_strerror                錯誤碼轉字串
#ifndef AP_HTTP_CONNECT_H
#define AP_HTTP_CONNECT_H

#include <stdint.h>

typedef enum {
    AP_HTTP_OK = 0,
    AP_HTTP_ERR_IO = -1,
    AP_HTTP_ERR_STATUS = -2, // 非 2xx 且非 407
    AP_HTTP_ERR_AUTH = -3,   // 407
    AP_HTTP_ERR_FORMAT = -4, // 請求無法組出：超過緩衝區，或 host 含控制字元
} ap_http_err;

ap_http_err ap_http_connect(int fd, const char *host, uint16_t port, const char *user, const char *pass,
                            int timeout_ms);
const char *ap_http_strerror(ap_http_err err);

#endif
