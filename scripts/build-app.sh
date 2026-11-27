#!/bin/zsh
# Monta o BetterMouse.app: compila em release e gera um .app assinado.
# Saída: build/BetterMouse.app
#
#   scripts/build-app.sh            # release
#   scripts/build-app.sh --debug    # debug
set -euo pipefail
export PATH=/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin
cd "${0:a:h}/.."

CONFIG=release
[[ "${1:-}" == "--debug" ]] && CONFIG=debug

echo "1/4 Swift ($CONFIG)"
swift build -c "$CONFIG" --product BetterMouse
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

echo "2/4 BetterMouse.app"
APP=build/BetterMouse.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/BetterMouse" "$APP/Contents/MacOS/BetterMouse"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
VERSION="$(git describe --tags --always 2>/dev/null || echo dev)"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>BetterMouse</string>
  <key>CFBundleDisplayName</key><string>BetterMouse</string>
  <key>CFBundleIdentifier</key><string>dev.marcofilho.bettermouse</string>
  <key>CFBundleExecutable</key><string>BetterMouse</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

if security find-identity -v -p codesigning | grep -q "Falai Dev"; then
  IDENTITY="Falai Dev"
else
  IDENTITY="-"
fi
echo "3/4 assinatura ($IDENTITY)"
codesign --force --deep --sign "$IDENTITY" "$APP" >/dev/null
echo "4/4 pronto: $PWD/$APP"
