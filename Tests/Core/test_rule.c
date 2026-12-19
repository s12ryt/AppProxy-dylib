// test_rule.c — APRule 略過規則測試（R3）
// 案例：空清單 / 精確網域 / 後置萬用 / IPv4 CIDR / 精確 IP / 非法樣式忽略 / NULL 安全 / 樣式前後空白修剪
#include "APRule.h"
#include "ap_test.h"

#include <string.h>

// 以 NULL 結尾的樣式列表建規則；呼叫端負責 ap_rule_free
static ap_rule_list_t *build(const char *a, const char *b, const char *c) {
    const char *pats[3] = {a, b, c};
    return ap_rule_parse(pats, 3);
}

AP_TEST(empty_list_matches_nothing) {
    ap_rule_list_t *l = ap_rule_parse(NULL, 0);
    AP_ASSERT(l != NULL);
    AP_ASSERT_EQ(ap_rule_match(l, "apple.com"), 0);
    ap_rule_free(l);
    AP_ASSERT_EQ(ap_rule_match(NULL, "apple.com"), 0);
}

AP_TEST(exact_domain) {
    ap_rule_list_t *l = build("apple.com", NULL, NULL);
    AP_ASSERT_EQ(ap_rule_match(l, "apple.com"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "APPLE.com"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "www.apple.com"), 0);
    ap_rule_free(l);
}

AP_TEST(suffix_wildcard) {
    ap_rule_list_t *l = build("*.apple.com", NULL, NULL);
    AP_ASSERT_EQ(ap_rule_match(l, "www.apple.com"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "a.b.apple.com"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "apple.com"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "notapple.com"), 0);
    AP_ASSERT_EQ(ap_rule_match(l, "apple.com.evil.net"), 0);
    ap_rule_free(l);
}

AP_TEST(cidr_ipv4) {
    ap_rule_list_t *l = build("192.168.0.0/16", "10.0.0.5", NULL);
    AP_ASSERT_EQ(ap_rule_match(l, "192.168.1.1"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "192.168.0.0"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "192.169.0.1"), 0);
    AP_ASSERT_EQ(ap_rule_match(l, "10.0.0.5"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "10.0.0.6"), 0);
    ap_rule_free(l);
}

AP_TEST(domain_rule_ignores_ips_and_ipv6) {
    ap_rule_list_t *l = build("apple.com", "192.168.0.0/16", NULL);
    AP_ASSERT_EQ(ap_rule_match(l, "1.2.3.4"), 0);
    AP_ASSERT_EQ(ap_rule_match(l, "example.com"), 0);
    AP_ASSERT_EQ(ap_rule_match(l, "::1"), 0);
    AP_ASSERT_EQ(ap_rule_match(l, "::ffff:192.168.1.1"), 0);
    ap_rule_free(l);
}

AP_TEST(invalid_patterns_ignored) {
    ap_rule_list_t *l = build("999.1.1.1/8", "foo/bar", "10.0.0.0/8");
    AP_ASSERT(l != NULL);
    AP_ASSERT_EQ(ap_rule_match(l, "10.1.2.3"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "999.1.1.1"), 0);
    AP_ASSERT_EQ(ap_rule_match(l, "foo"), 0);
    ap_rule_free(l);
    ap_rule_free(NULL);
}

AP_TEST(pattern_whitespace_is_trimmed) {
    ap_rule_list_t *l = build(" *.apple.com ", "apple.com\t", NULL); // 手動編輯 JSON 帶到的前後空白
    AP_ASSERT_EQ(ap_rule_match(l, "x.apple.com"), 1);
    AP_ASSERT_EQ(ap_rule_match(l, "apple.com"), 1);
    ap_rule_free(l);
}

int main(void) {
    AP_RUN(empty_list_matches_nothing);
    AP_RUN(exact_domain);
    AP_RUN(suffix_wildcard);
    AP_RUN(cidr_ipv4);
    AP_RUN(domain_rule_ignores_ips_and_ipv6);
    AP_RUN(invalid_patterns_ignored);
    AP_RUN(pattern_whitespace_is_trimmed);
    AP_SUMMARY();
}
