#!/usr/bin/env bash
# ينشئ مفتاح الرفع (upload key) لإصدارات «إجازة» على Google Play، خارج المستودع.
#
#   tools/make_release_key.sh              -> ~/.ijaza/upload.keystore
#   tools/make_release_key.sh <مجلد>       -> <مجلد>/upload.keystore
#
# يكتب بجانب المفتاح ملف upload.env (صلاحية 600) فيه المسار والاسم المستعار وكلمة سر عشوائية،
# ويقرؤه tools/build.sh --release. لا يكتب فوق مفتاح موجود أبداً: ضياع المفتاح أو تبديله يعني
# أن التحديثات لن تُقبل (انظر docs/RELEASE.md).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEY_DIR="${1:-${IJAZA_KEY_DIR:-$HOME/.ijaza}}"
ALIAS="upload"
DNAME="${IJAZA_KEY_DNAME:-CN=Ijaza, O=Ijaza, C=IQ}"

fail() { printf 'KEY NOT CREATED: %s\n' "$1" >&2; exit 1; }

command -v keytool >/dev/null || fail "keytool not found (install a JDK)"
KEY_DIR="$(realpath -m "$KEY_DIR")"
KEYSTORE="$KEY_DIR/upload.keystore"
ENV_FILE="$KEY_DIR/upload.env"

# المفتاح داخل المستودع قد يُرفع خطأً إلى GitHub، والمستودع عام.
case "$KEY_DIR/" in
  "$ROOT"/*) fail "$KEY_DIR is inside the repository. Keep the key outside it." ;;
esac
[[ -e "$KEYSTORE" ]] && fail "$KEYSTORE already exists. Refusing to overwrite an upload key."
[[ -e "$ENV_FILE" ]] && fail "$ENV_FILE already exists. Refusing to overwrite it."

mkdir -p "$KEY_DIR"
chmod 700 "$KEY_DIR"
umask 077
# كلمة سر من 32 حرفاً وعدداً من مولّد النظام، بلا رموز تكسر ملف الإعداد أو الصدفة.
PASSWORD="$(python3 -c 'import secrets, string; a = string.ascii_letters + string.digits; print("".join(secrets.choice(a) for _ in range(32)))')"
[[ ${#PASSWORD} -eq 32 ]] || fail "could not generate a password"
export PASSWORD  # يُمرَّر إلى keytool من البيئة لا من سطر الأوامر، فلا يظهر في قائمة العمليات.

# PKCS12 يجعل كلمة سر المخزن والمفتاح واحدة، وهذا ما يفترضه Godot.
# الصلاحية 10000 يوم (نحو 27 سنة): Google Play يطلب أن تتجاوز سنة 2033.
keytool -genkeypair -v -storetype PKCS12 -keystore "$KEYSTORE" -alias "$ALIAS" \
  -keyalg RSA -keysize 4096 -validity 10000 -dname "$DNAME" \
  -storepass:env PASSWORD -keypass:env PASSWORD >/dev/null 2>&1 \
  || { rm -f "$KEYSTORE"; fail "keytool failed"; }

cat >"$ENV_FILE" <<EOF
# مفتاح رفع «إجازة». سرّي: لا يُرفع إلى أي مستودع، ويُحفظ مع المفتاح في نسخة احتياطية.
GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$KEYSTORE
GODOT_ANDROID_KEYSTORE_RELEASE_USER=$ALIAS
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=$PASSWORD
EOF
chmod 600 "$KEYSTORE" "$ENV_FILE"

echo "upload key:  $KEYSTORE"
echo "secrets:     $ENV_FILE (mode 600)"
keytool -list -v -keystore "$KEYSTORE" -storepass:env PASSWORD 2>/dev/null \
  | grep -E "^(Alias name|Valid from|\s*SHA256):" || true
echo
echo "BACK UP BOTH FILES NOW (outside this machine). Without them the app cannot be updated."
