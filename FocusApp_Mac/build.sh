#!/bin/bash
# Compile FocusControl.app pour Mac Intel / macOS 11+ avec les outils Swift de Big Sur.
set -euo pipefail
cd "$(dirname "$0")"
APP="build/FocusControl.app"
TOOLCHAIN="$(xcode-select -p)"
SDK=""
if [[ -d "$TOOLCHAIN/SDKs/MacOSX11.3.sdk" ]]; then
    SDK="$TOOLCHAIN/SDKs/MacOSX11.3.sdk"
elif [[ -d "$TOOLCHAIN/SDKs/MacOSX11.sdk" ]]; then
    SDK="$TOOLCHAIN/SDKs/MacOSX11.sdk"
else
    echo "Erreur : SDK macOS 11 introuvable dans $TOOLCHAIN/SDKs"
    exit 1
fi
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -Onone -sdk "$SDK" -target x86_64-apple-macos11.0 -o "$APP/Contents/MacOS/FocusControl" Sources/*.swift
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "OK -> $APP"
echo "Lance avec : open $APP"
