#!/bin/bash
# Builds the signed Google Play bundle: builds/drive-odyssey.aab
# The first run creates your upload key and asks you to choose its password. BACK UP the key file and the password.
set -e; cd "$(dirname "$0")/.."
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
KEY="${UPLOAD_KEY:-$HOME/.android/drive-odyssey-upload.keystore}"; USER_ALIAS="${UPLOAD_ALIAS:-upload}"
if [ ! -f "$KEY" ]; then
  echo "No upload key yet. Creating $KEY"
  echo "Choose a password of at least 6 characters. Typing stays hidden."
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$KEY" -storetype PKCS12 -alias "$USER_ALIAS" -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Drive Odyssey"
  echo "Key created. Copy it somewhere safe outside this Mac."
fi
if [ -z "$UPLOAD_PASSWORD" ]; then read -r -s -p "Upload key password: " UPLOAD_PASSWORD; echo; fi
export UPLOAD_PASSWORD
"$JAVA_HOME/bin/keytool" -list -keystore "$KEY" -alias "$USER_ALIAS" -storepass:env UPLOAD_PASSWORD >/dev/null || { echo "That password does not open the key."; exit 1; }
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEY" GODOT_ANDROID_KEYSTORE_RELEASE_USER="$USER_ALIAS" GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$UPLOAD_PASSWORD"
OUT="${1:-builds/drive-odyssey.aab}"; case "$OUT" in /*) ;; *) OUT="$PWD/$OUT";; esac; rm -f "$OUT"
HEAVY_MAX=900 tools/heavy.sh godot --headless --export-release "Play Store" "$OUT" 2>&1 | grep -E "ERROR|SCRIPT|FAIL|went wrong|BUILD|Could not" | grep -v "BPTC" || true
[ -f "$OUT" ] || { echo "The bundle was not built."; exit 1; }
"$JAVA_HOME/bin/jarsigner" -verify "$OUT" | grep -m1 -E "verified|unsigned"
echo "Ready to upload: $OUT ($(du -h "$OUT" | cut -f1))"
