#!/bin/bash
# Compila Afar y crea build/Afar.app (firma ad-hoc, uso personal).
# Uso: ./build.sh            -> solo compila
#      ./build.sh install    -> compila e instala en /Applications
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Afar.app"
# Sonidos propios en Resources/Sonidos. Para regenerarlos: swift Tools/make-sounds.swift Resources/Sonidos

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Afar"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# `swift build` marca la app como hecha para macOS 14 y el Mac la dibuja con el diseño antiguo. Aquí se anota la versión real
# de las herramientas, para que use Liquid Glass. El mínimo (14.0) no cambia.
vtool -set-build-version macos 14.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace -output "$APP/Contents/MacOS/Afar" "$BIN" 2>/dev/null
chmod +x "$APP/Contents/MacOS/Afar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Versión: el número visible sale del archivo VERSION; el número interno (build) es la cantidad de commits.
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
cp Resources/Sonidos/*.wav "$APP/Contents/Resources/"
# Traducciones: una carpeta por idioma
xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory "$APP/Contents/Resources"
# Rutas completas en actool: lo atiende un servicio común, que puede seguir en la carpeta de otro proyecto.
# Icono (Icon Composer → Assets.car para macOS 26+ y Afar.icns para versiones anteriores)
xcrun actool "$PWD/Resources/Afar.icon" --compile "$PWD/$APP/Contents/Resources" --app-icon Afar \
  --platform macosx --minimum-deployment-target 14.0 \
  --output-partial-info-plist "$PWD/build/icon-partial.plist" >/dev/null
codesign --force --sign - --options runtime "$APP"
codesign --verify --verbose "$APP"
echo "Listo: $APP (versión $VERSION, build $BUILD)"

if [ "${1:-}" = "install" ]; then
  pkill -x Afar 2>/dev/null || true
  sleep 1
  rm -rf /Applications/Afar.app
  cp -R "$APP" /Applications/Afar.app
  open /Applications/Afar.app
  echo "Instalado en /Applications/Afar.app"
fi
