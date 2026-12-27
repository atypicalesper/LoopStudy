#!/bin/bash
# Package a verified bundle as a drag-and-drop disk image and ZIP.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="${DIST_DIR:-$ROOT/dist}"
APP="$DIST/Loop Study.app"
[[ -d "$APP" ]] || "$ROOT/scripts/build.sh"
/usr/bin/codesign --verify --strict "$APP"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
BASENAME="Loop-Study-${VERSION}-macOS"
mkdir -p "$DIST"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
/usr/bin/ditto "$APP" "$STAGE/Loop Study.app"
ln -s /Applications "$STAGE/Applications"
ZIP="$DIST/$BASENAME.zip"
DMG="$DIST/$BASENAME.dmg"
rm -f "$ZIP" "$DMG"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
/usr/bin/hdiutil create -volname "Loop Study" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
/usr/bin/hdiutil verify "$DMG"
(cd "$DIST" && shasum -a 256 "$BASENAME.zip" "$BASENAME.dmg" > SHA256SUMS.txt)
printf 'Packages:\n%s\n%s\n' "$ZIP" "$DMG"
