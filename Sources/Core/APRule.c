// APRule.c — 略過規則實作（R3 stub）
#include "APRule.h"

#include <stdlib.h>

struct ap_rule_list {
    int count;
};

ap_rule_list_t *ap_rule_parse(const char *const *patterns, int count) {
    (void)patterns;
    ap_rule_list_t *l = calloc(1, sizeof *l);
    if (l) l->count = count;
    return l;
}

void ap_rule_free(ap_rule_list_t *list) { free(list); }

int ap_rule_match(const ap_rule_list_t *list, const char *host) {
    (void)list;
    (void)host;
    return 0;
}
