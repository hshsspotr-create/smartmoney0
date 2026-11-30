#!/usr/bin/env bash
# اختبار انحدار لقواعد .gitleaks.toml: ما يجب اكتشافه وما يجب قبوله (عناصر نائبة وكود يقرأ من البيئة).
# القيم الوهمية تُركّب وقت التشغيل حتى لا يحتوي هذا الملف نفسه نصاً يطابق القواعد.
# الاستخدام: scripts/security/test-gitleaks-config.sh   (يتطلب gitleaks في PATH)
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
config="${1:-$root/.gitleaks.toml}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fake="Zq8""Lm2Xv9Tn4Wb7"   # قيمة عشوائية الشكل، وهمية
fail=0
pass=0

expect() { # expect <detect|clean> <rule-id or -> <file content>
  local want="$1" rule="$2" content="$3" out rc=0
  rm -rf "$tmp/d" && mkdir -p "$tmp/d"
  printf '%s\n' "$content" > "$tmp/d/sample.txt"
  out=$(gitleaks dir --no-banner --config "$config" --report-format json --report-path "$tmp/r.json" \
          --exit-code 1 "$tmp/d" 2>&1) || rc=$?
  if [ "$want" = detect ]; then
    if [ "$rc" -eq 1 ] && grep -q "\"RuleID\": \"$rule\"" "$tmp/r.json"; then pass=$((pass+1)); return; fi
  else
    if [ "$rc" -eq 0 ]; then pass=$((pass+1)); return; fi
  fi
  fail=$((fail+1))
  echo "FAIL: expected $want ($rule), rc=$rc for: $content"
  [ -n "$out" ] && echo "$out" | tail -2
}

P="PASS""WORD"
PEP="OTP_PEP""PER"; DBU="DATABASE""_URL"; SMS="SMS_API""_KEY"; SES="SESSION""_SECRET"
# --- يجب اكتشافه
expect detect smartmoney-env-secret      "${PEP}=${fake}"
expect detect smartmoney-env-secret      "${SMS}: \"${fake}\""
expect detect smartmoney-env-secret      "${SES}='CHANGE_ME_${fake}'"
expect detect postgres-url-with-password "${DBU}=postgres""://app:${fake}@db.internal:5432/app"
expect detect android-keystore-password  "storePassword=${fake}"
expect detect android-keystore-password  "keyPassword \"${fake}\""
expect detect gcp-service-account-json   "{\"type\": \"service""_account\", \"project_id\": \"x\"}"
expect detect pkcs8-private-key-block    "-----BEGIN ""PRIVATE KEY-----"

# --- يجب قبوله
expect clean - "${DBU}=postgres""://CHANGE_ME_USER:CHANGE_ME_${P}@localhost:5432/CHANGE_ME_DB"
expect clean - "${PEP}=<from-secret-manager>"
expect clean - "${PEP}=\${X_VALUE}"
expect clean - "${SMS}=REPLACE_ME"
expect clean - "const pepper = process.env.${PEP};"
expect clean - "${DBU}: 'postgres""://test_user:test_only_not_a_secret@127.0.0.1:5432/test_db'"
expect clean - "${DBU}: 'mysql://user:test-only-not-a-secret@host/db'"
expect clean - "storePassword = releaseSigning.getProperty(\"storePassword\")"
expect clean - "keyPassword = System.getenv(\"KEY_PASSWORD\")"

echo "test-gitleaks-config: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ]
