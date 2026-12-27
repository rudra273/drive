#!/bin/bash
# Builds the signed Google Play bundle: builds/drive-odyssey.aab
# The first run creates your upload key and asks you to choose its password. BACK UP the key file and the password.
set -e; cd "$(dirname "$0")/.."
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
# Optional local settings, never committed: UPLOAD_KEY=<path> and UPLOAD_ALIAS=<name> to use a key you already have.
[ -f .tools/release.env ] && . .tools/release.env
KEY="${UPLOAD_KEY:-$HOME/.android/drive-odyssey-upload.keystore}"; USER_ALIAS="${UPLOAD_ALIAS:-upload}"
if [ ! -f "$KEY" ] && [ -n "$UPLOAD_KEY" ]; then echo "Key not found: $KEY"; exit 1; fi
if [ ! -f "$KEY" ]; then
  echo "No upload key yet. Creating $KEY"
  echo "Choose a password of at least 6 characters. Typing stays hidden."
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$KEY" -storetype PKCS12 -alias "$USER_ALIAS" -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Drive Odyssey"
  echo "Key created. Copy it somewhere safe outside this Mac."
fi
# The password comes from a Mac window, or from the Keychain once you chose to save it there. It is never printed or written to a file.
# To forget it: security delete-generic-password -s "Drive Odyssey upload key"
SAVED="Drive Odyssey upload key"
opens(){ [ -n "$UPLOAD_PASSWORD" ] && "$JAVA_HOME/bin/keytool" -list -keystore "$KEY" -alias "$USER_ALIAS" -storepass:env UPLOAD_PASSWORD >/dev/null 2>&1; }
ask(){ osascript - "$1" <<'WINDOW'
on run argv
	activate
	set r to display dialog (item 1 of argv) default answer "" with hidden answer with title "Drive Odyssey release" buttons {"Cancel", "Use once", "Save and build"} default button 3 cancel button 1
	return (button returned of r) & linefeed & (text returned of r)
end run
WINDOW
}
export UPLOAD_PASSWORD
[ -n "$UPLOAD_PASSWORD" ] || UPLOAD_PASSWORD="$(security find-generic-password -s "$SAVED" -a "$USER_ALIAS" -w 2>/dev/null || true)"
TEXT="Password of your upload key. Save and build keeps it in this Mac's Keychain, so you are not asked again."
until opens; do
  echo "Waiting for your password in the window that opened."
  R="$(ask "$TEXT" 2>/dev/null)" || { echo "Cancelled. Nothing was built."; exit 1; }
  UPLOAD_PASSWORD="${R#*$'\n'}"
  if opens && [ "${R%%$'\n'*}" = "Save and build" ]; then
    Q="${UPLOAD_PASSWORD//\\/\\\\}"; Q="${Q//\"/\\\"}"
    # through stdin, so that it does not show in the list of running programs
    printf 'add-generic-password -U -s "%s" -a "%s" -w "%s"\n' "$SAVED" "$USER_ALIAS" "$Q" | security -i >/dev/null 2>&1
    if [ "$(security find-generic-password -s "$SAVED" -a "$USER_ALIAS" -w 2>/dev/null)" = "$UPLOAD_PASSWORD" ]; then echo "Saved in the Keychain."; else echo "Could not save it in the Keychain; used once."; fi
    unset Q
  fi
  unset R; TEXT="That password does not open the key. Please try again."
done
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEY" GODOT_ANDROID_KEYSTORE_RELEASE_USER="$USER_ALIAS" GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$UPLOAD_PASSWORD"
OUT="${1:-builds/drive-odyssey.aab}"; case "$OUT" in /*) ;; *) OUT="$PWD/$OUT";; esac; rm -f "$OUT"
# Gentle on the computer: low priority, two build workers, and nothing left running afterwards.
export GRADLE_OPTS="-Dorg.gradle.workers.max=2 -Dorg.gradle.daemon=false"
echo "Building quietly in the background. This takes a few minutes; you can keep using the Mac."
HEAVY_MAX=1800 taskpolicy -c utility tools/heavy.sh godot --headless --export-release "Play Store" "$OUT" 2>&1 | grep -E "ERROR|SCRIPT|FAIL|went wrong|BUILD|Could not" | grep -v "BPTC" || true
[ -f "$OUT" ] || { echo "The bundle was not built."; exit 1; }
"$JAVA_HOME/bin/jarsigner" -verify "$OUT" | grep -m1 -E "verified|unsigned"
echo "Ready to upload: $OUT ($(du -h "$OUT" | cut -f1))"
