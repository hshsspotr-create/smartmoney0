# دوال مشتركة لسكربتات البناء والقياس. تُستورد بـ `source`.
# shellcheck shell=bash

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$(cd "$APP_DIR/.." && pwd)"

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

# مجلد رموز التصحيح (--split-debug-info) يجب أن يكون خارج المستودع.
# الافتراضي: $HOME/.hassalati/symbols/<version>/<platform>
symbols_dir_for() {
  local platform="$1" version dir
  version="$(sed -n 's/^version: *//p' "$APP_DIR/pubspec.yaml")"
  dir="${HASSALATI_SYMBOLS_DIR:-$HOME/.hassalati/symbols}/$version/$platform"
  mkdir -p "$dir"
  dir="$(cd "$dir" && pwd -P)"
  case "$dir/" in
    "$(cd "$REPO_DIR" && pwd -P)/"*) die "مجلد الرموز $dir داخل المستودع. اضبط HASSALATI_SYMBOLS_DIR خارجه." ;;
  esac
  echo "$dir"
}
