# 004 UI redesign - plan (Phase 1: DeckCore groundwork; Phase 2: main window)

Spec: `spec.md` (section "Phase 1: DeckCore groundwork", acceptance A3, A7, A8, A1 list-model part).
Scope: DeckCore only, no visible UI change. Phase 2 is planned below; Phase 3 gets its own section later.

## Approach
Three tasks, in order, each with new unit tests in new test files and `swift test` green.

1. Poll data: `window_activity` and the host clock.
   - `TmuxCommands.windowFields` becomes `session_id, window_index, window_active, window_layout, window_activity,
     window_name` (free-form name stays last, invariant 3).
   - `TmuxCommands.poll` appends ` && echo ---TD--- && date +%s` (same ssh round trip, no tmux command added).
   - `TmuxParser.parsePoll` reads the new window field. The newest `window_activity` of a session's windows is stored
     as `Session.windowActivity: Date?` (default nil). `Window` itself does not gain a field, so `Window` equality,
     `WindowSnapshot` and the snapshot JSON stay unchanged.
   - `TmuxParser.parseHostClock(_:) -> Date?` reads the fourth section (nil when absent or not a number).
   - `HostMonitor` gains `@Published public private(set) var clockOffsets: [String: TimeInterval]` (host now minus
     Mac now, set on every successful poll that has a clock; dropped with the host in `setHosts`).
2. Status, row text, time wording.
   - `SessionStatus` enum (`busy`, `idle`, `offline`) and `ActivityStatus.status(_ session:, online:, now:, offset:,
     threshold:)`: offline host -> `.offline`; else busy when `(now + offset) - (windowActivity ?? activity) <=
     threshold`, else idle. Future activity (skew left over) counts as busy.
   - `BusyThreshold`: default 120 s, `clamp` to 10 ... 3600 s, `load(defaults:)` / `save(_:defaults:)` under one
     UserDefaults key (the Settings control is Phase 2).
   - `RowText.subtitle(_ session:)`: active pane (active window's active pane, else first pane) -> idle shell gives
     `PaneLabel.text`; non-shell with non-empty title gives the title; else the command label.
     `Session.activePane` moves into DeckCore (today a view helper in `SidebarView.swift`).
   - `RelativeTime.compact(_:now:)` -> "now" (under 10 s or future), "12s", "5m", "2h", "1d";
     `RelativeTime.spoken(_:now:)` -> "just now", "12 seconds ago", "5 minutes ago", ... `RelativeTime.text` and
     `HostStatus.text` unchanged.
3. List model `SessionList` (new file), built on the `[HostSection]` that `SidebarModel.sections` returns (so hidden
   filtering, saved sessions and search stay in one place).
   - Input: sections, view (`.all`, `.busy`, `.idle`, `.host(String)`, `.saved`), threshold, now, clock offsets.
   - Output: groups (Busy, Idle, Offline; flat for Busy/Idle/Saved views), rows with status, subtitle and stale flag,
     sidebar counts per view and per host, the summary line, the Stale section (All view only), and the visible
     order as `[SidebarItem]` for Shift range and Cmd+A.
   - Order inside every group and flat view: host order as given, then session name. Never by activity.
   - Counts: Busy/Idle views and counts exclude offline hosts; All and host views count everything, Offline has its
     own group count.
   - Summary: "3 hosts online · 4 busy · 2 idle" plus " · 1 host offline" when any (`counted` for plurals).
   - Stale: reuse `DashboardSummary`'s idle rule (3 days, all panes idle shells or dead), extracted into a static
     function both use.
   - Search: `SidebarModel` matches the session name today; the spec lists name, host and command, so the match is
     extended to the host display name and the pane commands (decision logged in `run.md`).

## Kept for Phase 2 (decided, see run.md Decisions)
- `SelectionRules.order(sections:)`, `SidebarItem.overview` and the Overview-only parts of `DashboardSummary`
  (recent, attachedClients) stay until Phase 2 removes the Overview page, because the current UI still uses them.

## Risks and traps
- Pre-commit leak hook: do not edit `TmuxParserTests.swift` or `CreateSessionTests.swift`; new tests go in new files.
  Fixtures that gain the new column may hold fake home paths; if the hook flags one, change only that path value to a
  `/tmp/...` path and check no test asserts it.
- `swift test --filter` takes a class name.
- Activity dates are host clock values: every "how long ago" for a live session uses `now + offset`.

# Phase 2: main window

Spec: `spec.md` section "Phase 2: main window", "Visual rules", acceptance A1, A2, A5, A6, A7, A9 (A3 counts already
unit-tested in Phase 1). Code map used for this plan: `ContentView.swift` holds the whole window (selection, sections,
detail switch, toolbar, alerts, sheets, DEBUG hooks); nothing in `Sources/TmuxDeck` uses Phase 1 yet; no view has a
timer; `DetailView` observes the whole `HostMonitor`.

## Approach
Six tasks, in order, one implementer each. The app target has no tests, so every rule that can live in DeckCore does,
with a unit test; view work is checked by `swift build`, `swift test` and the screenshots.

1. Split and settings (no visible change in the main window).
   - `ContentView.swift` keeps state and wiring; the sidebar, list, detail switch and toolbar move to their own views
     in new files so later tasks touch separate files. Alerts and sheets stay where they are.
   - `BusyThreshold.key` becomes public. Settings gains a "General" tab, first, with one control "Busy while output
     within" (a stepper or picker over preset values from 10 s to 1 h, default 2 minutes, value clamped by
     `BusyThreshold`). The app reads it with `@AppStorage(BusyThreshold.key)` through `BusyThreshold.clamp`.
2. Three columns, sidebar views, Overview removal (A1, A5, A7 removal part).
   - `NavigationSplitView` with sidebar, content (list) and detail columns at the spec widths; window minimum
     1000x560.
   - Sidebar: single-select `List` of `SessionList.View` (All sessions, Busy, Idle, one row per enabled host with the
     `HostStatus` dot, label and count, Saved sessions with count). Counts from `SessionList.counts` built with
     `unfiltered:` (search ""). The search field filters the current view.
   - The list column: `List(selection:)` over `Set<SidebarItem>`, groups from `SessionList` (Busy, Idle, Offline;
     flat for Busy/Idle; Saved rows for host and Saved views), plain rows for now (task 3 styles them). Selection
     order for `SelectionRules.normalize` is `SessionList.visibleOrder`; Shift detection stays as today. Changing the
     sidebar view prunes the selection to visible items. `contextMenu(forSelectionType:)` and `onDeleteCommand` move to
     this list (Delete in the sidebar does nothing).
   - Top bar: view title, summary line on All sessions, labelled "New Session" button. Toolbar: Tmux Config, Refresh,
     Show/Lock Hidden with icon and text; New Session leaves the toolbar.
   - Removed: `DashboardView.swift`, `SidebarItem.overview`, `SelectionRules.order(sections:)`, the Overview branch of
     `normalize` and `prune`, Overview-only `DashboardSummary` parts (`Item`, `make`, `recent`, `attachedClients`,
     tiles); `DashboardSummary.isStale` stays (SessionList uses it). Tests removed or trimmed for exactly these, each
     named in the commit message; other selection tests only lose `.overview` from their fixtures.
   - Nothing selected shows the empty state placeholder (task 4 finishes the right panel).
3. List rows (A2 list part, accessibility).
   - Row: status icon (SF Symbols, Busy green ring, Idle dashed grey ring, Offline dimmed), name, host chip (hidden in
     a host view), subtitle (`SessionList.Row.subtitle`), compact time; offline rows at 0.7 opacity; the existing
     hidden marker. About 28 pt high.
   - One `TimelineView(.periodic(by: 1))` per visible row cell group (status and time only) recomputes status from
     `Date()`, the host offset and the threshold. It posts no accessibility announcement and wraps nothing outside the
     row.
   - Hover shows Attach and Open in editor on the row (disabled, not hidden, under today's rules; none during a
     multi-selection). Each row is one VoiceOver element: name, host, status, subtitle, spoken time.
   - Stale: a collapsible "Stale" section at the end of All sessions; its rows use a prefixed `ForEach` id and no
     selection tag (one tag per item); clicking one selects the normal row.
   - Saved: host view ends with a "Saved" group whose header has "Restore All (N)"; the Saved view groups by host with
     the same button. Saved rows show name, host, saved time, with Restore and Forget buttons.
4. Right panel and menus (A2 panel and menu part).
   - Live session: header (name; host, window count, created time, path), an always visible action bar (Attach
     primary Cmd+Return, Open in <editor>, Rename, Hide or Unhide, Kill destructive through `model.killTargets`),
     shortcuts in tooltips; enable rules shared with `SessionMenu` and the Session menu (one helper, no copy).
   - Below: the 003 pane preview unchanged in look. The preview view receives only the preview strings it shows, not
     the whole `HostMonitor`, so the 1 s tick and unrelated `@Published` changes do not rebuild it.
   - Saved: `SavedDetailView` with labelled Restore and Forget. Multi: `BulkDetailView`. None: an empty state
     ("Select a session to see its panes and actions").
   - View menu gains Show Hidden Sessions / Lock Hidden Sessions (spec Action table: toolbar and menus). The "..."
     menu in the detail header goes away (its actions are now buttons).
5. Screenshot hooks and script (A6 tooling).
   - DEBUG: `TD_APPEARANCE=light|dark` sets `NSApp.appearance`; `TD_TINT=<name>` overrides the accent with a system
     colour; `TD_SELECT` accepts a comma list (multi-select); `TD_VIEW` picks the sidebar view.
   - `scripts/screenshots.sh`: writes one saved snapshot for a demo host so a saved shot exists; shots All sessions,
     session selected, offline host view, multi-select, saved session, each light and dark, plus one tint; output to
     `docs/images` (README uses a subset).
   - A6 objective check: `PreviewText.swift` maps ANSI palette codes to colours with `Color(red:)`; that is terminal
     data, not a theme colour, so the check excludes that one file (logged in run.md).
6. Docs (A9): `DESIGN.md`, `ARCHITECTURE.md`, `README.md`, `docs/images` as listed in A9.

## Checkpoint (end of Phase 2)
Full `swift test`; `scripts/screenshots.sh`, copy the shots to /tmp, `visual-check` agent against the A6 checklist;
one review of the Phase 2 diff (`reviewer`); fixes; owner checks the installed build. The 10 s preview text-selection
check is manual (owner or a scripted click is not reliable).

## Risks and traps
- Selection: the stale rows repeat group rows; tag only the group row. `List(selection:)` Cmd+A selects all rows,
  `normalize` then keeps one host (the first in visible order when nothing was selected).
- A `TimelineView` around the whole list would re-render the preview's parent; keep it per row cell.
- Removing `.overview` changes `TD_SELECT` defaults and the first-launch selection (now empty with All sessions view).
- Leak hook: new tests in new files; never edit `TmuxParserTests.swift` or `CreateSessionTests.swift`.
- The preview must stay selectable: do not wrap it in anything keyed on time.
