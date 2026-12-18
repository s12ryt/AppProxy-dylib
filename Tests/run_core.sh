#!/usr/bin/env bash
# run_core.sh — 編譯並執行所有核心 C 測試（Linux / macOS 皆可）
# 用法：bash Tests/run_core.sh [編譯器]   例：bash Tests/run_core.sh clang
# 每個 Tests/Core/test_*.c 編成獨立執行檔：測試 + Sources/Core/*.c + mock_server.c
set -euo pipefail
cd "$(dirname "$0")/.."
CC="${1:-${CC:-cc}}"
CFLAGS=(-std=gnu11 -Wall -Wextra -Werror -pthread -I Sources/Core -I Tests)
shopt -s nullglob
srcs=(Sources/Core/*.c)
tests=(Tests/Core/test_*.c)
[ ${#tests[@]} -eq 0 ] && { echo "no core tests"; exit 0; }
mkdir -p build/tests
status=0
for t in "${tests[@]}"; do
    name=$(basename "$t" .c)
    out="build/tests/$name"
    if "$CC" "${CFLAGS[@]}" -o "$out" "$t" "${srcs[@]}" Tests/Core/mock_server.c; then
        "./$out" || status=1
    else
        echo "BUILD FAIL $t"
        status=1
    fi
done
exit $status
