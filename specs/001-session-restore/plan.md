# Session restore - implementation plan

Spec: `specs/001-session-restore/spec.md` (rev 2). Branch: `feat/session-restore`.
Each task: tests first (DeckCore), code, `swift test` green, commit. UI tasks are checked with `./build.sh` + running
the app. Existing conventions apply: XCTest, user data only through `Shell.quote`, fixtures in `Tests/DeckCoreTests/Fixtures`.

## Task 1 - Poll windows section (TDD)
Files: `TmuxCommands.swift`, `Model.swift`, `TmuxParser.swift`, `TmuxCommandsTests`, `TmuxParserTests`.
- `TmuxCommands.windowFields = ["session_id", "window_index", "window_active", "window_layout", "window_name"]`;
  `poll` appends `&& echo ---TD--- && tmux list-windows -a -F …`.
- `Window { index: Int, name: String, layout: String, active: Bool }`; `Session.windowList: [Window] = []`
  (default value so existing `Session(...)` call sites and tests keep compiling).
- `parsePoll`: parse `sections[2]` when present → `windowList`, sorted by index; unknown `session_id` and broken
  lines skipped. Two-section (legacy) output still works.
- Fixture `devbox-poll-windows.txt`: hand-made from a real `list-windows -a` sample on devbox (2 sessions,
  one with 2 windows / 3 panes, a window name with spaces and `|`).
- Tests: new fixture parses windows; malformed window line and window of an unknown session are skipped; existing `devbox-poll.txt` / `edge-poll.txt` still parse with empty `windowList`;
  `TmuxCommandsTests` checks the poll string contains the windows format.
- Check `DebugSnapshot`/`DemoRunner` (`scripts/screenshots.sh`) still works with the new poll. Screenshots do not
  need to show saved sessions (decided).

## Task 2 - Snapshot types (TDD)
File: `Sources/DeckCore/SessionSnapshot.swift`, `SessionSnapshotTests`.
- `SessionSnapshot`, `WindowSnapshot`, `PaneSnapshot` (`Codable, Equatable`) per spec §3.
- `SessionSnapshot.init?(_ session: Session, at: Date)`: returns `nil` when data is incomplete (empty `windowList`,
  a pane whose window is not in `windowList`, a window with no panes). Panes grouped per window, sorted by index.
- `contentEquals(_:)`: equality ignoring `savedAt`.
- Tests: build from fixture session; each incomplete case → `nil`; order of panes/windows.

## Task 3 - `SnapshotStore` (TDD)
File: `Sources/DeckCore/SnapshotStore.swift`, `SnapshotStoreTests` (temp directory per test).
- `init(directory: URL = Application Support/TmuxDeck/snapshots)`; file `<percent-encoded host id>.json`
  (encode everything outside `[A-Za-z0-9._-]`, so the mapping is reversible and collision-free; `LocalHost.id` included); in-memory cache per host, loaded lazily.
- `merge(host:, live:, now:) -> Bool` (true if written), `forget(host:, name:)`, `rename(host:, old:, new:)`,
  `saved(host:, live:) -> [SessionSnapshot]`, `snapshot(host:, name:)`.
- Atomic write (`Data.write(options: .atomic)`); directory created on first write.
- Tests: merge adds/replaces live, keeps non-live; incomplete live session keeps the old entry; unchanged content →
  no write (check file modification date / return value); forget; rename (and rename of unknown name is a no-op);
  corrupt JSON → empty, overwritten on next change; host ids with `/`, `@`, `%`, spaces map to distinct files; `saved` excludes live names and sorts by name.

## Task 4 - Restore command (TDD)
Files: `TmuxCommands.swift` (`restore(_:)`), `TmuxCommandsTests`.
- Build per spec §4: `pb=$(tmux show -gv pane-base-index)`; per pane `d=…; [ -d "$d" ] || d="$HOME"`; `new-session -d`,
  conditional `move-window`, `new-window -d`, `split-window -d`, `{ select-layout …; } || true`,
  `select-pane`, `select-window`. Exact shape (POSIX sh only, like `listProjects`):
  ```
  PATH…; pb=$(tmux show -gv pane-base-index 2>/dev/null || echo 0); { STEP && STEP && …; } || { tmux kill-session -t '=NAME' 2>/dev/null; exit 1; }; { tmux select-layout …; } || true; tmux select-pane … || true; tmux select-window … || true
  ```
  The failing tmux step's stderr passes through; the rollback's own stderr is discarded; exit is 1.
- Targets: `Shell.quote("=" + name + ":" + idx)`; the `select-pane` target is `Shell.quote("=" + name + ":" + idx + ".")`
  followed directly by `"$((pb + k))"` (one shell word: quoted static prefix + arithmetic).
- Tests: exact string for a 2-window/3-pane snapshot; first window index ≠ 0; names and paths with spaces, `'`, `$(…)`,
  Vietnamese; run the generated string through `/bin/sh -n` for syntax.
- Fake-tmux execution test: run the command with `/bin/sh -c` and a `tmux` script first on `PATH` that logs argv
  (one arg per line) and fails on a chosen call. Assert argument boundaries for odd names/paths, `pb` arithmetic,
  and on a middle-step failure: rollback `kill-session` called, later steps not run, stderr kept, exit 1.
- Live test (`TD_LIVE=1`, local tmux on a private socket via `TMUX_TMPDIR`): restore a snapshot, then `list-windows` /
  `list-panes` match, including `pane-base-index 1` and a missing cwd → `$HOME`. Kill the test server after.

## Task 5 - Wire store into polling and actions
Files: `HostMonitor.swift`, `AppModel.swift`, `HostMonitorTests`.
- `HostMonitor` gets an optional `snapshots: SnapshotStore?` and calls `merge` after a `.online` classification
  (not `.offline` / `.noTmux` / `.loading`). Publishes a `snapshotVersion` bump when `merge` wrote.
- `AppModel`: `forget` after a successful kill; `rename` after a successful rename (next to `HiddenStore` calls).
- `AppModel.restore(host:, name:)` and `restoreAll(host:)`: run `TmuxCommands.restore` via `monitor.perform`;
  timeout → "Restore timed out; check the session" (no rollback); failures collected into one `actionError`;
  `monitor.refreshNow(host:)` after.
- `AppModel.forgetSaved(host:, name:)`.
- Tests: `HostMonitorTests` with fake runner using the Task 1 windows fixture (complete data): online → merged, offline → untouched, noTmux → untouched.

## Task 6 - Sidebar model + saved rows (TDD for model)
Files: `SidebarModel.swift`, `SidebarModelTests`, `SidebarView.swift`, `SessionMenu.swift`, `AppModel.swift` (`SidebarItem`),
`ContentView.swift` (selection lookup).
- `HostSection.saved: [SessionSnapshot]`: only for `.online` state; filtered by `HiddenStore` (dropped while locked)
  and by search like live rows. `count` stays live-only.
- `SidebarItem.saved(host:, name:)` selection. `ContentView` resolves it to a `SessionSnapshot` (from `HostSection.saved`);
  a selection whose snapshot disappears (restored or forgotten) falls back like a vanished live session.
- Sidebar: saved rows after live rows, secondary color, `clock.arrow.circlepath`; context menu Restore / Forget
  (Restore disabled if a live session has that name). Host header menu: Restore all (N).
- Tests: saved hidden while offline/loading; hidden+locked dropped; search filters saved; live name not in saved.

## Task 7 - Detail view + dashboard
Files: `DetailView.swift` (new `SavedDetailView`), `ContentView.swift` (route `.saved` → `SavedDetailView`), `DashboardView.swift`.
- Saved detail: "saved <RelativeTime>", windows → panes → cwd list, Restore (⌘↩).
- Dashboard host line: `· N saved` when N > 0; stats unchanged (`DashboardSummary` untouched).

## Task 8 - Manual checks + docs
- Via the `run` skill on a real host: create 2 sessions (one with split panes, one with 3 windows), wait for a poll,
  `tmux kill-server`, confirm saved rows, Restore one, Restore all, Forget; kill from the app → not saved; rename from
  the app → saved under the new name after server kill. Repeat on a host with `base-index 1` / `pane-base-index 1`.
- Check `select-layout` reproduces split geometry (spec §6).
- README: short "Saved sessions" section; update screenshots only if the sidebar changed visibly.
