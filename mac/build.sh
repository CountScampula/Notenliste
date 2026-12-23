#!/bin/bash
# Baut Notenliste.app (Universal: Apple Silicon + Intel) und daraus Notenliste-Mac.dmg / .zip.
# Läuft auf einem Mac mit Xcode-Kommandozeilenwerkzeugen:  ./mac/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:-1.0}"; BUILD="${2:-1}"
OUT=mac/build; APP="$OUT/Notenliste.app"
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for ARCH in arm64 x86_64; do
  swiftc -O -whole-module-optimization -target "$ARCH-apple-macos12.0" \
    -framework Cocoa -framework WebKit -framework LocalAuthentication -framework Security \
    mac/Sources/*.swift -o "$OUT/Notenliste-$ARCH"
done
lipo -create "$OUT/Notenliste-arm64" "$OUT/Notenliste-x86_64" -output "$APP/Contents/MacOS/Notenliste"

sed -e "s#<key>CFBundleShortVersionString</key><string>[^<]*</string>#<key>CFBundleShortVersionString</key><string>$VERSION</string>#" \
    -e "s#<key>CFBundleVersion</key><string>[^<]*</string>#<key>CFBundleVersion</key><string>$BUILD</string>#" \
    mac/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# App-Symbol aus icon-512.png
ICON="$OUT/AppIcon.iconset"; mkdir -p "$ICON"
for S in 16 32 128 256 512; do
  sips -z $S $S icon-512.png --out "$ICON/icon_${S}x${S}.png" >/dev/null
  D=$((S*2)); sips -z $D $D icon-512.png --out "$ICON/icon_${S}x${S}@2x.png" >/dev/null
done
iconutil -c icns "$ICON" -o "$APP/Contents/Resources/AppIcon.icns"

# Offline-Kopie für den allerersten Start ohne Internet
cp index.html "$APP/Contents/Resources/offline-index.html"

# Ad-hoc-Signatur (ohne Apple-Entwicklerkonto)
codesign --force --deep --sign - --timestamp=none "$APP"
codesign --verify --verbose "$APP"

( cd "$OUT" && ditto -c -k --keepParent Notenliste.app Notenliste-Mac.zip )
DMG="$OUT/dmg"; mkdir -p "$DMG"; cp -R "$APP" "$DMG/"; ln -s /Applications "$DMG/Programme"
hdiutil create -volname "Notenliste" -srcfolder "$DMG" -ov -format UDZO "$OUT/Notenliste-Mac.dmg" >/dev/null
echo "Fertig: $OUT/Notenliste-Mac.dmg"
