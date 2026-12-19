# deep_todos.md — 完整任務歷史

## 2026-12-19 專案建立

### 調研（已完成）
- [x] 確認 LiveContainer tweak 機制：TweakLoader 載入順序 ElleKit → 全域 Tweaks → app 指定資料夾；LC 自動簽名 tweak。
- [x] 找到 LC 保留接口 `LCLoadTweaksToSelf`（`LCBootstrap.m:941`），設定頁開發者模式有 Toggle（`LCSettingsView.swift:324`，版本資訊點 5 下）。
- [x] 確認角色判定依據：guest 行程有 `CFFIXED_USER_HOME`/`HOME` 被改（`LCBootstrap.m:283-284`），LC 自身無。
- [x] 確認 LC app 清單可用 ObjC 類別 `LCAppInfo`（`LiveContainerSwiftUI/Models/LCAppInfo.h`）。
- [x] 促成建置方式：GitHub Actions（`gh` 已登入 `s12ryt`，具 repo/workflow 權限）。

### 實作待辦（依 TDD 輪次）
- [x] R1 APProxyURL 解析（CI 全綠，run 50409956235）
- [x] R2 APNetIO + APSocks5 + APHTTPConnect 握手（CI run 50411774620 全綠）
- [x] R3 APFakeIP + APRule（CI run 50412697239 全綠）
- [x] R4 APConfig（CI run 50413791913 全綠）
- [x] R5 APHookURLSession + APHookSocket 端到端（CI run 50419521967 全綠；mock accept 逾時修復）
- [x] R6 入口角色判定（CFFIXED_USER_HOME）+ getaddrinfo UDP 放行修正（CI run 50421741305 全綠）
- [x] R7 iOS UI 浮鈕 + 設定頁（可測層 `APAppList` + `bypassText` run 50423423743；iOS 薄殼 run 50425369414 全綠）
- [x] R8 建置驗證 + README + 代碼審視（README af75108 run 50425833712；審視發現 UDP socket connect 被接管 → RED 5b368c8 run 50426064402 → GREEN a03f91a run 50426418103 全綠 ObjC 42）
- [x] R9 Release workflow：`.github/workflows/release.yml`（v* tag / 手動觸發 → 測試 → 建置 → gh release 上傳）+ `Tests/test_workflows.sh` 靜態檢查（RED 29226b0 → GREEN 498e109 run 50427208709）；tag v0.1.0 → Release run 50427402557 成功，附件 AppProxy.dylib（178 KB arm64）+ AppProxy.zip
- [x] R10 倉庫公開 + 三語 README：`README.md` 英文（主）、`README.zh-CN.md`、`README.zh-TW.md`（d35565d）；`gh repo edit --visibility public`、補英文 description 與 topics；匿名 HTTP 驗證三檔 200、Release zip 302
- [x] R11 真機「沒看到浮鈕」修復：根因為 LC 載入自身行程前不重簽 Tweaks（ad-hoc 不過 library validation、TweakLoader alert 無 scene 顯示不出、資料夾僅一項時不載入）。新增 `APLog`（dylib 旁 AppProxy.log）、移除弱定義覆蓋改 APUIEntry 自帶 constructor、安裝步驟補「簽名」與對齊 LC 介面文字、新增疑難排解段（RED 6c29043 run 50432634056 → GREEN 1ab2e98 run 50433467727 全綠 ObjC 46）；發 v0.2.0
- [x] R12 用戶 v0.2.0 log 判讀（dylib 已載入、guest=1、無 guest=0/ui: 行 → LC 主行程未載入）：guest 判定改「CF 存在且異於 LC_HOME_PATH」（LC 主行程 `LiveContainerMain` 開頭 setenv LC_HOME_PATH=HOME）；啟動 log 加 `env:` 行（RED 10bab11 run 50435198956 → GREEN c11b267 run 50435423428 全綠 ObjC 48）；README 三語疑難排解補「只有 guest=1」情境與 `env:` 對照；發 v0.2.1
- [x] R13 用戶 v0.2.1 log 顯示設定正確但「代理好像沒生效」；另發現用戶填 `socks://base64(user:pass)@host:port`（機場分享連結格式）：新增 `socks://` 別名與 base64 userinfo 解碼（`ap_base64_decode`、`try_base64_userinfo`）、設定頁儲存前驗證 URL、entry log 標示 invalid（RED 8eb9036 run 50437592326 → GREEN a9b644c 修 base64 斷言 9 bytes）
- [x] R14 執行期診斷：攔截成功/失敗寫 `socket: host:port → proxy ok/failed`（前 20 次）、URLSession 注入寫 `urlsession: proxy injected`（前 3 次）、hooks log 加 `chained=`（LC_DYLD_CHAINED_FIXUPS → fishhook 無效）與 `ellekit=`；`ap_io_connect` 每條失敗路徑設明確 errno + `test_netio.c`（RED 4a32ab2 / ad91337 run 50439105727 → GREEN 7e4ccec run 50439434084 全綠 Core 47×2、ObjC 54）；README 三語協定與疑難排解更新；發 v0.2.2
- [x] R15 ElleKit 掛鉤（用戶 v0.2.2 log 證實 `chained=1 ellekit=1` 且無 `socket:` 行 → fishhook 對 guest app 失效）：`APHookSocket.m` `ap_hook_via_ellekit` 以 `dlsym(RTLD_DEFAULT,"MSHookFunction")` 掛 connect/getaddrinfo 函式本體，兩者備齊才掛、否則退回 fishhook；測試以非 static mock `MSHookFunction` 驗證路徑（RED d0871ec run 50444932496 → GREEN 2dab005 run 50445171146 全綠 ObjC 55）；UI `ap_save` 對「啟用但空/錯 URL」一律警示；README 三語功能/限制/疑難排解更新；發 v0.2.3
- [x] R16 全面複查（用戶要求）：Core — `ap_base64_encode` 越界讀、`ap_io_read/write`+poll EINTR 重試、APRule 樣式修剪與 strdup 檢查、HTTP CONNECT host 控制字元注入、base64 userinfo 需全可列印；Socket — 代理自身判定 `ap_is_proxy_endpoint`（網域代理快取解析）、fake-IP 不偽造代理主機、無效 fd / 非 TCP 查詢放行、轉送保留 fd 旗標與 TCP 選項、後備 dlsym 改 RTLD_DEFAULT；APLog — 穩定預設路徑、os_unfair_lock、O_APPEND；版本顯示（build.sh `-DAP_VERSION`、`loaded: v…`、設定頁 footer）；README 三語限制更新（RED 833e87e run 50546893622 / 269f8d0 run 50547117994 → GREEN 0b74015 run 50547868590 僅斷言值 4/8 → ff6eb8e run 50548138595 全綠 Core 52×2、ObjC 62 → b59fa26 run 50548478288）；發 v0.2.4
