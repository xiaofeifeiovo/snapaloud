#!/bin/bash
# 构建并签名 dist/SnapAloud.app。只需要 Xcode 命令行工具。
set -euo pipefail
cd "$(dirname "$0")"

APP="dist/SnapAloud.app"
BUNDLE_ID="local.snapaloud"
VERSION="1.0.0"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
find Sources -name '*.swift' -print0 | sort -z | xargs -0 swiftc -O -swift-version 5 \
    -target arm64-apple-macosx14.0 -o "$APP/Contents/MacOS/SnapAloud"
cp -R Resources/web "$APP/Contents/Resources/web"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
  <key>CFBundleExecutable</key><string>SnapAloud</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>SnapAloud</string>
  <key>CFBundleDisplayName</key><string>SnapAloud</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppTransportSecurity</key>
  <dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null

# 没有开发者证书时用本地签名，并固定签名要求，这样重新构建后屏幕录制权限仍然有效。
codesign --force --sign - --requirements "=designated => identifier \"$BUNDLE_ID\"" "$APP"
codesign --verify --strict "$APP"
echo "已构建：$PWD/$APP"
