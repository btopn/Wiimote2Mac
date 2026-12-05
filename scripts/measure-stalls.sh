#!/bin/bash
# Prints how often a connected Wiimote's input stalls. Listens only, so Wiimote2Mac can stay open.
# Usage: scripts/measure-stalls.sh [seconds]
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product StallProbe >/dev/null
"$(swift build -c release --show-bin-path)/StallProbe" "${1:-30}"
