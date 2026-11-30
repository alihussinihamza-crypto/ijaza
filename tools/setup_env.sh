#!/usr/bin/env bash
# يجهّز جهاز بناء لينكس (حاوية سحابية أو CI) لبناء «إجازة»:
# Godot + قوالب تصدير أندرويد + Android SDK + مفتاح توقيع التجربة + إعدادات محرر Godot.
# آمن للتكرار: يتخطى ما هو مثبّت.
#
# تحذير: يكتب إعدادات تصدير أندرويد في ملف إعدادات محرر Godot للمستخدم الحالي.
set -euo pipefail

GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
GODOT_DIR="${GODOT_DIR:-/opt/godot}"
ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
CMDLINE_TOOLS_ZIP="${CMDLINE_TOOLS_ZIP:-commandlinetools-linux-13114758_latest.zip}"
BUILD_TOOLS_VERSION="${BUILD_TOOLS_VERSION:-35.0.1}"
ANDROID_PLATFORM="${ANDROID_PLATFORM:-android-35}"
JAVA_HOME="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"

RELEASE_URL="https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-stable"
GODOT_BIN="$GODOT_DIR/bin/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
TEMPLATES_DIR="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
DEBUG_KEYSTORE="$HOME/.android/debug.keystore"

step() { printf '\n==> %s\n' "$1"; }
fetch() { curl -fsSL --retry 4 --retry-delay 3 -o "$2" "$1"; }

# يتحقق من ملف مُنزَّل مقابل مجاميع SHA-512 الرسمية.
verify_sum() {
  local file="$1" name="$2" expected actual
  expected="$(awk -v n="$name" '$2 == n {print $1}' "$GODOT_DIR/dl/SHA512-SUMS.txt")"
  actual="$(sha512sum "$file" | cut -d' ' -f1)"
  [[ -n "$expected" && "$expected" == "$actual" ]] || { echo "checksum mismatch for $name" >&2; exit 1; }
}

mkdir -p "$GODOT_DIR/dl" "$GODOT_DIR/bin" "$ANDROID_HOME"

step "Godot $GODOT_VERSION"
if [[ ! -x "$GODOT_BIN" || ! -f "$TEMPLATES_DIR/android_debug.apk" ]]; then
  fetch "$RELEASE_URL/SHA512-SUMS.txt" "$GODOT_DIR/dl/SHA512-SUMS.txt"
fi
if [[ ! -x "$GODOT_BIN" ]]; then
  fetch "$RELEASE_URL/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" "$GODOT_DIR/dl/godot.zip"
  verify_sum "$GODOT_DIR/dl/godot.zip" "Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
  unzip -q -o "$GODOT_DIR/dl/godot.zip" -d "$GODOT_DIR/bin"
  rm -f "$GODOT_DIR/dl/godot.zip"
fi
ln -sf "$GODOT_BIN" /usr/local/bin/godot
godot --version

step "Android export templates"
if [[ ! -f "$TEMPLATES_DIR/android_debug.apk" ]]; then
  fetch "$RELEASE_URL/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" "$GODOT_DIR/dl/templates.tpz"
  verify_sum "$GODOT_DIR/dl/templates.tpz" "Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
  mkdir -p "$TEMPLATES_DIR" "$GODOT_DIR/dl/tpl"
  unzip -q -o "$GODOT_DIR/dl/templates.tpz" 'templates/android*' 'templates/version.txt' -d "$GODOT_DIR/dl/tpl"
  mv -f "$GODOT_DIR/dl/tpl/templates/"* "$TEMPLATES_DIR/"
  rm -rf "$GODOT_DIR/dl/templates.tpz" "$GODOT_DIR/dl/tpl"
fi
ls "$TEMPLATES_DIR"

step "Android SDK"
SDKMANAGER="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
if [[ ! -x "$SDKMANAGER" ]]; then
  fetch "https://dl.google.com/android/repository/$CMDLINE_TOOLS_ZIP" "$ANDROID_HOME/cmdline.zip"
  rm -rf "$ANDROID_HOME/cmdline-tools"
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  unzip -q -o "$ANDROID_HOME/cmdline.zip" -d "$ANDROID_HOME/cmdline-tools"
  mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
  rm -f "$ANDROID_HOME/cmdline.zip"
fi
if [[ ! -x "$ANDROID_HOME/build-tools/$BUILD_TOOLS_VERSION/apksigner" || ! -d "$ANDROID_HOME/platforms/$ANDROID_PLATFORM" ]]; then
  yes | "$SDKMANAGER" --sdk_root="$ANDROID_HOME" --licenses >/dev/null 2>&1 || true
  "$SDKMANAGER" --sdk_root="$ANDROID_HOME" \
    "platform-tools" "build-tools;$BUILD_TOOLS_VERSION" "platforms;$ANDROID_PLATFORM" >/dev/null 2>&1
fi
ls "$ANDROID_HOME/build-tools"

step "Debug keystore"
if [[ ! -f "$DEBUG_KEYSTORE" ]]; then
  mkdir -p "$(dirname "$DEBUG_KEYSTORE")"
  keytool -genkeypair -keyalg RSA -alias androiddebugkey -keypass android -storepass android \
    -keystore "$DEBUG_KEYSTORE" -dname "CN=Android Debug,O=Android,C=US" -validity 9999 \
    -deststoretype pkcs12 >/dev/null 2>&1
fi
ls "$DEBUG_KEYSTORE"

step "Godot editor settings for Android export"
SETTINGS="$HOME/.config/godot/editor_settings-${GODOT_VERSION%.*}.tres"
mkdir -p "$(dirname "$SETTINGS")"
[[ -f "$SETTINGS" ]] || printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n' >"$SETTINGS"
sed -i '/^export\/android\//d' "$SETTINGS"
cat >>"$SETTINGS" <<EOF
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$JAVA_HOME"
export/android/debug_keystore = "$DEBUG_KEYSTORE"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
EOF
grep '^export/android/' "$SETTINGS"

printf '\nSETUP OK\n'
