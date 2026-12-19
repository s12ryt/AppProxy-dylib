#!/usr/bin/env bash
# build.sh — 建置 iOS arm64 的 AppProxy.dylib（需 macOS + Xcode）
# 流程：1) Sources/ObjC/*.c 先編成物件檔（第三方碼，不套 -Werror）  2) 編譯其餘來源並連結  3) ad-hoc 簽名
set -euo pipefail
cd "$(dirname "$0")"
shopt -s nullglob
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
mkdir -p build
FLAGS=(-arch arm64 -mios-version-min=15.0 -isysroot "$SDK" -I Sources/Core -I Sources/ObjC)
VERSION=$(git describe --tags --always 2>/dev/null || echo dev) # 寫入 log 與設定頁，便於確認裝置上的版本
objs=()
for c in Sources/ObjC/*.c; do
    o="build/$(basename "$c" .c).o"
    objs+=("$o")
    xcrun clang -c "${FLAGS[@]}" -o "$o" "$c"
done
xcrun clang -dynamiclib "${FLAGS[@]}" -DAP_VERSION="\"$VERSION\"" -fobjc-arc -fvisibility=hidden -Wall -Wextra -Werror \
    Sources/Core/*.c Sources/ObjC/*.m Sources/iOS/*.m Sources/AppProxy.m \
    "${objs[@]}" \
    -framework Foundation -framework CFNetwork -framework UIKit -framework CoreGraphics -o build/AppProxy.dylib
codesign -s - build/AppProxy.dylib
echo "built build/AppProxy.dylib"
