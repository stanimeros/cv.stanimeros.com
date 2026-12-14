#!/usr/bin/env bash
# Render scripts/og.html to src/og.png (1200x630 link-preview image) with headless Chrome.
set -euo pipefail
cd "$(dirname "$0")/.."
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
"$chrome" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
  --window-size=1200,630 --virtual-time-budget=5000 \
  --screenshot="$PWD/src/og.png" "file://$PWD/scripts/og.html" 2>/dev/null
echo "✓ src/og.png"
