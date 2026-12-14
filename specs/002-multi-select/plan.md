# Multi-select - implementation plan

Spec: `specs/002-multi-select/spec.md`. Branch: `request/002-multi-select`.
Each task: tests first (DeckCore), code, `swift test` green, commit. UI tasks are checked with `./build.sh` plus running
the app. Existing conventions apply: XCTest, user data only through `Shell.quote`, logic in `DeckCore`, `TmuxDeck`
stays views plus `AppModel`.

## 1. Code map

New in `Sources/DeckCore/`:
- `Selection.swift`: `SessionRef` and `SidebarItem` (moved from `AppModel.swift`, made `public`), `SelectionRules`:
  - `normalize(old: Set<SidebarItem>, new: Set<SidebarItem>, order: [SidebarItem]) -> Set<SidebarItem>` (A2, A3).
  - `prune(_ selection: Set<SidebarItem>, sections: [HostSection]) -> Set<SidebarItem>`: drops items that are not in the filtered sections (A4, A16); also maps a saved item whose name is now live to the live item (restored-follow).
  - `host(of:)`, `isSingle`.
- `BulkActions.swift`:
  - `enum BulkAction { kill, restore, hide, unhide, forget }`.
  - `struct BulkItem { name, kind: live(hidden: Bool) | saved }` and `BulkAvailability.enabled(items:, hostOnline:, restoring:) -> Set<BulkAction>` (A6, A7). `canAttachOrRename(count:)` helper for A8.
  - `struct BulkResult { done: [String], failed: [(name: String, reason: String)] }` with `isClean` and `message(verb:)` ("K of N killed. Failed:" + lines, A13).
  - `BulkRun.run(names:, perform: (String) async -> String?) async -> BulkResult`: sequential, continues on failure (A12). `perform` returns nil on success or a reason.
  - `BulkConfirm.kill(names:warnings:)` / `.forget(names:)` -> title and message text (A9, A10).

Changed in `Sources/TmuxDeck/`:
- `AppModel.swift`: delete `SessionRef`/`SidebarItem` (now in DeckCore). `kill(_ targets: [SessionTarget])` and `restore(host:names:)` return/aggregate through `BulkRun`; `forgetSaved(host:names:)`, `setHidden(_:host:sessions:)` take lists. `killTarget: SessionTarget?` becomes `killTargets: [SessionTarget]` (empty = no alert). Snapshots, hidden store and `monitor.refreshNow(host:)` are updated per item that succeeded, refresh once at the end (A14).
- `ContentView.swift`: `@State selection: Set<SidebarItem> = [.overview]`... see 2. Resolves the set into `[ResolvedItem]` through the filtered `sections`; single selection keeps `selected`/`selectedSaved`; 2+ shows `BulkDetailView`. Kill alert handles a list. `onChange(of: sections)` runs `SelectionRules.prune`. Debug `selectFromEnvironmentOnce` sets a one-element set.
- `SidebarView.swift`: `List(selection: Binding<Set<SidebarItem>>)`; `.contextMenu(forSelectionType: SidebarItem.self)` replaces the per-row `.contextMenu` for rows (right-click on an unselected row acts on that row only, on a selected row acts on the whole selection); host header context menu stays. `onDelete` unchanged in shape.
- `SessionMenu.swift`: the context-menu content takes the resolved selection and builds buttons from `BulkAvailability`; the detail "..." menu keeps the single-row variant. `SavedMenu` merges into the same builder.
- `SessionCommands.swift`: `SessionContext` carries `[ResolvedItem]` (host, online, items) instead of `selected`/`saved`; Attach, Rename only for exactly one; Kill, Restore, Hide/Unhide, Forget from `BulkAvailability`.
- `DetailView.swift` (or new `BulkDetailView.swift`): "N sessions selected" view (A15).
- `DashboardView.swift`: `@Binding var selection` becomes `Set<SidebarItem>`; lines set `[.session(...)]`. No multi-select there.
- `Tests/DeckCoreTests/`: `SelectionRulesTests.swift`, `BulkActionsTests.swift` (availability, result, run, confirm text).

## 2. Selection type change `SidebarItem?` to `Set<SidebarItem>`
- `List(selection:)` with a `Set` binding enables Cmd/Shift multi-select on macOS; with an optional single it did not. `.tag` values stay the same.
- Rows of the Overview and session rows stay in one `List`, so A3 needs `normalize` run on every change. The binding setter in `ContentView` calls `SelectionRules.normalize(old:, new:, order:)` where `order` is the sidebar order of tags (needed for A2's "first added row in sidebar order").
- Empty set means Overview (was `nil`). `selection == .overview || selection == nil` becomes `selection.isEmpty || selection == [.overview]`.
- Single-selection code paths are kept by deriving `selected` and `selectedSaved` only when `selection.count == 1`.
- `followRestoredSession` and the hidden-relock lookup fold into `SelectionRules.prune`, so there is one place that reconciles the set with the data.
- Persisted state: selection is `@State`, not stored; no migration.

## 3. Risks
- **Context menu on multi-selection:** `contextMenu(forSelectionType:)` is macOS 13+, fine for the 14 minimum, but its behaviour on a right-click of an unselected row must be checked by hand (spec A5). Fallback: keep per-row menus and compute from the current selection when the clicked row is in it.
- **Delete key and focus:** `onDeleteCommand` fires only with the list focused (existing). Kill from Delete with 2+ must open the multi alert, not the single one.
- **Shift-range across hosts:** `List` selects the visible range regardless of host; `normalize` repairs it after the fact, so a flicker of one frame is possible. Accept.
- **Live id vs name:** live items are keyed by tmux session id, saved by name; `prune`'s restored-follow must compare by name. Covered by tests.
- **Restore concurrency:** `restoringKeys` guards a repeat; bulk Restore on a selection already restoring is disabled, not queued.
- **Behaviour regressions on single selection:** menu labels, shortcuts and alert text for one row must not change (A5, A11). Guarded by availability tests for count 1 and a manual pass.
- **Kill scope:** each kill uses `TmuxCommands.kill(name)` (exact match `=name`, invariant 2). Do not build one shell command for several names.
- Failure text may contain host paths; the alert shows stderr as today (no new exposure).

## 4. Test plan
- `SelectionRulesTests`: cross-host add replaces (A2); range spanning hosts keeps old host; no old selection keeps first added host in order; Overview vs session (A3); prune drops vanished, hidden-relocked and filtered rows (A4, A16); saved to live follow by name; empty stays empty.
- `BulkActionsTests`: availability matrix: all live online, all live offline, all saved online/offline, mixed, hidden/unhidden/mixed hidden, restoring, count 1 equals old behaviour, count 0 (A6 to A8); Delete maps to Kill only when Kill enabled (A7).
- Result and run: all ok is clean; one failure among three continues and reports `name: reason`; all fail; empty input; message pluralisation (A12, A13); confirm text lists every name in order (A9, A10).
- `HostMonitorTests` / `ActionsTests` unchanged; run the full `swift test` at each task.
- Manual (via the `run` skill, `TD_DEMO` for layout, local `td-test-*` sessions for real actions): Cmd/Shift-click, cross-host replace, Delete with 2 live, bulk Restore after `tmux kill-server` on a test socket, bulk Forget, Hide then lock/unlock, offline host (stop a fake host), partial failure (kill one session out from under the app). Record results in `run.md`.

## 5. Docs to update (same commits as the code)
- `ARCHITECTURE.md`: Code map lines for `Selection.swift` and `BulkActions.swift`; "App architecture" mentions selection is a set; Testing test count; invariant 9 unchanged.
- `DESIGN.md`: Components rows for `SidebarView` (multi-select list, context menu by selection), `ContentView` (kill alert lists several sessions), `SessionMenu`/`SessionCommands` (menu acts on the selection, Delete = Kill when enabled), new `BulkDetailView`; Layout and screens (Menus paragraph) and Patterns (destructive actions confirm once with all names; combined result alert).
- `README.md`: shortcuts and "Selecting several sessions" short section (Cmd/Shift-click, one host, Delete = Kill).
- Root `spec.md`: feature index status `planned` to `done` at the end.
