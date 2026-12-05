#!/bin/bash
# Builds build/Wiimote2Mac.dmg, the download people install from.
#
# By default the app is ad hoc signed (with the hardened runtime) and NOT notarized by Apple. It works, but the first time
# someone opens it macOS says it can't verify the developer, and they have to allow it once under
# System Settings > Privacy & Security > Open Anyway. The README walks through that.
#
# To produce a notarized build instead (opens with no warning), set both of these:
#   DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)"
#   NOTARY_PROFILE=<a profile saved with `xcrun notarytool store-credentials`>
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Wiimote2Mac.app"
DMG="build/Wiimote2Mac.dmg"

swift test
# Hardened runtime even when ad hoc signed: the app holds the Accessibility permission, and the
# hardened runtime stops other software from loading code into it.
HARDENED=1 CODESIGN_IDENTITY="-" scripts/build-app.sh Wiimote2Mac release

if [ -n "${DEVELOPER_ID:-}" ] && [ -n "${NOTARY_PROFILE:-}" ]; then
    codesign --force --options runtime --timestamp --entitlements Resources/Wiimote2Mac.entitlements -s "$DEVELOPER_ID" "$APP"
    ZIP="build/Wiimote2Mac.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
fi
codesign --verify --strict "$APP"

STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Wiimote2Mac" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

if [ -n "${DEVELOPER_ID:-}" ] && [ -n "${NOTARY_PROFILE:-}" ]; then
    codesign --force --timestamp -s "$DEVELOPER_ID" "$DMG"
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
fi
echo "release ready: $DMG"
