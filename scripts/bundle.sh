#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
swift build -c release
app="build/Claude Panel.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/ClaudePanel" "$app/Contents/MacOS/ClaudePanel"
cp Support/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp Support/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "$app"
