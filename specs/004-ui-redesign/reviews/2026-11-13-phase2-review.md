# Review: 004 UI redesign, Phase 2 (main window)

- Scope: `git diff a2adba5..b04a4a9` on `release/bora/004-ui-redesign` (T6 to T11).
- Inputs: `spec.md` (Phase 2, Visual rules, Acceptance), `plan.md` Phase 2, `tasks.md` T6 to T11, `run.md` Decisions, the
  diff, the visual-check reports under `/tmp/td-004-p2/`.
- Reviewer: independent, read-only. Not run by the reviewer: `swift test` and the app GUI. Test counts below are from
  `run.md` (implementer runs), not reproduced here.

## Verdict

**Changes needed.** The structure is good: the three-column split is clean, `SessionActions` matches the old rules,
the 1 s tick is limited to two row cells, the preview stays isolated from the tick, the DEBUG hooks are compiled out of
release builds, and the docs are mostly current. One possible blocker has not been checked: every live row has a
tap gesture that may take clicks away from `List` selection. There is also one selection-pruning bug and one A5
regression in the sidebar. If a real click check shows that row selection (click, Cmd-click, Shift-click) works, H1 drops to Low and the
verdict becomes "approve with changes".

## Findings

### High

**H1. Every live row carries `.onTapGesture`, which can take clicks from `List` selection (not reproduced)**
- Where: `Sources/TmuxDeck/SessionRowView.swift:51-53` (`.contentShape(Rectangle())` then `.onTapGesture { onTap?() }`),
  used by every group row via `SessionListView.swift:83`.
- Problem: the gesture is attached even when `onTap` is nil (all normal group rows). On macOS a plain
  `onTapGesture` on a `List` row commonly competes with the list's own click handling. Selection can then lag,
  need a second click, or lose Cmd/Shift modifiers. The full-row `contentShape` makes the whole row the gesture's
  hit area.
- Failure scenario: click `acme-api` in All sessions. The tap gesture fires a no-op closure. Depending on the gesture arbitration the
  row is not selected, or it is selected only after a delay. Cmd-click and Shift-click may also not reach
  `List(selection:)`. That breaks A2 and the selection rules. No screenshot can show this, because the shots set the
  selection through `TD_SELECT`, not through a click.
- Fix: attach the gesture only for Stale rows (`if let onTap { view.onTapGesture(perform: onTap) }` with a
  conditional modifier), or use `.simultaneousGesture(TapGesture().onEnded { onTap?() })`. Then click-test plain,
  Cmd and Shift selection in the installed build.

### Medium

**M1. Pruning on view change uses the `list` captured at the previous render, so it likely does nothing**
- Where: `Sources/TmuxDeck/ContentView.swift:109`
  `.onChange(of: listView) { selectionSet.formIntersection(list.visibleOrder) }`, where `list` is a body-local `let`
  (line 78).
- Problem: SwiftUI calls the `onChange` action closure with the values captured when the closure was created. Apple's
  own `[playState]` example shows that captured values are the old ones. The `list` built for the old view
  still contains every selected row, so the intersection keeps everything.
- Failure scenario: select `devbox/acme-api` (Busy) in All sessions, then click Idle in the sidebar. The row is no longer
  visible, but the selection keeps it. The detail column still shows `acme-api`, and Delete in the list asks to kill a row
  that the list does not show. DESIGN.md:34 says a new view starts a new selection (see L6).
- Fix: inside the closure, rebuild the order from current state:
  `{ _, new in let s = sections; selectionSet.formIntersection(sessionList(s, unfiltered: hostSections(search: ""), view: effectiveView(s)).visibleOrder) }`,
  or clear the selection on a view change if that is the intended rule. Add the rule to DeckCore with a unit test
  if possible (for example `SelectionRules.prune(_:visible:)`).

**M2. A visible status was lost: non-online hosts no longer show their status text in the sidebar**
- Where: `Sources/TmuxDeck/SidebarView.swift:40-54` (`HostRow`): a dot, the name, and a count only when online.
  `HostStatus.text` appears only in `.help`.
- Problem: the old host header showed the non-online detail ("Offline", "No tmux", "Loading") as caption text under
  the name. Now the status is shown only by the dot colour and a tooltip. Telling offline from no-tmux then
  depends on red versus orange alone, which goes against the spec's visual rule that status is not shown by colour
  alone, and against A5's "every host's state is visible". VoiceOver still gets it from `HostStatus.label`.
- Failure scenario: a colour-blind user, or anyone glancing at the sidebar, sees `nas` and `wslbox` with similar
  dots and no text. Without hovering, they cannot tell an unreachable host from one without tmux.
- Fix: show `HostStatus.text(section)` as `.caption2` secondary text for non-online states (the count slot is free
  there), or give each state a distinct SF Symbol. Otherwise DESIGN.md:54 ("A host's non-online states also show text under
  the name") is now false and has to be corrected.

### Low

**L1. The spec's "stale" marker on rows in their normal group is missing, and the gap is not logged**
- Where: `Sources/TmuxDeck/SessionRowView.swift:21-38` never reads `item.stale`. Spec `spec.md:91-93`: "they
  are also in their normal group, with a "stale" marker".
- Failure scenario: an Idle row untouched for 5 days looks the same as one idle for 10 minutes, except for the time text. The
  Stale section is collapsed by default, so the user has no sign that the row is stale.
- Fix: add a small marker (for example a `.caption2` "stale" text or an `archivebox` symbol with a help tooltip) when
  `item.stale`, and include it in `RowAccessibility.label`. Or log the owner's decision to drop it in `run.md`.

**L2. The select-all check swallows a Cmd-click on another host when that click completes the visible set**
- Where: `Sources/DeckCore/Selection.swift:36-38`.
- Problem: `selectAll` is true whenever the new set contains every visible item. A Cmd-click that adds the last
  visible row looks the same as Cmd+A.
- Failure scenario: the Busy view shows two rows, `devbox/a1` and `wslbox/b1`. With `a1` selected, Cmd-click `b1`. The new set is
  {a1, b1}, which is all of `order`, so `keep = oldHost` (devbox) and `b1` is dropped. The click looks ignored,
  while the rule says a single add on another host replaces the selection.
- Fix: treat the change as select-all only when more than one item was added (`added.count > 1 &&
  Set(order).isSubset(of: new)`). Add a test with this two-row case next to `SelectAllTests`.

**L3. The ticking status icon can disagree with the row's group and spoken status until the next poll**
- Where: `SessionRowView.swift:23-25` recomputes the status on each tick, but the group (`SessionListView.swift:80`) and
  the a11y label (`SessionRowView.swift:56`, `item.status`) use the status from list build time.
- Failure scenario: with a 10 s threshold and a slow poll interval, a row in the Busy group switches to the dashed Idle icon
  after 10 s and stays under "Busy 3", and VoiceOver still says "busy". This is acceptable if intended, but it is
  not documented.
- Fix: document it in DESIGN.md (the group and label follow the poll; the icon follows the clock), or rebuild the
  groups on a coarse timer (for example every 5 s) instead of per row.

**L4. View menu Show Hidden: no feedback on failure and no guard against a second prompt**
- Where: `Sources/TmuxDeck/TmuxDeckApp.swift:67-` (`HiddenSessionsCommand`), `Task { _ = await gate.unlock() }`.
- Failure scenario: if the user cancels or Touch ID fails, nothing happens and nothing is shown. Choosing the item
  twice quickly starts two authentication prompts. The toolbar path may handle this differently. Check that both paths share one
  helper.
- Fix: route both the menu and the toolbar through one `AppModel` method that ignores re-entry while a prompt is
  open and shows the same failure note as the toolbar.

**L5. ARCHITECTURE.md still lists a "sidebar menu" consumer**
- Where: `ARCHITECTURE.md:46` (and the matching wording near line 55): `ResolvedSelection` is said to be used by the
  "sidebar menu". Since T7 the sidebar has only views, and the menu is the list's `contextMenu(forSelectionType:)`.
- Fix: replace it with "list context menu".

**L6. DESIGN.md does not match the code in three places**
- `DESIGN.md:23`: "icon-only only when narrow". Since T10b the action bar is a `ViewThatFits` with two labelled layouts,
  with no icon-only form.
- `DESIGN.md:34`: "a new view ... starts a new selection". The code tries to prune to the visible rows (and see M1).
  The sentence must match whichever rule M1 settles on.
- `DESIGN.md:54`: "A host's non-online states also show text under the name". This is false since T7 (M2).
- Fix: update these sentences in the same commit as the M1 and M2 fixes.

### Nit

- **N1.** `SessionRowView.swift:69-76`: the hover Attach and Open in editor enable rules repeat the logic of
  `SessionActions.available`. Use `SessionActions.available(online:path:hasEditor:killing:hidden:)` so the menus, action bar
  and hover cannot drift apart.
- **N2.** `DetailView.swift`: the computed `can` property is evaluated several times per render, and each time it calls
  `EditorLauncher.installed()` (a Launch Services lookup). Compute it once per body, as `ContentView` does for `list`.
- **N3.** `DESIGN.md:14`: the Type line ends with a dangling `; `.
- **N4.** `ContentView.swift:23,77`: `hostSections(search:)` runs twice per render (filtered and unfiltered). This is fine
  at the current sizes; note it if host counts grow.

## Checks requested in the brief

| Check | Result | Evidence |
|---|---|---|
| Selection stays on one host | OK | `SelectionRules.normalize` keeps one host; `selection(order: list.visibleOrder)` at `ContentView.swift:88` |
| Shift range in visible order | OK | `visibleOrder` is group rows only; Stale rows have no tag (`SessionListView.swift:92`) |
| Cmd+A keeps the anchor host | OK with a gap | `Selection.swift:36`; see L2 for the Cmd-click edge case |
| Stale rows not double-tagged | OK | Stale rows use `.id("stale-"+id)` with no `.tag`; a tap selects the group row (but see H1) |
| Prune on view change | Not OK | M1 |
| Hidden sessions while locked and relocked | OK by reading | `onChange(of: sections)` prunes; `gate.unlocked` false calls `dismissHiddenTargets()` (`ContentView.swift:108,110`) |
| Delete = Kill only in the list | OK | `onDeleteCommand` is only on the list (`SessionListView.swift:114`); `deleteSelection` checks `enabled(model:)` |
| 1 s tick limited to row cells | OK | Two `TimelineView`s around the icon and the time only (`SessionRowView.swift:23,34`) |
| Preview not rebuilt by the tick | OK | `DetailView` no longer observes the monitor; it gets only the selected session's `previews` |
| Kill confirm, restore disabling, unsaved-changes guards, shortcuts | Unchanged | Same confirm dialogs in `ContentView`; Restore and Restore All disabled while restoring (`SessionRowView.swift:128,152`); config editor guards not touched by the diff |
| Only the allowed tests removed | OK | `DashboardSummaryTests` and the Overview cases in `SelectionRulesTests`, listed in commit 5e13c43 as the plan allows |
| `SessionActions` equals the old rules | OK | Each rule compared by hand: hide/unhide always; attach and rename when online; editor when online with a path and an editor; kill when online and not killing |
| `Shell.quote` and exact-match targets untouched | OK | No change in the command layer in this range |
| DEBUG hooks only in DEBUG | OK | `DebugSnapshot.swift` is wrapped in `#if DEBUG`; `selectFromEnvironmentOnce` and the tint hook are guarded |
| No hex colours outside `PreviewText.swift` | OK | `rg 'Color\(red:|#[0-9A-Fa-f]{6}' Sources` hits only `PreviewText.swift` (run.md exclusion) |
| Tracked files public-safe | OK | Script uses fake hosts, `/tmp/td-demo/home`, `192.0.2.17` (documentation range); docs and images use demo data |
| ARCHITECTURE.md, DESIGN.md, README match the code | Partly | L5, L6, N3; README image links resolve |

## Acceptance

| Id | Status | Evidence |
|---|---|---|
| A1 | Met | Three columns (sidebar views, list, detail) in `ContentView`; Overview page and its code removed; minimum size 1000 x 560 in `TmuxDeckApp.swift`; the all, session and multi shots show the layout |
| A2 | Partly | Rows, groups, the Stale section, the Saved groups and the hover overlay are present. The "stale" marker on normal rows is missing (L1). Click selection is at risk (H1, not checked with a real click). Hover was never seen in a shot |
| A5 | Partly | Offline rows are dimmed, and the Offline group exists in `SessionList` (unit-tested only; the demo has no Offline group, run.md). Host status text in the sidebar is lost (M2), and offline hosts show no count |
| A6 | Partly | The hex check passes, and only system colours and fonts are used. Accent and tint are not verified, because the shots capture an inactive window and run.md moves this to the owner. The 10 s preview selection check belongs to the owner. The multi-dark, saved-dark, offline-light, tint-orange and config shots were not judged. Cmd+K is in Phase 3 |
| A7 | Met by code reading | Shortcuts, kill confirm, restore disabling and unsaved-changes guards are unchanged in the diff. run.md reports 378 tests, 0 failures, 10 skipped; the reviewer did not run `swift test` |
| A9 | Partly | ARCHITECTURE.md, DESIGN.md and README were updated in T11, but L5, L6 and N3 are still wrong or stale |

## Not verified by this review

- `swift test`, `swift build`: not run.
- The app was not launched. Click selection (H1), hover, focus, the accent colour and the tint were not observed.
- Shots not judged: multi-dark, saved-dark, offline-light, tint-orange, config.
- Part of the second visual-check report (`/tmp/td-004-p2/visual-check-2.md`) was redacted by a hook before the
  reviewer could read it, so this review does not rely on that value.

## Re-review of T12 fixes (2026-11-13)

- Scope: `git diff 69ec089..f0cca75` (67b0bb3, da72c30, f0cca75), checked against the findings above and the
  coordinator's decision in `run.md` (L2 with an explicit `selectAll` flag, N4 rejected).
- Ran by the reviewer on b6b53ff: `swift build` clean; `swift test` 380 tests, 0 failures, 10 skipped (opt-in).
  Not run: the app GUI (no real click, Cmd-click, Shift-click, Cmd+A or Edit menu check).

### Verdict

**Approve with changes.** Every accepted finding is fixed in code. One new Low issue in the L2 fix (the Cmd+A
detection misses some real Cmd+A presses), and H1 still needs the owner's click check in the installed build,
because nothing in T12 exercised a real click.

### Per finding

| Id | Status | Evidence |
|---|---|---|
| H1 | Fixed in code, not click-tested | `SessionRowView.swift:54,87-93`: `OptionalTap` adds `onTapGesture` only when `onTap` is set. Group rows are built with `row(item).tag(...)` and no `onTap` (`SessionListView.swift:83`), so plain click, Cmd-click and Shift-click on them reach `List(selection:)` with no competing gesture; `contentShape` and `onHover` stay but do not take clicks. Only Stale rows (no tag) keep a tap, which sets the selection through the same Binding (`SessionListView.swift:92`). `run.md` T12 records no real click test. |
| M1 | Fixed | `ContentView.swift:115-118` builds the order with `view: new`, so the intersection uses the new view's rows. `sections` / `unfilteredSections` are captured from the render that made the closure, but a view change does not change them, and a data change is pruned by `onChange(of: sections)`. Using `new` instead of `effectiveView` is safe: `SidebarModel.sections` always returns every configured host, so the sidebar cannot offer a host view that `effectiveView` would remap. No unit test (logged in `run.md`). |
| M2 | Fixed | `SidebarView.swift:47-52`: `HostStatus.text` as `.caption2` secondary under the name for non-online hosts; the count stays online-only; the a11y label is unchanged (`HostStatus.label`). |
| L1 | Fixed | `SessionRowView.swift:29`: "stale" `.caption2` text on group rows when `item.stale` (not repeated inside the Stale section); `RowAccessibility.label(stale:)` (`RowAccessibility.swift`) with `testStaleMarkerSpokenAfterStatus`. |
| L2 | Fixed, with a new gap (R1) | `Selection.swift`: the implicit "every visible row selected" check is gone; `selectAll` is a parameter. `testCmdClickCompletingTheVisibleSetOnAnotherHostReplaces` covers the review case; the select-all tests now pass `selectAll: true`. The app-side signal is `ContentView.isSelectAllEvent` (`ContentView.swift:40,45-48`); see R1. |
| L3 | Fixed (doc) | `DESIGN.md:35-36`: icon and time follow the 1 s clock; group, stale marker and VoiceOver status follow the poll. |
| L4 | Fixed | `AppModel.tryUnlock` (`AppModel.swift:58-67`) is used by the toolbar (`MainToolbar.swift:24`) and the View menu (`TmuxDeckApp.swift:80`). `AppModel` is `@MainActor`, so `unlocking` and `unlockFailed` are main-actor state. The guard resets on every outcome: `unlocking = false` runs right after `await gate.unlock()`, which is non-throwing and returns false on Touch ID failure, on cancel and on a lock during the prompt (`LockGate.swift:57-67`). The menu path now shows the same "Not unlocked" note in the toolbar. |
| L5 | Fixed | `ARCHITECTURE.md:46,55` say "list context menu"; no "sidebar menu" left in ARCHITECTURE.md or DESIGN.md. |
| L6 | Fixed | `DESIGN.md:23` ("`ViewThatFits` with two labelled layouts, never icon-only"), `DESIGN.md:34-35` (a view change prunes to the rows still shown, matching M1), `DESIGN.md:55` (host row shows `HostStatus` text when not online, matching M2). |
| N1 | Fixed | `SessionRowView.swift:63-81`: hover Attach and Open in editor, and `openInEditor()`, use `SessionActions.available`; same result as the old `EditorLauncher.canOpen` (`online && !path.isEmpty && editor != nil`). |
| N2 | Fixed | `DetailView.swift:54-55`: editor and action set resolved once per `actionBar` render and passed to both `ViewThatFits` layouts. |
| N3 | Fixed | `DESIGN.md:14`: trailing `; ` removed. |
| N4 | Rejected by the coordinator | Not re-checked. |

### New findings from the fixes

**R1 (Low). `isSelectAllEvent` misses Cmd+A with Caps Lock on, and Select All from the Edit menu by mouse**
- Where: `ContentView.swift:45-48`:
  `e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command && e.charactersIgnoringModifiers == "a"`.
- Problem: `.deviceIndependentFlagsMask` includes `.capsLock` (and `.numericPad`, `.function`, `.help`). With Caps Lock on,
  the flags are `[.command, .capsLock]`, so the check is false, while AppKit still runs Select All (key equivalents
  ignore Caps Lock). On non-Latin input sources `charactersIgnoringModifiers` may not be "a" either (not checked). Edit >
  Select All chosen with the mouse is a mouse event, so it is never detected; this is noted in the code comment and in
  `run.md`, but DESIGN.md:22 still says Cmd-A / select-all keeps the anchor host without exception.
- Failure scenario: Busy view shows `devbox/a1` and `wslbox/b1`, `a1` is selected, Caps Lock is on. Cmd+A gives
  `new = {a1, b1}`, `added = {b1}`, `selectAll = false`, so `normalize` treats it as a Cmd-click on another host and the
  selection jumps to `b1`. Same result with Edit > Select All by mouse.
- Fix (smallest): compare only the relevant modifiers,
  `e.modifierFlags.intersection([.command, .shift, .option, .control]) == .command`, and compare `charactersIgnoringModifiers?.lowercased()`.
  More robust: invert the signal, so that select-all is "every visible row is in `new`" unless the current event is a mouse
  event with Command (the only way a single add can complete the visible set). That also covers the Edit menu by mouse and
  any keyboard layout. Either way, add one line to DESIGN.md if the mouse-menu case stays unsupported.

**Not verified (owner's check in the installed build):** that SwiftUI calls the selection Binding setter synchronously
inside the Cmd+A keyDown (the whole L2 app-side fix depends on `NSApp.currentEvent` being that keyDown at that moment);
plain click, Cmd-click and Shift-click on group rows (H1); a tap on a Stale row selecting its group row.

**Nit.** `SelectAllTests.testSelectAllWithOldHostFullySelectedKeepsOldHost` and
`SelectionRulesTests.testSelectAllKeepsSelectedHostWhenItIsFullySelected` are now the same case; one can go.
