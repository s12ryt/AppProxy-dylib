// APFakeIP.c — fake-IP 映射實作
// 功能：
//   fnv1a                 32 位元 FNV-1a 雜湊
//   ap_fakeip_create/free 容量固定的槽位表 + mutex
//   ap_fakeip_lookup      小寫化 → 雜湊定起點 → 線性探測：命中回同 IP，否則配置第一個空槽；滿了回 0
//   ap_fakeip_reverse     198.18.0.1 + 槽位索引 → 網域
//   ap_fakeip_is_fake     是否落在 198.18.0.0/15
#include "APFakeIP.h"

#include <arpa/inet.h>
#include <ctype.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>

#define AP_FAKEIP_BASE 0xC6120001u // 198.18.0.1（host byte order）
#define AP_FAKEIP_DOMAIN_MAX 254

struct ap_fakeip {
    int capacity;
    pthread_mutex_t lock;
    char *domains[]; // 每槽為 NULL 或 strdup 的小寫網域
};

static uint32_t fnv1a(const char *s) {
    uint32_t h = 2166136261u;
    for (; *s; s++) {
        h ^= (uint8_t)*s;
        h *= 16777619u;
    }
    return h;
}

ap_fakeip_t *ap_fakeip_create(int capacity) {
    if (capacity <= 0) capacity = 0;
    ap_fakeip_t *t = calloc(1, sizeof *t + (size_t)(capacity ? capacity : 1) * sizeof(char *));
    if (!t) return NULL;
    t->capacity = capacity;
    pthread_mutex_init(&t->lock, NULL);
    return t;
}

void ap_fakeip_free(ap_fakeip_t *t) {
    if (!t) return;
    for (int i = 0; i < t->capacity; i++) free(t->domains[i]);
    pthread_mutex_destroy(&t->lock);
    free(t);
}

int ap_fakeip_lookup(ap_fakeip_t *t, const char *domain, uint32_t *out_ip) {
    if (!t || !domain || !*domain || !out_ip || t->capacity == 0) return 0;
    char lc[AP_FAKEIP_DOMAIN_MAX + 1];
    size_t n = strlen(domain);
    if (n > AP_FAKEIP_DOMAIN_MAX) return 0;
    for (size_t i = 0; i <= n; i++) lc[i] = (char)tolower((unsigned char)domain[i]);

    pthread_mutex_lock(&t->lock);
    int start = (int)(fnv1a(lc) % (uint32_t)t->capacity), free_slot = -1;
    uint32_t ip = 0;
    for (int i = 0; i < t->capacity; i++) {
        int idx = (start + i) % t->capacity;
        if (!t->domains[idx]) {
            if (free_slot < 0) free_slot = idx;
        } else if (strcmp(t->domains[idx], lc) == 0) {
            ip = htonl(AP_FAKEIP_BASE + (uint32_t)idx);
            break;
        }
    }
    if (!ip && free_slot >= 0 && (t->domains[free_slot] = strdup(lc)) != NULL) {
        ip = htonl(AP_FAKEIP_BASE + (uint32_t)free_slot);
    }
    pthread_mutex_unlock(&t->lock);
    *out_ip = ip;
    return ip != 0;
}

const char *ap_fakeip_reverse(ap_fakeip_t *t, uint32_t ip) {
    if (!t) return NULL;
    uint32_t h = ntohl(ip);
    if (h < AP_FAKEIP_BASE || h >= AP_FAKEIP_BASE + (uint32_t)t->capacity) return NULL;
    return t->domains[h - AP_FAKEIP_BASE];
}

int ap_fakeip_is_fake(uint32_t ip) { return (ntohl(ip) & 0xFFFE0000u) == 0xC6120000u; }
