#!/usr/bin/env bash
# ينشئ نسخة مؤقتة من app/ (خارج المستودع) مع أصول عيّنة بحجم ميزانية ADR-001 س1-أ،
# لقياس الحجم قبل وجود المحتوى الحقيقي (FE-01، شرط ش9).
#
# الأصول العيّنة بايتات عشوائية: غير قابلة للضغط، مثل m4a وWebP والخطوط المضغوطة،
# فالقياس حد أعلى واقعي لأثرها في حجم التنزيل. لا تُضاف إلى المستودع أبداً.
#
# الاستخدام: make_probe_copy.sh <مجلد-الهدف> [--no-sample-assets]
# الأحجام قابلة للتغيير بمتغيرات البيئة (بالبايت):
#   PROBE_AUDIO_BYTES          الافتراضي 2000000  (كل الصوت ≤ 2.0MB)
#   PROBE_ILLUSTRATION_BYTES   الافتراضي 1400000  (رسوم القصتين ≤ 1.4MB)
#   PROBE_QUESTION_IMG_BYTES   الافتراضي 400000   (صور أسئلة 6-8 ≤ 0.4MB)
#   PROBE_ICON_BYTES           الافتراضي 400000   (الأيقونات والقطع ≤ 0.4MB)
#   PROBE_FONT_BYTES           الافتراضي 300000   (الخطوط، بحيث يبقى المجموع 4.5MB)
set -euo pipefail
source "$(dirname "$0")/../lib.sh"

DEST="${1:?مجلد الهدف مطلوب}"
SAMPLES=1
case "${2:-}" in
  "") ;;
  --no-sample-assets) SAMPLES=0 ;;
  *) die "وسيط غير معروف: $2 (المسموح --no-sample-assets فقط)" ;;
esac
[[ $# -le 2 ]] || die "وسائط زائدة"

assert_outside_repo "$DEST"
mkdir -p "$DEST"

# نسخ app/ دون مخرجات البناء. parent-dashboard يُنسخ إن وُجد لأن app يعتمد عليه بمسار نسبي.
mkdir -p "$DEST/app"
# لا تُنسخ ملفات التوقيع ولا الإعداد المحلي (ت7).
tar -C "$APP_DIR" --exclude=./build --exclude=./.dart_tool --exclude=./packages/core/.dart_tool \
  --exclude=./tool/.dart_tool --exclude=./android/.gradle --exclude=./ios/Pods \
  --exclude=key.properties --exclude=local.properties --exclude='*.jks' --exclude='*.keystore' \
  -cf - . | tar -C "$DEST/app" -xf -
if [[ -d "$REPO_DIR/parent-dashboard" ]]; then
  cp -R "$REPO_DIR/parent-dashboard" "$DEST/parent-dashboard"
fi

if [[ "$SAMPLES" == 1 ]]; then
  P="$DEST/app/assets/size_probe"
  mkdir -p "$P"/{audio,illustrations,question_images,icons,fonts}
  split_random() { # <dir> <total-bytes> <count> <ext>
    local dir="$1" total="$2" count="$3" ext="$4" each i
    each=$(( total / count ))
    for ((i = 1; i <= count; i++)); do
      head -c "$each" /dev/urandom > "$dir/sample_$i.$ext"
    done
  }
  split_random "$P/audio"           "${PROBE_AUDIO_BYTES:-2000000}"        40 m4a
  split_random "$P/illustrations"   "${PROBE_ILLUSTRATION_BYTES:-1400000}" 20 webp
  split_random "$P/question_images" "${PROBE_QUESTION_IMG_BYTES:-400000}"  18 webp
  split_random "$P/icons"           "${PROBE_ICON_BYTES:-400000}"          30 vec
  split_random "$P/fonts"           "${PROBE_FONT_BYTES:-300000}"          3  ttf
  # تُعلن كأصول عادية (لا خطوطاً) لأن الملفات ليست خطوطاً صالحة.
  python3 -I - "$DEST/app/pubspec.yaml" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
block = "  uses-material-design: true\n"
assert block in s, 'pubspec format changed'
assets = "".join(f"    - assets/size_probe/{d}/\n" for d in
                 ("audio", "illustrations", "question_images", "icons", "fonts"))
s = s.replace(block, block + "  assets:\n" + assets, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
  du -sb "$P"/* | sed 's#'"$P"'/##'
fi
echo "$DEST/app"
