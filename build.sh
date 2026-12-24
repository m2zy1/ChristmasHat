#!/bin/bash
# Builds build/ChristmasHat.app. Optional settings:
#   SIGN_ID  signing identity      ARCHS  e.g. "arm64 x86_64"
#   APP      output path           RELEASE=1  hardened runtime and timestamp
set -euo pipefail
cd "$(dirname "$0")"
APP=${APP:-build/ChristmasHat.app}
rm -rf "$APP" build/AppIcon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
SLICES=()
for ARCH in ${ARCHS:-$(uname -m)}; do
  swiftc -O -swift-version 5 -target "$ARCH-apple-macos14.0" Sources/*.swift -o "build/ChristmasHat-$ARCH"
  SLICES+=("build/ChristmasHat-$ARCH")
done
lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/ChristmasHat"
swiftc Tools/icon.swift -o build/icon
build/icon Assets/hat.svg build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp Info.plist "$APP/Contents/"
cp LICENSE "$APP/Contents/Resources/"
cp -R Assets "$APP/Contents/Resources/Assets"
# A real identity keeps the Accessibility permission across rebuilds.
# Ad-hoc signing works too, but macOS asks again after every build.
ID=${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')}
FLAGS=()
[ -n "${RELEASE:-}" ] && FLAGS=(--options runtime --timestamp)
codesign --force ${FLAGS[@]+"${FLAGS[@]}"} --sign "${ID:--}" "$APP"
echo "Built $APP"
