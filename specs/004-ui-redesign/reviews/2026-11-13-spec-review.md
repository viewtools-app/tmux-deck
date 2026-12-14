# 004 UI redesign: spec review (2026-11-13)

Reviewed: `specs/004-ui-redesign/spec.md` and `mockups/*.html` at commit d156de7 on `release/bora/004-ui-redesign`.
Compared against `AGENTS.md`, `DESIGN.md`, `ARCHITECTURE.md`, `GITFLOW.md`, `README.md` and the current sources.

## Verdict
Approve with changes. The spec serves the owner's intent well (status-grouped list, visible labelled actions, live
preview beside the list, native colours, no Waiting, no Overview, Cmd+K) and the tmux fact behind Busy is right. No
finding forces a redesign, but three High items must be settled in the spec before tasks are written: one acceptance
criterion contradicts the body, multi-select in a mixed-host list is undefined, and the right panel as mocked is too
narrow for the preview the owner wants to read.

## Findings

### High

**H1. A3 contradicts the Status section** (Acceptance A3 vs Status: Busy, Idle, Offline)
A3 says grouping "follows `session_activity`"; the Status section (correctly) says `session_activity` is mostly key
input and Busy must use the newest `window_activity`. A builder testing to A3 builds the wrong thing.
Change: A3 reads "Busy/Idle grouping follows the newest `window_activity` of the session's windows and the threshold
setting".

**H2. Multi-select in a mixed-host list is undefined** (Main window > Session list "Multi-select works as today";
Command menu)
Today a selection is one host only: `SelectionRules.normalize` keeps one host, a Shift range "never switches host",
the range order comes from `SelectionRules.order(sections:)` (sidebar order: Overview, then per host), `BulkDetailView`
shows one host name, and README says clicking a row on another host starts a new selection. In "All sessions", Busy
and Idle the rows of all hosts are interleaved and regroup over time, so "as today" has no single meaning for
Shift-click, Cmd-A and Delete = Kill.
Change: state the rule. Suggested: keep one host per selection (no change to `BulkAvailability`, `ResolvedSelection`,
`BulkDetailView`); a Shift range uses the visible list order and keeps only the anchor host's rows; Cmd-click on
another host's row starts a new selection; Cmd-A selects the anchor host's visible rows. Replace
`SelectionRules.order` with the visible order from the new DeckCore list model and add tests. Remove the "Overview
never mixed" rule together with `SidebarItem.overview`. Update README line on multi-select.

**H3. Right panel width and window minimums are not specified** (Main window, Visual rules; DESIGN.md Tokens)
The mockups give the peek panel 260 to 300 pt. The 003 preview is monospaced pane text; an 80-column pane needs about
500+ pt at caption size, so a 300 pt panel turns "check quickly what each busy one is doing" into horizontal
scrolling. The main window minimum is 760x440 (`TmuxDeckApp.swift`), which cannot hold sidebar + list + a readable
preview.
Change: specify column behaviour: sidebar about 180 to 220 pt and collapsible, list column min about 300 pt, the
detail column takes the remaining width (min about 420 pt); raise the main window minimum (for example about
1000x560) and update the DESIGN.md window-minimum token. If the builder picks an inspector layout instead, the same
minimum widths apply.

### Medium

**M1. Remote clock skew now decides Busy/Idle** (Status: "Classification is a pure DeckCore function taking `now`")
`window_activity` is the remote host's epoch; `now` is the Mac's clock. Today skew only changes a label
(`RelativeTime.text(row.session.activity)`); with a 2-minute threshold a host whose clock is a few minutes behind
shows every session Idle, and one ahead shows everything Busy and "now". VM and WSL clocks drift after sleep.
Change: append `date +%s` to the existing poll string (same ssh round trip, invariant 3 holds), store a per-host
offset at poll time, classify with host-relative now, and test it. Reword A8 to "no new ssh round trip or tmux
command per poll; the poll gains `window_activity` and the host's clock". Or accept the limit explicitly in the spec.

**M2. The Offline group is stated inconsistently** (G1, Decided, Session list, Status)
G1, Decided and the Session list section say two groups, Busy then Idle; the Status section adds a third group,
Offline. It is not said whether Busy/Idle views, sidebar counts and the "N busy · N idle" summary include offline
sessions (their times are stale).
Change: say "Busy, Idle, Offline" everywhere; Busy and Idle views, their counts and the summary line count online
hosts only (the rule `DashboardSummary` uses today); offline sessions appear only in All and host views, dimmed to
0.7 opacity as DESIGN.md requires.

**M3. "Pane title when set" shows the host name for most rows** (Session list > Row; Lead's calls)
`Model.swift` notes that tmux defaults `pane_title` to the hostname, and the poll reads `q:pane_title` raw. For every
plain shell the row would show the machine's hostname next to the host chip, and today's `DetailView` already shows
any non-empty title this way.
Change: define the row subtitle as a DeckCore function with tests, for example: idle shell -> `PaneLabel.text`;
otherwise the title when non-empty and the command is not a shell, else the command label. Do not add a field to
detect the default title unless needed.

**M4. Capabilities lost or not placed** (Anti-goals, Saved sessions, Overview removal)
- Overview "stale sessions" (only idle shells, untouched for 3 days; `DashboardSummary.idle`, README feature list),
  recent activity and attached-client count disappear with the Overview. The anti-goal list does not mention them.
- "Restore All (N)" for a host's saved sessions (host header context menu, `SidebarView.swift`) has no place in the
  new design; A2 only lists per-session actions.
- It is not said whether a host view still shows that host's saved sessions (today they sit under their host, and
  only for online hosts per `HostSection.saved`).
Change: either keep or explicitly drop each. Suggested: host view ends with a "Saved" group whose header has a
labelled "Restore All" button; the Saved view groups by host with the same button; stale sessions either get a
"stale" marker in the Idle group or are listed as dropped in Non-goals and README. Say whether `DashboardSummary` and
its tests are removed or reused for the summary line, so removing them is not read as "test weakened" under A7.

**M5. Most of the new logic is not assigned to DeckCore** (Status, Command menu, Acceptance; AGENTS.md project rules,
ARCHITECTURE invariant 9)
Only classification and Cmd+K matching are named as DeckCore. View filtering (All, Busy, Idle, host, Saved), grouping,
sort order, counts, the summary line, hidden-session handling, selection order (H2), row subtitle (M3) and the
threshold clamp are also logic. Without a DeckCore model, A1, A3 ("counts match the list") and A5 are only checkable
by eye.
Change: name one DeckCore list model (or extend `SidebarModel`, which already filters hidden sessions before search
and counts) and require unit tests for it. Reuse `RelativeTime` with a compact style for "now, 12s, 5m" instead of a
second formatter, and say whether "last seen" in `HostStatus.text` keeps its wording; VoiceOver should read the long
form.

**M6. Row order will move under the pointer** (Session list; Busy/Idle views "sorted by last activity")
Sort order inside the Busy and Idle groups of All and host views is unspecified, and Busy/Idle views sort by last
activity. With a 3 s poll and a 1 s tick, busy rows reorder and jump between groups continuously, which works against
the owner's "every button is hard to press" complaint (hover buttons and clicks land on a different row).
Change: sort inside each group by a stable key (host, then name; or name) and keep "sorted by last activity" out, or
re-sort only on user action. Group moves (Busy to Idle) stay, since they are the point.

**M7. Command menu targets and feasibility are ambiguous** (Command menu)
Not said: what a bare action item ("Kill" typed without a session) acts on; whether choosing a session result changes
the list selection; what happens on relock while the menu shows hidden sessions; where Cmd+K lives in the menu bar
(G-rule "every command has a menu item"). Arrow keys inside a focused `TextField` on macOS 14 need `onKeyPress`, which
is not proven in this codebase.
Change: a session result selects that session, then runs the action through the existing model calls (Kill still uses
`model.killTargets` and the alert); bare action items act on the current single selection and are disabled with 0 or
2+ rows; the menu closes on relock (as rename/kill alerts do today); add "Command Menu..." (Cmd+K) to the View menu,
disabled while a sheet is open. Make a small key-handling spike the first Cmd+K task.

**M8. No accessibility requirements** (whole spec; DESIGN.md Accessibility)
The redesign adds status icons, chips, hover buttons and a live-updating time label but states no accessibility rule.
Change: add an acceptance item: status icons carry "Busy", "Idle", "Offline" labels and do not rely on colour alone;
a list row is one VoiceOver element (name, host, status, subtitle, long-form time); sidebar host rows keep
`HostStatus.label`; offline rows stay at 0.7 opacity; the 1 s tick posts no announcements; keyboard path sidebar ->
list -> action bar works with Tab; Delete = Kill applies in the middle list (Delete in the sidebar does nothing).

**M9. The 1 s timer scope is unspecified** (Status: "the list re-renders on a local 1 s timer")
If the tick is state at `ContentView` level, the detail column (the 003 preview with text selection and pin-to-bottom)
re-evaluates every second. That risks dropping the user's text selection in the preview.
Change: limit the tick to the list (for example `TimelineView` around rows and group membership); the preview must not
depend on it. Add a check: a text selection in the preview survives 10 s.

**M10. Scope is large for one feature; split it** (whole spec)
It rewrites the main window (ContentView, SidebarView, DetailView, Overview removal), changes the poll, adds a
setting, a command menu, restyles five other windows, extends the screenshot script and updates four docs.
"Other windows ... restyled" has no concrete deltas and is not testable; Tmux Config already uses labelled
text-and-icon buttons (DESIGN.md).
Change: phase it with a checkpoint after each: (1) DeckCore groundwork: `window_activity` + clock, classification,
list model, selection rules, tests; (2) main window layout, list, right panel, toolbar labels, threshold setting,
Overview removal, docs and screenshots; (3) Cmd+K (could be its own spec). For other windows, list the exact changes
or move them out of 004.

**M11. A6 cannot be run as written** (A6)
`scripts/screenshots.sh` has no light/dark or accent switching; changing the system accent changes the owner's global
setting. "Look correct" has no checklist.
Change: add DEBUG-only hooks (for example `TD_APPEARANCE=light|dark` via `NSApp.appearance`; a tint override, noting
it only approximates the system accent) or state a manual step; add an objective check (`rg` finds no hex or
`Color(red:` in `Sources/TmuxDeck`) and a short checklist (readable text, selection follows accent, status icons
visible in both modes).

### Low

**L1. Busy semantics caveats** (Status; Lead's calls "not recent typing")
tmux bumps `window_activity` on any pane output (`window_update_activity` from input parsing), so the claim is right,
but echoed keystrokes are output too, so typing does make a session Busy; TUIs that redraw (htop, watch, a clock in the
prompt) are always Busy; attaching resizes and redraws. State these as accepted. Insert `window_activity` before
`window_name` in `windowFields` (free-form field last, invariant 3), update the poll fixtures, and keep the field out
of `WindowSnapshot` so snapshot JSON does not change every poll.

**L2. Sticky group headers** (Session list)
Keep `List(selection:)` (multi-select, `contextMenu(forSelectionType:)`, `onDeleteCommand`); a `LazyVStack` with
pinned headers would lose all of that. Say headers are sticky only if `List` provides it.

**L3. Threshold setting location** (Status; Left to the builder)
"Settings > General" does not exist (tabs: Hosts, Workspace, Terminal, Editor). Name the tab or add General. Clamp
10 s to 1 h in DeckCore with a test.

**L4. Branch base conflicts with GITFLOW** (header; Lead's calls)
GITFLOW: a feature branch starts from its release main. Since 003 must merge into `release/bora/main` first anyway,
rebase 004 onto `release/bora/main` before the build starts rather than after.

**L5. Mockup leftovers not covered by the ignore note** (header "Mockups")
Besides Waiting and the purple accent, the mockups show single-letter shortcuts (R, H, Delete glyph) and Cmd+O on
buttons, Tmux config in the sidebar, "Group" and "Filter" chips, and a forced dark terminal block. Say these are not
part of the spec (no single-key shortcuts; the preview keeps system default colours per DESIGN.md).

**L6. Minor duplication and overflow** (Toolbar; Session list top bar)
New Session appears in both the toolbar and the list top bar; pick one or accept it. Labelled toolbar items can
overflow into the toolbar's overflow menu in a narrow window, hiding them against G2; H3's minimum width covers it.

## Acceptance criteria testability
- A1, A5: testable once M5's DeckCore model exists; otherwise screenshot only.
- A2: needs a table of every action by context (live, saved, hidden, offline, multi) -> panel button, top bar,
  context menu, Session menu, Cmd+K. Suggest adding it to the spec; it also closes M4.
- A3: wrong field (H1); counts testable with M5.
- A4: matching and ranking testable; key handling manual (M7).
- A6: see M11. A7: testable (`swift test`), clarify DashboardSummary tests (M4). A8: testable with a poll-string test;
  reword per M1. A9: checkable by review.

## Project rules
- Public-safe: spec and mockups use only fake hosts (devbox, wslbox, This Mac) and generic paths; no real host names
  or home paths found. `specs/` is part of the public export, so this holds as required.
- DeckCore with tests: see M5.
- DESIGN.md changes the spec implies and A9 must cover: the "Monitor-first ... overview shows facts" principle,
  window minimums, stat tile and `DashboardView` components, "selection never mixes Overview", host header wording
  now in sidebar rows, the empty-state pattern (`EmptyLine` lives in `DashboardView.swift`). ARCHITECTURE.md: App
  architecture (selection held as `Set<SidebarItem>`, two-column split), code map entry for `DashboardSummary`,
  `Selection.swift` description.

## What I checked
Read the spec and both mockup sources in full; DESIGN.md and ARCHITECTURE.md in full; README feature list,
multi-select paragraph and shortcuts table; GITFLOW branch table. In sources: poll fields and format
(`TmuxCommands.swift`), `Session`/`Pane`/`PaneLabel` (`Model.swift`), parser field handling, `DashboardSummary`,
`RelativeTime` and `HostStatus`, `SelectionRules` and `HostSection` outlines, `SessionSnapshot` fields, sidebar saved
section and `SavedMenu`, menu and toolbar buttons, shortcuts, `searchable` and `onDeleteCommand` placement,
screenshot and DEBUG hooks.

## What I did not check
Did not build, run or test the app. tmux activity semantics are from knowledge of the tmux source, not re-verified
on a live server. SwiftUI feasibility points (sticky `List` headers on macOS, `onKeyPress` arrows in a focused
`TextField`, preview selection under a 1 s tick) are not prototyped. Did not read CONTRIBUTING.md Known traps,
`Sheets.swift`, `SettingsView.swift` or `ConfigEditorView.swift` beyond grep hits.
