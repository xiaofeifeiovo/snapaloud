#!/bin/bash
# 构建应用并打包成 dist/SnapAloud-版本号.dmg，用于发布。
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
APP="dist/SnapAloud.app"
VERSION=$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")
DMG="dist/SnapAloud-$VERSION.dmg"

STAGING=$(mktemp -d)
trap 'rm -rf "$STAGING"' EXIT
chmod 755 "$STAGING" # mktemp 建的目录只有本人能读，别人打开 DMG 会受影响
ditto "$APP" "$STAGING/SnapAloud.app"
ln -s /Applications "$STAGING/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname SnapAloud -srcfolder "$STAGING" -fs HFS+ -format UDZO "$DMG"
hdiutil verify -quiet "$DMG"
echo "已打包：$PWD/$DMG"
shasum -a 256 "$DMG"
