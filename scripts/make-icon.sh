#!/bin/zsh
# Gera Resources/AppIcon.icns a partir do símbolo (Sources/BetterMouse/ScrollGlyph.swift).
set -euo pipefail
cd "${0:a:h}/.."
TMP="$(mktemp -d)"
cp scripts/make-icon.swift "$TMP/main.swift"
swiftc -O "$TMP/main.swift" Sources/BetterMouse/ScrollGlyph.swift -o "$TMP/make-icon"
"$TMP/make-icon" "$TMP/AppIcon.iconset"
mkdir -p Resources
iconutil -c icns "$TMP/AppIcon.iconset" -o Resources/AppIcon.icns
cp "$TMP/AppIcon.iconset/icon_512x512@2x.png" Resources/AppIcon-1024.png
rm -rf "$TMP"
echo "Resources/AppIcon.icns pronto"
