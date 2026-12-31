#!/usr/bin/env bash
# Yayına hazır web sürümünü build/public içine çıkarır. Godot 4.8 ve web şablonları gerekir.
set -euo pipefail
cd "$(dirname "$0")"
godot="${GODOT:-godot}"
rm -rf build && mkdir -p build/public && touch build/.gdignore
"$godot" --headless --path . --import > /dev/null 2>&1 || true
"$godot" --headless --path . --export-release Web build/public/index.html
rm -f build/public/index.png
cp web/icon-180.png build/public/index.icon.png
cp web/icon-180.png build/public/index.apple-touch-icon.png
cp -r web/platform.js web/config.js web/lisanslar.txt web/manifest.webmanifest web/icon-180.png web/icon-512.png web/vendor build/public/
python3 tools/sayfalar.py build/public
for f in index.html index.js index.wasm index.pck; do test -s "build/public/$f" || { echo "Eksik dosya: $f" >&2; exit 1; }; done
