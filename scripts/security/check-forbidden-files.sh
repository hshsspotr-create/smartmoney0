#!/usr/bin/env bash
# يرفض ملفات المفاتيح والإعدادات السرية بالاسم أو الامتداد (gitleaks لا يفحص الملفات الثنائية بالاسم).
# الاستخدام:
#   check-forbidden-files.sh --staged        الملفات المضافة إلى الفهرس (pre-commit)
#   check-forbidden-files.sh --tracked       كل الملفات المتتبعة حالياً (CI)
#   check-forbidden-files.sh --history       كل ملف ظهر في أي التزام على أي فرع (الفحص الأسبوعي)
# السياسة: docs/security/secrets-policy.md
set -euo pipefail

FORBIDDEN_REGEX='(^|/)(\.env(\.[^/]*)?|key\.properties|google-services\.json|GoogleService-Info\.plist|credentials\.json|[^/]*service[-_]account[^/]*\.json|id_rsa|id_ed25519|[^/]*\.tfstate(\.backup)?)$|\.(jks|keystore|p12|pfx|p8|pem|key|mobileprovision|provisionprofile)$'
# مسموح: ملفات القوالب ذات العناصر النائبة فقط.
ALLOWED_REGEX='(^|/)\.env\.example$'

mode="${1:---staged}"
case "$mode" in
  --staged)  files=$(git diff --cached --name-only --diff-filter=ACMR) ;;
  --tracked) files=$(git ls-files) ;;
  --history) files=$(git log --all --pretty=format: --name-only | sort -u) ;;
  *) echo "usage: $0 [--staged|--tracked|--history]" >&2; exit 2 ;;
esac

bad=$(printf '%s\n' "$files" | grep -E "$FORBIDDEN_REGEX" | grep -Ev "$ALLOWED_REGEX" || true)
if [ -n "$bad" ]; then
  echo "ERROR: forbidden secret/key files detected ($mode):" >&2
  printf '%s\n' "$bad" | sed 's/^/  /' >&2
  if [ "$mode" = "--staged" ]; then
    echo "Unstage it (git rm --cached <file>) and keep it outside the repository. See docs/security/secrets-policy.md section 5." >&2
  else
    echo "Already committed: treat as a leak. Rotate first, then clean, then TL-01 (docs/security/secrets-policy.md section 7)." >&2
  fi
  exit 1
fi
echo "forbidden-files check ($mode): OK"
