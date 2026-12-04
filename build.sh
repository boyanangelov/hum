#!/bin/zsh
# Builds Hum.app with swiftc (no Xcode required): a universal binary
# (Apple Silicon + Intel) for macOS 13 or later.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=1.1.1
BUILD_STAMP=$(date -u +%y%m%d.%H%M%S)
APP=build/Hum.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Assets/*.m4a "$APP/Contents/Resources/"
sed -n '/^## Credits$/,/^## License$/{ /^## License$/d; p; }' README.md > "$APP/Contents/Resources/Audio Credits.md"

for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library \
    -target "$arch-apple-macos13.0" \
    Sources/HumCore/*.swift Sources/Hum/*.swift \
    -o "build/Hum-$arch"
done
lipo -create -output "$APP/Contents/MacOS/Hum" build/Hum-arm64 build/Hum-x86_64
rm build/Hum-arm64 build/Hum-x86_64

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Hum</string>
  <key>CFBundleDisplayName</key><string>Hum</string>
  <key>CFBundleIdentifier</key><string>io.github.boyanangelov.hum</string>
  <key>CFBundleExecutable</key><string>Hum</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>HumBuildStamp</key><string>$BUILD_STAMP</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null
echo "Built $APP v$VERSION ($BUILD_STAMP UTC)"
