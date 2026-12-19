# AppProxy.dylib — LiveContainer per-app 代理 tweak

[English](README.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md)

一支放進 LiveContainer（LC）全域 `Tweaks` 的 dylib，讓 LC 內的 app 各自決定要走 SOCKS5 / HTTP 代理或直連，並在 LC 主畫面提供浮動按鈕設定，不需要改 LC 本體。

## 功能

- **兩層攔截**：swizzle `NSURLSessionConfiguration` 注入系統 proxy 設定（URLSession / CFNetwork 走代理），並掛鉤 `connect` / `getaddrinfo`（行程內有 ElleKit 時透過 `MSHookFunction`，LC 會為每個 tweak 載入它；否則用 fishhook；直接開 socket 的程式庫也走代理）。
- **per-app 模式**：每個 LC app 可設「跟隨預設 / 代理 / 直連」。
- **代理協定**：`socks5://`、`socks5h://`、`socks://`（socks5 別名）、`http://`（HTTP CONNECT），URL 內可帶帳密：`socks5://user:pass@127.0.0.1:1080`，也接受機場分享連結的 base64 寫法：`socks://base64(user:pass)@host:port`。SOCKS5 走 RFC 1929 帳密驗證，HTTP 走 Basic。
- **DNS 可切換**：
  - `local`：本機解析，代理只收到 IP。
  - `fakeip`：回傳 198.18.0.0/15 假 IP，連線時反查網域交給代理端解析（避免 DNS 污染／洩漏）。
  - `auto`：URL 為 `socks5h://` 時遠端解析，否則本機。
- **略過清單**：精確網域 `localhost`、萬用 `*.apple.com`（符合所有子網域）、IPv4 CIDR `10.0.0.0/8`。只在 socket 層套用（見限制）。
- **設定檔**：`AppProxy.json` 與 dylib 同目錄，由設定頁產生，也可手動編輯。

## 安裝

1. 到 [Releases](../../releases/latest) 下載 `AppProxy.zip` 並解壓，得到 `AppProxy.dylib`（iOS Safari 無法直接儲存 `.dylib`，請下載 zip）。測試版可到 [Actions](../../actions) 下載最新成功 run 的 artifact `AppProxy-dylib`，或在本機執行 `gh run download -n AppProxy-dylib -R s12ryt/AppProxy-dylib`。
2. 把 `AppProxy.dylib` 放進 LC 的**全域補丁資料夾頂層**：`Documents/Tweaks/`（免 JIT / 共用容器安裝為 App Group 容器內的 `LiveContainer/Tweaks/`）。TweakLoader 不會遞迴子資料夾。
3. **用你的憑證簽名**：打開 LC「補丁」分頁，點右上角的簽名按鈕；或者直接啟動任一個 app 一次——LC 在每次啟動 guest 前都會用你的憑證重簽全域補丁資料夾。dylib 內建 ad-hoc 簽名，iOS 的 library validation 會讓 LC 自身行程載入 ad-hoc 簽名的 dylib 失敗，而且這種情況下 LC 不會跳出任何錯誤。
4. LC 設定 → 「關於」區 → 最底部的版本資訊連點 5 下 → 出現開發者模式 → 打開「向LiveContainer加載模組」（`LCLoadTweaksToSelf`）。這會讓 LC 自身行程也載入全域補丁資料夾，浮動按鈕才會出現。
5. **徹底關閉 LC**（多工介面滑掉）再重新開啟。右下會有一個藍色圓鈕（可拖曳）。點開設定頁，填入代理 URL、開啟「啟用」，按「儲存」。
6. 重新開啟要代理的 app 即生效（tweak 在 app 啟動時載入）。

## 設定頁

| 項目 | 說明 |
|---|---|
| 啟用 | 總開關；關閉時所有連線直接放行 |
| 代理伺服器 | `socks5://user:pass@host:port` 或 `http://host:port`，port 省略時 http 用 80、socks5 用 1080 |
| DNS 解析 | 本地 / Fake-IP / 自動 |
| 預設模式 | 未個別設定的 app 要走代理或直連 |
| 略過清單 | 一行一條規則 |
| 個別 App | 列出 LC 內所有 app，點一下循環切換 跟隨預設 → 代理 → 直連 |

儲存後會在 dylib 旁產生 `AppProxy.json`：

```json
{
  "version": 1,
  "enabled": true,
  "proxyURL": "socks5://user:pass@127.0.0.1:1080",
  "dnsMode": "auto",
  "bypass": ["*.apple.com", "10.0.0.0/8"],
  "defaultMode": "proxy",
  "apps": { "com.example.app": "direct" }
}
```

`dnsMode`：`local` | `fakeip` | `auto`；`defaultMode` 與 `apps` 的值：`proxy` | `direct`（`apps` 另接受 `default`）。

## 疑難排解

**沒看到浮動按鈕？** 到補丁資料夾裡 dylib 旁邊找 `AppProxy.log`——每次載入都會寫一行。`loaded: v…` 開頭的版本（v0.2.4 起）可直接確認裝置上裝的是哪一版。

- 完全沒有 log 檔 → dylib 根本沒被載入 LC。常見原因：
  - 沒用你的憑證簽名：到「補丁」分頁點「簽名」，或者先啟動任一個 app。
  - 「向LiveContainer加載模組」沒打開，或者打開後沒有徹底關閉 LC。
  - 資料夾裡只有一個檔案且還沒啟動過任何 app 時，TweakLoader 會跳過全域資料夾——先啟動任一個 app 一次（同時會把 `TweakLoader.dylib` 放進資料夾）。
- log 停在 `ui: LC host process, waiting for window` / `ui: no key window yet`，沒有 `floating button added` → 當時沒有前景視窗；重新開啟 LC，若仍不行請帶 log 提 issue。
- log 裡只有 `guest=1` 開頭的行（開啟了「使用 LC bundle ID」的 app 會顯示 LC 自己的 bundle ID），始終沒有 `guest=0` / `ui: LC host process` → LC 自身行程沒有載入 dylib：確認「向LiveContainer加載模組」已打開，然後徹底關閉 LC（上滑殺掉）再開啟。
- `env:` 行（v0.2.1 起）顯示 `HOME` / `CFFIXED_USER_HOME` / `LC_HOME_PATH`：在 LC 自身三者相同；在 guest app 中 `CFFIXED_USER_HOME` 指向 guest 容器。
- LC 自身的 log 出現 `guest=1`（且 `env:` 三者相同）→ 不應發生，請帶 log 提 issue。

**guest app 沒走代理？** 查看 `config ...: loaded` / `missing, pass-through` 與 `hooks: ... enabled=` 幾行，修改設定後重新開啟 app（設定在啟動時讀取）。

- `config: invalid proxy URL` → scheme 或格式錯誤，必須是 `socks5://`、`socks5h://`、`socks://` 或 `http://[user:pass@]host[:port]`。
- 操作一下 app 再看 log：`urlsession: proxy injected` 代表 URLSession 流量已掛上代理；`socket: host:port → proxy ok` 代表一條原生 socket 連線已經代理轉送（`failed rc=… errno=…` 代表代理拒絕或連不到）。
- `hooks: socket via ellekit`（v0.2.3 起）→ 原生 socket 已透過 ElleKit 的 `MSHookFunction` 掛鉤，不受 chained fixups 影響，連 CFNetwork 自己發起的連線也會被攔。`hooks: socket via fishhook` → 退回 fishhook；若同一組 log 也有 `chained=1`，該 app 二進位使用 chained fixups，fishhook 無法重綁，原生 socket 會繞過代理，URLSession 流量仍會走代理。`ellekit=1`/`0` 只表示行程內是否載入 ElleKit。
- 零工具快速測試：把代理 URL 的密碼故意打錯。app 仍有網路 = 流量根本沒經過代理；app 斷網 = 有經過代理。

## 已知限制

- **略過清單只對 socket 層有效**。URLSession 的系統 proxy 設定沒有 per-host 排除，走 URLSession 的請求一律經過代理。
- fishhook 只能重綁 image 內的符號引用、不支援 chained fixups，也攔不到 shared cache 內 CFNetwork 自己呼叫的 `connect`；行程內有 ElleKit 時改用 `MSHookFunction` 就沒有這些限制，兩層是為 fishhook 後備保留的。
- 只處理 IPv4 目標；IPv6 與 AF_UNIX 連線原樣放行，app 若走 IPv6（AAAA）連線會繞過代理。
- 「本機解析」模式下 socket 層只看得到 IP，**網域略過規則（精確 / 萬用字元）只在 fake-IP 模式生效**；CIDR 規則兩種模式都有效。
- 攔截後以 `dup2` 接管 fd：fd 旗標（non-blocking、close-on-exec）與 TCP_NODELAY / SO_KEEPALIVE 會帶到隧道，但 non-blocking connect 會回 0 而非 `EINPROGRESS`。
- 不支援 UDP / QUIC；fake-IP 對 UDP 與 RAW 查詢放行。
- 開啟「使用 LC bundle ID」的 app，`mainBundle.bundleIdentifier` 會是 LC 的 ID，這些 app 共用同一組 per-app 設定。
- 設定在 app 啟動時讀取，改設定後要重開 app。
- 只在 GitHub Actions 的 macOS runner 上測試過協定與攔截邏輯，iOS 真機行為未驗證。

## 開發

```
Sources/Core    純 C：URL 解析、SOCKS5 / HTTP CONNECT、Fake-IP、略過規則
Sources/ObjC    設定模型、fishhook / swizzle 攔截、入口角色判定
Sources/iOS     浮動按鈕、設定頁（UIKit）
Tests/Core      核心測試 + mock SOCKS5 / HTTP proxy（Linux / macOS 可跑）
Tests/ObjC      macOS 上的端到端測試（設定、swizzle、fishhook、入口）
build.sh        編出 arm64 iOS dylib 並 ad-hoc 簽名
```

每次推送 CI 會跑 `Tests/run_core.sh`（ubuntu + macos）、`Tests/run_objc.sh`、`build.sh`，並上傳 `AppProxy.dylib` artifact。推送 `v*` tag（或手動執行 Release workflow）會跑全部測試、建置並發布 `AppProxy.dylib` 到 [Releases](../../releases)。

角色判定：行程有 `CFFIXED_USER_HOME` 環境變數即視為 LC guest app，掛網路攔截；沒有則視為 LC 本身，只掛浮動按鈕。

## 授權

`Sources/ObjC/fishhook.{c,h}` 來自 [facebook/fishhook](https://github.com/facebook/fishhook)，BSD 授權。
