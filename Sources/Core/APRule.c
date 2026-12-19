// APRule.c — 略過規則實作
// 功能：
//   mask / ci_equal          CIDR 遮罩、大小寫不敏感字串比較
//   ap_rule_parse           解析樣式（先修剪前後空白）：含 '/' → CIDR；"*." 開頭 → 後置萬用；其餘 → 精確；非法或配置失敗忽略
//   ap_rule_match           依序比對所有規則
//   ap_rule_free            釋放
#include "APRule.h"

#include <arpa/inet.h>
#include <ctype.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

typedef enum { RULE_NONE = 0, RULE_EXACT, RULE_SUFFIX, RULE_CIDR } rule_type;

typedef struct {
    rule_type type;
    char *domain; // EXACT / SUFFIX
    uint32_t net; // CIDR（host byte order，已套遮罩）
    int prefix;
} rule;

struct ap_rule_list {
    int count;
    rule *items;
};

static uint32_t mask(int prefix) { return prefix == 0 ? 0 : ~0u << (32 - prefix); }

static bool ci_equal(const char *a, const char *b) {
    for (; *a && *b; a++, b++) {
        if (tolower((unsigned char)*a) != tolower((unsigned char)*b)) return false;
    }
    return *a == *b;
}

static void parse_cidr(rule *r, const char *pattern) {
    char buf[64];
    if (strlen(pattern) >= sizeof buf) return;
    strcpy(buf, pattern);
    char *slash = strchr(buf, '/'), *end = NULL;
    *slash = 0;
    long prefix = strtol(slash + 1, &end, 10);
    struct in_addr a;
    if (end == slash + 1 || *end || prefix < 0 || prefix > 32 || inet_pton(AF_INET, buf, &a) != 1) return;
    r->type = RULE_CIDR;
    r->net = ntohl(a.s_addr) & mask((int)prefix);
    r->prefix = (int)prefix;
}

ap_rule_list_t *ap_rule_parse(const char *const *patterns, int count) {
    ap_rule_list_t *l = calloc(1, sizeof *l);
    if (!l) return NULL;
    l->items = calloc((size_t)(count > 0 ? count : 1), sizeof *l->items);
    if (!l->items) {
        free(l);
        return NULL;
    }
    char pat[256];
    for (int i = 0; i < count; i++) {
        const char *p = patterns[i];
        if (!p) continue;
        while (*p && isspace((unsigned char)*p)) p++; // 手動編輯的 JSON 常帶到前後空白
        size_t n = strlen(p);
        while (n && isspace((unsigned char)p[n - 1])) n--;
        if (!n || n >= sizeof pat) continue;
        memcpy(pat, p, n), pat[n] = 0;
        p = pat;
        rule r = {0};
        if (strchr(p, '/')) {
            parse_cidr(&r, p);
        } else if (strncmp(p, "*.", 2) == 0 && p[2]) {
            r.type = RULE_SUFFIX, r.domain = strdup(p + 2);
        } else {
            r.type = RULE_EXACT, r.domain = strdup(p);
        }
        if (!r.domain && r.type != RULE_CIDR) r.type = RULE_NONE; // strdup 失敗：略過，之後比對才不會解引用 NULL
        if (r.type != RULE_NONE) l->items[l->count++] = r;
    }
    return l;
}

void ap_rule_free(ap_rule_list_t *list) {
    if (!list) return;
    for (int i = 0; i < list->count; i++) free(list->items[i].domain);
    free(list->items);
    free(list);
}

int ap_rule_match(const ap_rule_list_t *list, const char *host) {
    if (!list || !host || !*host) return 0;
    struct in_addr a;
    bool is_v4 = inet_pton(AF_INET, host, &a) == 1;
    uint32_t ip = is_v4 ? ntohl(a.s_addr) : 0;
    size_t hl = strlen(host);
    for (int i = 0; i < list->count; i++) {
        const rule *r = &list->items[i];
        if (r->type == RULE_CIDR) {
            if (is_v4 && (ip & mask(r->prefix)) == r->net) return 1;
        } else if (r->type == RULE_EXACT) {
            if (ci_equal(host, r->domain)) return 1;
        } else {
            size_t dl = strlen(r->domain);
            if (hl >= dl && (hl == dl || host[hl - dl - 1] == '.') && ci_equal(host + hl - dl, r->domain)) return 1;
        }
    }
    return 0;
}
