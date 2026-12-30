#!/bin/sh
# Builds Ginkgo.app and packages it as Ginkgo-<version>.dmg.
set -e
cd "$(dirname "$0")"
./build.sh
VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Ginkgo.app/Contents/Info.plist)
STAGE=$(mktemp -d)
cp -R Ginkgo.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Ginkgo -srcfolder "$STAGE" -ov -format UDZO "Ginkgo-$VERSION.dmg"
rm -rf "$STAGE"
