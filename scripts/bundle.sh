#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Prepvox
APP=build/Prepvox.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Prepvox" "$APP/Contents/MacOS/Prepvox"
strip -S "$APP/Contents/MacOS/Prepvox"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/Localization/*.lproj "$APP/Contents/Resources/"
cp Resources/Avatars/*.png "$APP/Contents/Resources/"
swift scripts/icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --options runtime --sign - --entitlements Resources/Prepvox.entitlements "$APP"
echo "$APP"
