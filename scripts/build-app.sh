#!/bin/bash
# Usage: scripts/build-app.sh <ProductName> [debug|release]
# Builds the SwiftPM product and wraps it in build/<ProductName>.app, signed for local development.
# CODESIGN_IDENTITY overrides the signing identity. A stable identity matters: ad hoc signing ("-")
# makes macOS forget the Accessibility and Bluetooth grants on every rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."
NAME="${1:?product name required}"
CONFIG="${2:-release}"
if [ -z "${CODESIGN_IDENTITY:-}" ]; then
    CODESIGN_IDENTITY="$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')"
    CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
fi
if [ "$NAME" = "Wiimote2Mac" ]; then BUNDLE_ID="dev.wiimote2mac.app"; else BUNDLE_ID="dev.wiimote2mac.$(echo "$NAME" | tr '[:upper:]' '[:lower:]')"; fi

swift build -c "$CONFIG" --product "$NAME"
APP="build/$NAME.app"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c "$CONFIG" --show-bin-path)/$NAME" "$APP/Contents/MacOS/$NAME"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
sed -e "s/__NAME__/$NAME/g" -e "s/__BUNDLE_ID__/$BUNDLE_ID/g" Resources/Info.plist > "$APP/Contents/Info.plist"
# HARDENED=1 signs the way a release is signed (hardened runtime + entitlements) so that
# configuration can be tested locally before notarizing.
if [ "${HARDENED:-0}" = "1" ]; then
    codesign --force --options runtime --entitlements Resources/Wiimote2Mac.entitlements -s "$CODESIGN_IDENTITY" "$APP"
else
    codesign --force -s "$CODESIGN_IDENTITY" "$APP"
fi
echo "built $APP"
