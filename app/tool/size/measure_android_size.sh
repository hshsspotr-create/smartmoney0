#!/usr/bin/env bash
# قياس حجم تنزيل Android لـ arm64-v8a بـ `bundletool get-size total` (ADR-001 س1).
#
# يبني AAB للإصدار بالإعداد نفسه الذي يُنشر (R8، وتعتيم Dart، ورموز خارج المستودع)
# على نسخة مؤقتة فيها أصول عيّنة بحجم الميزانية، ثم يطبع الحجم ويحفظ تقريراً.
#
# المتطلبات: Android SDK (ANDROID_HOME)، وJava 17+، وملف bundletool-all.jar في
# BUNDLETOOL_JAR (https://github.com/google/bundletool/releases). إن كان bundletool من
# Maven دون aapt2 مضمّن، يُؤخذ aapt2 من AAPT2 أو من أحدث build-tools في ANDROID_HOME.
#
# الاستخدام:
#   app/tool/size/measure_android_size.sh               # الهيكل مع أصول العيّنة
#   app/tool/size/measure_android_size.sh --no-sample-assets   # الهيكل الفارغ وحده
set -euo pipefail
source "$(dirname "$0")/../lib.sh"
require_pinned_flutter
[[ -n "${BUNDLETOOL_JAR:-}" && -f "$BUNDLETOOL_JAR" ]] || die "اضبط BUNDLETOOL_JAR على bundletool-all.jar"

disable_tool_analytics
case "${1:-}" in
  ""|--no-sample-assets) ;;
  *) die "وسيط غير معروف: $1" ;;
esac

WORK="$(mktemp -d "${TMPDIR:-/tmp}/hassalati-size-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
PROBE_APP="$("$(dirname "$0")/make_probe_copy.sh" "$WORK/src" "${1:-}" | tail -1)"
SYMBOLS="$(symbols_dir_for android-size-probe)"

# بناء القياس وحده يُسمح له بتوقيع debug (م3). الناتج لا يُوزّع ويُحذف مع WORK.
echo "تحذير: بناء قياس موقّع بمفتاح DEBUG، لا يُوزّع." >&2
(cd "$PROBE_APP" && flutter pub get --enforce-lockfile >/dev/null && \
  HASSALATI_ALLOW_DEBUG_SIGNING=1 \
  flutter build appbundle --release --obfuscate --split-debug-info="$SYMBOLS" --tree-shake-icons)
copy_r8_mapping "$PROBE_APP" "$SYMBOLS"
AAB="$PROBE_APP/build/app/outputs/bundle/release/app-release.aab"

cat > "$WORK/arm64.json" <<'JSON'
{"supportedAbis": ["arm64-v8a"], "supportedLocales": ["ar"], "screenDensity": 420, "sdkVersion": 26}
JSON
# bundletool من Maven (لا الإصدار all من GitHub) لا يضم aapt2، فنمرّر aapt2 من Android SDK.
AAPT2_ARGS=()
AAPT2="${AAPT2:-$(ls -d "${ANDROID_HOME:-/nonexistent}"/build-tools/*/aapt2 2>/dev/null | sort -V | tail -1)}"
[[ -n "$AAPT2" && -x "$AAPT2" ]] && AAPT2_ARGS=(--aapt2="$AAPT2")
java -jar "$BUNDLETOOL_JAR" build-apks --bundle="$AAB" --output="$WORK/app.apks" --overwrite "${AAPT2_ARGS[@]}"
REPORT_DIR="$APP_DIR/build/size"
mkdir -p "$REPORT_DIR"
{
  echo "# Android size report ($(date -u +%Y-%m-%dT%H:%MZ))"
  echo "flutter: $(tr -d '[:space:]' < "$APP_DIR/.flutter-version")"
  echo "sample assets: $([[ "${1:-}" == --no-sample-assets ]] && echo no || echo yes)"
  echo "aab bytes: $(stat -c %s "$AAB")"
  echo "## get-size total --device-spec arm64-v8a (download bytes)"
  java -jar "$BUNDLETOOL_JAR" get-size total --apks="$WORK/app.apks" --device-spec="$WORK/arm64.json"
  echo "## get-size total --dimensions=ABI"
  java -jar "$BUNDLETOOL_JAR" get-size total --apks="$WORK/app.apks" --dimensions=ABI
} | tee "$REPORT_DIR/android-size.txt"
echo "التقرير: $REPORT_DIR/android-size.txt"
