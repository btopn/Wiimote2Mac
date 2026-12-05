#!/bin/bash
# Regenerates Resources/AppIcon.icns from the SwiftUI drawing in Sources/Wiimote2Mac/AppIconView.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
swift build -c release --product Wiimote2Mac
"$(swift build -c release --show-bin-path)/Wiimote2Mac" -RenderIcon "$WORK/icon_1024.png"
SET="$WORK/AppIcon.iconset"
mkdir "$SET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$WORK/icon_1024.png" --out "$SET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$WORK/icon_1024.png" --out "$SET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns
echo "wrote Resources/AppIcon.icns"
