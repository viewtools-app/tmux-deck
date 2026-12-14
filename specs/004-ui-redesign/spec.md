# 004 UI redesign - spec

Status: approved by the owner 2026-11-13 (after the independent review, `reviews/2026-11-13-spec-review.md`). Phase 1 planned (`plan.md`, `tasks.md`, `run.md`).
Release: `bora`. Branch: `release/bora/004-ui-redesign`. The new detail panel builds on the 003 coloured, full-height
preview, so 003 merges into `release/bora/main` first and 004 is rebased onto `release/bora/main` before the build
starts (GITFLOW: a feature branch starts from its release main).
Mockups: `mockups/linear-v1.html` (layout A is the first option) and `mockups/colors-v1.html` (option 1, macOS native,
is the chosen style). Static HTML with fake data. Ignore these mockup details, they are not part of the spec: the
"Waiting" group, the purple accent, single-letter shortcuts (R, H, Delete glyph) and Cmd+O on buttons, Tmux Config in
the sidebar, the "Group" and "Filter" chips, and the forced dark terminal block (the preview keeps system default
colours, DESIGN.md).

## Intent and why
The owner opens Tmux Deck to see which tmux sessions exist across this Mac and the ssh hosts, which ones are busy,
and to check quickly what each busy one is doing. Today the app works but "looks not pretty, a bit cluttered, and
every button is hard to press": in the session detail only Attach is a visible button (Rename, Hide, Kill, Open in
editor sit behind a "..." menu or a right click), the toolbar is icon-only, sidebar rows have no actions, and the
Overview is a separate page. The redesign keeps every feature and changes how the main window is laid out and
operated, in the spirit of Linear (calm dense list, status icons, labelled buttons, a command menu) and in the macOS
native colour style.

## Goals
- G1: One main list of all sessions, grouped by status (Busy, Idle, Offline), scannable at a glance.
- G2: Every action on a session is a visible, labelled button (no action reachable only through a hidden menu).
- G3: Selecting a session shows a right-hand panel with its info, its action buttons and the live coloured preview.
- G4: A command menu (Cmd+K) to jump to a session or run any action by typing.
- G5: The look follows macOS: system colours, semantic light/dark, the user's accent colour.

## Non-goals
- No "Waiting for you" status and no detection of programs waiting for input.
- No new session features (no typing into panes, no new tmux commands) beyond what G1 to G4 need.
- No custom colour theme, no third-party UI dependency, no web view.
- Later feature (not 004): restyling Tmux Config, Settings, New Session, Rename and Copy To sheets. They keep their
  behaviour and look in 004. The only change to Settings is the new threshold control (Phase 2).
- Recent-activity list and attached-client count of the old Overview are dropped (README updated).

## Anti-goals
- Any existing capability becoming unreachable (hidden sessions behind Touch ID, saved sessions and restore,
  multi-select bulk actions, workspaces, Open in editor, Tmux Config copy-to, offline host data, stale-session list,
  Restore All).
- Buttons that only appear on hover with no other visible way to reach the same action.
- Hard-coded colours that break light mode, dark mode or the user's accent colour.
- More ssh round trips or tmux commands per poll than today.

## Decided (owner)
- Layout A: sidebar of views and hosts, a middle list grouped by status, a right panel with labelled buttons and the
  live preview.
- Colour style 1, macOS native.
- No Waiting status: groups are Busy, Idle and Offline.
- Overview page is removed; "All sessions" is the overview, with a one-line summary at its top.
- Cmd+K command menu: yes; every command it offers also has a visible button or menu item.
- Toolbar buttons get text labels.

## Phases
Each phase is shippable and testable on its own, with a checkpoint (`swift test` green, review) before the next.
- Phase 1, DeckCore groundwork (no UI change): poll and clock, status classification, row text, list model, selection
  order, `RelativeTime` seconds. All unit-tested. Saved-session JSON is unchanged.
- Phase 2, main window: sidebar views, grouped list, right panel, hover buttons, threshold setting, accessibility,
  Overview removal, docs and screenshots.
- Phase 3, Cmd+K command menu, starting with a small spike (arrow keys inside a text field on macOS 14).

## Phase 1: DeckCore groundwork
- Poll: `windowFields` gains `window_activity`, placed before `window_name` (the free-form field stays last,
  invariant 3). The poll command also runs `date +%s` on the host in the same ssh round trip (invariant 3 holds, no
  new command). The parser stores a per-host clock offset (host now minus Mac now) at poll time. `window_activity`
  is kept out of `WindowSnapshot`, so snapshot JSON does not change every poll. Poll fixtures and parser tests are
  updated.
- Classification: a pure function `status(session, now, offset, threshold)`. Busy when the newest `window_activity`
  of the session's windows, compared with host-relative now (`now + offset`), is within the threshold; otherwise
  Idle; sessions of an offline host are Offline. Threshold default 2 minutes, clamped to 10 s ... 1 h in DeckCore.
  Accepted limits: tmux bumps `window_activity` on any pane output, so echoed typing makes a session Busy, TUIs that
  redraw (htop, watch, a clock in the prompt) always look Busy, and attaching (resize and redraw) also counts.
- Row text: a function returns the subtitle. Idle shell: `PaneLabel.text`. A Claude Code pane: its pane title when
  non-empty, else its label. Any other program: the command label. (tmux defaults the title to the hostname, so a
  plain title is only trusted for Claude Code; owner decision 2026-11-13.) No new field.
- Time label: `RelativeTime` gets a compact style for "now, 12s, 5m, 2h, 1d" (seconds added) and a long form for
  VoiceOver. The wording of "last seen" in `HostStatus.text` is unchanged.
- List model (one DeckCore type, extending `SidebarModel` where it fits): given hosts, sessions, saved sessions,
  hidden-lock state, search text, view, threshold, now and offsets, it returns the groups and rows, the sidebar
  counts, the summary and the visible order. It owns:
  - Views: All, Busy, Idle, one host, Saved. Search matches name, host, command (today's rules). Hidden sessions are
    filtered before search and counts, as today.
  - Groups in All and host views: Busy, Idle, Offline (last, dimmed). Busy and Idle views are flat lists.
  - Stable order: inside every group and in the flat views, host order (This Mac first, then config order), then
    session name. Never by activity, so rows do not jump under the pointer. Only group moves (Busy to Idle) happen.
  - Counts: sidebar and group counts. The Busy and Idle views and their counts exclude Offline sessions (only online
    hosts, the rule `DashboardSummary` uses today). All and host views count every session, with Offline as its own
    group count.
  - Summary line (All sessions): "3 hosts online · 4 busy · 2 idle" plus, when any, " · 1 host offline" (offline
    hosts shown separately, offline sessions not counted in busy or idle).
  - Stale sessions: a session whose only pane is an idle shell untouched for 3 days (today's `DashboardSummary.idle`
    rule). The All sessions view shows them as a collapsible "Stale" section at its end (simpler than a filter:
    no new sidebar state); they are also in their normal group, with a "stale" marker.
  - `DashboardSummary` is reused: its stale rule feeds the Stale section and its online-hosts rule feeds the summary;
    the Overview-only parts (recent activity, client count) and their tests are removed, and A7 lists those removed
    tests explicitly. Kept tests stay green.
- Selection order: `SelectionRules.order(sections:)` is replaced by the visible order from the list model. The
  one-host rule stays (see Selection rules).

## Phase 2: main window

### Window and columns
- Main window minimum about 1000x560 (was 760x440; update the DESIGN.md token).
- Sidebar about 180 to 220 pt, collapsible. List column minimum about 300 pt. The right panel defaults to about 45%
  of the window width, minimum about 380 pt, so an 80-column preview needs little scrolling. A `NavigationSplitView`
  with three columns or an equivalent native layout (builder's choice, the same widths apply).

### Sidebar
- Views (single selection): All sessions, Busy, Idle, one row per enabled host (This Mac first, with the `HostStatus`
  dot and label and a session count), then Saved sessions (count). Count rules: Phase 1.
- Hidden sessions: no separate view. While unlocked (Touch ID, relocks on switch as today) they appear in their
  normal groups with a hidden marker and count in totals; while locked they are absent everywhere.
- Search field at the top filters the current view.

### Session list
- Top bar: the view's title, the summary line on All sessions, and one labelled "New Session" button (Cmd+N). New
  Session is not duplicated in the toolbar.
- Groups Busy, Idle, Offline with counts. Keep `List(selection:)` (multi-select, `contextMenu(forSelectionType:)`,
  `onDeleteCommand`); group headers are sticky only if `List` provides it.
- Row: status icon, session name, host chip, subtitle (row text rule), compact time label. Offline rows are dimmed to
  0.7 opacity and marked offline.
- Hovering a row shows Attach and Open in editor on that row; the same actions are always in the right panel and the
  context menu. Hover buttons follow today's availability rules (disabled, not hidden, for example Attach on an
  offline host) and do not appear during a multi-selection.
- Saved: a host view ends with a "Saved" group (that host's saved sessions, online hosts only as today) whose header
  has a labelled "Restore All (N)" button. The Saved view groups saved sessions by host with the same button. Rows
  show name, host, saved time, with Restore and Forget.
- Timer: a 1 s tick re-renders only the list rows' time labels and status (for example `TimelineView` around rows).
  The preview does not depend on it and is never re-rendered by it, so a text selection in the preview (003)
  survives. The tick posts no accessibility announcements.

### Selection rules
- A selection stays on one host (`SelectionRules.normalize`, `BulkAvailability`, `ResolvedSelection` and
  `BulkDetailView` unchanged). Plain click selects one row; Cmd-click on a row of another host starts a new selection
  there.
- Shift-click selects the range in the visible list order (stable order, Phase 1) and keeps only the anchor host's
  rows. Cmd+A selects all visible rows of the anchor host (of the only host when none is selected).
- Delete = Kill acts on the selected rows (all on one host) through `model.killTargets` and the confirm alert, only
  when focus is in the list; Delete in the sidebar does nothing.
- The README multi-select line is updated; `SidebarItem.overview` and the "Overview never mixed" rule are removed.

### Right panel
- Header: session name, then host, window count, created time, path.
- Action bar, always visible: Attach (primary, Cmd+Return), Open in <editor>, Rename (Cmd+Shift+R), Hide or Unhide,
  Kill (destructive, confirms). Labels visible, shortcuts in tooltips and the Session menu.
- Below: the 003 preview (coloured, trimmed, fills the remaining height, pinned to the latest line).
- Saved session: Restore and Forget plus the saved structure (`SavedDetailView` today). Multi-selection: the
  `BulkDetailView` content. Nothing selected: an empty state that says how to pick a session.

### Action table
Every action is reachable without hover. Columns: panel button, list top bar, context menu, Session menu, Cmd+K
(Phase 3).

| Context | Actions (panel button, context menu, Session menu) |
|---|---|
| Live session | Attach, Open in editor, Rename, Hide/Unhide, Kill |
| Offline host session | same, with Attach and Rename disabled as today |
| Hidden session (unlocked) | same, with Unhide |
| Saved session | Restore, Forget (panel and row); Restore All in the host and Saved view group header |
| Multi-selection | bulk actions as today in the panel; Kill via Delete or the context menu |
| Global | New Session (top bar, Cmd+N), Tmux Config, Refresh, Show/Lock Hidden (toolbar and menus) |

### Toolbar and menus
- Toolbar items show icon and text: Tmux Config, Refresh, Show Hidden or Lock Hidden. The 1000 pt minimum width keeps
  all labels visible (no overflow menu).
- The menu bar keeps File, View and Session menus with today's shortcuts. Phase 3 adds "Command Menu..." (Cmd+K) to
  the View menu.

### Threshold setting
- Settings has no General tab (tabs: Hosts, Workspace, Terminal, Editor). Phase 2 adds a "General" tab with one
  control, "Busy while output within" (10 s to 1 h, default 2 minutes), because no existing tab fits.

### Accessibility
- Status is a text label ("Busy", "Idle", "Offline") on the icon, never colour alone.
- Each list row is one VoiceOver element: name, host, status, subtitle, long-form time. Sidebar host rows keep
  `HostStatus.label`. Offline rows stay at 0.7 opacity.
- Keyboard: Tab moves sidebar, list, action bar, preview; arrows move in the list; Return/Cmd+Return attach as today.
  Delete = Kill applies in the list only.

## Phase 3: command menu (Cmd+K)
- A sheet or popover with a search field and a list, opened from View > "Command Menu..." (Cmd+K), disabled while a
  sheet is open and not available in Tmux Config or Settings. Hidden sessions appear only while unlocked; relock
  closes the menu (as rename and kill alerts do today).
- Matches session names (with host) and commands: Attach, Open in editor, Rename, Hide/Unhide, Kill, Restore,
  Forget, New Session, Refresh, Tmux Config, Settings, Show/Lock hidden. Ranking (prefix before substring, sessions
  before commands) lives in DeckCore with unit tests.
- Return runs the highlighted item, Escape closes, arrows move. A session result runs Attach on Return, and choosing
  it also selects that session; its other actions appear as indented items under it. Actions run through the existing
  model calls (Kill still uses `model.killTargets` and the alert).
- A bare action item (no session chosen) acts on the current single selection and is disabled with none or a
  multi-selection. Disabled actions (offline, restore running) are shown disabled and do nothing.
- First task: a spike proving arrow-key navigation inside a focused text field on macOS 14 (`onKeyPress`); if it
  fails, the owner decides the fallback.

## Visual rules (macOS native)
- Colours: only semantic SwiftUI/AppKit colours (`.primary`, `.secondary`, `.tertiary`, accent, system green, orange,
  red, `.background`, `.bar`, separators). No hex values in views.
- Type: system font; rows `.body`; meta `.callout`/`.caption` secondary; pane text monospaced (as 003).
- Density: rows about 28 pt high; separators instead of boxes. Selection uses the system selection colour.
- Status icons: Busy = filled or partial ring in system green; Idle = hollow dashed ring in secondary grey; Offline =
  dimmed icon. SF Symbols preferred.

## Acceptance
- A1: (Phase 2) The main window shows sidebar, grouped list and right panel at the stated widths; the Overview page
  is gone. The list model's views, groups and counts are unit-tested (Phase 1).
- A2: (Phase 2) Every action in the Action table is reachable by a visible labelled button without hover and via the
  context menu and Session menu; Restore All and the stale list are reachable as described.
- A3: Busy/Idle grouping follows the newest `window_activity` of the session's windows (host-relative now) and the
  threshold setting; offline sessions form the last group; unit tests cover classification with clock offset, the
  threshold clamp, counts, summary and the time wording.
- A4: (Phase 3) Cmd+K opens the command menu; typing filters sessions and commands; Return runs; Escape closes;
  hidden sessions only while unlocked; matching and ranking unit-tested; arrow keys checked manually after the spike.
- A5: (Phase 2) Sidebar host rows use `HostStatus` wording and dots; selecting a host filters the list; offline hosts
  keep their last known sessions in the Offline group, dimmed; counts equal the list model's.
- A6: (Phase 2) Screenshots of fake hosts from `scripts/screenshots.sh`, which gains `TD_APPEARANCE=light|dark`
  (DEBUG hook setting `NSApp.appearance`) and `TD_TINT` (DEBUG accent override; it approximates the system accent,
  which the script must not change). Shots: All sessions, a session selected, offline host, multi-select, saved
  session, Cmd+K open (Phase 3), each in light and dark, plus one non-blue tint. Checklist: text readable, selection
  follows the accent, status icons visible in both modes, no clipped toolbar labels at the minimum size, a text
  selection in the preview survives 10 s. Objective check: `rg` finds no hex value or `Color(red:` in
  `Sources/TmuxDeck`.
- A7: Hidden-session locking, restore-in-progress disabling, kill confirmation, unsaved-changes guards and existing
  shortcuts behave as before. Existing tests stay green except the removed Overview-only `DashboardSummary` tests
  (recent activity, client count), listed in the commit message; no other test is weakened.
- A8: No new ssh round trip or tmux command per poll; the poll gains `window_activity` and the host's clock
  (`date +%s`). A poll-string test covers it.
- A9: `DESIGN.md` (Monitor-first principle, window minimums, stat tile and `DashboardView` components, selection
  rule, empty-state pattern), `ARCHITECTURE.md` (selection held as `Set<SidebarItem>`, two-column split, code map for
  `DashboardSummary` and `Selection.swift`), `README.md` (feature list, multi-select, shortcuts table, screenshots)
  and `docs/images` are updated.

## Left to the builder
- Exact SwiftUI structure, SF Symbols, spacing values, how the Busy ring is drawn.
- Command menu details beyond the rules above.

## Lead's calls (owner did not decide; check while reading)
- The row shows the pane title or command (row text rule), not the last output line (no extra capture per poll).
- Busy threshold default 2 minutes, adjustable in a new Settings > General tab, clamped 10 s to 1 h.
- Busy = newest `window_activity` (output or echoed typing; redrawing programs always look Busy, accepted).
- Poll adds `window_activity` (before `window_name`) and `date +%s`; a per-host clock offset corrects skew.
- Offline is a third group, last and dimmed; Busy/Idle views and counts exclude offline; the summary names offline
  hosts separately.
- Stable order (host, then name) in groups and flat views; never by activity.
- One host per selection; Shift range in visible order keeps the anchor host; Cmd+A selects the anchor host's rows.
- Stale sessions: a collapsible "Stale" section in All sessions. Restore All in host and Saved views.
- `DashboardSummary` reused for the stale and online-host rules; Overview-only parts removed with their tests.
- Window minimum about 1000x560; right panel about 45%, min about 380 pt; list min about 300 pt.
- 1 s tick limited to list rows. Cmd+K in the View menu; a session result selects it; relock closes it.
- Three phases; restyling other windows is a later feature. New Session only in the list top bar.
- Hidden sessions live in the normal groups while unlocked; sidebar views are single-select.
- 004 rebases onto `release/bora/main` before the build starts (after 003 merges).
