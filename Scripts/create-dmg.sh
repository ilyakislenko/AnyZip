#!/bin/bash
set -euo pipefail

# Create a distributable DMG for AnyZip
# Usage: ./Scripts/create-dmg.sh [path-to-app-bundle]

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

APP_PATH="${1:-$PROJECT_DIR/build/Build/Products/Release/AnyZip.app}"
DMG_NAME="AnyZip"
VERSION=$(defaults read "$APP_PATH/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || echo "0.1.0")
DMG_OUTPUT="$PROJECT_DIR/build/${DMG_NAME}-${VERSION}.dmg"
STAGING_DIR=$(mktemp -d)

if [ ! -d "$APP_PATH" ]; then
    echo "Error: App bundle not found at $APP_PATH"
    echo "Build the app first: xcodebuild -project AnyZip.xcodeproj -scheme AnyZip -configuration Release build"
    exit 1
fi

echo "Creating DMG for AnyZip ${VERSION}..."

# Stage the DMG contents
cp -R "$APP_PATH" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

# Create DMG
mkdir -p "$(dirname "$DMG_OUTPUT")"
hdiutil create -volname "$DMG_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov -format UDZO \
    "$DMG_OUTPUT"

rm -rf "$STAGING_DIR"

echo "DMG created: $DMG_OUTPUT"
echo "Size: $(du -h "$DMG_OUTPUT" | cut -f1)"
