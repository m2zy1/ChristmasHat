#!/bin/bash
# Builds, signs, notarizes and zips a universal release.
# NOTARY_PROFILE names a keychain profile made by `notarytool store-credentials`.
set -euo pipefail
cd "$(dirname "$0")"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile}"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
export APP=build/release/ChristmasHat.app ARCHS="arm64 x86_64" RELEASE=1
SIGN_ID=${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/Developer ID Application/{print $2; exit}')}
: "${SIGN_ID:?No Developer ID Application certificate found}"
export SIGN_ID
./build.sh
ZIP="build/release/ChristmasHat-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
# Zip again so the download carries the notarization ticket.
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
shasum -a 256 "$ZIP"
