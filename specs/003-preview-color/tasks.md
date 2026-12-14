# 003 Preview colour - tasks

Spec: `spec.md`; plan: `plan.md`. Every task ends with `swift test` green and one commit (conventional commits, signed, no AI attribution).

## Task 1 - ANSI parser, palette, capture -e (DeckCore)
Files: `Sources/DeckCore/AnsiText.swift` (new), `Sources/DeckCore/TmuxCommands.swift`, `Tests/DeckCoreTests/AnsiTextTests.swift` (new), `Tests/DeckCoreTests/TmuxCommandsTests.swift`.
Acceptance: A1, A2, A3, A4, A5, A8.
Tests first: every SGR code group in A2 incl. colon forms and malformed 38; each A3 strip case (CSI `K`, OSC 8 hyperlink with BEL and with ESC `\`, unterminated OSC, lone ESC at end, `\r` and BEL removed, tab kept); style across `\n`; plain input -> single plain run; adjacent equal runs merge; palette 0, 9, 16, 21, 196, 231, 232, 255.
Done: tests red then green; `swift test` green.

## Task 2 - Coloured PanePreview and docs (TmuxDeck)
Files: `Sources/TmuxDeck/DetailView.swift` (and optionally `Sources/TmuxDeck/PreviewText.swift` new), `DESIGN.md`, `ARCHITECTURE.md`, `spec.md` (root index row 003).
Acceptance: A6, A7.
Done: `swift build` and `swift test` green; docs updated in the same commit.
