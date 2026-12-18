// APFakeIP.c — fake-IP 映射實作（R3 stub）
#include "APFakeIP.h"

#include <stdlib.h>

struct ap_fakeip {
    int capacity;
};

ap_fakeip_t *ap_fakeip_create(int capacity) {
    ap_fakeip_t *t = calloc(1, sizeof *t);
    if (t) t->capacity = capacity;
    return t;
}

void ap_fakeip_free(ap_fakeip_t *t) { free(t); }

int ap_fakeip_lookup(ap_fakeip_t *t, const char *domain, uint32_t *out_ip) {
    (void)t;
    (void)domain;
    (void)out_ip;
    return 0;
}

const char *ap_fakeip_reverse(ap_fakeip_t *t, uint32_t ip) {
    (void)t;
    (void)ip;
    return NULL;
}

int ap_fakeip_is_fake(uint32_t ip) {
    (void)ip;
    return 0;
}
