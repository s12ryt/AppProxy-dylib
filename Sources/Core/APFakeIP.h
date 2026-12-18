// APFakeIP.h — 網域 ↔ fake-IP（198.18.0.0/15）固定映射
// 功能：
//   ap_fakeip_create / ap_fakeip_free   建立容量固定的映射表（執行緒安全）
//   ap_fakeip_lookup                     查詢或配置；成功回 1 並填 out_ip（network byte order）
//   ap_fakeip_reverse                    IP 反查網域（回傳借用指標，表內無此 IP 回 NULL）
//   ap_fakeip_is_fake                    判斷 IP 是否落在 fake 網段
#ifndef AP_FAKEIP_H
#define AP_FAKEIP_H

#include <stdint.h>

typedef struct ap_fakeip ap_fakeip_t;

ap_fakeip_t *ap_fakeip_create(int capacity);
void ap_fakeip_free(ap_fakeip_t *t);
int ap_fakeip_lookup(ap_fakeip_t *t, const char *domain, uint32_t *out_ip);
const char *ap_fakeip_reverse(ap_fakeip_t *t, uint32_t ip);
int ap_fakeip_is_fake(uint32_t ip);

#endif
