# Review: 002 multi-select (whole feature)

Range: `request/ui-audit-fixes..request/002-multi-select` (14 commits, 19 files, +955/-106).
Reviewer: read-only, no source edits. Date: 2026-11-10.

## Verdict: fix first

One medium bug (Cmd-A with a session already selected jumps to Overview, a spec edge case and owner check 4).
The fix is a few lines plus one test. Everything else is low severity or a nit and can ship or follow up.

## Checks run
- `swift test` on `request/002-multi-select`: `Executed 232 tests, with 10 tests skipped and 0 failures (0 unexpected)`; rc=0. `swift build` rc=0 (app target compiles).
- Probe (scratch copy in `/tmp`, deleted afterwards, no repo change): `SelectionRules.normalize(old: [live a], new: Set(order))` returned `[.overview]`; `normalize(old: [saved devbox/old], new: + [live wslbox/x])` returned `[wslbox/x]`.
- Commits: all 14 signed (`%G?` = G), conventional subjects, no AI attribution trailers.
- Diff scanned for IPs, home paths, real host names: none. `devbox`/`wslbox` are fixture names already used on the base branch. `private/` is git-ignored.
- Not run: the app UI (no clicking possible), real tmux. All UI behaviour below is from code reading; the owner's manual list in `run.md` still stands.

## Findings (by severity)

### Medium

**M1. Cmd-A with a session already selected selects Overview only.** `Sources/DeckCore/Selection.swift:42-43`.
`added = new - old` contains `.overview` whenever select-all runs from a session selection (Overview was not in `old`), so the
`added.contains(.overview)` branch returns `[.overview]` and the detail pane switches to the dashboard. Spec section 3:
"Select all (Cmd-A) ... selects every session row of that host, applying A2 and A3 (Overview is dropped)". Only the case
`old == [.overview]` works, which is the only one tested (`SelectionRulesTests.swift:64`). Confirmed by the probe above.
Fix: let Overview win only when it is the only thing added, e.g. `if added == [.overview] { return [.overview] }`, else
recurse without Overview as today. Add a test `normalize(old: [live a], new: Set(order)) == {a, b, old}` (devbox rows).

### Low

**L1. Restore counts skipped names as restored.** `Sources/TmuxDeck/AppModel.swift:150,152` return `nil` (success) for a name
already in flight or with no snapshot. With one real failure the alert reads e.g. "2 of 3 restored" when only one was
restored. Coordinator flagged it; judged real but rare (needs a concurrent run or a Forget between click and run). Fix:
collect skipped names in a local array and `result.done.removeAll { skipped.contains($0) }` before building the message
(or have the closure return a tri-state). No test possible in DeckCore as written; acceptable.

**L2. Bulk Restore marks only the running name as in flight.** `AppModel.swift:147-152`. Names queued behind the current one
are not in `restoringKeys`, so a second trigger on an overlapping set (select a subset not containing the running name,
or host header "Restore All", which is never disabled) starts a parallel run; the later run then hits "duplicate session"
or skips (L1). Also `BulkRun.run` is nonisolated, so between items the main actor runs with no key held. Pre-existing for
"Restore All", not a regression, but the spec's "Restore in flight disables Restore for the whole selection" only holds
while a selected name is the one running. Fix: insert all keys before the run, remove each after its item.

**L3. Bulk Kill has no in-flight guard.** `AppModel.swift:122-137`. While a long kill run is going, rows not yet killed stay
listed and Kill/Delete stay enabled; a second confirm kills the same names again and produces a second failure alert
("can't find session") that overwrites `actionError` of the first. Old single kill had the same race. Fix: a
`killingKeys` set like `restoringKeys`, excluded from `BulkAvailability`.

**L4. Kill refreshes the host N+1 times, A14 says once at the end.** `AppModel.swift:125` uses `monitor.perform`, which
already calls `refreshNow` per item (`HostMonitor.swift:111-114`), then `:137` refreshes again. Fix: use
`monitor.execute` in the loop and keep the single `refreshNow` (as `restore` does). Side benefit of the current code:
killed rows disappear progressively, which narrows L3.

**L5. Kill failure line can have an empty reason.** `AppModel.swift:127` returns trimmed stderr only. A13 lists the reasons
as stderr, "timed out ...", or "exit N". A timed-out or silent failure gives `name: ` (bulk) or "Failed to kill session: "
(single, same as before). Fix: `err.isEmpty ? (r.timedOut ? "timed out" : "exit \(r.exit)") : err` for the bulk path.

**L6. Duplicated resolution and availability code.** `ContentView.swift:28-36` (`bulk`) re-implements
`ResolvedSelection.resolve` (`SessionMenu.swift:42`); `BulkDetailView.swift:12-19` re-implements
`ResolvedSelection.items`/`enabled` (`SessionMenu.swift:37,51`); `ContentView.swift:39-50` rebuilds the item list again.
Four copies of the same mapping can drift (the matrix is the core of A6). Fix: compute
`ResolvedSelection.resolve(selectionSet, sections:)` once in `ContentView`, pass it to `BulkDetailView`, and use
`r.enabled(model:)` in `deleteSelection`.

**L7. Shift-range from the last row of a host flips to the other host.** `Selection.swift:53-54`. If the anchor is the last
row of host A (its last saved row, or last live row when A has no saved rows) and the user Shift-clicks the first row of
host B, `added` holds only B rows, so the "single other-host add replaces" rule wins and the selection becomes B's rows.
A2 says a Shift range over a host boundary keeps the old host. If A has saved rows below the anchor the same gesture
keeps A, so the result depends on the row layout. The two A2 rules conflict here; pick one and add a test. Cheapest:
accept the current behaviour and note it in spec A2.

**L8. Docs drift.**
- `DESIGN.md:41` says the combined alert shows "N of M done. Failed:"; the code says "K of N killed/restored/... Failed:"
  (`BulkActions.swift:70`). `DESIGN.md:21` lists "a combined failure alert" and "Action Failed" as two alerts; they are the same alert.
- `ARCHITECTURE.md:75` says `AppModel` holds the selection; it is `@State selectionSet` in `ContentView.swift:8`.

### Nits
- `SelectionRules.isSingle` (`Selection.swift:36`) and `BulkAvailability.canAttachOrRename` (`BulkActions.swift:37`) are
  public but unused by the app (`SessionCommands.swift:28` uses `r?.count == 1`). Use them or delete them with their tests.
- Kill and Forget alert titles are computed from model state that is cleared on dismiss, so the title can flash
  "Kill 0 sessions?" / "Forget 0 saved sessions?" during the dismiss animation (`ContentView.swift:125,131`). The old
  title had the same flash ("Kill session ?"). Using `alert(_:isPresented:presenting:)` with a captured value avoids it.
- `BulkRun.run` passes a main-actor closure into a nonisolated async function. It compiles in Swift 5 mode
  (`Package.swift` tools 5.9) and each `perform` hops to the main actor, so state updates are main-actor. It will need
  `@MainActor` or `isolated` on `run` under Swift 6 strict concurrency.

## Acceptance criteria

| Id | Status | Evidence |
|---|---|---|
| A1 | met (code), UI unverified | `SidebarView.swift:6` `Binding<Set<SidebarItem>>`; `.tag` per row unchanged; mixed live+saved allowed in `normalize` |
| A2 | partial | cross-host add replaces, range keeps old host, no-old keeps first host: `Selection.swift:46-60`, tests `SelectionRulesTests` A2. Edge L7 |
| A3 | partial | Overview vs session works for click and Cmd-click (`Selection.swift:41-45`); Cmd-A from a session selection gives Overview (M1); empty set shows Overview (`ContentView.swift:87`) |
| A4 | met | `ContentView.swift:122` prunes on every `sections` change; `prune` drops vanished, filtered, removed-host rows and follows restore by name (`Selection.swift:66-85`); tests |
| A5 | met (code) | Session menu `SessionCommands.swift:25-58`, context menu `SidebarView.swift:34` + `SessionMenu.swift:58-86`, Delete `ContentView.swift:39-50`; one row delegates to unchanged `SessionMenu`/`SavedMenu` |
| A6 | met | `BulkActions.swift:16-31`; matrix tests incl. mixed = none, offline, hidden mix, restoring |
| A7 | met | `deleteAction` (`BulkActions.swift:40`), `ContentView.swift:48`; saved-only and mixed return without action (decision honoured) |
| A8 | met | Attach/Rename disabled unless one row (`SessionCommands.swift:39,45`), Cmd-Return shortcut removed with 2+ (`:38`); `watchKey`/`.task` use `selected`, which is nil for 2+ (`ContentView.swift:60,71,113-117`) |
| A9 | met | `BulkConfirm.kill` lists names and per-session warnings (`BulkActions.swift:104-121`); test `testMultiKillListsEveryName` |
| A10 | met | `requestForget` confirms 2+ only (`AppModel.swift:164-165`); single Forget immediate (decision honoured); Restore/Hide/Unhide never confirm |
| A11 | met | single text identical to the old alert; test `testSingleKillTextUnchanged` |
| A12 | met | `BulkRun.run` sequential, continues (`BulkActions.swift:86-97`); test `testRunContinuesPastFailureKeepsOrder` |
| A13 | partial | message format and single-item wording kept (`BulkActions.swift:63-71`, tests); Restore reasons keep wording; Kill can give an empty reason (L5); skipped Restore names counted as done (L1) |
| A14 | partial | successes applied even with failures (`AppModel.swift:130-136`); kill refreshes per item plus once more (L4) |
| A15 | met (code) | `BulkDetailView.swift`: "N sessions selected", host, names, buttons from `BulkAvailability`, same confirmations; no preview/Attach/Rename |
| A16 | met | relock changes `sections`, prune drops hidden rows (`testPruneDropsRelockedHiddenRow`); one left = single paths, none = Overview |

Decisions from `run.md`: single Forget no confirm (met, `AppModel.swift:165`, `SidebarView.swift:142`); mixed live+saved enables
nothing (met, test `testMixedEnablesNothing`, pane note `BulkDetailView.swift:61-64`); Delete on saved-only does nothing (met,
`testDeleteMapsToKillOnlyWhenEnabled`); offline disables Restore (met, `BulkActions.swift:24`, `SessionCommands.swift:40`; moot
in practice since saved rows are not listed offline, `SidebarModel.swift:25`); search filter drops a selected row (met, prune on
`sections`, which include the search filter). Note: this changes single selection too: before, clearing the search brought the
selected row back; now the selection falls to Overview. That is what the spec asks for.

## Single-selection regressions
- Session menu: labels, order (Attach/Restore, divider, Rename, Hide/Unhide, divider, Kill, Forget) and shortcuts (Cmd-Return,
  Cmd-Shift-R) unchanged for one row. Enabled rules equal the old ones except single saved Restore is now disabled offline
  (logged decision). No regression found.
- Context menu: one row delegates to the unchanged `SessionMenu` / `SavedMenu`. Host header menu (`SidebarView.swift:26`) kept.
- Kill alert text: identical (tested). Failure text "Failed to kill session: ..." identical (tested).
- Restore failure text for one name identical; for 2+ names (including host "Restore All") it changes from
  "Failed to restore sessions:" to "K of N restored. Failed:", which A13 asks for.
- Forget single: immediate, unchanged. Hidden relock: handled by `prune`. Preview watch: only for one live row.

## contextMenu(forSelectionType:) (unverified)
From the SwiftUI documentation as I recall it (not re-read here, not run): the closure receives the whole selection when the
clicked row is selected, a set with just the clicked row when it is not selected (the selection is not changed), and an empty
set for empty space; an empty menu is not shown. The code matches that model: `SelectionMenu` resolves whatever set it gets,
and renders nothing for the Overview row or empty space. Whether the host header's own `.contextMenu` still opens alongside
the list-level one is unverified; it is owner check 12.

## Tests
Meaningful: reverting `normalize` to pass-through, dropping the restored-follow in `prune`, enabling actions for mixed
selections, or stopping `BulkRun` at the first failure each fails at least one test. Gaps: M1 (select-all from a session),
L7, and nothing covers the AppModel paths (L1, L4, L5), which live in the app target and are not unit tested by design.

## Docs
`ARCHITECTURE.md` code map lists the new files and types; test count 232 matches the run. `README.md` section and shortcut
row match the code. `DESIGN.md` components and menus paragraph match except L8. Root `spec.md` status "built, awaiting owner
check" is correct for now.

Skipped/not checked: UI behaviour in the running app, real tmux kill/restore, the SwiftUI documentation text itself.
Risk: M1 is user-visible on a common gesture; L2/L3 races need fast repeated actions and are pre-existing in shape.
