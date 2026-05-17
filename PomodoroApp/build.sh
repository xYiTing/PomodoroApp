#!/bin/bash
set -e

APP_NAME="Pomodoro"
BUILD_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
MACOS_DIR="$APP_BUNDLE/Contents/MacOS"
RESOURCES_DIR="$APP_BUNDLE/Contents/Resources"

echo "=== Building $APP_NAME ==="

# Clean
rm -rf "$APP_BUNDLE"

# Create bundle structure
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Compile
echo "Compiling..."
swiftc \
    -O \
    -framework AppKit \
    -framework UserNotifications \
    -framework AVFoundation \
    -o "$MACOS_DIR/$APP_NAME" \
    "$BUILD_DIR/main.swift" \
    "$BUILD_DIR/TimerController.swift" \
    "$BUILD_DIR/MusicController.swift" \
    "$BUILD_DIR/NeteaseAPIManager.swift" \
    "$BUILD_DIR/NeteaseAPIClient.swift" \
    "$BUILD_DIR/NeteaseAuthController.swift" \
    "$BUILD_DIR/NeteasePlaylistController.swift" \
    "$BUILD_DIR/AppDelegate.swift" \
    "$BUILD_DIR/SettingsWindow.swift" \
    "$BUILD_DIR/PanelView.swift"

# Copy Info.plist
cp "$BUILD_DIR/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

# Copy app icon (skip if missing)
if [ -f "$BUILD_DIR/AppIcon.icns" ]; then
    cp "$BUILD_DIR/AppIcon.icns" "$RESOURCES_DIR/"
fi

echo "=== Build complete: $APP_BUNDLE ==="
echo ""
echo "To run: open \"$APP_BUNDLE\""
echo "To install to /Applications: cp -r \"$APP_BUNDLE\" /Applications/"
echo ""
echo "Note: NetEase Cloud Music requires Node.js (npx)."
echo "  Install from: https://nodejs.org"
echo "  First launch auto-downloads the API via npx."
echo ""

# Optionally run the app
if [ "$1" = "--run" ]; then
    echo "Launching..."
    open "$APP_BUNDLE"
fi
