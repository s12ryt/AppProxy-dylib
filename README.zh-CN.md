# AppProxy.dylib — LiveContainer 逐 App 代理插件

[English](README.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md)

一个放进 LiveContainer（LC）全局 `Tweaks` 的 dylib，让 LC 内的 App 各自决定走 SOCKS5 / HTTP 代理还是直连，并在 LC 主界面提供浮动按钮设置，不需要修改 LC 本体。

## 功能

- **双层拦截**：swizzle `NSURLSessionConfiguration` 注入系统代理设置（URLSession / CFNetwork 走代理），并挂钩 `connect` / `getaddrinfo`（进程内有 ElleKit 时通过 `MSHookFunction`，LC 会为每个 tweak 加载它；否则用 fishhook；直接开 socket 的库也走代理）。
- **逐 App 模式**：每个 LC App 可设「跟随默认 / 代理 / 直连」。
- **代理协议**：`socks5://`、`socks5h://`、`http://`（HTTP CONNECT），URL 中可带账号密码：`socks5://user:pass@127.0.0.1:1080`。SOCKS5 使用 RFC 1929 账号密码验证，HTTP 使用 Basic。
- **DNS 可切换**：
  - `local`：本机解析，代理只会收到 IP。
  - `fakeip`：返回 198.18.0.0/15 假 IP，连接时反查域名交给代理端解析（避免 DNS 污染 / 泄漏）。
  - `auto`：URL 为 `socks5h://` 时远程解析，否则本机。
- **绕过列表**：精确域名 `localhost`、通配符 `*.apple.com`（匹配所有子域）、IPv4 CIDR `10.0.0.0/8`。仅在 socket 层生效（见限制）。
- **配置文件**：`AppProxy.json` 与 dylib 同目录，由设置页生成，也可手动编辑。

## 安装

1. 到 [Releases](../../releases/latest) 下载 `AppProxy.zip` 并解压，得到 `AppProxy.dylib`（iOS Safari 无法直接保存 `.dylib`，请下载 zip）。测试版可到 [Actions](../../actions) 下载最新成功 run 的 artifact `AppProxy-dylib`，或在本地运行 `gh run download -n AppProxy-dylib -R s12ryt/AppProxy-dylib`。
2. 把 `AppProxy.dylib` 放进 LC 的**全局模块文件夹顶层**：`Documents/Tweaks/`（免 JIT / 共享容器安装为 App Group 容器内的 `LiveContainer/Tweaks/`）。TweakLoader 不会递归子文件夹。
3. **用你的证书签名**：打开 LC「模块」分页，点右上角的签名按钮；或者直接启动任意一个 App 一次——LC 在每次启动 guest 前都会用你的证书重签全局模块文件夹。dylib 自带 ad-hoc 签名，iOS 的 library validation 会让 LC 自身进程加载 ad-hoc 签名的 dylib 失败，而且这种情况下 LC 不会弹出任何错误。
4. LC 设置 → 「关于」区 → 最底部的版本号连点 5 下 → 出现开发者模式 → 打开「向LiveContainer加载模块」（`LCLoadTweaksToSelf`）。这会让 LC 自身进程也加载全局模块文件夹，浮动按钮才会出现。
5. **彻底关闭 LC**（多任务界面划掉）再重新打开。右下角会出现一个蓝色圆按钮（可拖动）。打开设置页，填入代理 URL、打开「启用」，点「保存」。
6. 重新打开要代理的 App 即生效（插件在 App 启动时加载）。

## 设置页

| 项目 | 说明 |
|---|---|
| 启用 | 总开关；关闭时所有连接直接放行 |
| 代理服务器 | `socks5://user:pass@host:port` 或 `http://host:port`，省略 port 时 http 用 80、socks5 用 1080 |
| DNS 解析 | 本地 / Fake-IP / 自动 |
| 默认模式 | 未单独设置的 App 走代理还是直连 |
| 绕过列表 | 一行一条规则 |
| 单独 App | 列出 LC 内所有 App，点一下循环切换 跟随默认 → 代理 → 直连 |

保存后会在 dylib 旁生成 `AppProxy.json`：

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

`dnsMode`：`local` | `fakeip` | `auto`；`defaultMode` 与 `apps` 的值：`proxy` | `direct`（`apps` 另接受 `default`）。

## 疑难排解

**没看到浮动按钮？** 到模块文件夹里 dylib 旁边找 `AppProxy.log`——每次加载都会写一行。`loaded: v…` 开头的版本（v0.2.4 起）可直接确认设备上装的是哪一版。

- 完全没有 log 文件 → dylib 根本没被加载进 LC。常见原因：
  - 没用你的证书签名：到「模块」分页点「签名」，或者先启动任意一个 App。
  - 「向LiveContainer加载模块」没打开，或者打开后没有彻底关闭 LC。
  - 文件夹里只有一个文件且还没启动过任何 App 时，TweakLoader 会跳过全局文件夹——先启动任意一个 App 一次（同时会把 `TweakLoader.dylib` 放进文件夹）。
- log 停在 `ui: LC host process, waiting for window` / `ui: no key window yet`，没有 `floating button added` → 当时没有前台窗口；重新打开 LC，若仍不行请带 log 提 issue。
- log 里只有 `guest=1` 开头的行（开启了「使用 LC bundle ID」的 App 会显示 LC 自己的 bundle ID），始终没有 `guest=0` / `ui: LC host process` → LC 自身进程没有加载 dylib：确认「向LiveContainer加载模块」已打开，然后彻底关闭 LC（上滑杀掉）再打开。
- `env:` 行（v0.2.1 起）显示 `HOME` / `CFFIXED_USER_HOME` / `LC_HOME_PATH`：在 LC 自身三者相同；在 guest App 中 `CFFIXED_USER_HOME` 指向 guest 容器。
- LC 自身的 log 出现 `guest=1`（且 `env:` 三者相同）→ 不应发生，请带 log 提 issue。

**guest App 没走代理？** 查看 `config ...: loaded` / `missing, pass-through` 与 `hooks: ... enabled=` 几行，修改设置后重新打开 App（设置在启动时读取）。

- `config: invalid proxy URL` → scheme 或格式错误，必须是 `socks5://`、`socks5h://`、`socks://` 或 `http://[user:pass@]host[:port]`。
- 操作一下 App 再看日志：`urlsession: proxy injected` 表示 URLSession 流量已挂上代理；`socket: host:port → proxy ok` 表示一条原生 socket 连接已经通过代理转发（`failed rc=… errno=…` 表示代理拒绝或连不上）。
- `hooks: socket via ellekit`（v0.2.3 起）→ 原生 socket 已通过 ElleKit 的 `MSHookFunction` 挂钩，不受 chained fixups 影响，连 CFNetwork 自己发起的连接也会被拦截。`hooks: socket via fishhook` → 回退到 fishhook；若同一组 log 也有 `chained=1`，该 App 二进制使用 chained fixups，fishhook 无法重绑，原生 socket 会绕过代理，URLSession 流量仍会走代理。`ellekit=1`/`0` 仅表示进程内是否加载了 ElleKit。
- 零工具快速测试：把代理 URL 的密码故意填错。App 仍有网络 = 流量根本没经过代理；App 断网 = 有经过代理。

## 已知限制

- **绕过列表只对 socket 层有效**。URLSession 的系统代理设置没有 per-host 排除，走 URLSession 的请求一律经过代理。
- fishhook 只能重绑 image 内的符号引用、不支持 chained fixups，也拦不到 shared cache 内 CFNetwork 自己调用的 `connect`；进程内有 ElleKit 时改用 `MSHookFunction` 就没有这些限制，两层是为 fishhook 后备保留的。
- 只处理 IPv4 目标；IPv6 与 AF_UNIX 连接原样放行，App 若走 IPv6（AAAA）连接会绕过代理。
- “本机解析”模式下 socket 层只能看到 IP，**域名绕过规则（精确 / 通配符）只在 fake-IP 模式生效**；CIDR 规则两种模式都有效。
- 拦截后以 `dup2` 接管 fd：fd 标志（non-blocking、close-on-exec）与 TCP_NODELAY / SO_KEEPALIVE 会带到隧道，但 non-blocking connect 会返回 0 而非 `EINPROGRESS`。
- 不支持 UDP / QUIC；fake-IP 对 UDP 与 RAW 查询放行。
- 开启「使用 LC bundle ID」的 App，`mainBundle.bundleIdentifier` 会是 LC 的 ID，这些 App 共用同一组 per-app 设置。
- 配置在 App 启动时读取，修改后要重新打开 App。
- 只在 GitHub Actions 的 macOS runner 上测试过协议与拦截逻辑，iOS 真机行为未验证。

## 开发

```
Sources/Core    纯 C：URL 解析、SOCKS5 / HTTP CONNECT、Fake-IP、绕过规则
Sources/ObjC    配置模型、fishhook / swizzle 拦截、入口角色判定
Sources/iOS     浮动按钮、设置页（UIKit）
Tests/Core      核心测试 + mock SOCKS5 / HTTP proxy（Linux / macOS 可运行）
Tests/ObjC      macOS 上的端到端测试（配置、swizzle、fishhook、入口）
build.sh        编出 arm64 iOS dylib 并 ad-hoc 签名
```

每次推送 CI 会运行 `Tests/run_core.sh`（ubuntu + macos）、`Tests/run_objc.sh`、`build.sh`，并上传 `AppProxy.dylib` artifact。推送 `v*` tag（或手动运行 Release workflow）会运行全部测试、构建并发布 `AppProxy.dylib` 到 [Releases](../../releases)。

角色判定：进程有 `CFFIXED_USER_HOME` 环境变量即视为 LC guest App，挂网络拦截；没有则视为 LC 本身，只挂浮动按钮。

## 许可证

`Sources/ObjC/fishhook.{c,h}` 来自 [facebook/fishhook](https://github.com/facebook/fishhook)，BSD 许可证。
