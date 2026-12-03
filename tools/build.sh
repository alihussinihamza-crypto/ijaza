#!/usr/bin/env bash
# بناء «إجازة» بأمر واحد: فحص البيانات -> استيراد -> اختبارات -> تصدير -> فحص الناتج.
#
#   tools/build.sh                    نسخة تجربة: APK موقّع بمفتاح التجربة (بلا Gradle، سريع)
#   tools/build.sh --release          نسخة المتجر: AAB و APK موقّعان بمفتاح الرفع.
#                                     بوابة الإصدار: تفشل إن بقي سجل قانوني غير مؤكد
#   tools/build.sh --release-preview  مثل --release تماماً إلا بوابة السجلات القانونية.
#                                     ناتجه *-preview-release.* للتجربة، وليس للمتجر
#
# مفتاح الرفع من متغيرات البيئة GODOT_ANDROID_KEYSTORE_RELEASE_{PATH,USER,PASSWORD}،
# وإن غابت فمن الملف ~/.ijaza/upload.env (أو IJAZA_KEY_ENV) الذي يكتبه tools/make_release_key.sh.
# المتطلبات تثبّتها tools/setup_env.sh. التفاصيل في docs/RELEASE.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

case "${1:-}" in
  "") MODE="debug" ;;
  --release) MODE="release" ;;
  --release-preview) MODE="preview" ;;
  *) echo "usage: tools/build.sh [--release | --release-preview]" >&2; exit 2 ;;
esac

GODOT="${GODOT:-godot}"
GODOT_VERSION="$("$GODOT" --version 2>/dev/null | sed -n 's/^\([0-9]*\.[0-9]*\.*[0-9]*\)\.\([a-z]*\)\..*/\1.\2/p' || true)"
TEMPLATES_DIR="$HOME/.local/share/godot/export_templates/$GODOT_VERSION"
ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
BUILD_TOOLS="$(ls -d "$ANDROID_HOME"/build-tools/* 2>/dev/null | sort -V | tail -1 || true)"
BUNDLETOOL="${BUNDLETOOL:-/opt/bundletool/bundletool.jar}"
KEY_ENV="${IJAZA_KEY_ENV:-$HOME/.ijaza/upload.env}"
PRESET="Android"
RELEASE_PRESET="Android Release"
PACKAGE_ID="com.alihussaine.ijaza"
MIN_SDK_REQUIRED=24
# Google Play يرفع الحد الأدنى لـ targetSdk كل سنة؛ قالب Godot 4.7 يستهدف 36.
TARGET_SDK_REQUIRED=36
# حجم التنزيل على أي هاتف (APK التجربة، أو أكبر ما يرسله Play لهاتف من ملف AAB).
MAX_APK_MB=150
# ملف APK العام للإصدار يحمل المعماريتين ومكتباتهما غير مضغوطة (القرار 222).
MAX_UNIVERSAL_APK_MB=250

step() { printf '\n==> %s\n' "$1"; }
fail() { printf 'BUILD FAILED: %s\n' "$1" >&2; exit 1; }
mb() { echo $(( ($(stat -c %s "$1") + 1048575) / 1048576 )); }

command -v "$GODOT" >/dev/null || fail "godot not found. Run tools/setup_env.sh"
[[ -n "$BUILD_TOOLS" ]] || fail "Android build-tools not found under $ANDROID_HOME. Run tools/setup_env.sh"

VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
[[ -n "$VERSION" ]] || fail "version not found in project.godot"
mkdir -p build

if [[ "$MODE" == "preview" ]]; then
  cat <<'EOF'

  ***************************************************************************
  *  RELEASE PREVIEW: signed like a store build, but the legal gate is       *
  *  SKIPPED. The output is NOT for Google Play or any store.                *
  ***************************************************************************
EOF
fi

# مفتاح الرفع والأدوات تُفحص قبل الاختبارات الطويلة، فلا يكتشف أحد غيابها بعد خمس دقائق.
if [[ "$MODE" != "debug" ]]; then
  if [[ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ]]; then
    [[ -f "$KEY_ENV" ]] || fail "no upload key: set GODOT_ANDROID_KEYSTORE_RELEASE_* or run tools/make_release_key.sh"
    set -a
    # shellcheck source=/dev/null
    . "$KEY_ENV"
    set +a
  fi
  : "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:?BUILD FAILED: GODOT_ANDROID_KEYSTORE_RELEASE_USER is not set}"
  : "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:?BUILD FAILED: GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD is not set}"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH GODOT_ANDROID_KEYSTORE_RELEASE_USER GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
  [[ -f "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" ]] || fail "upload keystore not found: $GODOT_ANDROID_KEYSTORE_RELEASE_PATH"
  case "$(realpath "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH")" in
    "$ROOT"/*) fail "the upload keystore is inside the repository. Move it out (the repository is public)." ;;
  esac
  KEY_SHA256="$(keytool -list -v -keystore "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" \
      -alias "$GODOT_ANDROID_KEYSTORE_RELEASE_USER" -storepass:env GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD 2>/dev/null \
    | sed -n 's/^\s*SHA256: //p' | tr -d ':' | tr 'A-F' 'a-f' || true)"
  [[ -n "$KEY_SHA256" ]] || fail "cannot open the upload keystore with the given alias and password"

  # قالب Gradle من قوالب التصدير، وأرقام SDK التي يطلبها من config.gradle داخله.
  [[ -f "$TEMPLATES_DIR/android_source.zip" ]] || fail "android_source.zip missing in $TEMPLATES_DIR. Run tools/setup_env.sh"
  GRADLE_CONFIG="$(unzip -p "$TEMPLATES_DIR/android_source.zip" config.gradle)"
  gradle_version() { sed -n "s/^ *$1 *: *'\{0,1\}\([0-9.]*\)'\{0,1\},.*/\1/p" <<<"$GRADLE_CONFIG" | head -1; }
  [[ -d "$ANDROID_HOME/platforms/android-$(gradle_version compileSdk)" ]] || fail "SDK platform android-$(gradle_version compileSdk) missing. Run tools/setup_env.sh"
  [[ -d "$ANDROID_HOME/build-tools/$(gradle_version buildTools)" ]] || fail "build-tools $(gradle_version buildTools) missing. Run tools/setup_env.sh"
  [[ -d "$ANDROID_HOME/ndk/$(gradle_version ndkVersion)" ]] || fail "NDK $(gradle_version ndkVersion) missing. Run tools/setup_env.sh"
  [[ -f "$BUNDLETOOL" ]] || fail "bundletool not found at $BUNDLETOOL. Run tools/setup_env.sh"
fi

step "1/5 Validate data ($MODE)"
if [[ "$MODE" == "release" ]]; then
  # بوابة المتجر: كل سجل قانوني مؤكد بمصدره وتاريخه. لا يؤكده إلا صاحب المشروع.
  python3 tools/validate_data.py --release \
    || fail "legal records are not verified (docs/LEGAL_REVIEW.md). For a test build use --release-preview"
else
  python3 tools/validate_data.py
fi
# الأصوات المولَّدة: قص، التحام، طيف، ومستويات (القرار 170). لا أحد يسمعها هنا، فهذه أذنها.
python3 tools/check_audio.py --quiet || fail "generated audio is out of budget (python3 tools/check_audio.py)"

step "2/5 Import assets"
"$GODOT" --headless --import >build/import.log 2>&1 || { tail -20 build/import.log; fail "import failed"; }
if grep -E "SCRIPT ERROR|Parse Error" build/import.log; then fail "script errors during import"; fi

step "3/5 Run tests"
tools/test.sh || fail "tests failed"

# يفحص ملف APK: الحزمة، الإصدار، SDK، المعماريات، الإذن الوحيد، الحجم، التوقيع.
verify_apk() {
  local apk="$1" max_mb="$2" badging package version_name min_sdk target_sdk abis label permissions size_mb
  # تحذير aapt2 عن themed_icon معروف وغير مؤثر (من قالب Godot)، فيُحجب خرج الأخطاء هنا.
  badging="$("$BUILD_TOOLS/aapt2" dump badging "$apk" 2>/dev/null || true)"
  package="$(sed -n "s/^package: name='\([^']*\)'.*/\1/p" <<<"$badging")"
  version_name="$(sed -n "s/^package: .*versionName='\([^']*\)'.*/\1/p" <<<"$badging")"
  min_sdk="$(sed -n "s/^\(sdkVersion\|minSdkVersion\):'\([0-9]*\)'.*/\2/p" <<<"$badging" | head -1)"
  target_sdk="$(sed -n "s/^targetSdkVersion:'\([0-9]*\)'.*/\1/p" <<<"$badging")"
  abis="$(sed -n "s/^native-code: //p" <<<"$badging")"
  label="$(sed -n "s/^application-label:'\(.*\)'/\1/p" <<<"$badging")"
  # الإذن الوحيد المسموح هو الاهتزاز. أي إذن آخر يُفشل البناء.
  permissions="$(grep "^uses-permission" <<<"$badging" | grep -vc "android.permission.VIBRATE" || true)"
  size_mb="$(mb "$apk")"

  echo "file:         $apk"
  echo "package:      $package"
  echo "label:        $label"
  echo "version:      $version_name"
  echo "minSdk:       $min_sdk   targetSdk: $target_sdk"
  echo "native code:  $abis"
  echo "permissions:  VIBRATE only (extra: $permissions)"
  echo "size:         ${size_mb} MB (limit ${max_mb} MB)"

  [[ "$package" == "$PACKAGE_ID" ]] || fail "package id is '$package', expected '$PACKAGE_ID'"
  [[ "$version_name" == "$VERSION" ]] || fail "versionName is '$version_name', expected '$VERSION' (project.godot)"
  [[ -n "$min_sdk" && "$min_sdk" -le "$MIN_SDK_REQUIRED" ]] || fail "minSdk is '$min_sdk', must be <= $MIN_SDK_REQUIRED (Android 7)"
  [[ "$abis" == *"arm64-v8a"* && "$abis" == *"armeabi-v7a"* ]] || fail "APK must contain arm64-v8a and armeabi-v7a"
  [[ "$abis" != *"x86"* ]] || fail "APK must not contain x86 libraries"
  [[ "$permissions" -eq 0 ]] || { grep "^uses-permission" <<<"$badging"; fail "APK requests a permission other than VIBRATE"; }
  [[ "$size_mb" -le "$max_mb" ]] || fail "APK is ${size_mb} MB, over the ${max_mb} MB limit"
  "$BUILD_TOOLS/apksigner" verify "$apk" 2>/dev/null || fail "APK signature does not verify"
  echo "signature:    OK"
  # رجل المرور (مجسّم صاحب المشروع، خارج المستودع): هيكله وحركاته وخاماته كلها، وإلا عاد البديل.
  local listing missing="" owned
  listing="$(unzip -Z1 "$apk")"
  for owned in officer_rig.scn officer_anims.res officer_albedo.jpg officer_normal.png officer_rm.jpg; do
    grep -q "^assets/assets/characters/officer_model/$owned" <<<"$listing" || missing="$missing $owned"
  done
  grep -q "officer_source_rig.scn" <<<"$listing" && fail "APK carries officer_source_rig.scn (a build input, see export_presets.cfg)"
  if [[ -n "$missing" ]]; then
    [[ "$MODE" == "release" ]] && fail "officer model files missing from the APK:$missing"
    echo "WARNING: officer model files missing, the built uniform ships instead:$missing"
  else
    echo "officer:      owner's model, skeleton, motions and textures"
  fi
  if [[ "$MODE" != "debug" ]]; then
    [[ "$target_sdk" -ge "$TARGET_SDK_REQUIRED" ]] || fail "targetSdk is '$target_sdk', Google Play needs >= $TARGET_SDK_REQUIRED"
    grep -q "^application-debuggable" <<<"$badging" && fail "release APK is debuggable"
    local cert
    cert="$("$BUILD_TOOLS/apksigner" verify --print-certs "$apk" 2>/dev/null \
      | sed -n 's/^Signer #1 certificate SHA-256 digest: //p' || true)"
    [[ "$cert" == "$KEY_SHA256" ]] || fail "APK is not signed with the upload key ($cert)"
    echo "signer:       upload key $KEY_SHA256"
  fi
}

if [[ "$MODE" == "debug" ]]; then
  APK="build/ijaza-$VERSION-debug.apk"
  step "4/5 Export $APK"
  rm -f "$APK"
  "$GODOT" --headless --export-debug "$PRESET" "$APK" >build/export.log 2>&1 \
    || { tail -30 build/export.log; fail "export failed"; }
  [[ -s "$APK" ]] || { tail -30 build/export.log; fail "export produced no APK"; }

  step "5/5 Verify APK"
  verify_apk "$APK" "$MAX_APK_MB"
  printf '\nBUILD OK: %s\n' "$ROOT/$APK"
  exit 0
fi

SUFFIX="release"
[[ "$MODE" == "preview" ]] && SUFFIX="preview-release"
AAB="build/ijaza-$VERSION-$SUFFIX.aab"
APK="build/ijaza-$VERSION-$SUFFIX.apk"
bundletool() { java -jar "$BUNDLETOOL" "$@" 2> >(grep -v "^Picked up" >&2); }

step "4/5 Export $AAB (Gradle) and $APK"
# قالب Gradle يُولَّد من جديد في كل بناء من قوالب Godot المثبّتة، ولا يدخل المستودع (القرار 220).
rm -rf android "$AAB" "$APK" "build/ijaza-$VERSION-$SUFFIX.apks"
"$GODOT" --headless --install-android-build-template --export-release "$RELEASE_PRESET" "$AAB" \
  >build/export-release.log 2>&1 || { tail -40 build/export-release.log; fail "release export failed (build/export-release.log)"; }
[[ -s "$AAB" ]] || { grep -iE "error|failed" build/export-release.log | tail -30; fail "export produced no AAB (build/export-release.log)"; }

# ملف APK للتثبيت المباشر يُشتق من ملف AAB نفسه (القرار 222): ما يُجرَّب هو ما يُرفع.
KS_PASS_FILE="$(umask 077; mktemp)"
trap 'rm -f "$KS_PASS_FILE"' EXIT
printf '%s' "$GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD" >"$KS_PASS_FILE"
APKS="build/ijaza-$VERSION-$SUFFIX.apks"
bundletool build-apks --bundle="$AAB" --output="$APKS" --mode=universal --overwrite \
  --ks="$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" --ks-key-alias="$GODOT_ANDROID_KEYSTORE_RELEASE_USER" \
  --ks-pass="file:$KS_PASS_FILE" --key-pass="file:$KS_PASS_FILE" || fail "bundletool could not build the APK"
unzip -p "$APKS" universal.apk >"$APK"
rm -f "$APKS"
[[ -s "$APK" ]] || fail "bundletool produced no universal APK"

step "5/5 Verify AAB and APK"
bundletool validate --bundle="$AAB" >/dev/null || fail "bundletool rejects the AAB"
MANIFEST="$(bundletool dump manifest --bundle="$AAB")" || fail "bundletool cannot read the AAB manifest"
attr() { sed -n "s/.*$1=\"\([^\"]*\)\".*/\1/p" <<<"$MANIFEST" | head -1 || true; }
AAB_PACKAGE="$(attr package)"
AAB_VERSION="$(attr 'android:versionName')"
AAB_CODE="$(attr 'android:versionCode')"
AAB_MIN_SDK="$(attr 'android:minSdkVersion')"
AAB_TARGET_SDK="$(attr 'android:targetSdkVersion')"
AAB_PERMISSIONS="$(grep -o 'uses-permission[^>]*android:name="[^"]*"' <<<"$MANIFEST" | sed 's/.*name="//; s/"$//' | sort -u || true)"
AAB_LIST="$(unzip -Z1 "$AAB")"
AAB_ABIS="$(grep -o '^base/lib/[^/]*/' <<<"$AAB_LIST" | cut -d/ -f3 | sort -u | tr '\n' ' ' || true)"
# أكبر حجم تنزيل يرسله Play لهاتف (لكل معمارية)، لا حجم الملف المرفوع.
DOWNLOAD_MB="$(bundletool build-apks --bundle="$AAB" --output="build/size.apks" --overwrite \
    --ks="$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" --ks-key-alias="$GODOT_ANDROID_KEYSTORE_RELEASE_USER" \
    --ks-pass="file:$KS_PASS_FILE" --key-pass="file:$KS_PASS_FILE" >/dev/null \
  && bundletool get-size total --apks="build/size.apks" --dimensions=ABI \
  | awk -F, 'NR > 1 && $3 > m {m = $3} END {print int((m + 1048575) / 1048576)}' || true)"
rm -f build/size.apks
JAR_CHECK="$(jarsigner -verify "$AAB" 2>&1 || true)"
AAB_CERT="$(keytool -printcert -jarfile "$AAB" 2>/dev/null | sed -n 's/^\s*SHA256: //p' | head -1 | tr -d ':' | tr 'A-F' 'a-f' || true)"

echo "file:         $AAB"
echo "package:      $AAB_PACKAGE"
echo "version:      $AAB_VERSION (code $AAB_CODE)"
echo "minSdk:       $AAB_MIN_SDK   targetSdk: $AAB_TARGET_SDK"
echo "native code:  $AAB_ABIS"
echo "permissions:  $(tr '\n' ' ' <<<"$AAB_PERMISSIONS")"
echo "size:         $(mb "$AAB") MB uploaded, ${DOWNLOAD_MB} MB largest download per phone (limit ${MAX_APK_MB} MB)"

[[ "$AAB_PACKAGE" == "$PACKAGE_ID" ]] || fail "AAB package id is '$AAB_PACKAGE', expected '$PACKAGE_ID'"
[[ "$AAB_VERSION" == "$VERSION" ]] || fail "AAB versionName is '$AAB_VERSION', expected '$VERSION' (project.godot)"
[[ -n "$AAB_MIN_SDK" && "$AAB_MIN_SDK" -le "$MIN_SDK_REQUIRED" ]] || fail "AAB minSdk is '$AAB_MIN_SDK', must be <= $MIN_SDK_REQUIRED"
[[ "$AAB_TARGET_SDK" -ge "$TARGET_SDK_REQUIRED" ]] || fail "AAB targetSdk is '$AAB_TARGET_SDK', Google Play needs >= $TARGET_SDK_REQUIRED"
[[ "$AAB_ABIS" == *"arm64-v8a"* && "$AAB_ABIS" == *"armeabi-v7a"* ]] || fail "AAB must contain arm64-v8a and armeabi-v7a"
[[ "$AAB_ABIS" != *"x86"* ]] || fail "AAB must not contain x86 libraries"
[[ "$AAB_PERMISSIONS" == "android.permission.VIBRATE" ]] || fail "AAB permissions must be VIBRATE only"
grep -q 'android:debuggable="true"' <<<"$MANIFEST" && fail "AAB is debuggable"
[[ -n "$DOWNLOAD_MB" && "$DOWNLOAD_MB" -le "$MAX_APK_MB" ]] || fail "download size ${DOWNLOAD_MB} MB is over ${MAX_APK_MB} MB"
grep -q "^jar verified" <<<"$JAR_CHECK" || { echo "$JAR_CHECK" | tail -5; fail "AAB signature does not verify"; }
[[ "$AAB_CERT" == "$KEY_SHA256" ]] || fail "AAB is not signed with the upload key ($AAB_CERT)"
echo "signature:    OK, upload key $KEY_SHA256"

# مواد صاحب المشروع خارج المستودع (رجل المرور، الموسيقى): بدونها تعود البدائل المبنية بالكود.
MISSING=""
for owned in officer_model/officer_rig.scn officer_model/officer_anims.res officer_photo/standee.png audio/music/theme.ogg; do
  grep -q "assets/assets/.*$owned" <<<"$AAB_LIST" || MISSING="$MISSING $owned"
done
if [[ -n "$MISSING" ]]; then
  [[ "$MODE" == "release" ]] && fail "owner assets missing from the build machine:$MISSING (see CLAUDE.md)"
  echo "WARNING: owner assets missing, fallbacks ship instead:$MISSING"
else
  echo "owner assets: officer model, officer photo, music"
fi

echo
verify_apk "$APK" "$MAX_UNIVERSAL_APK_MB"

if [[ "$MODE" == "preview" ]]; then
  printf '\nBUILD OK (PREVIEW, NOT FOR THE STORE): %s\n                                         %s\n' "$ROOT/$AAB" "$ROOT/$APK"
else
  printf '\nBUILD OK: %s\n          %s\n' "$ROOT/$AAB" "$ROOT/$APK"
fi
