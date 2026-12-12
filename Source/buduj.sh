#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="$PWD/DrawerLand.app"
# Nie nadpisuj działającej wersji, dopóki nowa nie przejdzie kompilacji.
STAGE="$(mktemp -d "$PWD/.build.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
B="$STAGE/DrawerLand.app"
mkdir -p "$B/Contents/MacOS" "$B/Contents/Resources"
cp FileLister.icns "$B/Contents/Resources/"
plutil -lint Info.plist
cp Info.plist "$B/Contents/"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
xcrun clang -Os -Werror=format-security -fobjc-arc -fno-modules -isysroot "$SDK" -target arm64-apple-macos13.0 -framework AppKit -framework ApplicationServices -framework Quartz -framework QuartzCore -framework ImageIO -framework SystemConfiguration -framework UniformTypeIdentifiers -framework WebKit -framework QuickLookThumbnailing -framework NetFS Workbench.m -o "$B/Contents/MacOS/DrawerLand"
codesign --force --sign - "$B"
codesign --verify --strict "$B"
if [[ -e "$APP" ]]; then
    echo "DrawerLand.app already exists. Move it before building again."
    exit 1
fi
mv "$B" "$APP"

