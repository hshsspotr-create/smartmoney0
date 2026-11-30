#!/usr/bin/env bash
# اختبار .github/scripts/changed-paths.sh (ج2): الفحوص الإلزامية تنجح دائماً، وتشغّل العمل فقط عند الحاجة.
set -euo pipefail
script="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/.github/scripts/changed-paths.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
cd "$tmp" && git init -q && git config user.email t@example.invalid && git config user.name t && git config commit.gpgsign false
c() { mkdir -p "$(dirname "$1")"; echo "$RANDOM" >> "$1"; git add -- "$1"; git commit -qm "$1"; git rev-parse HEAD; }
base=$(c README.md); git branch -q base
app=$(c app/lib/main.dart)
docs=$(c docs/x.md)
git checkout -q -b side base; side=$(c backend/src/a.ts)
APP='^(app/|parent-dashboard/|\.github/workflows/app\.yml$)'
BE='^(backend/|\.github/workflows/backend\.yml$)'
pass=0; fail=0
t() { # t <expected> <regex> KEY=VAL...
  local want="$1" rx="$2"; shift 2
  local got; : > "$tmp/out"
  env -i PATH="$PATH" GITHUB_OUTPUT="$tmp/out" "$@" "$script" "$rx" 2>/dev/null
  got=$(cat "$tmp/out")
  if [ "$got" = "relevant=$want" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: want $want got '$got' for $* /$rx/"; fi
}
t true  "$APP" EVENT_NAME=pull_request BASE_SHA="$base" HEAD_SHA="$app"
t false "$BE"  EVENT_NAME=pull_request BASE_SHA="$base" HEAD_SHA="$app"
t false "$APP" EVENT_NAME=pull_request BASE_SHA="$app"  HEAD_SHA="$docs"
# نقطة التفرع: الأساس تقدّم بتعديل app/، والطلب يمس backend/ فقط
t false "$APP" EVENT_NAME=pull_request BASE_SHA="$docs" HEAD_SHA="$side"
t true  "$BE"  EVENT_NAME=pull_request BASE_SHA="$docs" HEAD_SHA="$side"
t true  "$APP" EVENT_NAME=push BEFORE_SHA="$base" AFTER_SHA="$docs"
t false "$APP" EVENT_NAME=push BEFORE_SHA="$app"  AFTER_SHA="$docs"
t true  "$APP" EVENT_NAME=push BEFORE_SHA=0000000000000000000000000000000000000000 AFTER_SHA="$docs"
t true  "$APP" EVENT_NAME=push BEFORE_SHA=1111111111111111111111111111111111111111 AFTER_SHA="$docs"
t true  "$APP" EVENT_NAME=schedule
t true  "$APP" EVENT_NAME=workflow_dispatch
t true  "$APP" EVENT_NAME=pull_request
echo "test-changed-paths: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ]
