# AppProxy.dylib — per-app proxy tweak for LiveContainer

[English](README.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md)

A single dylib you drop into LiveContainer's (LC) global `Tweaks` folder. Each app inside LC can decide on its own whether to go through a SOCKS5 / HTTP proxy or connect directly, and a floating button on the LC main screen opens the settings. No modification to LC itself is needed.

## Features

- **Two-layer interception**: swizzles `NSURLSessionConfiguration` to inject system proxy settings (URLSession / CFNetwork traffic goes through the proxy) and hooks `connect` / `getaddrinfo` through ElleKit's `MSHookFunction` when ElleKit is loaded (LC loads it for every tweak), falling back to fishhook otherwise — so libraries that open raw sockets go through the proxy too.
- **Per-app mode**: every LC app can be set to *Follow default / Proxy / Direct*.
- **Proxy protocols**: `socks5://`, `socks5h://`, `socks://` (alias of socks5), `http://` (HTTP CONNECT); credentials can be embedded in the URL: `socks5://user:pass@127.0.0.1:1080`, or as base64(user:pass) in the share-link style used by proxy providers: `socks://base64(user:pass)@host:port`. SOCKS5 uses RFC 1929 username/password auth, HTTP uses Basic.
- **Switchable DNS**:
  - `local`: resolve on device; the proxy only ever receives IPs.
  - `fakeip`: hands out fake IPs from 198.18.0.0/15 and looks the domain back up at connect time, so the proxy side does the resolving (avoids DNS pollution / leaks).
  - `auto`: remote resolution when the URL is `socks5h://`, otherwise local.
- **Bypass list**: exact domain `localhost`, wildcard `*.apple.com` (matches all subdomains), IPv4 CIDR `10.0.0.0/8`. Socket layer only (see Limitations).
- **Config file**: `AppProxy.json` lives next to the dylib, written by the settings screen, and can also be edited by hand.

## Install

1. Download `AppProxy.zip` from [Releases](../../releases/latest) and unzip it to get `AppProxy.dylib` (iOS Safari cannot save a `.dylib` directly, so use the zip). For test builds, grab the `AppProxy-dylib` artifact of the latest successful run under [Actions](../../actions), or locally: `gh run download -n AppProxy-dylib -R s12ryt/AppProxy-dylib`.
2. Copy `AppProxy.dylib` into LC's global tweaks folder **at the top level**: `Documents/Tweaks/` (`LiveContainer/Tweaks/` inside the app group container for JIT-less / shared-container installs). TweakLoader does not recurse into subfolders.
3. **Sign it with your certificate**: open the LC "Tweaks" tab and tap the sign button (top right), or simply launch any app once — LC re-signs the global tweaks folder with your certificate before every guest launch. The dylib ships ad-hoc signed; iOS library validation rejects an ad-hoc signed dylib when LC loads it into its own process, and LC shows no error in that case.
4. LC Settings → "About Me" section → tap the version text at the very bottom 5 times → Developer Mode appears → turn on "Load Tweaks to LiveContainer Itself" (`LCLoadTweaksToSelf`). This makes LC's own process load the global tweaks folder as well, which is what makes the floating button appear.
5. **Fully quit LC** (swipe it away in the app switcher) and relaunch it. A blue round button appears at the bottom-right (draggable). Open it, fill in the proxy URL, turn on "Enabled", tap "Save".
6. Relaunch the app you want to proxy — the tweak is loaded at app launch.

## Settings screen

| Item | Description |
|---|---|
| Enabled | Master switch; when off, every connection is passed through untouched |
| Proxy server | `socks5://user:pass@host:port` or `http://host:port`; the port defaults to 80 for http and 1080 for socks5 |
| DNS resolution | Local / Fake-IP / Auto |
| Default mode | Proxy or Direct for apps without an individual setting |
| Bypass list | One rule per line |
| Apps | Lists every app in LC; tap to cycle Follow default → Proxy → Direct |

Saving writes `AppProxy.json` next to the dylib:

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

`dnsMode`: `local` | `fakeip` | `auto`; `defaultMode` and `apps` values: `proxy` | `direct` (`apps` also accepts `default`).

## Troubleshooting

**No floating button?** Look for `AppProxy.log` next to the dylib in the tweaks folder — every load writes a line there. The `loaded: v…` line (v0.2.4+) shows which build is installed.

- No log file at all → the dylib was never loaded into LC. Usual causes:
  - Not signed with your certificate: tap Sign in the "Tweaks" tab, or launch any app once.
  - "Load Tweaks to LiveContainer Itself" is off, or LC was not fully quit after turning it on.
  - TweakLoader skips the global folder while it contains a single item and no app has been launched yet — launching any app once also drops `TweakLoader.dylib` into the folder.
- Log ends with `ui: LC host process, waiting for window` / `ui: no key window yet` but never `floating button added` → LC had no foreground window; relaunch LC, and if it still does not show up, open an issue with the log.
- Only `guest=1` lines (an app launched with "Use LC bundle ID" reports LC's own bundle ID) and never `guest=0` / `ui: LC host process` → LC's own process did not load the dylib: check that "Load Tweaks to LiveContainer Itself" is on, then fully quit LC (swipe away) and reopen it.
- The `env:` line (v0.2.1+) shows `HOME` / `CFFIXED_USER_HOME` / `LC_HOME_PATH`: all three are equal inside LC itself; in a guest app `CFFIXED_USER_HOME` points to the guest container.
- `guest=1` inside LC itself (all `env:` values equal) → unexpected; please open an issue with the log.

**Guest app not proxied?** Check the `config ...: loaded` / `missing, pass-through` and `hooks: ... enabled=` lines, then relaunch the app (settings are read at launch).

- `config: invalid proxy URL` → wrong scheme or format; it must be `socks5://`, `socks5h://`, `socks://` or `http://[user:pass@]host[:port]`.
- Use the app, then read the log: `urlsession: proxy injected` means URLSession-based traffic was handed the proxy; `socket: host:port → proxy ok` means a raw-socket connection was relayed through the proxy (`failed rc=… errno=…` means the proxy refused or was unreachable).
- `hooks: socket via ellekit` (v0.2.3+) → raw sockets are hooked through ElleKit's `MSHookFunction`, which ignores chained fixups and also catches connections CFNetwork makes itself. `hooks: socket via fishhook` → fell back to fishhook; if that line group also shows `chained=1`, the app's binary uses chained fixups, which fishhook cannot rebind, so its raw sockets bypass the proxy while URLSession-based traffic still goes through it. `ellekit=1`/`0` only reports whether ElleKit is loaded in the process.
- Quick test without any tool: enter a wrong password in the proxy URL. If the app still has network access, its traffic is not going through the proxy; if it loses connectivity, it is.

## Known limitations

- **The bypass list only applies to the socket layer.** The system proxy settings used by URLSession have no per-host exclusion, so every URLSession request goes through the proxy.
- fishhook can only rebind symbol references inside loaded images, does not support chained fixups, and cannot catch `connect` calls that CFNetwork in the shared cache makes internally. When ElleKit is present the hook goes through `MSHookFunction` instead and none of this applies; the two layers are kept for the fishhook fallback.
- Only IPv4 targets are handled; IPv6 and AF_UNIX connections are passed through untouched, so an app that connects over IPv6 (AAAA) bypasses the proxy.
- In "local" DNS mode the socket layer only ever sees IP addresses, so **domain bypass rules (exact / wildcard) only take effect in fake-IP mode**; CIDR rules work in both modes.
- After interception the fd is taken over with `dup2`: fd flags (non-blocking, close-on-exec) and TCP_NODELAY / SO_KEEPALIVE carry over to the tunnel, but a non-blocking connect returns 0 instead of `EINPROGRESS`.
- UDP / QUIC are not supported; fake-IP is skipped for UDP and raw lookups.
- Apps with "Use LC bundle ID" enabled report LC's bundle ID as `mainBundle.bundleIdentifier`, so they all share the same per-app setting.
- Settings are read at app launch; relaunch the app after changing them.
- Protocol and interception logic have only been tested on GitHub Actions macOS runners; real-device iOS behaviour is unverified.

## Development

```
Sources/Core    Pure C: URL parsing, SOCKS5 / HTTP CONNECT, Fake-IP, bypass rules
Sources/ObjC    Config model, fishhook / swizzle interception, entry role detection
Sources/iOS     Floating button, settings screen (UIKit)
Tests/Core      Core tests + mock SOCKS5 / HTTP proxy (run on Linux / macOS)
Tests/ObjC      End-to-end tests on macOS (config, swizzle, fishhook, entry)
build.sh        Builds the arm64 iOS dylib and ad-hoc signs it
```

Every push runs `Tests/run_core.sh` (ubuntu + macos), `Tests/run_objc.sh` and `build.sh` on CI, and uploads `AppProxy.dylib` as an artifact. Pushing a `v*` tag (or running the Release workflow manually) runs the full test suite, builds, and publishes `AppProxy.dylib` to [Releases](../../releases).

Role detection: a process with the `CFFIXED_USER_HOME` environment variable is treated as an LC guest app and gets network interception; otherwise it is LC itself and only gets the floating button.

## License

`Sources/ObjC/fishhook.{c,h}` comes from [facebook/fishhook](https://github.com/facebook/fishhook), BSD license.
