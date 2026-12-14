<div align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Tmux Deck icon">
  <h1>Tmux Deck</h1>
  <p><b>All your tmux sessions, on every machine, in one native macOS window.</b></p>

  ![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue?style=flat-square)
  ![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-orange?style=flat-square)
  [![License: Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-green?style=flat-square)](LICENSE)
</div>

<br>

![All sessions across hosts](docs/images/all-light.png)

Tmux Deck watches tmux on this Mac and on every host in your `~/.ssh/config`. See what is running where, peek at
any pane, attach with one keystroke, and edit `tmux.conf` on any host without ever saving a broken config.

Nothing to install on your servers: it only needs `ssh` and `tmux`.

## Features

- **One live list for every host.** Sessions grouped Busy, Idle and Offline, refreshed every 3 seconds, with what
  each pane is running (`vim`, `node`, `idle shell`, …), attached clients and time since last activity. Views for
  All, Busy, Idle, each host and Saved. Offline hosts keep their last known sessions.
- **Busy or Idle at a glance.** A session is Busy while one of its windows had activity within the threshold (set in
  Settings, General). Stale sessions (only idle shells, untouched for 3+ days) get their own section to clean up.
- **Live preview.** Select a session to see every pane's screen, updated every 2 seconds.
- **Attach in your terminal** (⌘↩), with labelled Attach, Open in editor, Rename, Hide and Kill buttons in the detail
  header (also on row hover). Opens a new Ghostty tab, or Terminal.app, iTerm2 or any other terminal.
- **Open in your editor.** Right-click a session to open its current folder in Zed, Zed Preview or VS Code (pick one in
  Settings, Editor); on a remote host it opens over ssh with the same alias (VS Code needs the Remote-SSH extension).
- **Create, rename, kill.** New sessions from per-host workspaces (`<workspace>-<project>`) or with any name and
  folder. Kill tells you exactly what will stop first.
- **Restore after a reboot.** Sessions lost when a host reboots or its tmux server dies stay listed as *saved*.
  Restore rebuilds their windows, panes, layout and folders (each pane starts an empty shell).
- **Hidden sessions** that only appear after Touch ID and lock again when you switch away.
- **Tmux Config editor** (⌘⇧,). Every option your host's tmux supports, as a form, synced with the raw file.
  Changes are tested on a throwaway tmux server, backed up, then applied. Copy a config to other hosts with a diff
  preview.

![Session detail with live pane preview](docs/images/session.png)

![Several sessions selected](docs/images/multi-light.png)

![Tmux Config editor](docs/images/config.png)

## Requirements

- macOS 14 Sonoma or later
- `tmux` 3.4 or later on each host (`brew install tmux` on the Mac)
- For remote hosts: an entry in `~/.ssh/config` and key-based login (ssh-agent is fine). Password prompts are not
  supported.

## Install

### Homebrew

```sh
brew install viewtools-app/tap/tmux-deck
tmux-deck
```

Homebrew builds the app on your Mac, so it needs Xcode 15 or later installed.
To find it in Spotlight and Launchpad too:

```sh
ln -sf "$(brew --prefix)/opt/tmux-deck/Tmux Deck.app" ~/Applications/
```

Update with `brew upgrade tmux-deck`.

### From source

```sh
git clone https://github.com/viewtools-app/tmux-deck.git
cd tmux-deck
./build.sh
open ~/Applications/"Tmux Deck.app"
```

`build.sh` builds a release, installs it to `~/Applications`, and signs it with your "Apple Development" certificate
if you have one (ad-hoc otherwise). Run it again to update after `git pull`.

### About the build

Tmux Deck is not notarized and is not on the App Store. Homebrew and `build.sh` both build it on your Mac, so there is
no downloaded binary for macOS to quarantine. Without an "Apple Development" certificate the app is ad-hoc signed, and
macOS asks for Automation permission again after each rebuild.

## Getting started

1. On first launch only **This Mac** is shown. Open **Settings** (⌘,) → **Hosts** and tick the ssh hosts to watch.
2. Optionally set up **Workspaces** per host (a name and a root folder) so New Session can list your projects.
3. Optionally choose a terminal in **Settings → Terminal**. The default is the app macOS uses to open shell scripts.
4. The first attach through Ghostty asks for permission to control Ghostty. Click **OK**.

## Selecting several sessions

Cmd-click or Shift-click rows in the session list (or ⌘A) to select several sessions of **one host** (clicking a row on another host starts a new selection). The detail pane then offers Kill, Hide/Unhide, Restore and Forget for the whole selection, and the same actions are in the right-click and Session menus. Delete = Kill: it asks once, listing every session. Live and saved sessions can't be acted on together.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘↩ | Attach to the selected session (Restore, for a saved one) |
| ⌘A | Select every session of the host in the list |
| ⌘N | New session |
| ⌘⇧R | Rename the selected session |
| ⌫ (Delete) | Kill the selected session(s) when the session list has focus (asks first) |
| ⌘R | Refresh all hosts |
| ⌘⇧, | Tmux Config |
| ⌘S | Save and Apply (in Tmux Config) |
| ⌘, | Settings |

## Screenshots

The images above come from fake demo hosts (`devbox`, `wslbox`, `nas`) on throwaway tmux servers, so no real host or
session appears. Regenerate them with `scripts/screenshots.sh` (see [CONTRIBUTING.md](CONTRIBUTING.md#screenshots)).

## FAQ

**Is anything installed or left running on my servers?**
No. Tmux Deck runs plain `tmux` commands over your own ssh. Connections are reused for 60 seconds through a private
control socket (`~/.ssh/cm-td-*`) that never interferes with your other ssh sessions.

**What does it send, and where?**
Only those ssh commands to the hosts you enable. No telemetry. The one network call of its own is the update check,
which is **off by default**: turn it on in Settings, General and the app makes a single anonymous request to the
GitHub Releases API at launch and then at most once a day, to tell you a newer version exists. It sends no identifiers
and never downloads or installs anything; upgrade with `brew upgrade tmux-deck`. Settings and the hidden
session list stay in the app's local preferences; saved session structure (names, window names, folders) is kept in
`~/Library/Application Support/TmuxDeck/snapshots`.

**A session I killed in a terminal still shows as saved.**
Tmux Deck can't tell a session you killed outside the app from one lost to a reboot. Right-click it → Forget.
Sessions killed from Tmux Deck are forgotten automatically.

**Can a bad edit in Tmux Config break my tmux?**
Save and Apply first loads the new file into a separate, temporary tmux server. If tmux reports an error, nothing is
written. Otherwise the old file is backed up as `tmux.conf.bak-<timestamp>`, the new one is written, and your
running tmux reloads it.

**A host shows offline, or "Permission denied".**
Make sure `ssh <host> true` works in a terminal without asking for anything.

**It says tmux is not installed, but it is.**
Non-interactive ssh doesn't load your shell profile. Tmux Deck already looks in `/opt/homebrew/bin`,
`/usr/local/bin`, `~/bin` and `~/.local/bin`; if tmux lives somewhere else, symlink it into one of those.

**"Tmux Deck isn't allowed to control Ghostty."**
Enable it in System Settings → Privacy & Security → Automation → Tmux Deck. If macOS asks again after every
rebuild, the app is ad-hoc signed; see [CONTRIBUTING.md](CONTRIBUTING.md#signing).

**Why macOS 14?**
The app uses SwiftUI APIs introduced in Sonoma.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for building, testing, the project
layout and the tmux/ssh quirks the code works around. To understand the design first, read
[ARCHITECTURE.md](ARCHITECTURE.md), [DESIGN.md](DESIGN.md) and [docs/decisions.md](docs/decisions.md). Report security problems privately, as described in
[SECURITY.md](SECURITY.md). Everyone taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

