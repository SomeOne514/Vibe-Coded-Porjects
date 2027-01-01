#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_PATH="${1:-$SCRIPT_DIR/dist/rNotes.app}"
OUT_DMG="${2:-$SCRIPT_DIR/dist/rNotes-0.61-macOS.dmg}"

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Error: create_dmg.sh must be run on macOS (detected: $(uname -s))." >&2
    exit 1
fi

if [[ ! -d "$APP_PATH" ]]; then
    echo "App bundle not found at $APP_PATH; running build_macos_app.sh first..."
    "$SCRIPT_DIR/build_macos_app.sh"
fi

STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT

cp -R "$APP_PATH" "$STAGE_DIR/rNotes.app"
ln -s /Applications "$STAGE_DIR/Applications"

mkdir -p "$(dirname "$OUT_DMG")"
rm -f "$OUT_DMG"
hdiutil create -volname "rNotes V0.61" -srcfolder "$STAGE_DIR" -ov -format UDZO "$OUT_DMG"
echo "Created DMG: $OUT_DMG"
