// APRule.h — 略過（直連）規則比對
// 功能：
//   ap_rule_parse / ap_rule_free   由字串陣列建規則："apple.com"（精確）、"*.apple.com"（後置萬用，
//                                   含 bare domain）、"10.0.0.0/8"（IPv4 CIDR）；非法樣式忽略
//   ap_rule_match                  host（網域或 IP 字串，大小寫不敏感）是否略過
#ifndef AP_RULE_H
#define AP_RULE_H

typedef struct ap_rule_list ap_rule_list_t;

ap_rule_list_t *ap_rule_parse(const char *const *patterns, int count);
void ap_rule_free(ap_rule_list_t *list);
int ap_rule_match(const ap_rule_list_t *list, const char *host);

#endif
