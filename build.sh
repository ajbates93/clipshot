#!/usr/bin/env bash
# Builds Clipshot.app into ./build. Pass --install to copy it to ~/Applications and relaunch.
set -euo pipefail

cd "$(dirname "$0")"
APP="build/Clipshot.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/Info.plist"

swiftc -O -swift-version 5 \
    -target "$(uname -m)-apple-macos15.0" \
    -framework AppKit -framework Carbon -framework ServiceManagement \
    -framework ScreenCaptureKit -framework AVFoundation -framework Vision \
    Sources/Clipshot/*.swift \
    -o "$APP/Contents/MacOS/Clipshot"

# A stable certificate keeps the Screen Recording permission across rebuilds.
# Create it once with scripts/make-signing-cert.sh; otherwise fall back to ad-hoc.
IDENTITY="Clipshot Local Signing"
if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "warning: \"$IDENTITY\" not found, ad-hoc signing (Screen Recording permission resets each build)"
    codesign --force --sign - "$APP"
fi
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    DEST="$HOME/Applications/Clipshot.app"
    pkill -x Clipshot 2>/dev/null || true
    mkdir -p "$HOME/Applications"
    rm -rf "$DEST"
    cp -R "$APP" "$DEST"
    open "$DEST"
    echo "Installed and launched $DEST"
fi
