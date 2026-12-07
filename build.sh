#!/bin/bash
# Kara Delik.app'i derler: ./build.sh  →  build/Kara Delik.app
set -euo pipefail
cd "$(dirname "$0")"
APP="build/Kara Delik.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o "$APP/Contents/MacOS/KaraDelik"
cp Info.plist "$APP/Contents/Info.plist"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/"
codesign --force --deep -s - "$APP" >/dev/null 2>&1
echo "Hazır: $APP"
