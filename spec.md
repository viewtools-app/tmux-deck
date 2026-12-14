# Tmux Deck - spec index
<!-- spec-index: the project summary and feature index. Details live in specs/NNN-<feature>/. Agents update one line per feature; never put a full spec here. -->

## Summary
Tmux Deck is a native macOS (14+) SwiftUI app that lists tmux sessions on this Mac and on every enabled host in
`~/.ssh/config`: live pane preview, attach in Ghostty/Terminal/iTerm2, create/rename/kill, overview page with stale
session cleanup, hidden sessions behind Touch ID, saved sessions that can be restored after a reboot, and a tmux.conf
editor that validates on a throwaway server before applying. Nothing is installed on remote hosts. Open source
(Apache 2.0), installed through a Homebrew formula or `build.sh`. Details: `README.md`, `ARCHITECTURE.md`.
State: 000 to 002 shipped on `main`; 003 in progress on release bora. v1.0.0 is released internally only (no public release yet).

## Features
| ID | Feature | Status | Spec |
|---|---|---|---|
| 000 | Tmux Deck (original app) | done | [specs/000-tmux-deck/spec.md](specs/000-tmux-deck/spec.md), plan [specs/000-tmux-deck/plan.md](specs/000-tmux-deck/plan.md) |
| 001 | Session restore | done | [specs/001-session-restore/spec.md](specs/001-session-restore/spec.md), plan [specs/001-session-restore/plan.md](specs/001-session-restore/plan.md) |
| 002 | Multi-select | done | [specs/002-multi-select/spec.md](specs/002-multi-select/spec.md), plan [specs/002-multi-select/plan.md](specs/002-multi-select/plan.md) |
| 003 | Preview colour | merged into release bora | [specs/003-preview-color/spec.md](specs/003-preview-color/spec.md), plan [specs/003-preview-color/plan.md](specs/003-preview-color/plan.md) |
| 004 | UI redesign | spec approved (release bora) | [specs/004-ui-redesign/spec.md](specs/004-ui-redesign/spec.md) |
| 005 | Settings and sheets restyle | done, merged into release/bora/004-ui-redesign (2026-11-15) | [specs/005-settings-restyle/spec.md](specs/005-settings-restyle/spec.md) |
