#!/usr/bin/env bash
# Builds a distributable NexIsland: universal binary, hardened runtime,
# signed, optionally notarized and stapled, packaged as a DMG.
#
#   ./scripts/release.sh                       # ad-hoc signed — local testing only
#   DEVELOPER_ID="Developer ID Application: Name (TEAMID)" \
#   NOTARY_PROFILE=nexisland ./scripts/release.sh
#
# NOTARY_PROFILE is a notarytool keychain profile, created once with:
#   xcrun notarytool store-credentials nexisland --apple-id … --team-id …
#
# Options: --native (host architecture only), --skip-notarize
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

IDENTITY="${DEVELOPER_ID:--}"
UNIVERSAL=1
NOTARIZE=1
for arg in "$@"; do
    case "$arg" in
        --native) UNIVERSAL=0 ;;
        --skip-notarize) NOTARIZE=0 ;;
        *) echo "Unknown option $arg" >&2; exit 2 ;;
    esac
done

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
OUT="$ROOT/build/release"
APP="$OUT/NexIsland.app"
DMG="$OUT/NexIsland-$VERSION.dmg"

step() { printf '\n==> %s\n' "$*"; }

step "Testing"
swift test 2>&1 | grep -E "Executed [0-9]+ tests" | tail -1

step "Building $VERSION ($BUILD)"
if [[ $UNIVERSAL == 1 ]]; then
    swift build -c release --arch arm64 --arch x86_64
    BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
else
    swift build -c release
    BIN="$(swift build -c release --show-bin-path)"
fi

step "Assembling"
rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/NexIsland" "$APP/Contents/MacOS/NexIsland"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
lipo -info "$APP/Contents/MacOS/NexIsland"

step "Signing with ${IDENTITY/-/ad-hoc identity}"
codesign --force --options runtime --timestamp=none \
    --entitlements Resources/NexIsland.entitlements \
    --sign "$IDENTITY" "$APP" 2>/dev/null || \
codesign --force --options runtime \
    --entitlements Resources/NexIsland.entitlements \
    --sign "$IDENTITY" "$APP"
if [[ "$IDENTITY" != "-" ]]; then
    # A real identity gets a secure timestamp, which notarization requires.
    codesign --force --options runtime --timestamp \
        --entitlements Resources/NexIsland.entitlements \
        --sign "$IDENTITY" "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"
codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -p - | grep -E "apple-events|calendars"

if [[ "$IDENTITY" != "-" && $NOTARIZE == 1 ]]; then
    : "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile, or pass --skip-notarize}"
    step "Notarizing"
    ZIP="$OUT/NexIsland-$VERSION.zip"
    ditto -c -k --keepParent "$APP" "$ZIP"
    xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
    rm -f "$ZIP"
    spctl --assess --type execute --verbose=2 "$APP"
else
    step "Skipping notarization (ad-hoc or --skip-notarize): Gatekeeper will block this build on other Macs"
fi

step "Packaging"
STAGING="$OUT/dmg"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "NexIsland $VERSION" -srcfolder "$STAGING" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGING"
if [[ "$IDENTITY" != "-" ]]; then
    codesign --force --timestamp --sign "$IDENTITY" "$DMG"
    [[ $NOTARIZE == 1 ]] && xcrun stapler staple "$DMG" || true
fi

step "Done"
ls -lh "$DMG"
shasum -a 256 "$DMG"
