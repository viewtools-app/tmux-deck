# 004 UI redesign - tasks (Phase 1, Phase 2)

Spec: `spec.md`; plan: `plan.md`. Every task: tests first (red, then green), `swift test` green, one commit
(conventional commits, no AI attribution). New tests go in new files; never edit `TmuxParserTests.swift` or
`CreateSessionTests.swift` (pre-commit leak hook). No change under `Sources/TmuxDeck` except what a DeckCore API move
forces (none expected besides `activePane`).

## Task 1 - Poll: window_activity and host clock
Files: `Sources/DeckCore/TmuxCommands.swift`, `Sources/DeckCore/TmuxParser.swift`, `Sources/DeckCore/Model.swift`,
`Sources/DeckCore/HostMonitor.swift`, `Tests/DeckCoreTests/Fixtures/*-poll.txt` (new column), a new fixture with a
clock section, `Tests/DeckCoreTests/PollActivityTests.swift` (new), `Tests/DeckCoreTests/TmuxCommandsTests.swift`
(poll suffix assertion).
Acceptance: A8 (poll-string test: one round trip, `window_activity` before `window_name`, `date +%s` after a section
marker, no new tmux command); `Session.windowActivity` = newest of its windows; nil when no windows section;
`parseHostClock` nil when missing or malformed; `HostMonitor.clockOffsets` set from a fake runner result; snapshot
JSON unchanged (an existing `SessionSnapshotTests`/`SnapshotStoreTests` run stays green, plus one new test that
encodes a snapshot of a session with `windowActivity` set and finds no activity key).
Done: `swift test` green.

## Task 2 - Status, threshold, row text, time wording
Files: `Sources/DeckCore/ActivityStatus.swift` (new: `SessionStatus`, `ActivityStatus`, `BusyThreshold`, `RowText`),
`Sources/DeckCore/Model.swift` (`Session.activePane`), `Sources/DeckCore/HostStatus.swift` (`RelativeTime.compact`,
`.spoken`), `Sources/TmuxDeck/SidebarView.swift` (use `Session.activePane`),
`Tests/DeckCoreTests/ActivityStatusTests.swift` (new), `Tests/DeckCoreTests/RelativeTimeTests.swift` (new).
Acceptance: A3 classification part: busy/idle at the threshold edge, clock offset positive and negative, future
activity -> busy, fallback to `session.activity` when `windowActivity` is nil, offline host -> offline; clamp 5 s ->
10 s, 2 h -> 1 h, default 120 s, load/save round trip with a test `UserDefaults` suite; row text cases (idle shell,
claude with title, command with empty title, shell with hostname title); compact and spoken wording at 0 s, 9 s,
10 s, 59 s, 60 s, 59 m, 1 h, 23 h, 1 d, future.
Done: `swift test` green.

## Task 3 - List model
Files: `Sources/DeckCore/SessionList.swift` (new), `Sources/DeckCore/DashboardSummary.swift` (extract the stale rule),
`Sources/DeckCore/SidebarModel.swift` (search also matches host display name and pane commands),
`Tests/DeckCoreTests/SessionListTests.swift` (new), `Tests/DeckCoreTests/SearchMatchTests.swift` (new).
Acceptance: A1 list-model part and A3 counts/summary: views All, Busy, Idle, host, Saved; groups Busy, Idle, Offline
(last) in All and host views, flat Busy/Idle views; stable order host then name (a busy/idle flip moves a row between
groups only); Busy/Idle counts exclude offline hosts, All/host counts include Offline; summary text with and without
offline hosts and singular/plural; Stale section only in All, stale rows also in their normal group with the flag;
hidden sessions excluded while locked (via `SidebarModel`); visible order matches the rendered rows; existing
`DashboardSummaryTests` and `SidebarModelTests` stay green.
Done: `swift test` green.

## Checkpoint (end of Phase 1)
Full `swift test`, then one review of the Phase 1 diff (`reviewer`), fixes, then the owner decides on Phase 2.

# Phase 2: main window

Plan: `plan.md` "Phase 2". Same rules as Phase 1 (tests first for DeckCore changes, new test files, one commit per
task, conventional commits, no AI attribution). Each task: `swift build` and full `swift test` green; the GUI is not
judged per task (screenshots and `visual-check` run at the checkpoint). Tasks run in order; numbering continues from
Phase 1.

## Task 6 - Split the main window, General settings tab
Files: `Sources/TmuxDeck/ContentView.swift`, new view files for sidebar column, list column, detail column, toolbar
(names are the builder's choice), `Sources/TmuxDeck/SettingsView.swift`, `Sources/DeckCore/ActivityStatus.swift`
(`BusyThreshold.key` public).
Acceptance: main window looks and behaves as before (same selection, alerts, sheets, DEBUG hooks); Settings shows a
General tab first with "Busy while output within", values 10 s to 1 h, default 2 minutes, stored under
`BusyThreshold.key` and clamped; existing tests green.

## Task 7 - Three columns, sidebar views, Overview removed
Files: the task 6 view files, `ContentView.swift`, `TmuxDeckApp.swift` (min size, menus untouched),
`Sources/TmuxDeck/SidebarView.swift`, delete `Sources/TmuxDeck/DashboardView.swift`,
`Sources/DeckCore/Selection.swift`, `Sources/DeckCore/DashboardSummary.swift`, `Sources/DeckCore/SessionList.swift`
(only if a helper is needed, with a test), `Tests/DeckCoreTests/SelectionRulesTests.swift`,
`Tests/DeckCoreTests/ResolvedSelectionTests.swift`, `Tests/DeckCoreTests/DashboardSummaryTests.swift`, a new test file
for any new DeckCore rule (for example pruning the selection to a view's visible items).
Acceptance: A1 (three columns, widths, window min 1000x560, Overview page gone); A5 (sidebar views All, Busy, Idle,
hosts with `HostStatus` dot, label, count, Saved with count; counts equal `SessionList.counts` built with
`unfiltered:`; selecting a host filters the list; offline host sessions in the Offline group); search filters the
current view; the list uses `List(selection:)` with groups from `SessionList`, `visibleOrder` as the normalize order,
context menu and Delete = Kill on the list only; top bar with title, summary on All sessions and a "New Session"
button; toolbar Tmux Config, Refresh, Show/Lock Hidden with visible text, no New Session; removed `SidebarItem.overview`,
`SelectionRules.order(sections:)`, the Overview branches, Overview-only `DashboardSummary` parts and their tests, every
removed or trimmed test named in the commit message; `DashboardSummary.isStale` kept; hidden lock and relock, kill
confirm and existing shortcuts unchanged (A7).

## Task 8 - List rows, live tick, hover, Stale and Saved groups
Files: the list column view file(s), `Sources/TmuxDeck/SidebarView.swift` (row views move or are replaced), DeckCore
plus a new test file only if a rule is added (for example the row's VoiceOver text).
Acceptance: rows show status icon (labelled Busy/Idle/Offline for VoiceOver), name, host chip (not in a host view),
subtitle, compact time, about 28 pt; offline rows 0.7 opacity; hidden marker kept; a per-row 1 s `TimelineView`
updates status and time only, no announcements; hover Attach and Open in editor (disabled under today's rules, absent
during a multi-selection); each row one VoiceOver element (name, host, status, subtitle, spoken time); collapsible
Stale section in All sessions with one selection tag per item; host view Saved group and Saved view per-host groups
with "Restore All (N)" headers; saved rows with Restore and Forget; restore-in-progress disabling as today.

## Task 9 - Right panel, action bar, menus
Files: `Sources/TmuxDeck/DetailView.swift`, `Sources/TmuxDeck/BulkDetailView.swift`,
`Sources/TmuxDeck/SessionMenu.swift`, `Sources/TmuxDeck/SessionCommands.swift`, `TmuxDeckApp.swift` (View menu
item), the detail column view file.
Acceptance: A2 panel and menu part: live session header (name; host, window count, created, path) and action bar
Attach (primary, Cmd+Return), Open in <editor>, Rename (Cmd+Shift+R), Hide/Unhide, Kill (confirm via
`model.killTargets`), labels visible, shortcuts in tooltips, enable rules from one shared helper used by the bar, the
context menu and the Session menu; the "..." menu removed; the 003 preview below, look unchanged, fed only its preview
strings (not the whole `HostMonitor`); saved panel with Restore and Forget; `BulkDetailView` for multi; empty state
for none; View menu "Show Hidden Sessions" / "Lock Hidden Sessions".

## Task 10 - Screenshot hooks and script
Files: `Sources/TmuxDeck/DebugSnapshot.swift`, `ContentView.swift` (DEBUG hooks), `scripts/screenshots.sh`.
Acceptance: DEBUG-only `TD_APPEARANCE=light|dark`, `TD_TINT`, `TD_SELECT` comma list, `TD_VIEW`; the script makes All
sessions, session selected, offline host, multi-select, saved session, each light and dark, plus one non-blue tint,
using fake hosts only and a demo saved snapshot; it never touches the user's real tmux server or defaults; the
`rg` check (no hex, no `Color(red:` in `Sources/TmuxDeck` except `PreviewText.swift`) passes. Run the script once
and list the produced files (shots are judged at the checkpoint).

## Task 11 - Docs
Files: `DESIGN.md`, `ARCHITECTURE.md`, `README.md`, `docs/images` (from the task 10 run).
Acceptance: A9 items all updated (Monitor-first principle, window minimums, stat tile and `DashboardView` removed,
selection rule, empty-state pattern, three-column split and selection state, code map for `DashboardSummary`,
`Selection.swift`, `SessionList.swift`, README features, multi-select, shortcuts table, screenshots); no real host
names or home paths.

## Checkpoint (end of Phase 2)
Full `swift test`; screenshots + `visual-check` (A6 checklist); one review of the Phase 2 diff (`reviewer`); fixes;
owner checks the installed build (including the 10 s preview selection).
