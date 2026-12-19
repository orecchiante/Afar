#!/bin/bash
# Compila Descanso y crea build/Descanso.app (firma ad-hoc, uso personal).
# Uso: ./build.sh            -> solo compila
#      ./build.sh install    -> compila e instala en /Applications
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Descanso.app"
# Sonido de inicio de pausa (campanilla). Para regenerarlo: swift Tools/make-sounds.swift <carpeta>
if [ ! -f Resources/sonido.wav ]; then
  TMP="$(mktemp -d)"; swift Tools/make-sounds.swift "$TMP" >/dev/null
  cp "$TMP/2-campanilla.wav" Resources/sonido.wav; rm -rf "$TMP"
fi

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Descanso"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Descanso"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Versión: el número visible sale del archivo VERSION; el número interno (build) es la cantidad de commits.
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
cp Resources/sonido.wav "$APP/Contents/Resources/sonido.wav"
# Icono (Icon Composer → Assets.car para macOS 26+ y Descanso.icns para versiones anteriores)
xcrun actool Resources/Descanso.icon --compile "$APP/Contents/Resources" --app-icon Descanso \
  --platform macosx --minimum-deployment-target 13.0 \
  --output-partial-info-plist build/icon-partial.plist >/dev/null
codesign --force --sign - --options runtime "$APP"
codesign --verify --verbose "$APP"
echo "Listo: $APP (versión $VERSION, build $BUILD)"

if [ "${1:-}" = "install" ]; then
  pkill -x Descanso 2>/dev/null || true
  sleep 1
  rm -rf /Applications/Descanso.app
  cp -R "$APP" /Applications/Descanso.app
  open /Applications/Descanso.app
  echo "Instalado en /Applications/Descanso.app"
fi
