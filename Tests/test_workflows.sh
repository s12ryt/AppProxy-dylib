#!/bin/bash
# test_workflows.sh — GitHub Actions workflow 靜態檢查
# 案例：release.yml 存在且含 tag 觸發、寫入權限、測試、建置、上傳到 Release
set -euo pipefail
cd "$(dirname "$0")/.."
fail=0
need() { grep -q -- "$2" "$1" || { echo "FAIL $1 缺少 $2"; fail=1; }; }
f=.github/workflows/release.yml
if [ -f "$f" ]; then
    need "$f" "tags:"
    need "$f" "contents: write"
    need "$f" "run_objc.sh"
    need "$f" "build.sh"
    need "$f" "gh release upload"
    [ "$fail" -eq 0 ] && echo "ok   release workflow"
else
    echo "FAIL 缺少 $f"; fail=1
fi
if [ "$fail" -eq 0 ]; then echo "1 test, 0 failed"; else echo "1 test, 1 failed"; fi
exit "$fail"
