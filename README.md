# AppProxy-dylib

給 [LiveContainer](https://github.com/LiveContainer/LiveContainer) 用的 per-app 代理 tweak：一個 `AppProxy.dylib`，載入 LC 全域 `Tweaks` 資料夾後，可為每個 guest app 個別設定走 SOCKS5 / HTTP CONNECT 代理（支援帳密、本地或 fake-IP 遠端 DNS、略過規則），並在 LC 主頁面提供浮動按鈕設定 UI。

> 建置中，使用說明將於功能完成後補上。需求與架構見 `agent/question.md`。
