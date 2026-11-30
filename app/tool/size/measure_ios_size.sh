#!/usr/bin/env bash
# قياس حجم تنزيل iOS من App Thinning Size Report (ADR-001 س1). **macOS مع Xcode فقط.**
#
# الجهاز المرجعي: أقدم جهاز iOS 15 (iPhone SE الأول = iPhone8,4، أو iPhone 6s = iPhone8,1).
# المتطلبات: Xcode، وحساب مطوّر يملك HASSALATI_IOS_TEAM_ID (لا يُحفظ في المستودع).
#
# الاستخدام:
#   HASSALATI_IOS_TEAM_ID=XXXXXXXXXX app/tool/size/measure_ios_size.sh [--no-sample-assets]
set -euo pipefail
source "$(dirname "$0")/../lib.sh"
[[ "$(uname)" == Darwin ]] || die "قياس iOS يحتاج macOS وXcode"
require_pinned_flutter
[[ "${HASSALATI_IOS_TEAM_ID:-}" =~ ^[A-Z0-9]{10}$ ]] || die "HASSALATI_IOS_TEAM_ID يجب أن يكون 10 أحرف كبيرة أو أرقام (ت6)"
disable_tool_analytics
case "${1:-}" in
  ""|--no-sample-assets) ;;
  *) die "وسيط غير معروف: $1" ;;
esac

WORK="$(mktemp -d "${TMPDIR:-/tmp}/hassalati-ios-size-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
PROBE_APP="$("$(dirname "$0")/make_probe_copy.sh" "$WORK/src" "${1:-}" | tail -1)"
SYMBOLS="$(symbols_dir_for ios-size-probe)"
sed "s/__TEAM_ID__/$HASSALATI_IOS_TEAM_ID/" "$(dirname "$0")/ExportOptions-size.plist.template" > "$WORK/ExportOptions.plist"

(cd "$PROBE_APP" && flutter pub get --enforce-lockfile >/dev/null && \
  flutter build ipa --release --obfuscate --split-debug-info="$SYMBOLS" \
    --export-options-plist="$WORK/ExportOptions.plist")

REPORT="$(find "$PROBE_APP/build/ios/ipa" -name 'App Thinning Size Report.txt' | head -1)"
[[ -f "$REPORT" ]] || die "لم يُنتج Xcode تقرير App Thinning"
mkdir -p "$APP_DIR/build/size"
cp "$REPORT" "$APP_DIR/build/size/ios-app-thinning-size-report.txt"
echo "== الجهاز المرجعي (iPhone8,4 / iPhone8,1) =="
grep -A3 -E 'iPhone8,(4|1)' "$REPORT" || true
echo "التقرير الكامل: $APP_DIR/build/size/ios-app-thinning-size-report.txt"
