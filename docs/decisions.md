# Decisions
Append-only. One entry per decision: date, decision, why. Entries before 2026-11-05 are taken from existing docs.

## 2026-10-14 - Session restore starts empty shells
Restore rebuilds windows, panes, layout and folders, but panes start empty shells and commands are not re-run (the owner's choice). Source: the session restore handoff (local only).

## 2026-10-14 - Local merge, no GitHub repo yet
The session restore feature was merged into local `main` (fast-forward) instead of creating the GitHub repo first (the owner's choice). Source: same handoff.

## 2026-11-05 - Infrastructure
Profile native-apple (`ARCHITECTURE.md` Infrastructure and deploy). Why each answer:
- No sandbox and no entitlements: the app must run `/usr/bin/ssh` and `/bin/sh`; sandboxing would block it. This also rules out the App Store.
- Homebrew formula that builds from source (not a cask with a prebuilt app): there is no Developer ID signing or notarization, so a prebuilt binary would be blocked by Gatekeeper; building on the user's Mac with an Apple Development or ad-hoc signature avoids that (confirmed by the owner 2026-11-05).
- Stable signing identity in `build.sh`: ad-hoc signing changes the code signature each build and macOS re-asks for the Ghostty Automation permission (`CONTRIBUTING.md` Signing).
- No data store beyond UserDefaults and snapshot JSON, no backup: both are rebuildable or low value; losing snapshots loses only restore data.
- No ports, no server, no telemetry: privacy promise in `README.md` FAQ.
- No CI: only local `swift test` (no workflow files in the repo).
- Release tags are `v<x.y.z>` (existing rule), not `dev/`/`prod/` deploy tags, because the app is not deployed (confirmed by the owner 2026-11-05, see `GITFLOW.md`).

## 2026-11-05 - Release names are winds
Release names for the release-train model are winds (bora, chinook, ...) because other repos already use mushrooms, Theurgia-Goetia spirits, drinks, constellations, gemstones, birds and hand tools. Confirmed by the owner 2026-11-05.

## 2026-11-05 - v1.0.0 is internal only
v1.0.0 is released internally (the owner's own machines, through the local tap). There is no public release: the formula's `url` and `sha256` placeholders stay until a public repo exists.

## 2026-11-05 - Single repo, internal notes in private/
The separate public mirror is retired. This repo is the only one and its tracked files must be public-safe; anything internal (handoffs, real hosts, accounts, infrastructure notes) lives only in the untracked `private/` (listed in `.git/info/exclude`). Publishing happens from this repo after a leak check. Decided by the owner 2026-11-05.

## 2026-11-13 - Private repo with a single-commit public export
Replaces the publishing part of "Single repo, internal notes in private/" (2026-11-05). This repo stays private and keeps its full history; its tracked files stay public-safe. The public repo is built from it as a single-commit copy by `tools/publish/export-public.sh` after a leak check against a deny list kept outside the repo; the script never pushes and publishing is the owner's manual step. Same model as the owner's other apps. Decided by the owner 2026-11-13.

## 2026-11-13 - Open in editor instead of Open in VS Code
The session menu opens the session's folder in the editor chosen in Settings (Zed, Zed Preview or VS Code; default the first installed in that order). Zed opens remote folders with `zed://ssh/<host><path>`, VS Code with its Remote-SSH URL. The owner uses Zed; decided 2026-11-13.


## 2026-11-13 - Briefs are not tracked; the export keeps specs and decisions
Same as the owner's other apps: `tasks/` (one-off agent briefs) is untracked and listed in `.git/info/exclude`; older briefs stay only in this private history. The public export drops only `tools/` and keeps `specs/`, `spec.md` and this log; it stops if REF tracks `tasks/` or `private/`. Decided by the owner 2026-11-13.

## 2026-11-13 - First release bora keeps version 1.0.0
The first release train is `bora`, cut from `main` at `fa1e00d`. It is the first public release, so it keeps `CFBundleShortVersionString` 1.0.0 (the earlier 1.0.0 was internal only and never tagged) instead of bumping. The `v1.0.0` tag and the tap formula update come later and are the owner's call. The public export's deny and allow lists live outside the repo in `$TMUXDECK_PUBLIC_CONFIG`; the deny list may be shared with the machine-wide repo-hygiene list.

## 2026-11-13 - Pane preview colour is a native SGR parser
`capture-pane -e` already returns a rendered screen whose only escapes are SGR colour codes, and the owner wants the preview view only. A small parser in DeckCore (`AnsiText`) is enough; SwiftTerm and xterm.js were rejected (new dependency, a terminal emulator or web view for a read-only view). The preview trims blank edges and fills the window height, pinned to the latest line.

## 2026-11-13 - UI redesign direction (004)
The owner chose a Linear-style layout (sidebar views, one list grouped Busy / Idle / Offline, right panel with labelled buttons and the live preview), macOS native colours, no "waiting for input" detection, the Overview page folded into All sessions, and a Cmd+K command menu. Busy uses `window_activity` (output), not `session_activity` (mostly key input). Built in three phases; restyling the other windows is a later feature. Details: `specs/004-ui-redesign/spec.md`.

## Public repo is the working repo, history squashed (2026-12-14)
Supersedes "Public copy" above. Instead of a separate single-commit export, the repository itself is public at `viewtools-app/tmux-deck`, like the other tools in the organization. The pre-public history (230 commits, never fully leak-scanned) was squashed into one root commit; the old history is kept only in private local backups. `tools/publish/` was removed with the squash. Real values stay in the untracked `private/`.
