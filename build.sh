#!/bin/sh
# Build and install "Tmux Deck.app" into ~/Applications. Re-run after every code change.
set -eu
cd "$(dirname "$0")"
APP="$HOME/Applications/Tmux Deck.app"
# Sign with a STABLE identity: ad-hoc signing changes the cdhash every build ⇒ macOS re-asks for
# Automation permission (controlling Ghostty) after each build. Defaults to the first
# "Apple Development" identity in the keychain, else ad-hoc; override with TD_SIGN_ID.
SIGN_ID="${TD_SIGN_ID:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: .*\)"/\1/p' | head -n1)}"

scripts/bundle.sh build "${SIGN_ID:--}"

osascript -e 'tell application id "io.github.viewtools-app.tmux-deck" to quit' >/dev/null 2>&1 || true
rm -rf "$APP" && mkdir -p "$HOME/Applications" && cp -R "build/Tmux Deck.app" "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
echo "OK -> $APP"
