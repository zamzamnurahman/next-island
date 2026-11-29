#!/usr/bin/env bash
# Wraps the SwiftPM executable into a real NexIsland.app bundle.
# Usage: ./scripts/make-app.sh [debug|release]
set -euo pipefail

CONFIG="${1:-release}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> Building ($CONFIG)"
swift build -c "$CONFIG"

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)"
APP="$ROOT/build/NexIsland.app"

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH/NexIsland" "$APP/Contents/MacOS/NexIsland"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Ad-hoc signature so macOS treats it as a stable app identity during development.
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "    (ad-hoc codesign skipped)"

echo "==> Done. Launch with: open \"$APP\""
