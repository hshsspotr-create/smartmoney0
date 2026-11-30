#!/usr/bin/env bash
# خطوات CI لتطبيق الطفل (FE-01). يُستدعى من سير عمل CI الذي يملكه tech-lead
# (خارج app/). كل خطوة تُفشل البناء عند أي خطأ.
#
#   app/tool/ci.sh            # الفحوص والتحليل والاختبارات
#   app/tool/ci.sh --android  # إضافة بناء release وفحص الـ manifest المدمج (يحتاج Android SDK)
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_pinned_flutter
cd "$APP_DIR"

echo "== pub get"
(cd packages/core && flutter pub get)
flutter pub get --enforce-lockfile

echo "== الترجمة المولّدة مطابقة لملفات ARB"
before="$(cd packages/core && find lib/l10n/generated -type f -exec sha256sum {} + | sort)"
(cd packages/core && flutter gen-l10n)
after="$(cd packages/core && find lib/l10n/generated -type f -exec sha256sum {} + | sort)"
[[ "$before" == "$after" ]] || die "ملفات الترجمة المولّدة قديمة: شغّل flutter gen-l10n في packages/core"

echo "== التنسيق"
dart format --output=none --set-exit-if-changed lib test tool packages/core/lib

echo "== الفحوص المعمارية (الضيف، استعادة الحالة، قائمة المنع، إصدار Flutter، إعداد المنصتين)"
dart run tool/checks/check_architecture.dart

echo "== التحليل"
flutter analyze
(cd packages/core && flutter analyze)

echo "== الاختبارات"
flutter test
(cd packages/core && if [[ -d test ]]; then flutter test; fi)

if [[ "${1:-}" == "--android" ]]; then
  echo "== بناء Android release وفحص الـ manifest المدمج"
  "$APP_DIR/tool/build_android_release.sh"
fi
echo "CI: OK"
