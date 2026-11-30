#!/usr/bin/env bash
# بناء Android App Bundle للإصدار (ADR-000 البند 1):
#   R8 وتقليص الموارد (build.gradle.kts)، وتعتيم Dart، ورموز التصحيح وmapping.txt
#   خارج المستودع، وtree-shaking للأيقونات، ثم فحص الـ manifest المدمج (ف4، ف5).
#
# الاستخدام:
#   HASSALATI_SIGNING_PROPERTIES=/path/outside/repo/signing.properties app/tool/build_android_release.sh
# متغيرات:
#   HASSALATI_SIGNING_PROPERTIES  **مطلوب**: ملف توقيع الإصدار خارج المستودع (TL-02).
#   HASSALATI_SYMBOLS_DIR         جذر مجلد الرموز خارج المستودع (الافتراضي ~/.hassalati/symbols).
#   HASSALATI_ALLOW_DEBUG_SIGNING=1  للتحقق والقياس فقط (يضبطه ci.sh وسكربتا القياس). الناتج لا يُوزّع.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_pinned_flutter
disable_tool_analytics
cd "$APP_DIR"

if [[ -z "${HASSALATI_SIGNING_PROPERTIES:-}" ]]; then
  [[ "${HASSALATI_ALLOW_DEBUG_SIGNING:-}" == 1 ]] || die \
    "HASSALATI_SIGNING_PROPERTIES غير مضبوط. بناء الإصدار لا يُوقَّع بمفتاح debug (م3)."
  echo "تحذير: بناء release موقّع بمفتاح DEBUG للتحقق أو القياس فقط. لا يُرفع ولا يُوزّع." >&2
else
  assert_outside_repo "$HASSALATI_SIGNING_PROPERTIES"
fi

SYMBOLS="$(symbols_dir_for android)"
echo "رموز التصحيح: $SYMBOLS"

flutter pub get --enforce-lockfile
flutter build appbundle --release \
  --obfuscate --split-debug-info="$SYMBOLS" \
  --tree-shake-icons \
  "$@"
copy_r8_mapping "$APP_DIR" "$SYMBOLS"

run_tool check_android_manifest "$APP_DIR"
echo "AAB: $APP_DIR/build/app/outputs/bundle/release/app-release.aab"
