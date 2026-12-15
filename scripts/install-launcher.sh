#!/bin/bash
# Build "RetroArch Arcade.app" (tools/arcade-launcher) and install it in /Applications.
# It opens RetroArch with the display in its 1:1 mode and gives the display back when RetroArch ends.
# Writes only /Applications/RetroArch Arcade.app. Needs the Xcode Command Line Tools.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NAME="RetroArch Arcade"
BUILD="$REPO/build/arcade-launcher"
APP="$BUILD/$NAME.app"
DEST="/Applications/$NAME.app"
RA_ICON="/Applications/RetroArch.app/Contents/Resources/AppIcon.icns"
[[ -f "$RA_ICON" ]] || { echo "error: RetroArch is not installed (scripts/install-retroarch.sh)" >&2; exit 1; }

rm -rf "$BUILD"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O "$REPO/tools/arcade-launcher/main.swift" -o "$APP/Contents/MacOS/$NAME"
swiftc -O "$REPO/tools/arcade-launcher/make-icon.swift" -o "$BUILD/make-icon"
"$BUILD/make-icon" "$RA_ICON" "$BUILD/AppIcon.iconset"
iconutil -c icns "$BUILD/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>io.github.mbarradev-debug.retroarch-arcade</string>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
rm -rf "$DEST"
cp -R "$APP" "$DEST"
touch "$DEST"   # refresh the icon in Finder and Spotlight
echo "Installed $DEST"
