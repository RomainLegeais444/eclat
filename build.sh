#!/bin/bash
# Compile Éclat et assemble l'application dans ./Eclat.app
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP="Eclat.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Eclat" "$APP/Contents/MacOS/Eclat"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Éclat</string>
    <key>CFBundleDisplayName</key><string>Éclat</string>
    <key>CFBundleIdentifier</key><string>studio.liberum.eclat</string>
    <key>CFBundleExecutable</key><string>Eclat</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleDevelopmentRegion</key><string>fr</string>
    <key>CFBundleLocalizations</key><array><string>fr</string></array>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0.1</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSAppleEventsUsageDescription</key><string>Éclat demande ton mot de passe administrateur pour les tâches de maintenance que tu lances.</string>
</dict>
</plist>
PLIST
xattr -cr "$APP"
# Signature stable si le certificat local « Eclat Dev » existe, sinon signature ad hoc.
if security find-identity -v -p codesigning 2>/dev/null | grep -q "Eclat Dev"; then
    codesign --force --deep --sign "Eclat Dev" "$APP"
else
    codesign --force --deep --sign - "$APP"
fi
echo "OK : $(pwd)/$APP"
