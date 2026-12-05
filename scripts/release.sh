#!/bin/bash
# Builds the downloadable GuitarLink.dmg: Developer ID signed, hardened runtime, notarized, stapled.
#
# You need, once:
#   1. A "Developer ID Application" certificate in your keychain (Xcode > Settings > Accounts >
#      Manage Certificates, or developer.apple.com).
#   2. A notarytool keychain profile:
#        xcrun notarytool store-credentials guitarlink-notary --apple-id <you> --team-id <team>
#      (it asks for an app-specific password; nothing is stored in this repo)
#
# Usage:
#   DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=guitarlink-notary scripts/release.sh
set -euo pipefail
cd "$(dirname "$0")/.."
: "${DEVELOPER_ID:?set DEVELOPER_ID to your Developer ID Application identity}"
: "${NOTARY_PROFILE:?set NOTARY_PROFILE to your notarytool keychain profile name}"

APP="build/GuitarLink.app"
ZIP="build/GuitarLink.zip"
DMG="build/GuitarLink.dmg"

swift test
CODESIGN_IDENTITY="-" scripts/build-app.sh GuitarLink release
codesign --force --options runtime --timestamp --entitlements Resources/GuitarLink.entitlements -s "$DEVELOPER_ID" "$APP"
codesign --verify --strict --verbose=2 "$APP"

rm -f "$ZIP" "$DMG"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"

STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname GuitarLink -srcfolder "$STAGE" -ov -format UDZO "$DMG"
codesign --force --timestamp -s "$DEVELOPER_ID" "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature -v "$DMG"
echo "release ready: $DMG"
