#!/bin/sh
# Builds Ginkgo.app next to this script.
# The app icon is made from "ginkgo logo.svg".
set -e
cd "$(dirname "$0")"
APP=Ginkgo.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# Universal binary: Apple silicon and Intel.
SLICES=$(mktemp -d)
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" Sources/*.swift -o "$SLICES/$arch"
done
lipo -create "$SLICES/arm64" "$SLICES/x86_64" -output "$APP/Contents/MacOS/Ginkgo"
rm -rf "$SLICES"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Ginkgo</string>
  <key>CFBundleIdentifier</key><string>local.ginkgo.app</string>
  <key>CFBundleExecutable</key><string>Ginkgo</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
cp "ginkgo leaf.svg" "$APP/Contents/Resources/Leaf.svg"
if [ -f "ginkgo logo.svg" ]; then
  ICONS=$(mktemp -d)
  swift tools/make-icons.swift "ginkgo logo.svg" "$ICONS/icon.png"
  SET="$ICONS/AppIcon.iconset" && mkdir -p "$SET"
  for n in 16 32 128 256 512; do
    sips -z $n $n "$ICONS/icon.png" --out "$SET/icon_${n}x${n}.png" >/dev/null
    sips -z $((n*2)) $((n*2)) "$ICONS/icon.png" --out "$SET/icon_${n}x${n}@2x.png" >/dev/null
  done
  iconutil -c icns "$SET" -o "$APP/Contents/Resources/AppIcon.icns"
  rm -rf "$ICONS"
fi
codesign --force --sign - "$APP"
echo "Built $APP"
