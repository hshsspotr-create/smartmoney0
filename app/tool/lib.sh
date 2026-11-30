# دوال مشتركة لسكربتات البناء والقياس. تُستورد بـ `source`.
# shellcheck shell=bash

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$(cd "$APP_DIR/.." && pwd)"
TOOL_DIR="$APP_DIR/tool"

die() { echo "خطأ: $*" >&2; exit 1; }

# يتحقق أن Flutter الجاري هو المثبّت في .flutter-version (ADR-000 البند 1).
require_pinned_flutter() {
  command -v flutter >/dev/null || die "flutter غير موجود في PATH"
  local pinned running
  pinned="$(tr -d '[:space:]' < "$APP_DIR/.flutter-version")"
  running="$(flutter --version --machine 2>/dev/null | sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p' | head -1)"
  [[ "$running" == "$pinned" ]] || die "Flutter الجاري ($running) لا يطابق .flutter-version ($pinned)"
  FLUTTER_ROOT="$(cd "$(dirname "$(command -v flutter)")/.." && pwd)"
  export FLUTTER_ROOT
}

# يعطّل telemetry أداتي Flutter وDart (docs/security/dependencies.md 4.1). لا يمس التطبيق.
disable_tool_analytics() {
  flutter --disable-analytics >/dev/null 2>&1 || true
  dart --disable-analytics >/dev/null 2>&1 || true
}

# يرفض أي مسار داخل المستودع. يُحسب المسار المطلق **قبل** إنشاء أي مجلد (ت5).
assert_outside_repo() {
  local path="$1" abs repo
  case "$path" in
    /*) abs="$path" ;;
    *) abs="$PWD/$path" ;;
  esac
  # توحيد . و.. دون إنشاء شيء.
  abs="$(python3 -I -c 'import os,sys; print(os.path.normpath(sys.argv[1]))' "$abs")"
  repo="$(cd "$REPO_DIR" && pwd -P)"
  case "$abs/" in
    "$repo/"*|"$REPO_DIR/"*) die "المسار $abs داخل المستودع" ;;
  esac
  # إن وُجد جزء منه فعلاً، نتحقق من مساره الحقيقي أيضاً (روابط رمزية).
  local existing="$abs"
  while [[ ! -e "$existing" ]]; do existing="$(dirname "$existing")"; done
  case "$(cd "$existing" && pwd -P)/" in
    "$repo/"*) die "المسار $abs يؤدي إلى داخل المستودع" ;;
  esac
}

# مجلد رموز التصحيح (--split-debug-info) ونسخة mapping.txt، خارج المستودع.
# الافتراضي: $HOME/.hassalati/symbols/<version>/<platform>
symbols_dir_for() {
  local platform="$1" version dir
  version="$(sed -n 's/^version: *//p' "$APP_DIR/pubspec.yaml")"
  dir="${HASSALATI_SYMBOLS_DIR:-$HOME/.hassalati/symbols}/$version/$platform"
  assert_outside_repo "$dir"
  mkdir -p "$dir"
  (cd "$dir" && pwd -P)
}

# ينسخ mapping.txt الخاص بـ R8 إلى مجلد الرموز الخارجي (ت5)، لأنه يلزم لفك التعتيم.
copy_r8_mapping() {
  local app="$1" dest="$2" mapping
  mapping="$app/build/app/outputs/mapping/release/mapping.txt"
  if [[ -f "$mapping" ]]; then
    cp "$mapping" "$dest/r8-mapping.txt"
    echo "R8 mapping: $dest/r8-mapping.txt"
  else
    echo "تحذير: لم يُعثر على $mapping" >&2
  fi
}

# يشغّل أداة الفحوص (حزمة app/tool) على مجلد تطبيق.
run_tool() {
  local script="$1"; shift
  (cd "$TOOL_DIR" && flutter pub get --enforce-lockfile >/dev/null && dart run "bin/$script.dart" "$@")
}
