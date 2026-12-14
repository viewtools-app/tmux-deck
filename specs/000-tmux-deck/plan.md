# Tmux Deck - implementation plan

Spec: `specs/000-tmux-deck/spec.md`. Each task: write tests first (for DeckCore), code, `swift test` green,
commit. UI tasks without unit tests are checked with `./build.sh` + running the app.

Conventions: XCTest (runs under both Xcode on the Mac and devbox), `swift-tools-version: 5.9`, `platforms: [.macOS(.v14)]`.
Tests that touch real hosts only run with `TD_LIVE=1`.

## Task 0 - Project skeleton
- `Package.swift`: library `DeckCore`, executable `TmuxDeck` (depends on DeckCore), test `DeckCoreTests`.
- `Sources/DeckCore/Placeholder.swift`, `Sources/TmuxDeck/main.swift` (empty single-window SwiftUI app), 1 dummy test.
- `.gitignore`: `.build/`, `build/`.
- Done when: `swift build` + `swift test` are green.

## Task 1 - Shell quoting + `TmuxCommands` (TDD)
Files: `Sources/DeckCore/Shell.swift`, `TmuxCommands.swift`, `Tests/.../TmuxCommandsTests.swift`.
- `Shell.quote(_:)`: wrap in single quotes, `'` → `'\''`.
- `TmuxCommands`: `poll`, `capture(paneIDs:)`, `rename(old:new:)`, `kill(_:)`, `attach(_:)`, `newSession(name:dir:)`,
  `ws(workspace:project:instance:)`, `hasWS`, `listProjects(dir:)`. Every command has the PATH prefix; targets are always `-t '=<name>'`.
- Two separate quoting layers: `TmuxCommands` returns **one remote command string** (fixed PATH prefix + quoted user words);
  `SSHCommand.interactive(host:remote:)` returns the ssh command for the local shell, quoting the remote string as one unit once.
  The PATH prefix and command structure never contain user data.
- Directories: only absolute paths (`/...`) or `~/...` are accepted; `~/x` → `"$HOME"/'x'`; other forms (`~other`, relative) are rejected.
- Test the **final string** (including the local ssh layer): names with `'`, `$(rm -rf ~)`, backtick, spaces, `;`, newline,
  Vietnamese; run the string through `/bin/sh -c` locally with `ssh` replaced by an argv-echo script to prove arguments split
  correctly; every target has `=`; the PATH prefix is present.

## Task 2 - Model + `TmuxParser` (TDD)
Files: `Model.swift`, `TmuxParser.swift`, matching tests.
- `Session`, `Pane` per spec; `Pane.label` (idle shell / claude <ver> / command name).
- Parse poll output (`\x1f`, sections split by `---TD---`), assign panes to sessions by `session_id`, sort sessions by name.
- Tests: normal output (real sample from devbox, saved to `Tests/.../Fixtures/devbox-poll.txt`); 0 sessions; broken lines
  are skipped without crashing; names with spaces/emoji/`'`; dead pane; label `2.1.296` → `claude 2.1.296`, `zsh` → idle shell.
  Besides the real fixture, add hand-written fixtures for odd cases (paths with spaces, lines missing fields).

## Task 3 - Classify poll results → `HostState` (TDD)
File: `HostState.swift`, test.
- `classify(exit:stdout:stderr:timedOut:previous:) -> HostState` per the table in spec §4.
- `Backoff.next(failures:) -> seconds`: 3, 6, 12, 30, 30...
- "No server yet" only when **exit 1** AND stderr matches `no server running` or `error connecting to`.
- Tests: each branch (0 / no server / error connecting (wslbox sample) / exit 1 with another tmux error → not online /
  127 / 255 / timeout); offline keeps `last` from the previous state; reason = last non-empty stderr line.

## Task 4 - `SSHConfigReader` (TDD)
- Parse `~/.ssh/config` text: `Host` lines (case-insensitive, may be indented), skip aliases containing `*`/`?`/`!`, take the
  first alias per line, keep order, dedupe.
- Test with a fixture copying the real config's structure (no IPs/keys).

## Task 5 - `HiddenStore` + name validation (TDD)
- `HiddenStore` takes an injectable `UserDefaults` (tests use a separate suite). API: `hide`, `unhide`, `isHidden`, `rename`,
  `visible(_ sessions:, host:, unlocked:)`.
- `SessionName.validate(_:existing:) -> Error?`: empty, contains `.`/`:`, duplicate.
- Tests: renaming a hidden session keeps it hidden; locked filters them out, unlocked returns all with a hidden flag.

## Task 6 - `SSHRunner`
- `ProcessRunner.run(executable:args:timeout:) async -> SSHResult` uses `Process` + 2 pipes read concurrently (avoids deadlock
  when output > 64 KB). **A single exit path:** on timeout → `terminate()`, `SIGKILL` if still alive after 1 s,
  wait for process exit, wait until BOTH pipes are drained, then return `(exit, stdout, stderr, timedOut)`.
- `SSHRunner` wraps `ProcessRunner` with the ssh options from the spec. On `Control socket connect` → get `controlpath` from
  `ssh -G` (same options), **delete only if** the path is inside `~/.ssh/`, the name starts with `cm-td-`, it is a socket, and
  it is not `none`; then retry once.
- Local tests (no host needed): fake process prints > 1 MB to both stdout and stderr → all bytes received; `sleep 30` with a
  1 s timeout → `timedOut`, returns in < 3 s, no process left; the socket path check rejects `none`, `~/.ssh/cm-other`, `/tmp/x`.
- Live tests (`TD_LIVE=1`): poll devbox exits 0; host `td-nonexistent.invalid` → exit 255 in < 8 s; docker → 127;
  after the first poll, `ssh -O check` with the same ControlPath returns "Master running" (timing logged for reference only).

## Task 7 - `HostMonitor`
- `@MainActor ObservableObject`, one looping `Task` per host: poll → classify → publish; sleep per `Backoff`/visibility.
- `refreshNow(host:)`, `setVisible(_:)`, probe `hasWS` once when online.
- Preview: `watch(session:)` captures every 2 s, stops when the selection changes; skips hidden sessions while locked.
- Inject a fake runner (protocol `SSHRunning`) and fake sleeper (protocol `Sleeper`, records sleep intervals).
- Tests: 3 s cadence when online; backoff 3/6/12/30 on errors, back to 3 s when online again; hidden window → 30 s;
  `refreshNow` interrupts the sleep; toggling hosts or visibility repeatedly still yields one poll loop per host; no capture
  of hidden sessions while locked.

## Task 8 - `GhosttyLauncher`
- **Spike first (5 min, by hand with `osascript`):** confirm whether `new tab in front window with configuration {command:"..."}`
  runs the command via a shell or execs it directly, and how to create a `surface configuration`. Record the result in a comment at the top of the file.
- **Never splice data into AppleScript source.** A fixed script with an `openTab(cmd)` handler; call it via
  `NSAppleScript.executeAppleEvent` with the command passed as an `NSAppleEventDescriptor` parameter. Nothing to escape.
- The spike decides how Ghostty runs `command`; the command passed in is the `SSHCommand.interactive` string (task 1).
- Tests: the script is a constant (no interpolation); commands with `"`, `\`, newline arrive intact in the descriptor.
- Error `-1743` → `LauncherError.automationDenied`; Ghostty missing → `.notInstalled`.

## Task 9 - `LockGate`
- `unlock() async -> Bool` via `LAContext.evaluatePolicy(.deviceOwnerAuthentication)` (falling back to the login password is
  intentional); `lock()`; listen for `didResignActiveNotification` to lock and `invalidate()` any pending context.
- Each prompt gets a sequence number; a success only unlocks if the sequence number still matches (the app hasn't lost focus/re-locked meanwhile).
- Test the sequence logic with a fake authenticator: late success after `lock()` → stays locked; cancel/fail → stays locked.

## Task 10 - Main UI
- `TmuxDeckApp`, `ContentView` (`NavigationSplitView`), `SidebarView` (section per host, session rows), `DetailView`
  (header + per-pane preview), toolbar (+, refresh ⌘R, lock, `.searchable`). Offline hosts greyed out + reason.
- Check: build, open the app, see 3 devbox sessions, wslbox with 0 sessions, preview updating.

## Task 11 - Actions
- Context menu: Attach / Rename… / Hide / Kill….
- Rename sheet (inline validation), kill alert (red warning when attached or a pane isn't a shell), new-session sheet
  (`ws` branch and plain branch, projects from `listProjects`).
- Error alerts show tmux stderr; the Automation alert has a button opening `x-apple.systempreferences:com.apple.preference.security?Privacy_Automation`.

## Task 12 - Settings
- Host list from `SSHConfigReader` with toggles (default devbox + wslbox), workspace → directory map for hosts with `ws`.
  Stored via `@AppStorage`/UserDefaults.

## Task 13 - Packaging
- `Info.plist` (bundle id `io.github.viewtools-app.tmux-deck`, `CFBundleExecutable TmuxDeck`, `NSAppleEventsUsageDescription`,
  `LSMinimumSystemVersion 14.0`), `make-icon.swift`.
- `build.sh`: `swift build -c release` → create `Tmux Deck.app/Contents/{MacOS,Resources}`, copy the binary from
  `$(swift build -c release --show-bin-path)/TmuxDeck` into `Contents/MacOS/`, `chmod +x`, copy plist, icns,
  **sign with a stable Apple Development identity** (ad-hoc changes the cdhash every build ⇒ macOS
  re-asks for Automation permission after each build), quit the running app, copy into `~/Applications`, `lsregister`.
- Done when: `codesign -dv` shows the right identity + bundle id; `plutil -lint` passes; `~/Applications/Tmux Deck.app` opens.

## Task 14 - Manual checks on real hosts
Per spec §8. Record each step's result in `docs/verification-2026-10-13.md` (cross-check with `ssh devbox tmux ls`).
Only touch `td-test-*` sessions. Also:
- Hidden sessions while locked: absent from `.searchable` results, not counted in host totals.
- Unlock, then switch to another app → re-locks automatically.
- Automation: deny → alert with a button to open Settings + manual command → grant → Attach works.
- Rebuild (`./build.sh`) twice → Attach still works without re-asking for permission.
Touch ID + Automation permission prompts: the user clicks them.

## Task 15 - Handoff
- Project `README.md` (build, usage, traps).
- Handoff notes for the next session, including any new traps.
