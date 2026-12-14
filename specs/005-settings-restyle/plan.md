# 005 Settings and sheets restyle - plan

Spec: `spec.md` (approved 2026-11-14). Branch `release/bora/005-settings-restyle` (from the 004 tip).

## Approach
- Hooks first (spec G4, B5): without them neither the before nor the after shots exist. The coordinator takes the before
  shots right after task 1 lands, from that commit, into `/tmp` (heavy evidence stays out of git).
- Logic before views: Settings summaries are pure `DeckCore` functions with unit tests (spec B4). The sidebar's host
  status dot and text become one shared view so Settings shows exactly what the sidebar shows (spec B1); the main window
  must look the same.
- One shared sheet layout in `TmuxDeck` (spec Sheets), then the three sheets move onto it in one task, so they cannot
  drift apart again.
- Tmux Config (layout B) and Settings (option B) are separate tasks: different files, different risks.
- Last: after shots, a visual check, fixes, and docs (`DESIGN.md`, `ARCHITECTURE.md`, `CONTRIBUTING.md`, README images
  if a shown screen changed).
- Tasks run one at a time (project option: parallel 1), each by a fresh implementer (sonnet), TDD where there is logic.
  Per-task review off; one review of the whole feature at the end.

## Code map (shared by the briefs)
- `Sources/TmuxDeck/SettingsView.swift`: tabs (Hosts toggles at :16-18, Workspace picker and rows :63-95, General
  threshold picker :122, Terminal :144, Editor :173), fixed frame at :39, `Color.red`/`Color.primary` at :80.
- `Sources/TmuxDeck/ConfigEditorView.swift`: window body (`VSplitView` :22-38, status bar :39-49, title :50-51, toolbar
  :54-76 with host picker, Reload, Copy To, Save & Apply Cmd+S, `.searchable`), dialogs :79-100, option list with
  "Only Options Set in File" :123 and scope sections :127-134, `OptionRowView` :142, `CommitField` :192, `CopySheet` :227-311 (`DiffView` :312, `UnsavedCloseGuard` :338).
- `Sources/TmuxDeck/ConfigEditorModel.swift`: `dirty` (:37), host, load/save, copy targets.
- `Sources/TmuxDeck/Sheets.swift`: `RenameSheet` :4 (width 380), `CreateSheet` :43 (width 460).
- `Sources/TmuxDeck/SidebarView.swift`: `HostRow` (:40-58) with `HostStatus.text/label`.
- DEBUG hooks: `ContentView.swift` (`TD_OPEN` :140, `TD_SELECT`, `TD_VIEW`), `DebugSnapshot.swift` (`TD_SNAPSHOT`,
  `TD_SNAPSHOT_TITLE` window title match), `TmuxDeckApp.swift` (window ids, `Settings` scene).
- `scripts/screenshots.sh`: `shot`, `shot_pair`, demo hosts devbox and others under `TD_DEMO_ROOT`.

## Checkpoint (end of task 6)
- `swift build` clean, `swift test` green (count noted), colour grep (spec A3) clean, leak hook clean.
- Before and after shots compared by a `visual-check` agent; anti-goal capability list checked by reading the code.
- Then one review of the whole feature (reviewer, opus).

## Risks and traps
- Sheets and the Settings window may not match `TD_SNAPSHOT_TITLE` (sheets have no own window title). Task 1 must make
  the snapshot find them (for example capture the parent window, or match by a sheet identifier).
- The `Settings` scene cannot be opened by `openWindow(id:)`; task 1 picks a working DEBUG path (for example
  `SettingsLink`/`openSettings` environment action, or the app's `showSettingsWindow:` action) and checks it opens.
- Inactive-window captures grey out selection and tint (004 lesson): activate the window before capture.
- Leak hook: no home paths or private-range IPs in tracked files; demo root `/tmp/td-demo/home`, fake IPs `192.0.2.x`.
- `.borderedProminent` main buttons in sheets with `.defaultAction`: check Return does nothing while disabled.
- Copy To stages: Return/Esc per stage as spec B6; a running copy must still cancel on Esc.
