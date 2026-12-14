#!/bin/sh
# scripts/bundle.sh <out-dir> [sign-identity]: release build → "<out-dir>/Tmux Deck.app", signed (ad-hoc by default).
# Shared by build.sh and the Homebrew formula. Extra `swift build` flags go in SWIFT_BUILD_FLAGS.
set -eu
cd "$(dirname "$0")/.."
OUT="$1"
SIGN_ID="${2:--}"
APP="$OUT/Tmux Deck.app"

# shellcheck disable=SC2086
swift build -c release ${SWIFT_BUILD_FLAGS:-}
# shellcheck disable=SC2086
BIN="$(swift build -c release ${SWIFT_BUILD_FLAGS:-} --show-bin-path)/TmuxDeck"

rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/TmuxDeck"
cp Info.plist "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign "$SIGN_ID" "$APP"
codesign --verify --strict "$APP"
