#!/bin/bash
# Install the locally built app for the current user only. Never requests admin privileges.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="${1:-$ROOT/dist/Loop Study.app}"
DEST="${HOME}/Applications/Loop Study.app"
[[ -d "$APP" ]] || { echo "App bundle does not exist. Run scripts/build.sh first." >&2; exit 1; }
/usr/bin/codesign --verify --strict "$APP"
mkdir -p "$HOME/Applications"
if [[ -e "$DEST" ]]; then
  echo "An existing Loop Study app is installed. Quit that app before continuing."
  read -r -p "Replace it (a backup will be retained)? [y/N] " answer
  [[ "$answer" == y || "$answer" == Y ]] || { echo "Installation cancelled."; exit 0; }
  BACKUP="$HOME/Applications/Loop Study backup $(date +%Y%m%d-%H%M%S).app"
  mv "$DEST" "$BACKUP"
  printf 'Original app backed up to %s\n' "$BACKUP"
fi
ditto "$APP" "$DEST"
printf 'Installed %s. Open it from Finder to configure reminders.\n' "$DEST"
