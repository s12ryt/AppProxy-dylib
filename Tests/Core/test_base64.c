// test_base64.c — APNetIO Base64 解碼測試（R13）
// 案例：編碼往返 / padding 與無 padding / 非法輸入與緩衝區不足 / 編碼不讀取終止字元之後的位元組
#include "APNetIO.h"
#include "ap_test.h"

AP_TEST(decode_roundtrip) {
    char enc[64], dec[64];
    AP_ASSERT_EQ(ap_base64_encode("user:pass", enc, sizeof enc), 0);
    AP_ASSERT_EQ(ap_base64_decode(enc, dec, sizeof dec), 9); // "user:pass" 為 9 bytes
    AP_ASSERT_STR_EQ(dec, "user:pass");
}

AP_TEST(decode_with_and_without_padding) {
    char dec[32];
    AP_ASSERT_EQ(ap_base64_decode("YWI=", dec, sizeof dec), 2); // "ab"
    AP_ASSERT_STR_EQ(dec, "ab");
    AP_ASSERT_EQ(ap_base64_decode("dXNlcg==", dec, sizeof dec), 4); // "user"
    AP_ASSERT_STR_EQ(dec, "user");
    AP_ASSERT_EQ(ap_base64_decode("MGI2ZjI1ZGI6OTJmMTg0NTI2N2Qx", dec, sizeof dec), 21); // "0b6f25db:92f1845267d1"
    AP_ASSERT_STR_EQ(dec, "0b6f25db:92f1845267d1");
}

AP_TEST(decode_rejects_invalid) {
    char dec[32];
    AP_ASSERT_EQ(ap_base64_decode("abcde", dec, sizeof dec), -1); // 長度 mod 4 == 1 不可能是 base64
    AP_ASSERT_EQ(ap_base64_decode("abc", dec, sizeof dec), 2); // 無 padding 的 3 字元合法
    AP_ASSERT_EQ(ap_base64_decode("ab*d", dec, sizeof dec), -1); // 非法字元
    AP_ASSERT_EQ(ap_base64_decode("dXNlcg==", dec, 4), -1); // 4 bytes + NUL 放不進 4
    AP_ASSERT_EQ(ap_base64_decode("", dec, sizeof dec), 0);
}

AP_TEST(encode_ignores_bytes_after_terminator) {
    char in[] = {'a', 0, 'z', 'z'}, enc[16]; // 終止字元之後的位元組不可讀取：越界讀會污染 padding
    AP_ASSERT_EQ(ap_base64_encode(in, enc, sizeof enc), 0);
    AP_ASSERT_STR_EQ(enc, "YQ==");
}

int main(void) {
    AP_RUN(decode_roundtrip);
    AP_RUN(decode_with_and_without_padding);
    AP_RUN(decode_rejects_invalid);
    AP_RUN(encode_ignores_bytes_after_terminator);
    AP_SUMMARY();
}
