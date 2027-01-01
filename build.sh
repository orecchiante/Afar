#!/bin/bash
# Compila Afar y crea build/Afar.app (firma ad-hoc, sin cuenta de desarrollador de Apple).
# Uso: ./build.sh            -> solo compila, para este Mac
#      ./build.sh install    -> compila e instala en /Applications
#      ./build.sh dmg        -> compila para Apple y para Intel, y crea build/Afar-<versión>.dmg
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Afar.app"
# Sonidos propios en Resources/Sonidos. Para regenerarlos: swift Tools/make-sounds.swift Resources/Sonidos

fail() { printf '\n✗ %s\n' "$@" >&2; exit 1; }
# Ejecuta una herramienta en silencio y, si falla, muestra lo que dijo.
quiet() {
  local out
  out="$("$@" 2>&1)" || { printf '%s\n' "$out" >&2; fail "Falló «$2». / “$2” failed."; }
}

# Hace falta Xcode completo: las herramientas de línea de comandos no traen las del icono ni las de las traducciones.
XCODE="$(xcodebuild -version 2>/dev/null | awk 'NR == 1 { split($2, v, "."); print v[1] }' || true)"
if [ "${XCODE:-0}" -lt 26 ]; then
  fail "Afar necesita Xcode 26 o posterior. Instálalo desde la App Store y ábrelo una vez.
  Si ya lo tienes, elígelo con: sudo xcode-select -s /Applications/Xcode.app" \
       "Afar needs Xcode 26 or later. Install it from the App Store and open it once.
  If you already have it, select it with: sudo xcode-select -s /Applications/Xcode.app"
fi

mkdir -p build
BIN="build/Afar-bin"
if [ "${1:-}" = "dmg" ]; then
  SLICES=()
  for ARCH in arm64 x86_64; do
    TARGET=(-c release --triple "$ARCH-apple-macosx14.0")
    swift build "${TARGET[@]}"
    cp "$(swift build "${TARGET[@]}" --show-bin-path)/Afar" "$BIN-$ARCH"
    SLICES+=("$BIN-$ARCH")
  done
  lipo -create "${SLICES[@]}" -output "$BIN"
else
  swift build -c release
  cp "$(swift build -c release --show-bin-path)/Afar" "$BIN"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# `swift build` marca la app como hecha para macOS 14 y el Mac la dibuja con el diseño antiguo. Aquí se anota la versión real
# de las herramientas, para que use Liquid Glass. El mínimo (14.0) no cambia.
quiet xcrun vtool -set-build-version macos 14.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace -output "$APP/Contents/MacOS/Afar" "$BIN"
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
quiet xcrun actool "$PWD/Resources/Afar.icon" --compile "$PWD/$APP/Contents/Resources" --app-icon Afar \
  --platform macosx --minimum-deployment-target 14.0 \
  --output-partial-info-plist "$PWD/build/icon-partial.plist"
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

if [ "${1:-}" = "dmg" ]; then
  DMG="build/Afar-$VERSION.dmg"
  rm -rf build/dmg "$DMG"
  mkdir build/dmg
  cp -R "$APP" build/dmg/
  ln -s /Applications build/dmg/Applications
  hdiutil create -volname Afar -srcfolder build/dmg -fs HFS+ -format UDZO "$DMG"
  rm -rf build/dmg
  echo "Listo: $DMG"
fi
