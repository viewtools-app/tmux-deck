# Session restore - design

Date: 2026-10-14 · Status: awaiting review (rev 2, after Codex review)

## 1. Purpose

tmux keeps sessions in memory only. A host reboot or a dead tmux server loses every session, and with them the
window/pane structure the user built up. Tmux Deck already polls every session every few seconds, so it can keep a
local snapshot and rebuild the structure on request.

Success when:
- After a host reboot, the sessions that existed before show up in the sidebar as **saved**.
- One click (Restore, or Restore all per host) rebuilds each session with the same name, windows (index + name),
  panes, pane layout, working directories, and active window/pane.
- Sessions the user killed through the app never come back as saved.

### Out of scope (intentional)
- **No command re-run.** Every restored pane starts an empty shell in its saved cwd. No scrollback, no process state.
- No automatic restore. The app never creates sessions on its own.
- Nothing installed or written on hosts; the poll stays read-only.
- No syncing snapshots across Macs.
- A session created and lost while the app was not running is not known and cannot be restored.

## 2. Data captured

The poll gains a third section after another `sectionMarker`:

```
tmux list-windows -a -F '#{session_id}|~|#{window_index}|~|#{window_active}|~|#{window_layout}|~|#{window_name}'
```

`window_name` is last (free-form). `window_layout` is a tmux layout string (e.g. `b25d,80x24,0,0{40x24,0,0,1,39x24,41,0,2}`),
which never contains `|~|`. `Session` gets `windowList: [Window]` with `Window { index, name, layout, active }`.
Older poll output without the third section still parses (empty `windowList`).

## 3. Snapshot model and store (DeckCore)

```swift
struct SessionSnapshot: Codable, Equatable { name, created: Date, savedAt: Date, windows: [WindowSnapshot] }
struct WindowSnapshot: Codable, Equatable { index, name, layout, active: Bool, panes: [PaneSnapshot] }
struct PaneSnapshot: Codable, Equatable { path, active: Bool }   // in pane order; no index (see §4.5)
```

`SessionSnapshot.init(_ session: Session, at:)` builds from live data; panes are grouped by window and sorted by index.

`SnapshotStore`: one JSON file per host at `~/Library/Application Support/TmuxDeck/snapshots/<host>.json`
(directory injectable for tests). Keyed by session name.

- `merge(host:, live: [Session], now:)`: each live session replaces its entry; entries not live are kept. Writes the
  file only if the content changed, ignoring `savedAt` (so an unchanged session does not rewrite every poll).
  A live session is **skipped** (its old entry kept) unless its data is complete: `windowList` is non-empty, every
  pane's window is in `windowList`, and every window has at least one pane. This stops a partial or old-format poll
  from overwriting a good snapshot.
- `forget(host:, name:)`, `rename(host:, old:, new:)` (called after a successful rename in the app).
- `saved(host:, live: [Session]) -> [SessionSnapshot]`: entries whose name is not live, sorted by name.

Call sites (all in `AppModel` / `HostMonitor`):
- `merge` runs in the poll loop **only when the state is `.online`**. `.offline` (host unreachable) and `.noTmux`
  never touch the snapshot.
- Kill in the app → `forget` after tmux succeeds. Rename in the app → `rename` after tmux succeeds (same place
  `HiddenStore.rename` is called).
- A name reused later (killed outside the app, then created again) just becomes live; the next `merge` overwrites it.
- Hidden sessions: saved entries follow `HiddenStore` rules by name (dropped entirely while locked).
- A corrupt or unreadable file is treated as empty and overwritten on the next change.

## 4. Restore command

`TmuxCommands.restore(_ s: SessionSnapshot) -> String`: one remote shell command. Every name, path, and whole target
argument (e.g. `=my session:2`) goes through `Shell.quote`; tmux accepts `=NAME:IDX` as exact-name session + window.

1. Each pane path goes through `d=PATH; [ -d "$d" ] || d="$HOME"`, so a deleted directory falls back to home.
2. `tmux new-session -d -s NAME -n WNAME -c "$d"` for the first window, then `move-window -s =NAME: -t =NAME:IDX`
   if its index differs (host `base-index` may differ from the snapshot).
3. For each other window: `new-window -d -t =NAME:IDX -n WNAME -c "$d"`.
4. For each extra pane in a window: `split-window -d -t =NAME:IDX -c "$d"`. Then `select-layout -t =NAME:IDX 'LAYOUT'`
   with `|| true` (layout may not fit the current size; the panes exist anyway).
5. Active pane: saved pane indexes are not reused, because the host's `pane-base-index` may differ from when the
   snapshot was taken. The store keeps panes in order, so the active pane is the k-th pane of its window. The command
   reads `pb=$(tmux show -gv pane-base-index)` once and runs `select-pane -t "=NAME:IDX.$((pb + k))"`. Then
   `select-window` on the active window (window indexes are always created explicitly, so they match the snapshot).
6. Steps 2–4 are chained with `&&`; the layout step is grouped as `{ tmux select-layout …; } || true` so it cannot mask
   other failures. Steps 5 are best-effort (`|| true`). On failure of 2–4, `tmux kill-session -t =NAME` removes the
   partial session and the command exits non-zero, so stderr reaches the existing "Action Failed" alert.
7. **Timeout:** no rollback (the remote side may still be finishing). The alert says the restore timed out and to check
   the session; the next poll shows it live if it was created.

Restore is disabled if a live session has the same name. **Restore all** runs sessions one by one, continues past
failures, and reports all failures in one alert. The next poll sees the session live and it stops being "saved".

## 5. UI

- **Sidebar:** saved sessions listed after live ones in the same host section, secondary color, icon
  `clock.arrow.circlepath`. Context menu: **Restore**, **Forget**. Host header menu: **Restore all (N)** when N > 0.
  Not shown while the host is `.offline` or `.loading`.
- **Detail view:** selecting a saved session shows "saved <relative time>" and the structure (windows → panes → cwd).
  **Restore** (⌘↩) replaces Attach. No preview.
- **Dashboard:** saved sessions are not counted in stats. Host status line appends `· N saved` when N > 0.
- **Forget** has no confirmation (local data only).

## 6. Testing

- `TmuxParser`: new fixture with the windows section; old fixtures still parse.
- `SnapshotStore`: merge keeps non-live entries, replaces live ones, no write when unchanged, forget, rename,
  corrupt file, hidden/locked filtering.
- `TmuxCommands.restore`: exact command for a 2-window/3-pane snapshot, non-zero base index, names and paths with
  spaces and quotes.
- Manual: restore on a real host after `tmux kill-server`, via the `run` skill. Include a host with
  `pane-base-index 1`, and check that `select-layout` reproduces the saved split geometry.
- `SnapshotStore.merge`: incomplete live data (no windows, pane in unknown window) keeps the old entry.
