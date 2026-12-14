# Multi-select - tasks

Spec: `spec.md`; plan: `plan.md`. Order matters: 1 and 2 are DeckCore only; 3 to 5 are SwiftUI.
Every task ends with `swift test` green and one commit (conventional commits, signed).

## Task 1 - Selection types and rules (DeckCore)
Files: `Sources/DeckCore/Selection.swift` (new), `Sources/TmuxDeck/AppModel.swift` (remove the moved types, add `import DeckCore` use only), `Tests/DeckCoreTests/SelectionRulesTests.swift` (new).
Acceptance: A2, A3, A4, A16.
Tests first: cross-host add replaces; range across hosts keeps the old host; no old selection keeps the first added host in order; Overview versus session; prune drops vanished, relocked-hidden and filtered rows; saved item becomes the live item of the same name; empty set stays empty.
Done: new tests red then green; `swift build` passes (the app compiles with the moved types); `swift test` green.

## Task 2 - Bulk actions, availability, result, run loop (DeckCore)
Files: `Sources/DeckCore/BulkActions.swift` (new), `Tests/DeckCoreTests/BulkActionsTests.swift` (new).
Acceptance: A6, A7, A8, A9, A10, A12, A13.
Tests first: availability matrix (live/saved/mixed, online/offline, hidden mix, restoring, count 0/1/many); Delete maps to Kill only when enabled; `BulkRun.run` with a fake performer continues past failures and keeps order; `BulkResult.message` wording and plural forms; confirm text lists every name, single Kill text unchanged.
Done: tests red then green; `swift test` green.

## Task 3 - AppModel bulk operations
Files: `Sources/TmuxDeck/AppModel.swift`, `Sources/TmuxDeck/ContentView.swift` (kill alert only), `Sources/TmuxDeck/SessionMenu.swift` (call sites of the changed signatures only).
Acceptance: A12, A13, A14, A9, A10, A11.
Tests first: none new (logic is in Task 2); add one DeckCore test if a gap shows up while wiring.
Work: `killTargets`, `kill(_:[SessionTarget])`, `restore` reporting through `BulkResult`, list-taking `forgetSaved` and `setHidden`, one `refreshNow` at the end, one `actionError` per run, Forget confirmation state. Single-session paths produce the same text as before.
Done: `swift build` and `swift test` green; run the app on `TD_DEMO` and a local `td-test-*` session: single kill, single restore, single forget still work as before.

## Task 4 - Multi-select sidebar and detail pane
Files: `Sources/TmuxDeck/SidebarView.swift`, `Sources/TmuxDeck/ContentView.swift`, `Sources/TmuxDeck/DashboardView.swift`, `Sources/TmuxDeck/DetailView.swift` or new `BulkDetailView.swift`.
Acceptance: A1, A2, A3, A4, A8, A15, A16, A7 (Delete).
Tests first: Task 1 and 2 tests already cover the logic; none new unless a gap shows.
Work: `Set<SidebarItem>` selection with `normalize` on set, `prune` on `sections` change, derived `selected`/`selectedSaved` only for one item, `BulkDetailView` ("N sessions selected", host, names, action buttons from `BulkAvailability`), Delete opens the bulk Kill alert, `watch` stops with 2+ selected, Dashboard lines set a one-element set.
Done: `./build.sh` and run: Cmd-click, Shift-click, cross-host replace, Cmd-A, Delete with 2 live (one alert listing both), relock drops hidden items; `swift test` green.

## Task 5 - Menus act on the selection
Files: `Sources/TmuxDeck/SessionCommands.swift`, `Sources/TmuxDeck/SessionMenu.swift`, `Sources/TmuxDeck/SidebarView.swift` (context menu by selection type).
Acceptance: A5, A6, A7, A8, A10.
Tests first: none new (availability tested in Task 2); extend `BulkActionsTests` if the menu builder needs a pure helper (label choice Hide/Unhide, Attach/Restore).
Work: `SessionContext` carries the resolved selection; Session menu items enabled from `BulkAvailability`; `contextMenu(forSelectionType:)`; single selection keeps today's labels, order and shortcuts (Attach/Restore ⌘↩, Rename ⌘⇧R).
Done: manual pass on a one-host demo: every menu item enabled and disabled as the A6 matrix says for 1, 2 live, 2 saved, mixed, offline host; partial failure (kill one session outside the app first) shows one combined alert; `swift test` green.

## Task 6 - Docs and final manual check
Files: `ARCHITECTURE.md`, `DESIGN.md`, `README.md`, `spec.md` (status), `specs/002-multi-select/run.md`.
Acceptance: all (final verification); docs per plan section 5.
Work: update the three docs and the test count; manual checklist from plan section 4 on `td-test-*` sessions only; record results in `run.md`; set the root `spec.md` line to `done` only after the owner merges.
Done: docs match the code (grep the new type names); `swift test` count recorded in `ARCHITECTURE.md`; `run.md` status updated.
