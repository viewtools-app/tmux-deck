# 006 Update check

Status: approved by the owner 2026-12-14 (option "GitHub Releases, opt-in").

## Problem
Tmux Deck has no way to tell the user a newer version exists. Users on Homebrew only learn by running `brew upgrade`.

## Decision
An opt-in update check against the public GitHub Releases API. It only tells the user a newer version exists and how to
upgrade. It never downloads or installs anything.

## Requirements
1. Settings, General: a toggle "Check for updates", **off by default**, stored in UserDefaults. Next to it a
   "Check now" button and a status line ("Up to date, version 1.0.0", "Version 1.1.0 is available", or "Could not
   check" after a manual check).
2. When enabled: check once at launch (after the first refresh, not blocking startup) and then at most every 24 hours
   while the app runs. Remember the time of the last check so a relaunch does not check again within 24 hours.
3. One anonymous HTTPS GET to `https://api.github.com/repos/viewtools-app/tmux-deck/releases/latest`
   (`Accept: application/vnd.github+json`, `User-Agent: TmuxDeck/<version>`). No other data is sent, no cookies,
   no identifiers. Timeout 10 s. Ignore draft and prerelease releases.
4. Parse `tag_name` (`v1.2.3`), compare with `CFBundleShortVersionString` numerically per component. Update is available
   only when the remote version is greater. Anything unparsable counts as "no update".
5. Failures (offline, rate limit, bad JSON) are silent for automatic checks and never block or alert; only a manual
   "Check now" shows "Could not check".
6. When an update is available show a quiet, dismissible indicator in the main window (follow `DESIGN.md`; no modal,
   no sound, no badge in the Dock) with the new version, a Copy button for `brew upgrade tmux-deck` and a link
   to the release page (`html_url`). Dismissing hides it for that version only.
7. Nothing is requested while the toggle is off.

## Out of scope
Auto-download, auto-install, Sparkle, notifications, release notes in the app, a changelog viewer.

## Rules
- Logic (version parsing and comparison, release JSON decoding, "is a check due") lives in `DeckCore` with unit tests.
  The URLSession call and UI stay in `TmuxDeck` (`AppModel` plus a view). Tests need no network.
- Tracked files stay public-safe. Fake hosts only in fixtures.
- Update `README.md` (FAQ "What does it send") and `ARCHITECTURE.md` (the "no network calls" invariant becomes
  "no network calls except the opt-in update check") in the same change.

## Acceptance
- Toggle off (default): no request is made. Verify by reading the code path and a unit test of the "due" logic.
- Remote 1.1.0 vs local 1.0.0 shows the indicator; remote 1.0.0 or 0.9.9 shows nothing.
- `swift test` passes.
