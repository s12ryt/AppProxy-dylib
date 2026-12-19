// test_proxy_url.c — APProxyURL 解析測試（R1）
// 案例：帳密 / SOCKS5 / socks5h / IPv6 / 預設埠 / percent-encoding / 各類錯誤 / socks:// 別名 / base64 帳密自動解碼
#include "APProxyURL.h"
#include "ap_test.h"
#include <string.h>

AP_TEST(http_with_credentials) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("http://user:pass@127.0.0.1:8001", &u), AP_URL_OK);
    AP_ASSERT_EQ(u.scheme, AP_PROXY_HTTP);
    AP_ASSERT_STR_EQ(u.host, "127.0.0.1");
    AP_ASSERT_EQ(u.port, 8001);
    AP_ASSERT_STR_EQ(u.user, "user");
    AP_ASSERT_STR_EQ(u.pass, "pass");
    AP_ASSERT_EQ(u.remote_dns, 0);
}

AP_TEST(socks5_no_credentials) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("socks5://proxy.local:1080", &u), AP_URL_OK);
    AP_ASSERT_EQ(u.scheme, AP_PROXY_SOCKS5);
    AP_ASSERT_STR_EQ(u.host, "proxy.local");
    AP_ASSERT_EQ(u.port, 1080);
    AP_ASSERT_STR_EQ(u.user, "");
    AP_ASSERT_STR_EQ(u.pass, "");
    AP_ASSERT_EQ(u.remote_dns, 0);
}

AP_TEST(socks5h_ipv6_remote_dns) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("socks5h://u:p@[::1]:1080", &u), AP_URL_OK);
    AP_ASSERT_EQ(u.scheme, AP_PROXY_SOCKS5);
    AP_ASSERT_STR_EQ(u.host, "::1");
    AP_ASSERT_EQ(u.port, 1080);
    AP_ASSERT_STR_EQ(u.user, "u");
    AP_ASSERT_STR_EQ(u.pass, "p");
    AP_ASSERT_EQ(u.remote_dns, 1);
}

AP_TEST(default_ports) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("http://proxy.local", &u), AP_URL_OK);
    AP_ASSERT_EQ(u.port, 80);
    AP_ASSERT_EQ(ap_proxy_url_parse("socks5://[2001:db8::1]", &u), AP_URL_OK);
    AP_ASSERT_EQ(u.port, 1080);
    AP_ASSERT_STR_EQ(u.host, "2001:db8::1");
}

AP_TEST(percent_encoded_credentials) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("http://us%40er:pa%3Ass@127.0.0.1:8080/", &u), AP_URL_OK);
    AP_ASSERT_STR_EQ(u.user, "us@er");
    AP_ASSERT_STR_EQ(u.pass, "pa:ss");
    AP_ASSERT_EQ(u.port, 8080);
}

AP_TEST(user_only) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("socks5://user@127.0.0.1", &u), AP_URL_OK);
    AP_ASSERT_STR_EQ(u.user, "user");
    AP_ASSERT_STR_EQ(u.pass, "");
}

AP_TEST(unsupported_scheme) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("https://127.0.0.1:443", &u), AP_URL_ERR_SCHEME);
    AP_ASSERT_EQ(ap_proxy_url_parse("ftp://127.0.0.1", &u), AP_URL_ERR_SCHEME);
}

AP_TEST(port_errors) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("http://h:0", &u), AP_URL_ERR_PORT);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://h:65536", &u), AP_URL_ERR_PORT);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://h:abc", &u), AP_URL_ERR_PORT);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://h:", &u), AP_URL_ERR_PORT);
}

AP_TEST(syntax_errors) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("127.0.0.1:8080", &u), AP_URL_ERR_SYNTAX);
    AP_ASSERT_EQ(ap_proxy_url_parse("", &u), AP_URL_ERR_SYNTAX);
    AP_ASSERT_EQ(ap_proxy_url_parse(NULL, &u), AP_URL_ERR_SYNTAX);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://", &u), AP_URL_ERR_SYNTAX);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://h:80:90", &u), AP_URL_ERR_SYNTAX);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://h/path", &u), AP_URL_ERR_SYNTAX);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://h?x=1", &u), AP_URL_ERR_SYNTAX);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://[::1", &u), AP_URL_ERR_SYNTAX);
    AP_ASSERT_EQ(ap_proxy_url_parse(" http://h", &u), AP_URL_ERR_SYNTAX);
}

AP_TEST(credential_errors) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("http://@127.0.0.1", &u), AP_URL_ERR_CRED);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://u:p@:8080", &u), AP_URL_ERR_SYNTAX);
    AP_ASSERT_EQ(ap_proxy_url_parse("http://u%zz:p@127.0.0.1", &u), AP_URL_ERR_CRED);
}

AP_TEST(too_long) {
    ap_proxy_url u;
    char url[1024], longhost[AP_URL_HOST_MAX + 1], longuser[AP_URL_CRED_MAX + 1];
    memset(longhost, 'a', sizeof longhost - 1);
    longhost[sizeof longhost - 1] = 0;
    memset(longuser, 'u', sizeof longuser - 1);
    longuser[sizeof longuser - 1] = 0;
    snprintf(url, sizeof url, "http://%s:80", longhost);
    AP_ASSERT_EQ(ap_proxy_url_parse(url, &u), AP_URL_ERR_TOO_LONG);
    snprintf(url, sizeof url, "http://%s:p@127.0.0.1", longuser);
    AP_ASSERT_EQ(ap_proxy_url_parse(url, &u), AP_URL_ERR_TOO_LONG);
}

AP_TEST(strerror_nonempty) {
    AP_ASSERT(ap_url_strerror(AP_URL_OK)[0] != '\0');
    AP_ASSERT(ap_url_strerror(AP_URL_ERR_SYNTAX)[0] != '\0');
    AP_ASSERT(ap_url_strerror(AP_URL_ERR_SCHEME)[0] != '\0');
    AP_ASSERT(ap_url_strerror(AP_URL_ERR_PORT)[0] != '\0');
    AP_ASSERT(ap_url_strerror(AP_URL_ERR_TOO_LONG)[0] != '\0');
    AP_ASSERT(ap_url_strerror(AP_URL_ERR_CRED)[0] != '\0');
}

AP_TEST(socks_scheme_alias) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("socks://127.0.0.1:23959", &u), AP_URL_OK);
    AP_ASSERT_EQ(u.scheme, AP_PROXY_SOCKS5);
    AP_ASSERT_STR_EQ(u.host, "127.0.0.1");
    AP_ASSERT_EQ(u.port, 23959);
}

AP_TEST(base64_userinfo_decoded) {
    ap_proxy_url u; // 機場 / Shadowrocket 式分享連結：socks://base64(user:pass)@host:port
    AP_ASSERT_EQ(ap_proxy_url_parse("socks://MGI2ZjI1ZGI6OTJmMTg0NTI2N2Qx@35.209.193.201:23959", &u), AP_URL_OK);
    AP_ASSERT_STR_EQ(u.user, "0b6f25db");
    AP_ASSERT_STR_EQ(u.pass, "92f1845267d1");
    AP_ASSERT_STR_EQ(u.host, "35.209.193.201");
    AP_ASSERT_EQ(u.port, 23959);
}

AP_TEST(base64_userinfo_without_colon_kept_verbatim) {
    ap_proxy_url u;
    AP_ASSERT_EQ(ap_proxy_url_parse("socks5://dXNlcg==@127.0.0.1:1080", &u), AP_URL_OK);
    AP_ASSERT_STR_EQ(u.user, "dXNlcg=="); // 解開是 "user"，沒有冒號 → 當一般使用者名稱
    AP_ASSERT_STR_EQ(u.pass, "");
}

AP_TEST(base64_userinfo_with_control_chars_is_not_decoded) {
    ap_proxy_url u;
    // "ab:cd\0ef" 的 base64：含控制字元，不是帳密 → 整段視為使用者名稱，不得在 NUL 處悄悄截斷
    AP_ASSERT_EQ(ap_proxy_url_parse("socks5://YWI6Y2QAZWY=@h:1", &u), AP_URL_OK);
    AP_ASSERT_STR_EQ(u.user, "YWI6Y2QAZWY=");
    AP_ASSERT_STR_EQ(u.pass, "");
}

int main(void) {
    AP_RUN(http_with_credentials);
    AP_RUN(base64_userinfo_with_control_chars_is_not_decoded);
    AP_RUN(socks5_no_credentials);
    AP_RUN(socks5h_ipv6_remote_dns);
    AP_RUN(default_ports);
    AP_RUN(percent_encoded_credentials);
    AP_RUN(user_only);
    AP_RUN(unsupported_scheme);
    AP_RUN(port_errors);
    AP_RUN(syntax_errors);
    AP_RUN(credential_errors);
    AP_RUN(too_long);
    AP_RUN(strerror_nonempty);
    AP_RUN(socks_scheme_alias);
    AP_RUN(base64_userinfo_decoded);
    AP_RUN(base64_userinfo_without_colon_kept_verbatim);
    AP_SUMMARY();
}
