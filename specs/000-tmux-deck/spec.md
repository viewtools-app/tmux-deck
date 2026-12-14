# Tmux Deck - design

Date: 2026-10-13 · Status: awaiting review

## 1. Purpose

Native macOS app to **monitor + launch** tmux sessions on multiple hosts over ssh, from one window.
Replaces typing `ssh devbox` → `tmux ls` → `tmux a -t ...` by hand.

Success when:
- Opening the app shows every session on the selected hosts, with the running command, whether anyone is attached, and last activity.
- Selecting a session shows a preview of its panes without attaching.
- Attach / create / rename / kill / hide in 1-2 clicks.
- A dead host doesn't hang the app; errors show clearly per host.

### Out of scope (intentional)
- No built-in terminal: attach always opens a **Ghostty tab**.
- No guessing Claude Code state (running / waiting for input). Only tmux data is used.
- No sending keys to panes, no detaching other clients.
- No syncing the hidden list across machines.
- Nothing installed on hosts.

## 2. Environment

- Runs on **the Mac** (MacBook Air M4, Touch ID, macOS 26, Xcode installed). Target **macOS 14**, no APIs exclusive to
  SDK 26 (so devbox Intel / SDK 15.5 can still build).
- Ghostty **1.3.1** has AppleScript (`Ghostty.sdef`: `new window`, `new tab ... with configuration`, `command` property).
- Hosts measured 2026-10-13:

| Host | tmux | Notes |
|---|---|---|
| devbox | 3.6a (`/opt/homebrew/bin`) | 3 sessions, has a `ws` helper script |
| wslbox | 3.4 | no server yet (`error connecting to /tmp/tmux-1000/default`) |
| docker | none | |
| homeserver | - | ssh `Connection refused` at measurement time |

- Panes running Claude Code have `pane_current_command` = version number (e.g. `2.1.296`).

## 3. Architecture

Directory: `tmux-deck/`. SwiftPM, 3 targets:
- `DeckCore` (library): all non-UI logic, unit-testable.
- `TmuxDeck` (executable): SwiftUI app.
- `DeckCoreTests`: `swift test`.

`build.sh`: `swift build -c release`, package `Tmux Deck.app` (Info.plist, icon), `codesign --sign -`,
quit the running app, copy into `~/Applications`, `lsregister`. Bundle id `io.github.viewtools-app.tmux-deck`.
Info.plist has `NSAppleEventsUsageDescription` (to request permission to control Ghostty).

### Components

| Component | Job | Depends on |
|---|---|---|
| `SSHRunner` | Runs `/usr/bin/ssh` with `-o ControlMaster=auto -o ControlPersist=60s -o ControlPath=~/.ssh/cm-td-%C -o BatchMode=yes -o ConnectTimeout=5`. Returns `(exitCode, stdout, stderr)`. Kills the process after an 8 s timeout | `Process` |
| `TmuxCommands` | Builds quoted remote command strings (list, capture, new, rename, kill). Always prefixed with `PATH=$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/bin:$HOME/.local/bin` | pure |
| `TmuxParser` | Parses poll output into `[Session]` with `[Pane]` | pure |
| `SSHConfigReader` | Reads `~/.ssh/config` → list of host aliases | file |
| `HostMonitor` | One poll loop per host, holds `HostState` | `SSHRunner`, `TmuxParser` |
| `HiddenStore` | Set of hidden `host/session`, stored in UserDefaults | pure + UserDefaults |
| `LockGate` | Unlocks via `LAContext` policy `.deviceOwnerAuthentication` (Touch ID, else login password). Auto-locks when the app loses focus (`NSApplication.didResignActiveNotification`) | `LocalAuthentication` |
| `GhosttyLauncher` | Opens a Ghostty tab running one command | `NSAppleScript` |
| UI | `NavigationSplitView`, new-session sheet, Settings scene | all |

### Model

```swift
struct Session { id: String /* $N */; name: String; attached: Int; activity: Date; created: Date; windows: Int; panes: [Pane] }
struct Pane    { sessionID: String; target: String /* "win.pane" */; command: String; path: String; active: Bool; dead: Bool }
enum HostState { loading, online([Session]), noTmux, offline(reason: String, last: [Session], at: Date) }
```

Pane command label: `zsh`/`bash`/`sh`/`fish` → "idle shell"; matches `^\d+\.\d+\.\d+$` → "claude <ver>"; otherwise unchanged.

## 4. Data flow

### Poll
One ssh command per host per poll. Fields separated by `|~|`, free-form field last on the line:

```
tmux list-sessions -F '#{session_id}|~|#{session_attached}|~|#{session_activity}|~|#{session_created}|~|#{session_windows}|~|#{session_name}'
echo ---TD---
tmux list-panes -a -F '#{session_id}|~|#{pane_id}|~|#{window_index}|~|#{pane_index}|~|#{pane_active}|~|#{pane_dead}|~|#{pane_current_command}|~|#{pane_current_path}'
```

> Revised 2026-10-13 (measured on devbox): the first version used `\x1f` as the separator, but tmux **escapes control
> characters** in `-F` output (`\x1f` → `_`, tab → `\t`), while UTF-8 is kept as-is. So use printable ASCII, split into a fixed
> number of fields, and the remainder is the free-form field (names containing `|~|` still work). Names with control characters
> are rejected on create/rename because tmux prints them differently from the real name.

Only format variables available in tmux 3.4 are used.

Result classification:
- exit 0 → `online(sessions)`.
- stderr contains `no server running` or `error connecting to` → `online([])`.
- stderr contains `tmux: command not found` / `not found` (exit 127) → `noTmux`.
- exit 255 (ssh) or timeout → `offline(reason = last stderr line, last = previous list)`.

Cadence: 3 s. Consecutive errors back off 3 → 6 → 12 → 30 s, back to 3 s once online. Window hidden/minimized → 30 s. ⌘R polls all hosts immediately.

### Preview
Only for the selected session: for each pane, `tmux capture-pane -p -J -S -40 -t <pane_id>`. Combined into one ssh command every 2 s.
Plain text (no `-e`), monospaced font. Hidden sessions not yet unlocked: **capture is never called**.

### Hiding
Filtered in the model layer before reaching the UI: while locked, hidden sessions are absent from the list, search results,
and per-host counts, and are never captured. When unlocked: shown in italics + lock icon. Hiding needs no Touch ID; showing does.

## 5. Actions

General rule: every session target uses **`-t '=<name>'`** (exact match; without `=` tmux matches a prefix, so killing
`acme-web_frontend` could kill `acme-web_frontend-fixbug`). Every user-supplied argument is single-quoted
(`'` → `'\''`), because ssh joins arguments into one shell string on the remote. After each action, poll that host immediately.

| Action | How |
|---|---|
| Attach | Ghostty tab: `ssh -t <host> 'tmux attach -t =<name>'` (with PATH prefix) |
| Create (host with `ws`) | Sheet: workspace (acme/globex/personal) → project (`ls -1` of the workspace directory on the host) → instance (optional). Ghostty tab: `ssh -t <host> 'ws <ws> <project> [instance]'`, letting `ws` create + set up the bar + attach |
| Create (host without `ws`) | Sheet: name + directory. Ghostty tab: `ssh -t <host> 'tmux new-session -A -s <name> -c <dir>'` |
| Rename | `tmux rename-session -t =<old> <new>`. Validate: non-empty, no `.` `:`, not an existing name. If hidden, rename in `HiddenStore` at the same time |
| Kill | Confirmation alert. Red warning if `attached > 0` or a pane isn't a shell, listing what will die. `tmux kill-session -t =<name>` |
| Hide / Show | Right-click → Hide. Toolbar lock button → Touch ID → show hidden sessions until the app loses focus |

Whether `ws` exists: probed once each time the host comes online (`command -v ws`), then cached.
Workspace → directory map defaults to `~/Working/{acme,globex,personal}`, editable per host in Settings.

### Ghostty
AppleScript: if Ghostty has a window, `new tab in front window with configuration {command: ...}`, otherwise `new window`.
Then `activate`.

## 6. UI

- **Sidebar:** each host is a section (name + status dot + session count). Each session row: name, active pane's command label,
  person icon if attached, "X minutes ago". Offline host: greyed out + reason + "last updated ...".
- **Detail:** header (name, host, window count, created at), Attach button; below, a preview per pane (target, command label, path, text).
- **Toolbar:** New (+), Refresh, lock button (show hidden sessions), `.searchable` filtering by name.
- **Session right-click:** Attach · Rename… · Hide · Kill….
- **Settings (⌘,):** toggle which hosts are shown (default devbox + wslbox), workspace map for hosts with `ws`.

## 7. Errors

| Situation | Handling |
|---|---|
| ssh timeout / refused / no route | `offline`, reason = last stderr line, keep the previous list greyed out, back off |
| Dead ControlMaster socket (`Control socket connect`) | Delete the socket, retry once |
| Host requires a password | `BatchMode` fails immediately → reason "ssh key required" |
| No tmux | `noTmux`, show "tmux not installed" |
| Automation denied (`-1743`) | Alert: button opening System Settings → Privacy → Automation + show the command to run by hand. **Don't write to the clipboard** |
| Ghostty not installed | Alert |
| Touch ID cancelled / failed | Stay locked, no error shown |
| Action command fails | Alert showing tmux stderr |

## 8. Testing

**Automated (`swift test`, DeckCore):**
- `TmuxParser`: normal output; 0 sessions; "no server" output; names with spaces / Vietnamese / emoji / `'`; dead pane; label `claude 2.1.296`.
- `TmuxCommands`: quoting names containing `'`, `$`, spaces, `;`; targets always have `=`; PATH prefix present.
- Poll result classification → `HostState` (exit 0 / no server / 127 / 255 / timeout).
- Rename validation.
- `HiddenStore`: hide, show, renaming a hidden session keeps it hidden, correct filtering.
- `SSHConfigReader`: skips `Host *` and patterns with `*`/`?`; multi-alias lines (`Host desktop winbox windows`) take the first alias.

**Manual, on real hosts** (cross-checked with `ssh devbox tmux ls`):
- devbox: create a throwaway session `td-test-<timestamp>`, rename, hide, unlock with Touch ID, kill. **Only touch throwaway sessions.**
- wslbox → 0 sessions; docker → no tmux; homeserver → refused. Each host shows the correct state.
- Attach opens the right Ghostty tab; the first time asks for Automation permission.
- Touch ID + Automation permission: the user clicks for real.
