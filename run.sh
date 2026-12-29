#!/bin/zsh
set -euo pipefail

cd "$(dirname "$0")"
swift build

APP=".build/SwiftDoc.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/zh-Hans.lproj"

cp ".build/debug/SwiftDoc" "$APP/Contents/MacOS/SwiftDoc"
cp ".build/debug/swiftdoc-cli" "$APP/Contents/MacOS/swiftdoc-cli"
cp "Info.plist" "$APP/Contents/Info.plist"
cp "Assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "Sources/SwiftDoc/Resources/en.lproj/Localizable.strings" "$APP/Contents/Resources/en.lproj/"
cp "Sources/SwiftDoc/Resources/zh-Hans.lproj/Localizable.strings" "$APP/Contents/Resources/zh-Hans.lproj/"

# Copy SwiftPM resource bundle if present
if [ -d ".build/debug/SwiftDoc_SwiftDoc.bundle" ]; then
  cp -R ".build/debug/SwiftDoc_SwiftDoc.bundle" "$APP/Contents/Resources/"
fi

# Kill previous instance if running and launch fresh
pkill -x SwiftDoc 2>/dev/null || true
open "$APP"
