# memory.md — 專案操作紀錄

| 時間 | 操作 | 備註 |
|---|---|---|
| 2026-12-19 | 接手空工作區，建立 `agent/question.md`、`項目表.md`、`deep_todos.md`、`memory.md` | 需求來自問答，見 question.md |
| 2026-12-19 | 建立 `Tests/ap_test.h`、`Tests/Core/mock_server.{h,c}`、`Tests/run_core.sh`、`Tests/run_objc.sh`、`build.sh`、`.github/workflows/ci.yml`、`.gitignore`、`.gitattributes` | 下載 facebook/fishhook 至 `Sources/ObjC/` |
| 2026-12-19 | `git init` → `gh repo create s12ryt/AppProxy-dylib --private` 推送 | 倉庫 https://github.com/s12ryt/AppProxy-dylib ；`.omo-v2/` 已加入 .gitignore |
| 2026-12-19 | R1 RED→GREEN：`Sources/Core/APProxyURL.{h,c}`、`Tests/Core/test_proxy_url.c`、`Sources/AppProxy.m` 骨架 | CI run 50409956235 全綠（core 12/12、dylib 建置成功） |
| 2026-12-19 | 修正：build.sh 工作目錄、mock_server.c 缺 stdio.h、uint8_t 比較警告、too_long 測試長度、fishhook 重複連結 | 均已推送驗證 |
| 2026-12-19 | R2 RED→GREEN：`Sources/Core/APNetIO.{h,c}`、`APSocks5.{h,c}`、`APHTTPConnect.{h,c}`、`Tests/Core/test_socks5.c`、`test_http_connect.c`；mock 新增 force_rep/force_status/after_ok/raw_request | CI run 50411774620 全綠 |
| 2026-12-19 | `Tests/run_core.sh` 改 `-std=gnu11`（getaddrinfo 需 POSIX.1-2008）；修正 APHTTPConnect snprintf 下溢、缺 stdbool.h | 已推送驗證 |
| 2026-12-19 | R3 RED→GREEN：`Sources/Core/APFakeIP.{h,c}`（FNV-1a 雜湊、線性探測、198.18.0.1 起、mutex）、`APRule.{h,c}`（精確/*.後置萬用/IPv4 CIDR）、`Tests/Core/test_fakeip.c`、`test_rule.c` | CI run 50412697239 全綠（核心 40 案例） |
| 2026-12-19 | R4 RED→GREEN：`Sources/ObjC/APConfig.{h,m}`、`Tests/ObjC/test_config.m`；`Tests/ap_test.h` 新增 `AP_ASSERT_NS_EQ` | CI run 50413791913 全綠（ObjC 10 案例） |
| 2026-12-19 | R5 RED：`Sources/ObjC/APHookURLSession.{h,m}`、`APHookSocket.{h,m}` stub、`Tests/ObjC/test_hooks_urlsession.m`、`test_hooks_socket.m` | RED run 50419267922 斷言層失敗（socket 4、urlsession 1） |
| 2026-12-19 | 修 CI 卡死：`mock_server.c` accept 改 `poll` 逾時；`ci.yml` 加 job timeout；`run_objc.sh` 加 CFNetwork 與 `-no_fixup_chains`；`build.sh` 加 CFNetwork | run 50415764202 卡 24 分鐘已取消（用戶指出） |
| 2026-12-19 | R5 GREEN：swizzle 注入 `connectionProxyDictionary`；fishhook `connect`/`getaddrinfo` → SOCKS5/HTTP CONNECT + fake-IP，`dup2` 接管 fd | CI run 50419521967 全綠（ObjC 28：config 10 + socket 10 + urlsession 8；core 40） |
| 2026-12-19 | R6 RED：`Sources/ObjC/APEntry.{h,m}` stub、`Sources/AppProxy.m` 改呼 `APEntryStart()`、`Tests/ObjC/ap_hook_util.h`（共用 helper）、`test_entry.m`（5 案例）、socket 新增 UDP 放行案例 | RED run 50421010273 斷言層失敗（entry 3 + udp 1）；中途修：C 函式誤用 `[ ]`、helper `unused` 屬性 |
| 2026-12-19 | R6 GREEN：`APEntry.m` 角色判定（`CFFIXED_USER_HOME`）、載設定、掛 hooks；`ap_getaddrinfo` 對 `SOCK_DGRAM` 放行；`APEntryInstallUI` 改弱定義（`weak_import` 在執行檔連結失敗 run 50421405395） | CI run 50421741305 全綠（ObjC 34：config 10 + entry 5 + socket 11 + urlsession 8；core 40） |
| 2026-12-19 | R7 RED→GREEN（可測層）：`Sources/ObjC/APAppList.{h,m}`（掃 `*.app/Info.plist`、去重、依名排序）、`APConfig` 加 `bypassText`/`setBypassText:`、`Tests/ObjC/test_app_list.m`（5 案例）、`test_config.m` +2 案例 | RED run 50423101700 斷言層失敗；GREEN run 50423423743 全綠（ObjC 41） |
| 2026-12-19 | R7b iOS 薄殼：`Sources/iOS/APUIEntry.m`（浮動按鈕、強定義 `APEntryInstallUI`）、`APSettingsViewController.{h,m}`（設定表單 + per-app 模式）、`APBypassEditorViewController.{h,m}`（略過清單編輯） | 修 `-Wnullability-completeness`（NS_ASSUME_NONNULL）、arm64 CGRect 符號（build.sh 加 CoreGraphics）；GREEN run 50425369414 全綠（dylib 含 UI 建置成功） |
| 2026-12-19 | R8 README + 最終代碼審視：撰寫 `README.md`（安裝、設定頁、JSON 格式、已知限制）；審視 Core/ObjC/iOS 全部檔案，發現 `ap_connect` 未檢查 socket 類型（UDP socket 會被 `dup2` 成 TCP 隧道） | af75108 run 50425833712 成功 |
| 2026-12-19 | R8 RED→GREEN（UDP 修正）：`test_hooks_socket.m` 新增 `udp_socket_connect_passes_through`（socket 12 案例）；`ap_connect` 加 `getsockopt(SO_TYPE)` 非 TCP 放行 | RED 5b368c8 run 50426064402 斷言層失敗（expected 0, got -1）；GREEN a03f91a run 50426418103 全綠（ObjC 42：app_list 5 + config 12 + entry 5 + socket 12 + urlsession 8；core 40×2） |
| 2026-12-19 | R9 RED→GREEN（用戶要求「構建到 Releases 的 actions」）：新增 `Tests/test_workflows.sh`（檢查 release.yml 含 tags/contents: write/測試/建置/gh release upload）並掛進 ci.yml core job；新增 `.github/workflows/release.yml`（push v* tag 或 workflow_dispatch 輸入 tag → 全部測試 → build.sh → `gh release view/create --generate-notes` → `upload --clobber` dylib + zip）；README 安裝改為從 Releases 下載 | RED 29226b0 run 50426984993（缺少 release.yml）；GREEN 498e109 run 50427208709；tag v0.1.0 → Release run 50427402557 成功，https://github.com/s12ryt/AppProxy-dylib/releases/tag/v0.1.0（下載驗證：AppProxy.dylib 178 KB、Mach-O cffaedfe、cputype 0x100000c arm64） |
| 2026-12-19 | R10（用戶要求「改成公開倉庫並補齊英文(主)/簡中/繁中」）：`README.md` 改為英文主檔、新增 `README.zh-TW.md`（原繁中內容）、`README.zh-CN.md`（簡中），三者頂部語言切換、開發段落補 Release 流程；`gh repo edit --visibility public --accept-visibility-change-consequences`，補英文 description 與 topics（livecontainer/ios/proxy/socks5/tweak） | d35565d；匿名 HEAD 驗證 raw README 三檔 200、releases/download AppProxy.zip 302。未加 LICENSE（待用戶決定） |
