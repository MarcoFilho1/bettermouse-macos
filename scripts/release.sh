#!/bin/zsh
# Gera o zip para a página de Releases do GitHub: app universal (Apple Silicon + Intel).
# Saída: build/BetterMouse.zip (nome fixo: o site e o README apontam para ele)
#
#   APP_VERSION=0.1.0 scripts/release.sh
set -euo pipefail
cd "${0:a:h}/.."
APP_VERSION="${APP_VERSION:-0.1.0}"
APP_VERSION="$APP_VERSION" scripts/build-app.sh --universal
ZIP="build/BetterMouse.zip"
rm -f "$ZIP"
ditto -c -k --norsrc --noextattr --keepParent build/BetterMouse.app "$ZIP"
# Confere como quem baixa: descompacta com o unzip comum e valida a assinatura.
CHECK="$(mktemp -d)"
/usr/bin/unzip -q "$ZIP" -d "$CHECK"
codesign --verify --strict "$CHECK/BetterMouse.app"
rm -rf "$CHECK"
lipo -archs build/BetterMouse.app/Contents/MacOS/BetterMouse
shasum -a 256 "$ZIP"
echo "pronto: $PWD/$ZIP"
