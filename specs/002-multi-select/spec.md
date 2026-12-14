# Multi-select - design

Date: 2026-11-10 · Status: planned (scope approved by the owner 2026-11-10)

## 1. Purpose

The sidebar selects one row at a time. Cleaning up after a reboot or a busy day (kill five stale sessions, restore
three saved ones, hide a group) takes one click, one menu and one confirmation per session. This feature lets the
user select several sessions of one host and act on them together.

Success when the user can Cmd-click or Shift-click several sessions of one host, run Kill, Restore, Hide/Unhide or
Forget once, confirm once (Kill, Forget), and read one combined result.

## 2. User stories and acceptance criteria

Ids are stable: tasks and tests refer to them.

### US1 Select several sessions (one host)
- **A1** Cmd-click toggles a row, Shift-click selects a range, in the sidebar `List`. Live and saved rows of the same host can be mixed in one selection.
- **A2** A selection never spans hosts. Adding a row of another host replaces the selection with the added row(s). A bulk change that spans hosts (select all, a Shift range over a host boundary) keeps only the rows of the host that was already selected; with no prior selection it keeps the host of the first added row in sidebar order.
- **A3** Overview is never mixed with sessions: selecting Overview replaces the selection, selecting any session drops Overview. An empty selection shows the Overview page, as today.
- **A4** Rows that vanish (killed, forgotten, restored, host removed, search filter) leave the selection. A saved row that became live because of Restore is replaced by the live row of the same name (existing single-selection behaviour, extended to a set).

### US2 Bulk actions
- **A5** Actions: Kill, Restore, Hide, Unhide, Forget. Each is reachable from the Session menu, the sidebar context menu and (Kill only) the Delete key. With one selected row the menus and shortcuts behave exactly as before.
- **A6** An action is enabled only if it is valid for every selected item:
  - Kill: all live and the host is online.
  - Restore: all saved, the host is online, none is already restoring.
  - Hide: all live. Unhide: all live and all hidden. The menu shows "Unhide" when every item is hidden, else "Hide" (hiding an already hidden item is a no-op). Both are local and work while the host is offline.
  - Forget: all saved (local; no host needed).
  - A mixed live and saved selection enables none of these (Hide and Unhide need live only; so they are disabled too).
- **A7** Delete on the focused sidebar list opens the Kill confirmation when Kill is enabled. For a saved-only selection (or any selection where Kill is disabled) Delete does nothing. Reason: Forget is not undoable and Delete must stay a "kill" key; the user picks Forget from a menu.
- **A8** Attach, Rename and the pane preview are single-selection only. With 2 or more rows selected they are disabled (menu) or absent (detail pane), and no pane watch runs.

### US3 One confirmation
- **A9** Kill with 2 or more sessions opens one alert titled "Kill N sessions?" that lists every session name (and, per session, the existing "will stop" lines). Cancel does nothing.
- **A10** Forget with 2 or more saved sessions opens one alert listing every name. Forget of one session stays without confirmation (unchanged). Restore, Hide and Unhide never confirm.
- **A11** A single Kill keeps today's alert text.

### US4 Partial failure, one result
- **A12** A bulk action runs the items one by one and continues after a failure. Hide, Unhide and Forget cannot fail.
- **A13** After the run, if every item succeeded nothing is shown (matches today). If at least one failed, one "Action Failed" alert shows "K of N <verb>. Failed:" followed by one line per failure: `name: reason` (stderr, "timed out; check whether the session was created", or "exit N"). The failure lines of Restore keep today's wording.
- **A14** Items that succeeded are applied even when others failed (snapshots forgotten, hidden flags updated, host refreshed once at the end).

### US5 Detail pane with 2 or more selected
- **A15** The detail pane shows "N sessions selected", the host name, the names, and buttons for the actions enabled by A6 (same labels, same confirmations). No preview, no Attach, no Rename.

### US6 Hidden sessions and Touch ID
- **A16** When hidden sessions are locked again (switching away, Lock button), hidden rows leave the selection (A4 covers it; the existing lookup in filtered data keeps working). If the selection ends with one row it behaves as a single selection; with none, the Overview page.

## 3. Edge cases
- Host goes offline while selected: Kill and Restore disable; Hide, Unhide, Forget stay enabled. Saved rows are not listed while a host is offline, so they leave the selection (A4).
- A session is killed outside the app while selected: it leaves the selection on the next poll; a Kill already in flight reports its stderr as a failure line.
- Two sessions with the same name on different hosts: selection is per host, so no clash. Live rows are keyed by tmux session id, saved rows by name (unchanged).
- Search filter hides a selected row: it leaves the selection (same as A4).
- Restore in flight (`restoringKeys`) disables Restore for the whole selection.
- Delete pressed while a Kill alert is open: ignored (alert is modal).
- Select all (Cmd-A) in a one-host sidebar selects every session row of that host, applying A2 and A3 (Overview is dropped).

## 4. Out of scope
- Cross-host selection or cross-host bulk actions.
- Multi-select in the Overview page (its lines stay single click).
- Attach of many sessions; bulk Rename; bulk Create.
- Undo of Kill or Forget.
- A shortcut for Forget, or Delete = Forget.
- Drag and drop of sessions.

## 5. Testing
- Unit tests in DeckCore: selection normalization (A2, A3), pruning and restored-follow (A4, A16), action availability matrix (A6, A7, A8), result aggregation and run loop with a fake performer (A12 to A14), confirmation text (A9, A10).
- Views, menus and the Delete key are not unit testable; they are checked by hand with the `run` skill against the demo host fixtures (`TD_DEMO`) and, for Kill, Restore and Forget, against throwaway `td-test-*` sessions on a local tmux. Never touch real sessions.
