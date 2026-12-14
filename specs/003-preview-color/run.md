# Run: 003 preview colour

Status: merged into `release/bora/main` 2026-11-13 (owner OK). Reviewed (approve, reviews/2026-11-13-review.md); review fixes aae53e4; owner feedback on the installed app: trim blank edges 31e9437, full-height preview b832ecf; 318 tests, 0 failures, 10 skipped. Owner looked at the colours in the release build; the full-height layout was checked only by a screenshot of fake hosts.
Branch: `release/bora/003-preview-color` (from `release/bora/main`); tasks commit directly on it, one at a time.

## Tasks
| Task | Title | Deps | Agent model | Status |
|---|---|---|---|---|
| T1 | ANSI parser, palette, capture -e | - | sonnet | done 9c9c6c1 (306 tests, 0 failures, 10 skipped; fake HOME in TmuxCommandsTests moved to /tmp/fakehome after the pre-commit leak check flagged /home/fake) |
| T2 | Coloured PanePreview and docs | T1 | sonnet | done 806b6c1 (306 tests, 0 failures, 10 skipped; GUI not launched) |

## Decisions
- 2026-11-13: native SGR parser instead of SwiftTerm or xterm.js; the owner wants view only, so a terminal emulator and a new dependency are not justified (`capture-pane -e` already gives a rendered screen with only SGR codes).
