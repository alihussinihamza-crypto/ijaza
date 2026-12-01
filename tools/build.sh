#!/usr/bin/env bash
# بناء «إجازة» بأمر واحد: فحص البيانات -> استيراد -> اختبارات -> تصدير APK -> فحص الناتج.
#
#   tools/build.sh            نسخة تجربة (debug) موقّعة بمفتاح التجربة
#   tools/build.sh --release  بوابة الإصدار: تفشل إن بقي سجل قانوني غير مؤكد
#
# المتطلبات تثبّتها tools/setup_env.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MODE="debug"
if [[ "${1:-}" == "--release" ]]; then MODE="release"; fi

GODOT="${GODOT:-godot}"
ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
BUILD_TOOLS="$(ls -d "$ANDROID_HOME"/build-tools/* 2>/dev/null | sort -V | tail -1 || true)"
PRESET="Android"
PACKAGE_ID="com.alihussaine.ijaza"
MIN_SDK_REQUIRED=24
MAX_APK_MB=150

step() { printf '\n==> %s\n' "$1"; }
fail() { printf 'BUILD FAILED: %s\n' "$1" >&2; exit 1; }

command -v "$GODOT" >/dev/null || fail "godot not found. Run tools/setup_env.sh"
[[ -n "$BUILD_TOOLS" ]] || fail "Android build-tools not found under $ANDROID_HOME. Run tools/setup_env.sh"

VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
[[ -n "$VERSION" ]] || fail "version not found in project.godot"

step "1/5 Validate data ($MODE)"
if [[ "$MODE" == "release" ]]; then
  python3 tools/validate_data.py --release
  fail "release export (signed AAB) is Phase 7 work and is not set up yet"
fi
python3 tools/validate_data.py
# الأصوات المولَّدة: قص، التحام، طيف، ومستويات (القرار 170). لا أحد يسمعها هنا، فهذه أذنها.
python3 tools/check_audio.py --quiet || fail "generated audio is out of budget (python3 tools/check_audio.py)"

step "2/5 Import assets"
"$GODOT" --headless --import >build/import.log 2>&1 || { tail -20 build/import.log; fail "import failed"; }
if grep -E "SCRIPT ERROR|Parse Error" build/import.log; then fail "script errors during import"; fi

step "3/5 Run tests"
tools/test.sh || fail "tests failed"

APK="build/ijaza-$VERSION-debug.apk"
step "4/5 Export $APK"
rm -f "$APK"
"$GODOT" --headless --export-debug "$PRESET" "$APK" >build/export.log 2>&1 \
  || { tail -30 build/export.log; fail "export failed"; }
[[ -s "$APK" ]] || { tail -30 build/export.log; fail "export produced no APK"; }

step "5/5 Verify APK"
# تحذير aapt2 عن themed_icon معروف وغير مؤثر (من قالب Godot)، فيُحجب خرج الأخطاء هنا.
BADGING="$("$BUILD_TOOLS/aapt2" dump badging "$APK" 2>/dev/null)"
PACKAGE="$(sed -n "s/^package: name='\([^']*\)'.*/\1/p" <<<"$BADGING")"
MIN_SDK="$(sed -n "s/^\(sdkVersion\|minSdkVersion\):'\([0-9]*\)'.*/\2/p" <<<"$BADGING" | head -1)"
TARGET_SDK="$(sed -n "s/^targetSdkVersion:'\([0-9]*\)'.*/\1/p" <<<"$BADGING")"
ABIS="$(sed -n "s/^native-code: //p" <<<"$BADGING")"
LABEL="$(sed -n "s/^application-label:'\(.*\)'/\1/p" <<<"$BADGING")"
# الإذن الوحيد المسموح هو الاهتزاز. أي إذن آخر يُفشل البناء.
PERMISSIONS="$(grep "^uses-permission" <<<"$BADGING" | grep -vc "android.permission.VIBRATE" || true)"
SIZE_MB="$(( ($(stat -c %s "$APK") + 1048575) / 1048576 ))"

echo "package:      $PACKAGE"
echo "label:        $LABEL"
echo "version:      $VERSION"
echo "minSdk:       $MIN_SDK   targetSdk: $TARGET_SDK"
echo "native code:  $ABIS"
echo "permissions:  VIBRATE only (extra: $PERMISSIONS)"
echo "size:         ${SIZE_MB} MB (limit ${MAX_APK_MB} MB)"

[[ "$PACKAGE" == "$PACKAGE_ID" ]] || fail "package id is '$PACKAGE', expected '$PACKAGE_ID'"
[[ -n "$MIN_SDK" && "$MIN_SDK" -le "$MIN_SDK_REQUIRED" ]] || fail "minSdk is '$MIN_SDK', must be <= $MIN_SDK_REQUIRED (Android 7)"
[[ "$ABIS" == *"arm64-v8a"* && "$ABIS" == *"armeabi-v7a"* ]] || fail "APK must contain arm64-v8a and armeabi-v7a"
[[ "$ABIS" != *"x86"* ]] || fail "APK must not contain x86 libraries"
[[ "$PERMISSIONS" -eq 0 ]] || { grep "^uses-permission" <<<"$BADGING"; fail "APK requests a permission other than VIBRATE"; }
[[ "$SIZE_MB" -le "$MAX_APK_MB" ]] || fail "APK is ${SIZE_MB} MB, over the ${MAX_APK_MB} MB limit"
"$BUILD_TOOLS/apksigner" verify "$APK" 2>/dev/null || fail "APK signature does not verify"
echo "signature:    OK"

printf '\nBUILD OK: %s\n' "$ROOT/$APK"
