#!/bin/bash
# Build the native macOS application without an Xcode project or third-party dependencies.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="${DIST_DIR:-$ROOT/dist}"
APP="$DIST/Loop Study.app"
MIN_OS="${MIN_OS:-14.0}"
ARCH="${ARCH:-$(uname -m)}"
[[ "$(uname -s)" == Darwin ]] || { echo "Build requires macOS." >&2; exit 1; }

SOURCES=()
while IFS= read -r -d '' source; do SOURCES+=("$source"); done < <(find "$ROOT/Sources" -name '*.swift' -type f -print0)
[[ "${#SOURCES[@]}" -gt 0 ]] || { echo "No Swift sources found in Sources/." >&2; exit 1; }
PLIST="$ROOT/Resources/Info.plist"
[[ -f "$PLIST" ]] || { echo "Missing Resources/Info.plist" >&2; exit 1; }

mkdir -p "$DIST"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
BUNDLE="$STAGE/Loop Study.app"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$PLIST" "$BUNDLE/Contents/Info.plist"
EXECUTABLE="$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$PLIST")"
ICON="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIconFile' "$PLIST")"
[[ -f "$ROOT/Resources/$ICON" ]] || { echo "Missing app icon: $ICON" >&2; exit 1; }
if [[ -d "$ROOT/Resources" ]]; then
  /usr/bin/ditto "$ROOT/Resources" "$BUNDLE/Contents/Resources"
  rm -f "$BUNDLE/Contents/Resources/Info.plist"
fi
build_arch() {
  local arch="$1" target="$2"
  xcrun swiftc -O -target "$arch-apple-macos$MIN_OS" -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
    -framework AppKit -framework EventKit -framework SwiftUI -framework ImageIO \
    "${SOURCES[@]}" -o "$target"
}
if [[ "$ARCH" == universal ]]; then
  build_arch arm64 "$STAGE/arm64"
  build_arch x86_64 "$STAGE/x86_64"
  xcrun lipo -create "$STAGE/arm64" "$STAGE/x86_64" -output "$BUNDLE/Contents/MacOS/$EXECUTABLE"
else
  build_arch "$ARCH" "$BUNDLE/Contents/MacOS/$EXECUTABLE"
fi
/usr/bin/plutil -lint "$BUNDLE/Contents/Info.plist"
# Use an ad-hoc signature by default. Developer ID signing may be opted in.
IDENTITY="${CODESIGN_IDENTITY:--}"
/usr/bin/codesign --force --sign "$IDENTITY" "$BUNDLE"
 /usr/bin/codesign --verify --strict --verbose=2 "$BUNDLE"
rm -rf "$APP"
/usr/bin/ditto "$BUNDLE" "$APP"
printf 'Built %s\n' "$APP"
