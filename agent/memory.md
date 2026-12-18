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
