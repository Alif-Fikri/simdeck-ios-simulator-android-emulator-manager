#!/bin/zsh
# Build SimDeck.app. Usage: ./build.sh          (build into ./build)
#                             ./build.sh install  (build + copy to /Applications)
set -e
cd "$(dirname "$0")"

APP="build/SimDeck.app"
rm -rf build && mkdir -p "$APP/Contents/MacOS"

swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macosx14.0 \
  -framework AppKit -framework SwiftUI -framework ServiceManagement \
  Sources/*.swift -o "$APP/Contents/MacOS/SimDeck"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>SimDeck</string>
  <key>CFBundleDisplayName</key><string>SimDeck</string>
  <key>CFBundleIdentifier</key><string>id.fikri.simdeck</string>
  <key>CFBundleExecutable</key><string>SimDeck</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

codesign --force --sign - "$APP"
echo "Built: $APP"

if [[ "$1" == "install" ]]; then
  pkill -x SimDeck 2>/dev/null || true
  rm -rf /Applications/SimDeck.app
  cp -R "$APP" /Applications/SimDeck.app
  open /Applications/SimDeck.app
  echo "Installed: /Applications/SimDeck.app"
fi
