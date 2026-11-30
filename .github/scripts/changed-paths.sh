#!/usr/bin/env bash
# يحدد هل يمس الحدث الحالي مسارات معيّنة، ليُشغَّل العمل الثقيل داخل مهمة إلزامية تنجح دائماً
# (ج2 في docs/reviews/2026-11-30-foundation-rereview.md). بديل عن paths: على مستوى الـ workflow،
# الذي يترك الفحص الإلزامي «Expected» إلى الأبد في الطلبات التي لا تمس المسارات.
#
# الاستخدام: changed-paths.sh <ERE>   ويكتب relevant=true|false إلى $GITHUB_OUTPUT (أو stdout إن لم يُضبط).
# المتغيرات: EVENT_NAME، وBASE_SHA وHEAD_SHA (pull_request)، وBEFORE_SHA وAFTER_SHA (push).
# أي حالة غير مؤكدة (حدث آخر، أو التزام غير موجود، أو دفع أول) تعطي true: الخطأ في اتجاه التشغيل.
set -euo pipefail
regex="${1:?usage: changed-paths.sh <extended-regex>}"
emit() {
  if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "relevant=$1" >> "$GITHUB_OUTPUT"; else echo "relevant=$1"; fi
  echo "changed-paths: relevant=$1 ($2)" >&2; exit 0; }

case "${EVENT_NAME:-}" in
  pull_request) from="${BASE_SHA:-}"; to="${HEAD_SHA:-}" ;;
  push)         from="${BEFORE_SHA:-}"; to="${AFTER_SHA:-}" ;;
  *)            emit true "event ${EVENT_NAME:-unknown}: always run" ;;
esac

zero="0000000000000000000000000000000000000000"
if [ -z "$from" ] || [ -z "$to" ] || [ "$from" = "$zero" ] \
   || ! git cat-file -e "${from}^{commit}" 2>/dev/null || ! git cat-file -e "${to}^{commit}" 2>/dev/null; then
  emit true "range unknown: always run"
fi

# في طلب الدمج نقارن بنقطة التفرع (ثلاث نقاط) مثل ما يعرضه GitHub. وفي الدفع نقارن الطرفين مباشرة.
if [ "$EVENT_NAME" = "pull_request" ]; then range="${from}...${to}"; else range="${from}..${to}"; fi

# لا grep -q في أنبوب مع pipefail: يخرج مبكراً فيتلقى git إشارة SIGPIPE ويفشل الأنبوب.
# --no-renames: إعادة التسمية تظهر حذفاً للمسار القديم وإضافة للجديد، فيُرى الاثنان (ج3 في المراجعة الثالثة).
# دونه يعرض git المسار الجديد وحده، فنقل ملف من app/tool/ إلى docs/ كان يعطي relevant=false.
matches="$(git -c core.quotePath=false -c diff.renames=false diff --no-renames --name-only -z "$range" | { grep -zE -- "$regex" || true; } | tr '\0' '\n')"
if [ -n "$matches" ]; then
  emit true "changes match $regex"
fi
emit false "no changes match $regex"
