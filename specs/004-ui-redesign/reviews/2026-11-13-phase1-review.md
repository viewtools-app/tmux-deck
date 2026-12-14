# 004 Phase 1 review (DeckCore groundwork)

Range: `27cf196..HEAD` (2fc150f, 1a1d3c5, 5b5ca53, efaa758), `Sources`, `Tests`, `ARCHITECTURE.md`.
Checked against `spec.md` (Phase 1, A1 list-model part, A3, A7, A8, Lead's calls), `plan.md`, `tasks.md` T1-T3,
`run.md` Decisions, `AGENTS.md`, `ARCHITECTURE.md` Invariants and traps.

Verdict: **approve with changes**. The poll, parser, status, threshold and wording work is correct and well tested.
One run.md interpretation (host view without a Saved group) contradicts the spec and should be fixed before Phase 2;
two API gaps would very likely turn into Phase 2 bugs.

Check run: `swift test` on HEAD: 362 tests, 0 failures, 10 skipped (live and Ghostty opt-in, not run).

## Findings (by severity)

### M1 (medium): host view has no Saved group; run.md T3 interpretation contradicts the spec
- Where: `Sources/DeckCore/SessionList.swift:96-98` (`.host` fills only live groups) and `:105-108` (`savedRows`
  only for `.saved`); `run.md` Decisions, implementer T3 line ("host view shows live groups only, saved rows only in
  the Saved view").
- Spec: "a host view ends with a 'Saved' group (that host's saved sessions, online hosts only as today) whose header
  has a labelled 'Restore All (N)' button" (spec.md:125); Action table "Restore All in the host and Saved view group
  header" (spec.md:159); Lead's calls "Restore All in host and Saved views" (spec.md:245).
- Scenario: `SessionList(view: .host("devbox"))` with a saved snapshot `saved-d` returns `savedRows == []` and a
  `visibleOrder` without `.saved(devbox, saved-d)`. Phase 2 cannot render the host view's Saved group or its
  "Restore All (N)" from the model, and Shift-click / Cmd+A in a host view cannot reach saved rows (today's sidebar
  shows saved rows under each host, so this is a capability regression the anti-goals forbid).
- Fix: for `.host(h)` set `savedRows` to that host's `section.saved` (name order) and append them to `visibleOrder`
  after the live groups (as for `.saved`). Optionally expose saved rows grouped by host (`[(host, [SavedRow])]`) so
  the Saved view's per-host groups and both "Restore All (N)" headers come from one place. Add a test for the host
  view (rows, order, visibleOrder) and correct the run.md decision line.

### M2 (medium): row text shows the tmux default title (the host name) for most programs
- Where: `Sources/DeckCore/ActivityStatus.swift:43` (`pane.title.isEmpty ? label.text : pane.title`).
- Scenario: a pane running `node`, `python`, `tail` or `htop`, none of which set an OSC title. tmux keeps the default
  pane title, the host name (see the comment at `Model.swift:44` and the `host` titles in the fixtures). The subtitle
  becomes `devbox` (duplicating the host chip) instead of `node`. The spec rule is implemented literally, but its own
  reason ("tmux defaults the title to the hostname") applies to every program that does not set a title, not only
  shells. No test covers a non-shell pane with the default title (`testRowTextEmptyTitleUsesCommand` uses `""`).
- Fix (needs a lead/owner call because it changes the spec rule): simplest is to use the title only for `.claude`
  panes (the motivating case) and the command label otherwise; or ignore a title equal to the title of an idle-shell
  pane of the same host in the same poll. Add the test "node with title `devbox` -> `node`".

### M3 (medium): rows carry no host-relative time, so the Phase 2 time label is easy to get wrong
- Where: `Sources/DeckCore/SessionList.swift:10-19` (`Row` has status and subtitle but no activity time);
  plan.md:55 ("every 'how long ago' for a live session uses `now + offset`").
- Scenario: host clock 120 s behind the Mac (offset -120), output 5 s ago. `windowActivity` = Mac now - 125 s;
  `status` is correctly Busy, but a view calling `RelativeTime.compact(row.row.session.windowActivity!)` shows "2m"
  on a Busy row (host ahead: "now" for minutes). The offset lives in `HostMonitor.clockOffsets` and the row does not
  carry it, so each view must remember to add it.
- Fix: add `lastActivity: Date` to `Row`, converted to the Mac clock
  (`(windowActivity ?? activity).addingTimeInterval(-offset)`), so `RelativeTime.compact/spoken(row.lastActivity,
  now: now)` is right with no offset at the call site; one test with a non-zero offset.

### L1 (low): search does not find Claude Code sessions by "claude"
- Where: `Sources/DeckCore/SidebarModel.swift:29-30` (matches the raw `pane.command`).
- Scenario: Claude Code's process name is its version (`2.1.296`, `PaneLabel.claude`), so searching "claude" does not
  match a session whose only program is Claude Code, although the row shows "claude 2.1.296".
- Fix: match `pane.label.text` as well as `pane.command`; add a case to `SearchMatchTests`.

### L2 (low, lead call): sidebar counts and the summary follow the search text
- Where: `SessionList.init` builds `counts` and `summary` from the search-filtered `SidebarModel.sections`.
- Scenario: search "vim" in All sessions: summary becomes "3 hosts online · 1 busy · 0 idle" and the sidebar Busy and
  host counts shrink. The spec says search "filters the current view"; it does not say counts and the summary change.
- Fix: decide before Phase 2. If counts should not follow search, build counts and summary from a second
  `SidebarModel.sections(search: "")` (still hidden-filtered, so nothing leaks) and add a test.

### L3 (low): numeric parsing accepts nan/inf and `compact`/`spoken` can trap
- Where: `TmuxParser.swift:40` and `:54` (`Double(...)`), `HostStatus.swift:23` and `:36`
  (`Int(now.timeIntervalSince(date))`).
- Scenario: a clock section `inf` (or a window activity `nan`/`1e300`) parses; offset becomes `inf`, and
  `RelativeTime.compact(x, now: now + offset)` traps on `Int(inf)`. tmux and `date +%s` print integers, so only a
  broken or hostile host triggers it. Related: a window line whose activity does not parse is now dropped whole
  (`TmuxParser.swift:40`), which removes it from `windowList` (snapshot skipped, `activePane` may move).
- Fix: parse these fields with `Int` (or guard `isFinite`), and on a bad activity keep the window and skip only the
  activity.

### Nits
- `ActivityStatusTests.swift:26`: the comment is wrong (host 60 s ahead, activity 150 s before Mac now is 210 s old
  on the host scale, not 90 s); the assertions are right.
- `ARCHITECTURE.md:61` invariant 3 "Enforced by" could add `PollActivityTests`/`TmuxCommandsTests`; `:31` and `:76`
  could mention the clock offset that `HostMonitor` now keeps. Not wrong, only incomplete.
- Phase 2 note: Stale rows reuse the same `Row.id` and `SidebarItem` as their group rows; with `List(selection:)`
  the same tag appears twice (selecting one highlights both). Fine if intended; keep IDs unique per `ForEach`.

## Acceptance

| Item | Status | Evidence |
|---|---|---|
| T1/A8 poll string (one round trip, `window_activity` before `window_name`, `date +%s` after a marker, no new tmux command) | met | `TmuxCommands.swift:27-38`; `PollActivityTests.testPollStringShape` (3 `tmux `, 3 markers), `TmuxCommandsTests.testPollListsWindows` |
| T1 `windowActivity` = newest of windows; nil without windows section | met | `testWindowActivityIsNewestOfWindows`, `testWindowActivityNilWithoutWindowsSection` |
| T1 `parseHostClock` nil when missing/malformed | met | `testParseHostClock` (missing, "now", empty) |
| T1 `HostMonitor.clockOffsets` from a fake runner, dropped in `setHosts` | met | `testClockOffsetsFromPoll`, `testNoClockSectionLeavesNoOffset` |
| T1 snapshot JSON unchanged | met | `Window` unchanged; `testSnapshotJSONHasNoActivityKey`; snapshot tests green |
| T1 separator in names, no-server exit 1 | met | `windows-poll` keeps `edit\|~\|x` (`TmuxParserTests:67`); exit 1 stops the `&&` chain before `date`, `PollClassifier` unchanged |
| T2/A3 classification (edge, +/- offset, future, fallback, offline) | met | `ActivityStatusTests` |
| T2 threshold clamp 5->10, 2h->1h, default 120, store round trip | met | `testClamp`, `testThresholdStore` |
| T2 row text cases (idle shell, claude title, empty title, shell with hostname title) | met (see M2 for the missing non-shell default-title case) | `testRowText*` |
| T2 compact and spoken wording at 0, 9, 10, 59, 60 s, 59 m, 1 h, 23 h, 1 d, future | met | `RelativeTimeTests` |
| T3/A1 views, groups, flat Busy/Idle, Offline last | met for All, Busy, Idle, Saved; host view not met against spec.md:125 (M1) | `SessionListTests` |
| T3 stable order, flip moves between groups only | met | `testOrderIsHostThenNameNotActivity`, `testFlipMovesRowBetweenGroupsOnly` |
| T3/A3 counts (Busy/Idle exclude offline, All/host include) | met | `testCounts` |
| T3/A3 summary with/without offline, singular/plural | met | `testSummary` |
| T3 Stale only in All, also in group with flag | met | `testStaleSectionAllViewOnlyAndAlsoInGroup` |
| T3 hidden excluded while locked | met | `testHiddenSessionsAbsentWhileLocked`; counts, summary, stale and search all derive from the hidden-filtered rows |
| T3 visible order matches rendered rows | met for rendered views (host view saved rows missing, M1) | `testVisibleOrderMatchesGroups`, `testSavedView` |
| A7 existing tests green, none weakened | met | only `TmuxCommandsTests.testPollListsWindows` changed (extended); `DashboardSummaryTests`, `SidebarModelTests` untouched and green; Overview-only tests stay until Phase 2 (run.md decision) |
| Spec: selection order replaced by visible order | provided (`visibleOrder`); the switch happens in Phase 2 (run.md decision) | `SessionList.swift:112-114` |

## Invariants and rules
- One round trip, no new tmux command per poll, free-form field last: held (`window_name` and pane path stay last).
- Snapshot JSON unchanged: held.
- Hidden sessions while locked: no leak found (counts, summary, search, stale and saved all start from the
  hidden-filtered `SidebarModel` output; saved snapshots of hidden names are filtered while locked).
- `Shell.quote`: no new user data reaches a shell (the poll suffix is a constant).
- `TmuxDeck` change limited to `SessionRow.activePane` (`SidebarView.swift:90`), as tasks.md allows.
- `ARCHITECTURE.md` matches the code (nits above only).
- Public safety: no real host names, IPs or home paths in the added lines (fake hosts `devbox`, `wslbox`, `nas`).

## Run.md decisions checked
- `Session.windowActivity`, fourth poll section, offsets in `HostMonitor`, Overview parts kept, separate search
  commit, offset including ssh latency, `activePane` rule: fine.
- T3 interpretations: Stale only for online hosts (matches `DashboardSummary`), Stale outside `visibleOrder`
  (workable for Shift range: the item has its group position), counts live only with a separate `saved` count, offline
  count only for `.offline`: fine. "Host view shows live groups only": wrong against the spec (M1).

Skipped/not checked: the GUI was not launched; nothing was run against real tmux or ssh; Phase 2 code does not exist yet,
so M3 and the Stale tag note are about the API, not an observed bug.
