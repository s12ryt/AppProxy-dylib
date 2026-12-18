# 需求與驗收標準（question.md）

> 本文件為 TDD 驗收標準。來源：2026-12-19 與用戶的問答（原文保留於「用戶原話」）。

## 用戶原話

- 「我想要做一個給LC(LiveContainer)用的可以設定app代理的補丁插件,可行嗎」
- 代理協定：「1,要處理一串http://xxxx:xxxx@127.0.0.1:8001這種,還有身份驗證部分」
- 攔截範圍：「我不確定,一定是能攔的都攔最好」
- DNS：「兩者可切換」（本地解析 / fake-IP 遠端解析）
- 建置：GitHub Actions macOS runner
- UI：「應當創建一個只在"LC"中的ui讓user透過這個ui去調整」→「就是只在LC主頁面那一區有,或是可以把那個打包進設定」
- 「我不要一個新的LC 你看看LC開發文檔或是代碼塊有沒有留接口」
- UI 入口最終選定：「主頁面浮動按鈕」
- 「我去躺床上了,請你每次實作時都回頭檢查一下自己的代碼」

## 定案需求

| 編號 | 需求 | 驗收條件（可執行證據） |
|---|---|---|
| R1 | 代理 URL 解析 | `http://user:pass@127.0.0.1:8001`、`socks5://h:1080`、`socks5h://u:p@[::1]:1080`、無帳密、percent-encoding 帳密、預設埠（http 80 / socks5 1080）、非法輸入回錯 |
| R2 | SOCKS5 握手（RFC 1928/1929） | 對 mock SOCKS5 伺服器：無帳密→選 method 0x00；有帳密→選 0x02 並送 RFC1929；支援 IPv4 / IPv6 / 網域三種 ATYP；回應非 0x00 回錯 |
| R3 | HTTP CONNECT 握手（含 Basic 驗證） | 對 mock HTTP proxy：送 `CONNECT host:port HTTP/1.1`、`Proxy-Authorization: Basic …`、`Proxy-Connection: Keep-Alive`；解析狀態行，2xx 成功、407 回明確錯誤；正確消耗到 header 結尾（不吞掉後續資料） |
| R4 | fake-IP 映射 | 同網域→同 IP、不同網域→不同 IP、可反查、容量上限後可預期行為、不產生 198.18.0.0/15 以外的位址 |
| R5 | 略過規則 | 網域後置萬用字元（`*.apple.com`）、精確網域、CIDR（IPv4） |
| R6 | 設定檔模型 | JSON 載入→有效設定；`apps[bundleId]` 覆寫全域；壞 JSON / 缺欄位容錯；儲存往返一致 |
| R7 | NSURLSession 注入 | swizzle 後 `defaultSessionConfiguration` / `ephemeralSessionConfiguration` 的 `connectionProxyDictionary` 含代理主機/埠與帳密 |
| R8 | socket 層透明轉發 | fishhook `connect` 後，對外連線實際落到 mock SOCKS5/HTTP proxy；握手的目標位址正確；非 SOCKS 情境（AF_UNIX、未啟用）原樣放行 |
| R9 | 角色判定 | guest 行程（有 `CFFIXED_USER_HOME`）→ 只掛網路；LC 啟動器行程（無）→ 只掛 UI |
| R10 | LC 主頁面浮動按鈕與設定頁 | 在 LC 自身行程顯示可拖曳浮鈕；點開可編輯 URL / 啟停 / DNS 模式 / 各 app 模式；寫入 JSON |
| R11 | 建置 | GitHub Actions 產出 arm64 `AppProxy.dylib`（iOS 15.0+），測試全綠 |

## 明確不做（本期）

- WKWebView 跨行程流量、UDP / QUIC、修改或 fork LC、inline hook（`__TEXT` 改權限）。
- 把頁面塞進 LC 的 SwiftUI 設定頁（需 hook Swift `body` 符號，LC 改版易壞）。

## 架構決策

- **單一 dylib `AppProxy.dylib`**，放 LC 全域 `Tweaks` 資料夾**頂層**（TweakLoader 載入全域資料夾不遞迴）。
- **LC 接口**：`LCLoadTweaksToSelf`（LC 設定 → 版本資訊點 5 下 → 開發者模式第一個 Toggle）。LC 在 `LiveContainerMain` 結尾 `dlopen` TweakLoader → 載入全域 tweaks 到 LC 自身 UI 行程。
- **設定檔** `AppProxy.json` 與 dylib 同目錄（`dladdr` 取自身路徑）；兩種角色共用同一份。
- **核心協定純 C**（`Sources/Core`，Linux/macOS 皆可測）；ObjC 層（設定、swizzle、fishhook 掛鉤）；UIKit UI 只在 iOS 編譯、不做單元測試（例外：以 build 驗證）。
- **不依賴 CydiaSubstrate**：只用 fishhook + ObjC runtime。

## 設定檔格式

```json
{
  "version": 1,
  "enabled": true,
  "proxyURL": "socks5://user:pass@127.0.0.1:1080",
  "dnsMode": "local" | "fakeip",
  "bypass": ["*.apple.com", "192.168.0.0/16"],
  "defaultMode": "proxy" | "direct",
  "apps": { "com.example.app": { "mode": "proxy" | "direct" | "default" } }
}
```
