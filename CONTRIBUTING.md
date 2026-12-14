# Contributing to Tmux Deck

Thanks for helping. Issues and pull requests are welcome; for larger changes, open an issue first so we can agree on
the approach.

## Build and run

```sh
swift build && .build/debug/TmuxDeck     # debug build, run from the terminal
./build.sh                               # release build installed to ~/Applications/Tmux Deck.app
```

Debug builds use the `TmuxDeck` preferences domain, so they don't share settings with the installed app
(the bundle id from `Info.plist`).

### Signing

macOS ties the Automation permission (controlling Ghostty) to the app's code signature. Ad-hoc signing changes it on
every build, so macOS asks again each time. `build.sh` therefore signs with the first "Apple Development" identity in
your keychain, falling back to ad-hoc. Pick another identity with `TD_SIGN_ID="Apple Development: …" ./build.sh`.

`scripts/bundle.sh <dir>` does the build and packaging (`Info.plist`, `Resources/AppIcon.icns`, signing) for both
`build.sh` and the Homebrew formula. The icon is prebuilt; regenerate it with `scripts/make-icon.swift`.

## Tests

```sh
swift test                                              # ~195 tests, no network, no tmux needed
TD_LIVE=1 TD_LIVE_HOSTS=host1,host2 swift test          # also runs against real hosts
TD_LIVE=1 TD_LIVE_NO_TMUX_HOST=host3 swift test         # the "tmux not installed" path, on a host without tmux
TD_GHOSTTY=1 TD_TERMINAL=1 swift test                   # opens real Ghostty tabs / Terminal windows
TD_LIVE=1 swift test --filter RestoreLiveTests          # restore against local tmux on a private socket dir
```

Live tests only create sessions named `td-test-*` and only write files under `/tmp`; they never touch your
`~/.tmux.conf`. Please run `swift test` before opening a pull request, and add tests for new logic.

## Project layout and how it talks to hosts

The code map, the invariants (ssh options, quoting, one round trip per poll, `PATH` extension) and the data
locations are in [ARCHITECTURE.md](ARCHITECTURE.md). In short: logic and tests go in `Sources/DeckCore`, the SwiftUI
app in `Sources/TmuxDeck` stays thin, and tests use captured tmux output from `Tests/DeckCoreTests/Fixtures/`.

## Known traps

Measured on real hosts. Read these before changing the command layer:

- tmux **escapes control characters** in `-F` output (`\x1f` → `_`, tab → `\t`), so fields are separated by `|~|` and
  the free-form field goes last. Titles use `#{q:pane_title}` (escapes `|`), so they can't produce `|~|`.
- `set-option -t '=name'` fails with "no such session" (it is a pane-style target); it needs `'=name:'`. For
  `has/kill/rename-session` and `attach`, `=name` is right. Without `=`, tmux matches a **prefix** and can kill the
  wrong session.
- tmux **doesn't delete its socket file** on `kill-server`, so the temporary validation server uses `-S` inside
  `mktemp -d` and removes the directory afterwards.
- tmux 3.4 stores `$HOME` correctly but **prints** it as `\$HOME` (confirmed with `#{n:}`); 3.6a prints it as-is.
- Ghostty 1.3.1 wraps `command` as `exec -l <command>`: only the first command runs and anything after `;` is
  dropped. Ghostty also **won't run** an executable passed via `open`; Terminal.app will.
- With ssh `ControlPersist`, the background master keeps the pipe open, so reading to EOF hangs. The runner waits
  only 0.5 s more after ssh exits.
- As a **pane** target, `=name` resolves to nothing: `display -p -t '=name' …` prints an empty line and exits 0.
  Use `'=name:'`.
- `split-window -d` splits the active pane and inserts the new pane right after it, so splitting the same window
  repeatedly with `-d` creates panes in **reverse** order. Restore always splits the last created pane.
- tmux **3.8** prints `window_layout` as JSON (`{"V":2,...}`); 3.4/3.6 print the classic `b25d,80x24,...` string.
  3.8's `select-layout` accepts both; older tmux rejects JSON. Layouts are stored opaque.
- `show -g` needs a running server, which restore doesn't have before `new-session`; it reads the new session's
  actual window and pane index instead (that also covers `base-index` / `pane-base-index`).
- Remote commands run in the user's **login shell** (zsh on a Linux test host over ssh), not `/bin/sh`. Keep commands POSIX and
  quote every `=target`: zsh expands an unquoted `=word`.
- The Touch ID dialog takes focus, so the app receives `didResignActive`. Lock-on-focus-loss must ignore that while
  prompting, or the dialog cancels itself.

## Screenshots

`scripts/screenshots.sh` regenerates `docs/images/*.png`. It starts throwaway tmux servers with sample sessions for
fake hosts (`devbox`, `wslbox`, an offline `nas`), then launches the debug build against them, so no real host or
session ends up in an image. It needs tmux, vim and python3.

The debug-only hooks it uses can also be set by hand:

| Variable | Effect |
|---|---|
| `TD_DEMO=<dir>` | Route every host to a local tmux server under `<dir>/<host>` instead of ssh; Settings lists the demo hosts and uses throwaway workspaces |
| `TD_SNAPSHOT=<file.png>` | Save the main window as PNG (no Screen Recording permission needed) |
| `TD_SNAPSHOT_DELAY=<s>` | Wait before the snapshot (default 5); the app retries for 8 s if the window is blank, then writes nothing |
| `TD_SNAPSHOT_TITLE=<title>` | Snapshot the window with this title, e.g. `Tmux Config` |
| `TD_SELECT=<host>/<session>[,...]` | Preselect one session, or several (comma list, one host) |
| `TD_VIEW=all\|busy\|idle\|saved\|host:<name>` | Start on this list view |
| `TD_APPEARANCE=light\|dark` | Force the appearance |
| `TD_TINT=<name>` | Approximate a system accent colour |
| `TD_OPEN=tmux-config\|settings` | Open the Tmux Config or Settings window on launch |
| `TD_SETTINGS=general\|hosts\|workspace\|terminal\|editor` | Open Settings on this tab (window title is the tab name) |
| `TD_RENAME=<host>/<session>` | Open the Rename sheet for that session once it appears |
| `TD_CREATE=1` | Open the New Session sheet |
| `TD_COPY=1` | Open Copy To in Tmux Config |
| `TD_CONFIG_HOST=<host>` | Host Tmux Config starts on |
| `TD_CONFIG_EDIT=1` | Add one small draft edit in Tmux Config, so the shot shows the edited state and an enabled Save and Apply |

The snapshot parks the mouse pointer in the screen corner before capture so no hover state shows. The script writes light and dark shots of each state (main window, Settings tabs, the Rename, New Session and Copy To sheets, Tmux Config plain and edited); the demo hosts are fake. These hooks are compiled out of release builds.

## Releasing

Release steps (version bump, tag, Homebrew formula update and checks) are in
[ARCHITECTURE.md](ARCHITECTURE.md#infrastructure-and-deploy); maintainers only.
