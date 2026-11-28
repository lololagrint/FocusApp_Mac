#!/bin/bash
# Compile FocusControl.app pour Mac Intel / macOS 11+ (nécessite les Command Line Tools : xcode-select --install)
set -euo pipefail
cd "$(dirname "$0")"
APP="build/FocusControl.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target x86_64-apple-macos11.0 -o "$APP/Contents/MacOS/FocusControl" Sources/*.swift
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "OK -> $APP"
echo "Lance avec : open $APP"
