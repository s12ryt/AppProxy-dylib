// test_fakeip.c — APFakeIP 映射測試（R3）
// 案例：同網域同 IP / 不同網域不同 IP / 落在 198.18.0.0/15 / 反查 / 容量上限 / 大小寫不敏感 / is_fake / NULL 安全
#include "APFakeIP.h"
#include "ap_test.h"

#include <arpa/inet.h>
#include <string.h>

static int in_fake_range(uint32_t ip) { return (ntohl(ip) & 0xFFFE0000u) == 0xC6120000u; }

AP_TEST(same_domain_same_ip) {
    ap_fakeip_t *t = ap_fakeip_create(16);
    uint32_t a = 0, b = 0;
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "example.com", &a), 1);
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "example.com", &b), 1);
    AP_ASSERT_EQ(a, b);
    AP_ASSERT(in_fake_range(a));
    ap_fakeip_free(t);
}

AP_TEST(different_domains_different_ips) {
    ap_fakeip_t *t = ap_fakeip_create(16);
    uint32_t a = 0, b = 0, c = 0;
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "a.com", &a), 1);
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "b.com", &b), 1);
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "c.com", &c), 1);
    AP_ASSERT(a != b);
    AP_ASSERT(b != c);
    AP_ASSERT(a != c);
    ap_fakeip_free(t);
}

AP_TEST(reverse_lookup) {
    ap_fakeip_t *t = ap_fakeip_create(16);
    uint32_t ip = 0;
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "example.com", &ip), 1);
    AP_ASSERT_STR_EQ(ap_fakeip_reverse(t, ip), "example.com");
    AP_ASSERT(ap_fakeip_reverse(t, ip + 1) == NULL);
    ap_fakeip_free(t);
}

AP_TEST(capacity_limit) {
    ap_fakeip_t *t = ap_fakeip_create(2);
    uint32_t a = 0, b = 0, c = 0;
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "a.com", &a), 1);
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "b.com", &b), 1);
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "c.com", &c), 0);
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "a.com", &c), 1);
    AP_ASSERT_EQ(a, c);
    AP_ASSERT_STR_EQ(ap_fakeip_reverse(t, b), "b.com");
    ap_fakeip_free(t);
}

AP_TEST(case_insensitive) {
    ap_fakeip_t *t = ap_fakeip_create(16);
    uint32_t a = 0, b = 0;
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "Example.COM", &a), 1);
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "example.com", &b), 1);
    AP_ASSERT_EQ(a, b);
    ap_fakeip_free(t);
}

AP_TEST(is_fake_range) {
    AP_ASSERT_EQ(ap_fakeip_is_fake(htonl(0xC6120001)), 1); // 198.18.0.1
    AP_ASSERT_EQ(ap_fakeip_is_fake(htonl(0xC613FFFF)), 1); // 198.19.255.255
    AP_ASSERT_EQ(ap_fakeip_is_fake(htonl(0xC611FFFF)), 0); // 198.17.255.255
    AP_ASSERT_EQ(ap_fakeip_is_fake(htonl(0xC6140000)), 0); // 198.20.0.0
    AP_ASSERT_EQ(ap_fakeip_is_fake(htonl(0x08080808)), 0); // 8.8.8.8
}

AP_TEST(null_safety) {
    ap_fakeip_t *t = ap_fakeip_create(0);
    uint32_t ip = 0;
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "a.com", &ip), 0);
    AP_ASSERT_EQ(ap_fakeip_lookup(t, NULL, &ip), 0);
    AP_ASSERT_EQ(ap_fakeip_lookup(t, "", &ip), 0);
    AP_ASSERT_EQ(ap_fakeip_lookup(NULL, "a.com", &ip), 0);
    AP_ASSERT(ap_fakeip_reverse(NULL, 0) == NULL);
    AP_ASSERT(ap_fakeip_reverse(t, 0) == NULL);
    ap_fakeip_free(t);
    ap_fakeip_free(NULL);
}

int main(void) {
    AP_RUN(same_domain_same_ip);
    AP_RUN(different_domains_different_ips);
    AP_RUN(reverse_lookup);
    AP_RUN(capacity_limit);
    AP_RUN(case_insensitive);
    AP_RUN(is_fake_range);
    AP_RUN(null_safety);
    AP_SUMMARY();
}
