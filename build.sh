#!/bin/zsh
# Compile et assemble HiddenBar.app
#   ./build.sh            → build + installe dans /Applications + lance
#   ./build.sh --release  → build + zip dans build/ (pour une release GitHub / Homebrew)
set -e
cd "$(dirname "$0")"

VERSION="1.2.0"
BUILD_NUMBER="5"

BUILD_FLAGS=(-c release --arch arm64 --arch x86_64)
swift build "${BUILD_FLAGS[@]}"
# Le dossier de sortie change selon la version de Xcode : on le demande à SwiftPM.
BIN_DIR="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)"

APP="build/HiddenBar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/HiddenBar" "$APP/Contents/MacOS/HiddenBar"
# SwiftPM peut inscrire « SDK 13.0 » dans le binaire : macOS lancerait alors l'app en
# mode compatibilité (ancienne apparence). On inscrit le SDK réellement utilisé.
BIN="$APP/Contents/MacOS/HiddenBar"
vtool -set-build-version macos 13.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace -output "$BIN" "$BIN" 2>/dev/null
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>HiddenBar</string>
    <key>CFBundleIdentifier</key><string>com.noah.hiddenbar</string>
    <key>CFBundleExecutable</key><string>HiddenBar</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>fr</string></array>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key><string>com.noah.hiddenbar</string>
            <key>CFBundleURLSchemes</key><array><string>hiddenbar</string></array>
        </dict>
    </array>
</dict>
</plist>
PLIST

# En local, un vrai certificat garde l'autorisation Accessibilité d'un build à l'autre.
# Une release reste ad hoc : le certificat contient l'adresse e-mail du développeur.
IDENTITY="-"
if [[ "$1" != "--release" ]]; then
    FOUND=$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ {print $2; exit}')
    IDENTITY="${FOUND:--}"
fi
codesign --force --sign "$IDENTITY" "$APP" || codesign --force --sign - "$APP"

if [[ "$1" == "--release" ]]; then
    ZIP="build/HiddenBar-$VERSION.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    echo "OK → $ZIP"
    echo "sha256: $(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
    exit 0
fi

# Installe toujours au même endroit : sur macOS 27, MenuBarAgent mémorise
# la position des icônes par chemin d'app. Lancer une copie ailleurs
# (ex. build/) repartirait de zéro et « oublierait » les icônes cachées.
pkill -x HiddenBar || true
ditto "$APP" /Applications/HiddenBar.app
open /Applications/HiddenBar.app
echo "OK → /Applications/HiddenBar.app"
