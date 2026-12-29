#!/bin/zsh
set -euo pipefail

cd "$(dirname "$0")/.."

VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)}"
ARCH="$(uname -m)"
DIST_DIR="dist"
APP_BUNDLE="$DIST_DIR/SwiftDoc.app"
DMG_STAGE="$DIST_DIR/dmg-stage"
DMG_PATH="$DIST_DIR/SwiftDoc-${VERSION}-macos-${ARCH}.dmg"
ZIP_PATH="$DIST_DIR/SwiftDoc-${VERSION}-macos-${ARCH}.zip"

echo "==> Building SwiftDoc v${VERSION} (${ARCH}, release)..."
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/SwiftDoc"
CLI_PATH="$BIN_DIR/swiftdoc-cli"

rm -rf "$DIST_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources/en.lproj" "$APP_BUNDLE/Contents/Resources/zh-Hans.lproj"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/SwiftDoc"
cp "$CLI_PATH" "$APP_BUNDLE/Contents/MacOS/swiftdoc-cli"
cp "Info.plist" "$APP_BUNDLE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$APP_BUNDLE/Contents/Info.plist"
cp "Assets/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "Sources/SwiftDoc/Resources/en.lproj/Localizable.strings" "$APP_BUNDLE/Contents/Resources/en.lproj/"
cp "Sources/SwiftDoc/Resources/zh-Hans.lproj/Localizable.strings" "$APP_BUNDLE/Contents/Resources/zh-Hans.lproj/"

if [ -d "$BIN_DIR/SwiftDoc_SwiftDoc.bundle" ]; then
  cp -R "$BIN_DIR/SwiftDoc_SwiftDoc.bundle" "$APP_BUNDLE/Contents/Resources/"
fi

echo "==> Ad-hoc code signing SwiftDoc.app..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Creating ZIP archive..."
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

echo "==> Creating DMG image..."
mkdir -p "$DMG_STAGE"
cp -R "$APP_BUNDLE" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create \
  -volname "SwiftDoc ${VERSION}" \
  -srcfolder "$DMG_STAGE" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null
rm -rf "$DMG_STAGE"

echo "==> Generating SHA256SUMS.txt..."
(
  cd "$DIST_DIR"
  shasum -a 256 "$(basename "$DMG_PATH")" "$(basename "$ZIP_PATH")" > SHA256SUMS.txt
)

echo ""
echo "Build artifacts ready in $DIST_DIR/:"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$DIST_DIR/SHA256SUMS.txt"
