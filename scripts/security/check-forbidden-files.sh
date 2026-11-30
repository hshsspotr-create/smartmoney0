#!/usr/bin/env bash
# يرفض ملفات المفاتيح والإعدادات السرية بالاسم أو الامتداد (gitleaks لا يفحص الملفات الثنائية بالاسم).
# الاستخدام:
#   check-forbidden-files.sh --staged        الملفات المضافة إلى الفهرس (pre-commit)
#   check-forbidden-files.sh --tracked       كل الملفات المتتبعة حالياً (CI)
#   check-forbidden-files.sh --history       كل ملف ظهر في أي التزام على أي فرع (الفحص الأسبوعي)
# السياسة: docs/security/secrets-policy.md
# الاختبار: scripts/security/test-check-forbidden-files.sh
#
# الأسماء تُقرأ مفصولة بـ NUL ومع core.quotePath=false، فلا يحيطها git بعلامات اقتباس
# (الأسماء العربية أو التي فيها " أو tab أو سطر جديد). والمطابقة غير حساسة لحالة الأحرف.
set -euo pipefail

# يجب أن يغطي على الأقل كل قسم الأسرار في .gitignore.
# [[:space:].]*$: مسافات أو نقاط زائدة في آخر الاسم لا تُخفي الامتداد (`x.jks `، ت5 في المراجعة الثانية).
# ولواحق النسخ الاحتياطية بعد الامتداد (.bak و.orig و.old و.tmp و~ و.1 ونحوها) لا تُخفيه أيضاً (ت9 في المراجعة الثالثة).
# اللواحق قائمة محددة لا «أي لاحقة»، حتى لا يُرفض ملف مشروع مثل notes.jks.md.
FORBIDDEN_REGEX='(^|/)secrets/|(^|/)(\.env(\.[^/]*)?|[^/]*\.env|key\.properties|google-services\.json|googleservice-info\.plist|credentials\.json|[^/]*service[-_]account[^/]*\.json|id_rsa|id_ed25519|id_ecdsa|[^/]*\.tfstate(\.[^/]*)?)((\.(bak|backup|orig|old|tmp|temp|save|sav|swp|copy|prev|[0-9]+))|~[0-9]*)*[[:space:].]*$|\.(jks|keystore|p12|pfx|p8|pem|key|mobileprovision|provisionprofile)((\.(bak|backup|orig|old|tmp|temp|save|sav|swp|copy|prev|[0-9]+))|~[0-9]*)*[[:space:].]*$'
# مسموح: ملفات القوالب ذات العناصر النائبة فقط.
ALLOWED_REGEX='(^|/)\.env\.example$'

mode="${1:---staged}"
g() { git -c core.quotePath=false "$@"; }

list_files() {
  case "$mode" in
    --staged)  g diff --cached --name-only -z --diff-filter=ACMRT ;;
    --tracked) g ls-files -z ;;
    # أسماء الملفات من كل التزام في كل الفروع، بما فيها الجانب الجديد من إعادة التسمية.
    --history) g log --all -z --pretty=format: --name-only --no-renames | tr -s '\0' ;;
    *) echo "usage: $0 [--staged|--tracked|--history]" >&2; exit 2 ;;
  esac
}

# NUL بين الأسماء طوال الأنبوب. grep -z يعامل كل اسم كسجل مستقل.
# الأسماء تبقى مفصولة بـ NUL حتى الطباعة، فلا ينقسم اسم فيه سطر جديد.
bad=()
while IFS= read -r -d '' f; do bad+=("$f"); done < <(
  list_files | { grep -zEi -- "$FORBIDDEN_REGEX" || true; } \
             | { grep -zEvi -- "$ALLOWED_REGEX" || true; } \
             | sort -zu)

if [ "${#bad[@]}" -gt 0 ]; then
  echo "ERROR: forbidden secret/key files detected ($mode):" >&2
  # printf %q يُظهر الأسماء غير المرئية (tab، سطر جديد، مسافة في الآخر) بوضوح دون تنفيذها.
  for f in "${bad[@]}"; do printf '  %q\n' "$f" >&2; done
  if [ "$mode" = "--staged" ]; then
    echo "Unstage it (git rm --cached <file>) and keep it outside the repository. See docs/security/secrets-policy.md section 5." >&2
  else
    echo "Already committed: treat as a leak. Rotate first, then clean, then TL-01 (docs/security/secrets-policy.md section 7)." >&2
  fi
  exit 1
fi
echo "forbidden-files check ($mode): OK"
