# Architecture

<!-- One fact, one owner file: internals only. User-facing facts (install, settings, FAQ) live in README.md; contributor commands and the measured tmux/ssh traps live in CONTRIBUTING.md. -->

Last reviewed: 2026-11-05 at 3a681ea (main)
Project type: apple-app

## Purpose and scope
Tmux Deck shows tmux sessions of this Mac and of every enabled `~/.ssh/config` host in one SwiftUI window: live list,
pane preview, attach in a terminal, create/rename/kill, restore lost sessions, hidden sessions behind Touch ID, and a
tmux.conf editor. User description: `README.md`.

What it is NOT: not a tmux replacement or terminal emulator; installs nothing on remote hosts (plain `tmux` over the
user's own ssh); no password login; no telemetry; no network calls of its own except the opt-in update check (off by default, one anonymous GET to the GitHub Releases API, see `specs/006-update-check/`); no server component.

## Stack and entry points
Swift 5.9 (tools 5.9), SwiftPM, macOS 14+, SwiftUI. No third-party dependencies. Entry: `Sources/TmuxDeck/TmuxDeckApp.swift`
(`Window` "Tmux Deck" as the single main window, `Window` "Tmux Config", `Settings`; menu commands in `SessionCommands.swift`). Build and test commands: `AGENTS.md`.

## Code map
```
Package.swift               targets DeckCore (library), TmuxDeck (executable), DeckCoreTests
Sources/DeckCore/           all logic, no SwiftUI; unit tested
  Shell.swift               POSIX quoting in 2 layers (local argv -> remote shell), RemotePath, ssh/attach command strings
  TmuxCommands.swift        command strings incl. the poll and restore
  TmuxParser.swift          poll output -> Model types
  AnsiText.swift            `AnsiText.parse`: `capture-pane -e` text -> styled runs (SGR colours and attributes, other escapes dropped), `TermPalette` (256-colour table)
  SSHRunner.swift           /usr/bin/ssh with BatchMode, ConnectTimeout, ControlMaster
  LocalHost.swift           "This Mac" runner and `HostRouter` (local vs ssh)
  ProcessRunner.swift       child process with timeout
  UpdateCheck.swift         opt-in update check logic: `AppVersion`, `ReleaseInfo`, `UpdateCheck.availableUpdate`, `isCheckDue`, `UpdateState`, safe release URL
  HostMonitor.swift         one poll loop per host, backoff, previews, `clockOffsets` (host clock minus Mac clock per host, from the poll's `date +%s`)
  HostState.swift           classify a poll: online / noTmux / offline
  HostStatus.swift          `HostStatus.text` (one wording of a host's state for the sidebar), `RelativeTime`, `counted`
  ActivityStatus.swift      `SessionStatus`, `ActivityStatus.status` (busy/idle/offline from window activity and clock offset), `BusyThreshold` (clamped, UserDefaults), `RowText.subtitle`
  SessionList.swift         `SessionList`: views (All, Busy, Idle, host, Saved), Busy/Idle/Offline groups, rows, counts, summary line, Stale section, visible order
  CommandFailure.swift      error text for a failed host command: detail (stderr, "timed out" or "exit N"), next-step hint, message with host and session
  SessionSnapshot.swift, SnapshotStore.swift   saved sessions, one JSON file per host
  HiddenStore.swift, LockGate.swift            hidden sessions (UserDefaults), Touch ID gate
  GhosttyLauncher.swift, TerminalLauncher.swift   attach in a terminal
  EditorLauncher.swift      open a session's folder in Zed, Zed Preview or VS Code (per-editor URL, installed list, failure text)
  Actions.swift, DashboardSummary.swift, SidebarModel.swift   create plans, workspaces (unique names per host), `DashboardSummary.isStale` (all that is left of the removed Overview), sidebar rows
  SessionActions.swift      single-session enable rules (Attach, Open in editor, Rename, Hide, Kill...), shared by the detail bar and the menus
  RowAccessibility.swift    `RowAccessibility.label`: one spoken line per session row
  HostChoice.swift          which host a picker shows after the host list changes (New Session, Tmux Config)
  Selection.swift           `SessionRef`, `SidebarItem`, `SelectionRules` (one-host normalize, select-all keeps the anchor host, prune stale rows; no Overview item)
  ResolvedSelection.swift   `ResolvedSelection`: the one place a `Set<SidebarItem>` becomes host, online, live and saved rows plus `BulkAvailability` (ContentView, BulkDetailView, Session menu, list context menu)
  BulkActions.swift         `InFlight` (host + name pairs with a Kill running; a second trigger is skipped), `BulkAvailability` (which of Kill/Restore/Hide/Unhide/Forget are enabled, Delete = Kill), `BulkResult` (combined failure text), `BulkRun`, `BulkConfirm` (one confirm text with all names)
  TmuxOptionCatalog.swift, TmuxConf.swift, TmuxConfCommands.swift, LineDiff.swift, OptionRows.swift   config editor logic
Sources/TmuxDeck/           SwiftUI views plus `AppModel.swift`, `ConfigEditorModel.swift` (the update check strip is `UpdateIndicator.swift`)
  SidebarView.swift         sidebar of views (single-select `SessionList.View`) and host rows
  SessionListView.swift, SessionRowView.swift   the list column: groups, rows (1 s `TimelineView`), Stale and Saved sections, hover actions
  DetailColumn.swift, DetailView.swift   detail switch, session header and labelled action bar, preview
  MainToolbar.swift         toolbar (Tmux Config, Refresh, Show/Lock Hidden)
  BulkDetailView.swift      detail pane for 2+ selected rows on one host
  SessionMenu.swift         list context menu; also the `enabled(model:)` adapter that applies in-flight restores and kills to `ResolvedSelection`
  PreviewText.swift         styled runs -> `AttributedString` for `PanePreview` (colour, font, inverse and dim rules)
  DebugSnapshot.swift       DEBUG-only demo and screenshot hooks
Tests/DeckCoreTests/        XCTest; captured tmux output in `Fixtures/`
scripts/                    `bundle.sh` (build + package + sign), `screenshots.sh`, `make-icon.swift`
build.sh, Info.plist, Resources/AppIcon.icns   app bundle inputs
docs/                       old design specs and plans, README images
```

## Invariants and traps
1. Remote commands run only through `/usr/bin/ssh` with `BatchMode=yes`, `ConnectTimeout=5` and a private ControlPath `~/.ssh/cm-td-%C`, so user ssh config, keys and ProxyJump apply and no other ssh session is touched. "This Mac" runs the same strings through `/bin/sh -c`. Enforced by: `HostRouter`; `LocalHostTests`.
2. All user data in a shell string goes through `Shell.quote` / `RemotePath`; session targets use tmux exact match (`=name`, and `=name:` for pane-style targets). Without `=` tmux matches prefixes and can kill the wrong session. Enforced by: `TmuxCommandsTests`, `ActionsTests`.
3. One poll = one round trip (`list-sessions`, `list-panes -a`, `list-windows -a` with `window_activity`, then `date +%s` for the host clock; separator `---TD---`, fields `|~|`, free-form field last). Do not add a second round trip per host. Enforced by: `TmuxParserTests` with fixtures, `PollActivityTests`, `TmuxCommandsTests`.
4. Every command extends `PATH` first (Homebrew, `/usr/local/bin`, `~/bin`, `~/.local/bin`) because non-interactive ssh skips the profile.
5. Exactly one poll loop per host; a cancelled loop's results are discarded. Enforced by: `HostMonitorTests`.
6. Saved snapshots are updated only from `.online` polls, and kill/rename from the app keep them in sync; sessions killed outside the app stay "saved" until Forget (cannot be told apart from a reboot). Enforced by: `SnapshotStoreTests`, `RestoreCommandTests`.
7. Config apply never writes an unvalidated file: validate on a throwaway tmux server (`-S` in `mktemp -d`, removed after), back up as `tmux.conf.bak-<timestamp>`, then write. Enforced by: `TmuxConfCommandsTests`.
8. Restore rolls back on a middle failure and never re-runs pane commands (panes start empty shells). Enforced by: `RestoreCommandTests`.
9. `Sources/TmuxDeck` stays thin; new behaviour goes in `DeckCore` with a test. `#if DEBUG` hooks (`TD_DEMO`, `TD_SNAPSHOT`, ...) are compiled out of release builds. Convention.
10. The measured tmux/ssh/Ghostty quirks (escaped control characters, `-t` target forms, 3.8 JSON layouts, zsh `=word` expansion, ControlPersist EOF hang) are listed in `CONTRIBUTING.md` Known traps; read them before changing the command layer.

## Data and state
- UserDefaults (domain = the bundle id in `Info.plist`; debug builds use `TmuxDeck`): enabled hosts, workspaces, terminal choice, hidden sessions, text-substitution overrides (smart quotes etc. off). Update check: `checkForUpdates` (off by default), `updateLastCheck`, `updateDismissedVersion`. Local only, never synced. Losing it resets settings and un-hides sessions.
- `~/Library/Application Support/TmuxDeck/snapshots/<host>.json`: last known session structure per host (names, windows, layout, folders; no pane contents). Owned by `SnapshotStore`; unreadable file = empty, overwritten on next change. Losing it loses restore data only.
- Remote state belongs to tmux on each host; the app only reads it and, on request, changes it. Secrets: none stored.

## Key flows
- Poll: `HostMonitor` -> `HostRouter` -> runner -> `TmuxParser` -> `HostState`; an online result also merges complete sessions into `SnapshotStore` and records the host clock offset in `HostMonitor.clockOffsets`.
- Attach: `TerminalLauncher` picks the user's terminal; Ghostty goes through `GhosttyLauncher` (AppleScript, needs Automation permission tied to the code signature).
- Restore: `TmuxCommands.restore` rebuilds windows, panes, layout, cwd and active pane from a snapshot.

## Targets and modules
`DeckCore` (library) <- `TmuxDeck` (executable) and `DeckCoreTests`. macOS 14 minimum (`Package.swift`, `Info.plist` `LSMinimumSystemVersion`). No extensions or App Group.

## App architecture
SwiftUI with `ObservableObject` models: `AppModel` (hosts, actions, the opt-in update check state and schedule) and `HostMonitor` injected as environment objects; the row selection is a `Set<SidebarItem>` held as `@State` in `ContentView` (one host at a time) and the sidebar's chosen `SessionList.View` is separate view state; three-column `NavigationSplitView` (sidebar, list, detail; minimum window 1000x560); `ContentView` keeps state, alerts, sheets and the watch, `DetailColumn` is the detail switch and `MainToolbarButtons` the toolbar. Swift concurrency for polling.

## Entitlements and platform constraints
Not sandboxed, no `.entitlements` file: it must run `/usr/bin/ssh` and `/bin/sh`. Permissions it asks for: Automation (control Ghostty, `NSAppleEventsUsageDescription`) and Touch ID (`LocalAuthentication`, hidden sessions).

## Infrastructure and deploy
Profile: native-apple (no hybrid; the Homebrew `tmux-deck` command is only a launcher script that runs `open` on the app).
Runs / artifact / distribution: on the user's Mac; artifact = signed `Tmux Deck.app` built from source by `scripts/bundle.sh` (either `build.sh` into `~/Applications`, or the Homebrew formula in the separate `<tap repo>`); no notarization, no App Store/TestFlight; the formula builds on the user's Mac (needs Xcode 15+). Data / backup: UserDefaults + snapshot JSON on the Mac; no backup needed (rebuildable except settings; Time Machine covers it if enabled, restore not tested). Exposure / auth / secrets: no ports; auth = the user's ssh keys/agent; Touch ID for hidden sessions; no secrets stored. Observability / environments / external services: no telemetry or crash reporting (macOS crash logs only); one environment (the installed app) plus debug builds with a separate defaults domain; no external services or cost except the opt-in update check (one anonymous GET to the GitHub Releases API) (public GitHub is only the source/tap host). Failure impact: a broken release only affects the Mac it runs on; remote tmux is never modified without a user action.
Deploy: (1) bump `CFBundleShortVersionString` in `Info.plist` and commit; (2) tag `v<x.y.z>` (the owner pushes); (2b) publish a GitHub Release for that tag (the update check reads `releases/latest`, which ignores bare tags); (3) take `shasum -a 256` of GitHub's tag tarball; (4) in `<tap repo>` set `url` and `sha256` in `Formula/tmux-deck.rb`; (5) check with `brew install --build-from-source <tap>/tmux-deck && brew test tmux-deck && brew audit --strict tmux-deck`. Local install: `./build.sh`.
Rollback: re-point the formula `url`/`sha256` at the previous tag; locally, `git checkout <tag> && ./build.sh`. Version check: `CFBundleShortVersionString` in the app's `Info.plist`; `brew list --versions tmux-deck`.
Public repo: `viewtools-app/tmux-deck`; its history starts from a squashed initial public release. Tracked files are public: keep real host names, IPs and personal values in the untracked `private/`.
State of the first release: v1.0.0 is tagged and published through the formula in the `viewtools-app/tap` tap repo.
Real values: `private/INFRA.md`. Why: `docs/decisions.md`.

## Testing and verification
`swift test`: 232 tests, 10 skipped live tests (verified 2026-11-10). Pure logic is tested with fake runners and captured tmux output; live tests (`TD_LIVE`, `TD_GHOSTTY`, `TD_TERMINAL`) need real hosts or terminals and are opt-in. Not testable locally: the Touch ID dialog, Automation permission prompts, SwiftUI layout; screenshots via `scripts/screenshots.sh`.

## Where to make a change
| Task | Start in |
|---|---|
| New or changed tmux command | `Sources/DeckCore/TmuxCommands.swift` + test |
| Poll output format | `TmuxParser.swift`, fixtures in `Tests/DeckCoreTests/Fixtures/` |
| Saved sessions, restore | `SessionSnapshot.swift`, `SnapshotStore.swift`, `TmuxCommands.swift` |
| Config editor | `TmuxConf*.swift`, `OptionRows.swift`, `ConfigEditorView.swift` |
| New view or setting | `Sources/TmuxDeck/` (read `DESIGN.md`) |
| New sheet | `SheetLayout.swift` (shared title, content, actions frame), then `Sheets.swift` |
| Host status dot and text | `HostStatusView.swift` (sidebar and Settings), text from `DeckCore/HostStatus` |
| Summary text in Tmux Config or Settings headers | `DeckCore/ConfigEditorSummary.swift`, `DeckCore/SettingsSummary.swift` + test |
| Open a session's folder in an editor | `EditorLauncher.swift` (editor list, URL and error text, tested; choice in UserDefaults `editorApp`, Settings Editor tab), `Session.currentPath` in `Model.swift`, `AppModel.openInEditor` |
| Release | `Info.plist`, Infrastructure and deploy above |

## Decisions and known debt
Decisions: `docs/decisions.md`. Specs and plans: `specs/`; handoffs live in the central handoff repo.
- Restored windows get a fixed name (`new-window -n` disables automatic-rename).
- A JSON layout (tmux 3.8+) cannot be applied on older tmux; panes are created, split sizes are lost.
- Sessions created and lost while the app was closed are unknown.
- Restore tested by clicking only on one host; not tried on a bash/dash login shell host.
