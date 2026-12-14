# Tmux Deck - agent rules

Native macOS app (SwiftUI, SwiftPM) that shows tmux sessions on this Mac and on every host in `~/.ssh/config`, in one
window. the owner's own app, runs on their Mac, released as a Homebrew formula and open source under Apache 2.0.
This repo is public at `viewtools-app/tmux-deck`; its history starts at the squashed initial public release. Internal notes live only in the untracked `private/`.

## Project profile
- **Project type:** apple-app (infra profile native-apple)
- **Build / run:** `swift build && .build/debug/TmuxDeck`; release install `./build.sh` (details: `CONTRIBUTING.md` Build and run)
- **Test (narrow -> full):** `swift test --filter <TestCase>`; `swift test` (no network, no tmux needed); live and Ghostty tests are opt-in via `TD_*` env vars (`CONTRIBUTING.md` Tests). No CI.
- **Lint / typecheck:** none configured (the compiler is the check)
- **Heavy commands:** none; release builds take a minute. This repo lives on the Mac, so no idle-runner wrapper applies
- **Debug flow:** none (agent-skills `debugging-and-error-recovery`); tmux/ssh traps list: `CONTRIBUTING.md` Known traps
- **Deploy & production:** no server; a release is a version tag plus a formula update in the separate tap repo. Both are the owner's call (`GITFLOW.md`, `ARCHITECTURE.md` Infrastructure and deploy). Never touch real hosts' sessions: live tests only create `td-test-*` sessions
- **Data & secrets:** no secrets, no database. UserDefaults + snapshot JSON files (`ARCHITECTURE.md` Data and state). Never put real host names in tracked files
- **UI:** SwiftUI in `Sources/TmuxDeck`; logic in `Sources/DeckCore`
- **Git flow:** `GITFLOW.md` (branches, commit format, merging, push and release rules)
- **Read first:** `ARCHITECTURE.md` (Invariants and traps, Where to make a change); `DESIGN.md` for UI work; `CONTRIBUTING.md` Known traps before touching the command layer
- **Visibility:** public (history squashed to one root commit for the first release; internal notes stay in the untracked `private/`)
- **Handoff:** `handoffs:auto` (central private repo, folder from the folder rule; shared `handoff` and `resume-handoff` skills)
- **Workflow options:** parallel task agents: 1; per-task review: off
- **Language:** English in the repo

## Project rules
- Tracked files are public: no real host names, IPs, home paths or personal accounts in code, tests, fixtures or docs (use fake hosts like `devbox`, `wslbox`). Real values go in `private/INFRA.md` (untracked).
- New behaviour goes in `DeckCore` with a unit test; `TmuxDeck` stays views plus `AppModel` and `ConfigEditorModel`.
- User data reaching a shell goes through `Shell.quote`; session targets use tmux exact match (`=name:` as a pane target).
