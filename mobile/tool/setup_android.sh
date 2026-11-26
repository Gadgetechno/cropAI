#!/usr/bin/env sh
# Generate the Android platform folder (not committed) and apply CropCare settings.
# Run from mobile/:  sh tool/setup_android.sh
set -e
cd "$(dirname "$0")/.."

flutter create --platforms=android --org org.cropcare --project-name cropcare .

MAIN=android/app/src/main/AndroidManifest.xml
DEBUG=android/app/src/debug/AndroidManifest.xml

# Release builds need INTERNET (Flutter only adds it to debug/profile) and notification permission (API 33+).
if ! grep -q 'android.permission.INTERNET' "$MAIN"; then
  sed -i.bak 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application#' "$MAIN"
fi
# Cleartext HTTP only for local development against http://10.0.2.2:8000 (debug builds only).
if ! grep -q 'usesCleartextTraffic' "$DEBUG"; then
  sed -i.bak 's#</manifest>#    <application android:usesCleartextTraffic="true"/>\n</manifest>#' "$DEBUG"
fi

# LiteRT runtime + plugins need a modern minSdk.
for f in android/app/build.gradle android/app/build.gradle.kts; do
  [ -f "$f" ] && sed -i.bak -E 's/minSdk( =|) .*/minSdk\1 26/' "$f"
done
rm -f android/app/src/main/AndroidManifest.xml.bak android/app/src/debug/AndroidManifest.xml.bak android/app/build.gradle*.bak

echo "Android project ready. Optional push: run 'flutterfire configure' (see README)."
