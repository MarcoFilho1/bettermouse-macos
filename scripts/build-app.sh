#!/bin/zsh
# Monta o BetterMouse.app: compila e gera um .app assinado.
# Saída: build/BetterMouse.app
#
#   scripts/build-app.sh               # release, só a arquitetura deste Mac
#   scripts/build-app.sh --universal   # release, Apple Silicon + Intel (para distribuir)
#   scripts/build-app.sh --debug       # debug
#
# Variáveis opcionais:
#   SIGN_IDENTITY   identidade de assinatura (padrão: "Falai Dev" se existir; senão "-", assinatura ad hoc)
#   BUNDLE_ID       identificador do app (padrão: dev.marcofilho.bettermouse)
#   APP_VERSION     versão mostrada no app (padrão: 0.1.0)
set -euo pipefail
export PATH=/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin
cd "${0:a:h}/.."

CONFIG=release
UNIVERSAL=0
for ARG in "$@"; do
  case "$ARG" in
    --debug) CONFIG=debug ;;
    --universal) UNIVERSAL=1 ;;
    *) echo "opção desconhecida: $ARG" >&2; exit 2 ;;
  esac
done
BUNDLE_ID="${BUNDLE_ID:-dev.marcofilho.bettermouse}"
APP_VERSION="${APP_VERSION:-0.1.0}"

# Universal: compila cada arquitetura com o seu triple e junta com lipo
# (o "--arch a --arch b" do SwiftPM pede o xcbuild do Xcode, que as Command Line Tools não têm).
BIN_OUT="$(mktemp -d)/BetterMouse"
if (( UNIVERSAL )); then
  echo "1/4 Swift ($CONFIG, arm64 + x86_64)"
  PARTS=()
  for TRIPLE in arm64-apple-macosx14.0 x86_64-apple-macosx14.0; do
    swift build -c "$CONFIG" --product BetterMouse --triple "$TRIPLE"
    PARTS+=("$(swift build -c "$CONFIG" --triple "$TRIPLE" --show-bin-path)/BetterMouse")
  done
  lipo -create "${PARTS[@]}" -output "$BIN_OUT"
else
  echo "1/4 Swift ($CONFIG)"
  swift build -c "$CONFIG" --product BetterMouse
  cp "$(swift build -c "$CONFIG" --show-bin-path)/BetterMouse" "$BIN_OUT"
fi

echo "2/4 BetterMouse.app"
APP=build/BetterMouse.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_OUT" "$APP/Contents/MacOS/BetterMouse"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp LICENSE THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/"
BUILD="$(git describe --tags --always 2>/dev/null || echo dev)"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
  <key>CFBundleLocalizations</key><array><string>pt-BR</string></array>
  <key>CFBundleName</key><string>BetterMouse</string>
  <key>CFBundleDisplayName</key><string>BetterMouse</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>BetterMouse</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${APP_VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  IDENTITY="$SIGN_IDENTITY"
elif security find-identity -v -p codesigning | grep -q "Falai Dev"; then
  IDENTITY="Falai Dev"
else
  IDENTITY="-"
fi
echo "3/4 assinatura ($IDENTITY)"
codesign --force --options runtime --sign "$IDENTITY" "$APP" >/dev/null
echo "4/4 pronto: $PWD/$APP"
