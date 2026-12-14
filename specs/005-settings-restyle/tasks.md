# 005 Settings and sheets restyle - tasks

Each task: fresh implementer (sonnet), commits on `release/bora/005-settings-restyle`, `swift build` and `swift test`
green, leak hook clean. Spec refs are to `spec.md`.

## Task 1 - DEBUG hooks and shots for Settings, sheets, Tmux Config
Files: `Sources/TmuxDeck/ContentView.swift`, `TmuxDeckApp.swift`, `DebugSnapshot.swift`, `SettingsView.swift` (tab
selection binding only), `ConfigEditorView.swift` (Copy To open hook only), `AppModel.swift` (only if a hook needs it),
`scripts/screenshots.sh`, `CONTRIBUTING.md` (hook list).
Acceptance: DEBUG-only hooks open Settings on a named tab, Rename for a named demo session, New Session, and Tmux
Config on devbox with Copy To open (spec G4, B5); `TD_SNAPSHOT` captures each (sheets included); `screenshots.sh` has
light/dark pairs for the five Settings tabs, the three sheets and Tmux Config into its output folder; no visible change
to any screen; release builds contain none of it (`#if DEBUG`).

## Task 2 - DeckCore Settings summaries, shared host status view
Files: new `Sources/DeckCore/SettingsSummary.swift` plus `Tests/DeckCoreTests/SettingsSummaryTests.swift`;
`Sources/TmuxDeck/SidebarView.swift` (extract the dot and status text into a shared view, new file allowed).
Acceptance: pure functions for the five tab summaries with the empty cases of spec B4, tested; the sidebar renders the
same as before using the shared view; no Settings layout change yet.

## Task 3 - Shared sheet layout; Rename, New Session, Copy To
Files: new shared sheet view file in `Sources/TmuxDeck`, `Sheets.swift`, `ConfigEditorView.swift` (`CopySheet` only).
Acceptance: spec Sheets and B6: title + secondary line, bottom-right Cancel (Esc) and main button (Return,
`.borderedProminent`, destructive where it is today), two widths, every field, mode, validation and error kept,
wording per spec (L2, L3), Copy To stage buttons per B6.

## Task 4 - Tmux Config layout B
Files: `ConfigEditorView.swift` (window body, toolbar, list, editor; not `CopySheet`), `ConfigEditorModel.swift` only
for read-only helpers, `TmuxDeckApp.swift` (window min size).
Acceptance: spec "Tmux Config window", B2, B3: toolbar with icon + text buttons and prominent Save and Apply (Cmd+S),
header and option list left, file header and editor right, both visible at min size, status bar kept; every anti-goal
capability of Tmux Config kept; no hard-coded colours or paddings beyond the `DESIGN.md` tokens.

## Task 5 - Settings option B
Files: `SettingsView.swift`, uses task 2.
Acceptance: spec Settings, B4, B7: each tab starts with a bold title and its summary, window resizable with a minimum,
Hosts rows show the shared status view plus the polling toggle, labels Title Case, no `Color.red`/`Color.primary`;
every control kept.

## Task 6 - After shots, visual check, docs
Files: `DESIGN.md`, `ARCHITECTURE.md`, `CONTRIBUTING.md`, `README.md` and `docs/images/*` if a shown screen changed,
plus small view fixes from the visual check.
Acceptance: spec A4, A5; coordinator runs a `visual-check` agent on before/after shots and lists its findings for the
fixes.

## Checkpoint
Spec A1-A6; colour grep; then one feature review (reviewer, opus).
