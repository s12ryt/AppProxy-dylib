#!/usr/bin/env bash
# build.sh — 建置 iOS arm64 的 AppProxy.dylib（需 macOS + Xcode）
# 流程：1) 編譯第三方 fishhook.c（不套 -Werror）  2) 編譯其餘來源並連結  3) ad-hoc 簽名
set -euo pipefail
cd "$(dirname "$0")/.."
shopt -s nullglob
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
mkdir -p build
FLAGS=(-arch arm64 -mios-version-min=15.0 -isysroot "$SDK" -I Sources/Core -I Sources/ObjC)
xcrun clang -c "${FLAGS[@]}" -o build/fishhook.o Sources/ObjC/fishhook.c
xcrun clang -dynamiclib "${FLAGS[@]}" -fobjc-arc -fvisibility=hidden -Wall -Wextra -Werror \
    Sources/Core/*.c Sources/ObjC/*.c Sources/ObjC/*.m Sources/iOS/*.m Sources/AppProxy.m \
    build/fishhook.o \
    -framework Foundation -framework UIKit -o build/AppProxy.dylib
codesign -s - build/AppProxy.dylib
echo "built build/AppProxy.dylib"
