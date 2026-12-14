# Run: 002 multi-select

Status: built, reviewed, owner manual checks passed 2026-11-10; merged into `main` (follow-up nits and UI audit Low fixes merged 2026-11-13, `6166d88`)
Branch: `request/002-multi-select` (from `request/ui-audit-fixes`); tasks commit directly on it, one at a time.

## Tasks
| Task | Title | Deps | Agent model | Status |
|---|---|---|---|---|
| T1 | Selection types and rules | - | sonnet | done f2eb25d |
| T2 | Bulk actions, availability, result | - | sonnet | done 6f15dee |
| T3 | AppModel bulk operations | T1, T2 | sonnet | done d85ce32 |
| T4 | Multi-select sidebar and detail pane | T3 | sonnet | done 95b1323 |
| T5 | Menus act on the selection | T4 | sonnet | done 481d914 |
| T6 | Docs and final manual check | T5 | sonnet | done ff9ed1d |

## Decisions
- 2026-11-10 | user | Multi-select only within one host | owner reply | spec scope
- 2026-11-10 | coordinator | Branch `request/` not `release/<name>/...`: no release main exists and GITFLOW switch plan is UNCONFIRMED; same pattern as `request/ui-audit-fixes` | GITFLOW.md "Current state" | -
- 2026-11-10 | coordinator | parallel 1, per-task review off | AGENTS.md Workflow options | -
- 2026-11-10 | coordinator | Spec design calls accepted as written (Delete on saved-only does nothing, single Forget no confirm, mixed live+saved enables nothing, cross-host normalize rules, failure-only result alert) | routine, inside approved scope | spec.md
- 2026-11-10 | T5 | `.contextMenu(forSelectionType:)` on the List (no fallback used); one row delegates to the unchanged `SessionMenu`/`SavedMenu`, 2+ rows use bulk buttons from `BulkAvailability`; `ResolvedSelection` (SessionMenu.swift) is shared by sidebar menu and Session menu. Single saved Restore in the Session menu is now disabled on an offline host (A6 matrix) | untestable by agents, owner checks below | plan.md 1, 3
- 2026-11-10 | coordinator | Agents cannot click the UI: "run the app" checks = `swift build`/`./build.sh` plus launch smoke only; interactive checks go to the owner's manual list in this file. This Mac has no tmux: no local `td-test-*` sessions; never touch real hosts | environment | -
- 2026-11-10 | fix | L1: skipped Restore names (in flight, no snapshot) are tracked in `BulkResult.skipped` and excluded from both done and N (the message counts only names that were attempted); an all-skipped run shows no alert | review L1 | A13
- 2026-11-10 | fix | L7: a range and a Cmd-click on another host are the same set difference when the anchor is the last row of its host, so `normalize` gets `extend` (Shift held, read from `NSEvent.modifierFlags` in ContentView); with `extend` a cross-host add never switches host, without it A2 "single other-host add replaces" applies | review L7 | A2
- 2026-11-10 | fix | M1: Overview wins only when it is the sole added item | review M1 | A3

## Deferred
- L3: DONE 15f4439 (`InFlight` in DeckCore, `AppModel.kill` skips names already being killed, Kill disabled while in flight).
- L6: DONE (`ResolvedSelection` now in DeckCore, see commit subject "resolve selection in one ResolvedSelection").
- Nit: DONE (deleted `SelectionRules.isSingle` and `BulkAvailability.canAttachOrRename`).
- Nit: DONE (Kill and Forget alerts use `alert(presenting:)` via `ConfirmAlerts` in ContentView; dismiss flash is UI-only, not unit-tested; follow-up: the alert title argument is not covered by `presenting:`, so `ConfirmAlerts` now keeps the last shown title in `@State` to avoid an empty-title flash).
- Nit: DONE (`BulkRun` is `@MainActor`).

- Owner checked L3/L6 by hand on the build from `416c81b` (local `td-test-*` sessions) and reported OK (2026-11-10).

## Checkpoints
## Review fixes
Commits: 587ca9a review, dfc5289 M1+L7+L1 core, ab1666b L1/L2/L4/L5 app, feb5cea docs (L8). `swift test`: Executed 235 tests, with 10 tests skipped and 0 failures. `swift build` and `./build.sh` rc=0. Deferred items listed above.
Review fixes 2: ad6ac2d select-all keeps the selected host (A2), bulk kill always refreshes the host once (A14). `swift test`: Executed 236 tests, with 10 tests skipped and 0 failures. `swift build` and `./build.sh` rc=0.

## Owner manual checks
Agents cannot click the UI or run tmux here; run these on `td-test-*` sessions only.

Result: the owner checked these and the UI audit list on the build from `3af00a3` and reported OK (2026-11-10).

1. T3: single Kill alert text and result unchanged (title "Kill session X?", warnings or "The session on H will be terminated."); failed kill still shows "Failed to kill session: ...".
2. T3: single Restore, single Forget (immediate, no alert) and Hide/Unhide still work from the menu, Session menu and sidebar.
3. T3: Delete key on a live session still opens the kill alert.
4. T4: Cmd-click and Shift-click select several rows; Cmd-A selects all; detail pane shows "N sessions selected" with host and names.
5. T4: Cmd-click a row on another host replaces the selection; Overview never stays selected with sessions.
6. T4: Delete with 2 live sessions opens one Kill alert listing both; Delete with saved only or mixed does nothing.
7. T4: bulk pane buttons enable per matrix (Restore/Forget for saved, Hide/Unhide/Kill for live, none for mixed); Forget confirm lists all names.
8. T4: select 2 hidden sessions, relock: they drop from the selection; restoring a selected saved session keeps it selected as the live one.
9. T4: single selection still starts the preview; with 2+ selected the preview stops.
10. T5: Session menu and sidebar context menu enable matrix: 1 live, 2 live, 2 saved, mixed live+saved (nothing enabled), offline host (only Hide/Unhide and Forget). Hide flips to Unhide only when all selected are hidden.
11. T5: single selection menus keep labels, order and shortcuts (Attach/Restore Cmd-Return, Rename Cmd-Shift-R); with 2+ selected Attach and Rename are disabled and Cmd-Return does nothing.
12. T5: right-click a selected row acts on the whole selection and keeps it; right-click an unselected row acts on that row only; right-click the host header still offers Restore All.
13. T5: Forget from the menu with 2+ saved asks first (lists names); with 1 saved it forgets at once.
14. T5: partial failure: kill one of 3 sessions outside the app, then Kill all 3 from the menu: one combined alert lists the failure, the other two are killed.
15. T4: Forget from the bulk detail pane with 2+ saved shows the confirm alert (lists all names); this replaces the old T3 note about `forgetRequest`.
16. T6 docs: skim README "Selecting several sessions", DESIGN.md menus/patterns and ARCHITECTURE.md code map against what you see in the app.
