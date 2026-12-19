#!/usr/bin/env bash
# run_objc.sh — 在 macOS 編譯並執行 ObjC 測試（Tests/ObjC/test_*.m）
# 每個測試編成獨立執行檔：測試 + Sources/Core/*.c + Sources/ObjC/* + mock_server.c
# 連結時關閉 chained fixups，讓測試執行檔自身的 connect / getaddrinfo 可被 fishhook rebind
set -euo pipefail
cd "$(dirname "$0")/.."
shopt -s nullglob
tests=(Tests/ObjC/test_*.m)
[ ${#tests[@]} -eq 0 ] && { echo "no objc tests"; exit 0; }
srcs=(Sources/Core/*.c Sources/ObjC/*.c Sources/ObjC/*.m)
mkdir -p build/tests
status=0
for t in "${tests[@]}"; do
    name=$(basename "$t" .m)
    out="build/tests/$name"
    if xcrun clang -fobjc-arc -Wall -Wextra -Werror -pthread \
        -I Sources/Core -I Sources/ObjC -I Tests -I Tests/Core -framework Foundation -framework CFNetwork \
        -Wl,-no_fixup_chains \
        -o "$out" "$t" "${srcs[@]}" Tests/Core/mock_server.c; then
        "./$out" || status=1
    else
        echo "BUILD FAIL $t"
        status=1
    fi
done
exit $status
