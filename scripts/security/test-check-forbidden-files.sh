#!/usr/bin/env bash
# اختبار انحدار لـ check-forbidden-files.sh (ح2 وم6 في docs/reviews/2026-11-29-foundation-be01-tl02.md).
# يُنشئ مستودعاً مؤقتاً خارج المستودع، ويختبر الأوضاع الثلاثة بكل اسم على حدة.
# الاستخدام: scripts/security/test-check-forbidden-files.sh   (رمز الخروج 0 = كل الحالات نجحت)
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/check-forbidden-files.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

tab=$'\t'
nl=$'\n'

# أسماء يجب رفضها.
forbidden=(
  "upload.jks"
  "upload key.jks"
  "مفتاح.jks"
  "مجلد/مفتاح التوقيع.keystore"
  "a\"b.p12"
  "tab${tab}x.pem"
  "new${nl}line.p8"
  "UPLOAD.JKS"
  "Release.KEYSTORE"
  "Key.Properties"
  "android/key.properties"
  "app/android/app/google-services.json"
  "ios/Runner/GoogleService-Info.plist"
  "GOOGLESERVICE-INFO.PLIST"
  "dist.mobileprovision"
  "AuthKey_ABC.p8"
  "server.key"
  "cert.PEM"
  ".env"
  ".env.production"
  "backend/.ENV.local"
  "prod.env"
  "backend/secrets.env"
  "secrets/anything.txt"
  "backend/secrets/db.txt"
  "SECRETS/x.txt"
  "infra/terraform.tfstate"
  "infra/terraform.tfstate.backup"
  "infra/terraform.tfstate.1700000000.backup"
  "credentials.json"
  "play-service-account.json"
  "gcp_service_account_prod.json"
  "id_rsa"
  "id_ed25519"
  # ت5 (المراجعة الثانية): مسافات أو نقاط أو tab في آخر الاسم
  "x.jks "
  "x.jks  "
  "x.jks."
  "x.jks${tab}"
  "key.properties "
  "google-services.json "
  ".env.example "
  "upload.p12 ."
  # ت9 (المراجعة الثالثة): لواحق النسخ الاحتياطية
  "k.jks.bak"
  "k.jks~"
  "upload.p12.old"
  "release.keystore.orig"
  "AuthKey.p8.tmp"
  "k.JKS.BAK"
  "k.jks.bak~"
  "k.jks.1"
  "k.jks.backup"
  "key.properties.bak"
  "google-services.json.orig"
  "server.pem.swp"
  "k.jks.bak "
)

# أسماء يجب قبولها.
allowed=(
  ".env.example"
  "backend/.env.example"
  "README.md"
  "docs/security/secrets-policy.md"
  "keys.md"
  "app/lib/keyboard.dart"
  "environment.ts"
  "app.environment.json"
  "docs/secrets-howto.md"
  "mysecrets/readme.txt"
  "public.key.md"
  "ملف عربي.md"
  "notes.jks.md"
  "jks "
  "docs/how-to-use-p12.md"
  "app/lib/keystore_service.dart"
  "k.jks.md"
)

fail=0
pass=0

new_repo() {
  rm -rf "$tmp/r" && mkdir -p "$tmp/r" && cd "$tmp/r"
  git init -q
  git config user.email test@example.invalid
  git config user.name test
  git config commit.gpgsign false
  # الإعداد الافتراضي لـ git: هذا ما كشف الثغرة.
  git config core.quotePath true
  echo base > base.txt
  git add base.txt && git commit -qm base
}

add_file() {
  local f="$1"
  mkdir -p "$(dirname -- "$f")"
  printf 'x\n' > "$f"
  git add -f -- "$f"
}

check() { # check <label> <mode> <expect: reject|accept> <name>
  local label="$1" mode="$2" expect="$3" name="$4" rc=0
  "$script" "$mode" >/dev/null 2>&1 || rc=$?
  if { [ "$expect" = reject ] && [ "$rc" -eq 1 ]; } || { [ "$expect" = accept ] && [ "$rc" -eq 0 ]; }; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL [%s %s] expected %s, rc=%s: %q\n' "$label" "$mode" "$expect" "$rc" "$name"
  fi
}

for name in "${forbidden[@]}"; do
  new_repo; add_file "$name"
  check forbidden --staged reject "$name"
  git commit -qm add --no-verify
  check forbidden --tracked reject "$name"
  # يبقى الاسم في التاريخ حتى بعد حذفه من الشجرة.
  git rm -q --cached -- "$name" && git commit -qm rm --no-verify
  check forbidden --tracked accept "$name"
  check forbidden --history reject "$name"
done

for name in "${allowed[@]}"; do
  new_repo; add_file "$name"
  check allowed --staged accept "$name"
  git commit -qm add --no-verify
  check allowed --tracked accept "$name"
  check allowed --history accept "$name"
done

# إعادة التسمية إلى اسم ممنوع تُرفض في --staged و--history.
new_repo; add_file "notes.txt"; git commit -qm n --no-verify
git mv notes.txt "مفتاح.jks"
check rename --staged reject "notes.txt -> مفتاح.jks"
git commit -qm mv --no-verify
check rename --history reject "مفتاح.jks"

echo "test-check-forbidden-files: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ]
