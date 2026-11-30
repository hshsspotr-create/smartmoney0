#!/usr/bin/env bash
# بناء Android App Bundle للإصدار (ADR-000 البند 1):
#   R8 وتقليص الموارد (build.gradle.kts)، وتعتيم Dart، ورموز التصحيح خارج المستودع،
#   وtree-shaking للأيقونات، ثم فحص الـ manifest المدمج (ف4، ف5).
#
# الاستخدام (من أي مكان):
#   app/tool/build_android_release.sh
# متغيرات اختيارية:
#   HASSALATI_SYMBOLS_DIR        جذر مجلد الرموز خارج المستودع (الافتراضي ~/.hassalati/symbols)
#   HASSALATI_SIGNING_PROPERTIES ملف توقيع الإصدار خارج المستودع (TL-02). دونه يُوقّع بمفتاح debug.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_pinned_flutter
cd "$APP_DIR"

SYMBOLS="$(symbols_dir_for android)"
echo "رموز التصحيح: $SYMBOLS"

flutter build appbundle --release \
  --obfuscate --split-debug-info="$SYMBOLS" \
  --tree-shake-icons \
  "$@"

dart run tool/checks/check_android_manifest.dart
echo "AAB: $APP_DIR/build/app/outputs/bundle/release/app-release.aab"
