#!/bin/bash
# Builds build/ChristmasHat.app. Set SIGN_ID to choose a signing identity.
set -euo pipefail
cd "$(dirname "$0")"
APP=build/ChristmasHat.app
rm -rf "$APP" build/AppIcon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o "$APP/Contents/MacOS/ChristmasHat"
swiftc Tools/icon.swift -o build/icon
build/icon Assets/hat.svg build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp Info.plist "$APP/Contents/"
cp LICENSE "$APP/Contents/Resources/"
cp -R Assets "$APP/Contents/Resources/Assets"
# A real identity keeps the Accessibility permission across rebuilds.
# Ad-hoc signing works too, but macOS asks again after every build.
ID=${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')}
codesign --force --sign "${ID:--}" "$APP"
echo "Built $APP"
