#!/usr/bin/env bash
# خطوات CI لتطبيق الطفل (FE-01). يستدعيه .github/workflows/app.yml (يملكه tech-lead):
#
#   app/tool/ci.sh            # الفحوص والتحليل والاختبارات
#   app/tool/ci.sh --android  # ومعه بناء AAB للتحقق وفحص الـ manifest المدمج (يحتاج Android SDK)
#
# بناء --android للتحقق فقط: يُوقَّع بمفتاح debug (HASSALATI_ALLOW_DEBUG_SIGNING=1)
# ولا يُرفع ولا يُوزّع. بناء الإصدار الموقّع في بيئة release منفصلة (TL-02).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_pinned_flutter
disable_tool_analytics
cd "$APP_DIR"

case "${1:-}" in
  ""|--android) ;;
  *) die "وسيط غير معروف: $1" ;;
esac

echo "== pub get (القفل ملزم)"
flutter pub get --enforce-lockfile
(cd packages/core && flutter pub get --enforce-lockfile)   # قفل core ملتزم ويطابق قفل app (يفحصه check_architecture)
(cd tool && flutter pub get --enforce-lockfile)

echo "== الترجمة المولّدة مطابقة لملفات ARB"
before="$(cd packages/core && find lib/l10n/generated -type f -exec sha256sum {} + | sort)"
(cd packages/core && flutter gen-l10n)
after="$(cd packages/core && find lib/l10n/generated -type f -exec sha256sum {} + | sort)"
[[ "$before" == "$after" ]] || die "ملفات الترجمة المولّدة قديمة: شغّل flutter gen-l10n في packages/core"

echo "== التنسيق"
dart format --output=none --set-exit-if-changed lib test packages/core/lib tool/lib tool/bin tool/test

echo "== الفحوص المعمارية (الضيف، والـ URI، واستعادة الحالة، وقائمة المنع، وإصدار Flutter، والمنصتان)"
run_tool check_architecture "$APP_DIR"

echo "== التحليل"
flutter analyze
(cd packages/core && flutter analyze)
(cd tool && flutter analyze)

echo "== الاختبارات"
flutter test
(cd packages/core && if [[ -d test ]]; then flutter test; fi)
(cd tool && flutter test)

if [[ "${1:-}" == "--android" ]]; then
  echo "== بناء Android release للتحقق (توقيع debug) وفحص الـ manifest المدمج"
  HASSALATI_ALLOW_DEBUG_SIGNING=1 "$TOOL_DIR/build_android_release.sh"
fi
echo "CI: OK"
