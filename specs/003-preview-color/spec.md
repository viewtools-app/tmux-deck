# 003 Preview colour - spec

Status: approved by the owner 2026-11-13 (view only, no typing; native parser, no new dependency; owner skipped the design questions).
Release: `bora`. Branch: `release/bora/003-preview-color`.

## Intent
The pane preview in the session detail shows plain text today (`tmux capture-pane -p` without `-e`), so
colourful programs (Claude Code, htop, vim, git diff, prompts) look flat and hard to read. Show the pane's
own colours and text attributes, so the preview looks like the pane does in a terminal.

## Goals
- The preview shows the pane's ANSI colours: 16 colours, 256 colours and 24-bit true colour, foreground and background.
- Text attributes: bold, dim, italic, underline, strikethrough, inverse.
- No escape garbage: any escape sequence that is not a colour/attribute (other CSI, OSC such as hyperlinks, lone ESC, other control characters) is removed, never shown.
- Text without escapes renders exactly as today (same characters, same lines).
- Copying selected preview text gives plain text (no escape codes).

## Non-goals
- No typing, no input, no interactive terminal (owner: view only).
- No terminal emulator and no new dependency (SwiftTerm and xterm.js were considered and rejected for view-only use).
- No change to refresh rate (2 s), line count (40), pane layout or grouping.
- No cursor display, no window/split layout rendering.

## Anti-goals
- Unreadable text in light or dark mode for programs that use only the default colours (default foreground and background must keep following the system, as today).
- Escape codes leaking into the visible text or the copied text.
- A hidden session captured while locked (the existing rule stays).

## Acceptance
- A1: `TmuxCommands.capture` runs `tmux capture-pane -p -e -J -S -40 -t <pane>` (only `-e` is added).
- A2: SGR parsing covers reset (0 and empty), 1, 2, 3, 4 (and `4:N` sub-parameters, `4:0` = off), 7, 9, 21 (= underline), 22, 23, 24, 27, 29, 30-37, 38;5;N, 38;2;R;G;B (also the colon forms `38:5:N`, `38:2:R:G:B`, `38:2::R:G:B`), 39, 40-47, 48 (same forms), 49, 90-97, 100-107. Unknown codes are ignored; `58`/`59` (underline colour) are consumed and ignored; a malformed extended colour ends that sequence's processing without crashing.
- A3: Non-SGR escapes are removed: CSI with any other final byte, OSC terminated by BEL or ESC `\` (or unterminated to the end), other two-byte ESC sequences, a trailing lone ESC, and C0 control characters except `\n` and `\t`.
- A4: Style carries across lines within one pane and starts from default for each pane.
- A5: Input without escapes yields one run whose text equals the input.
- A6: Default foreground/background are not coloured (system text colour, no background), so light and dark mode look as today. Inverse with default colours uses the window background as text and the primary text colour as background.
- A7: The preview renders the runs in the existing monospaced caption font, keeps text selection, horizontal scroll and the "…" placeholder.
- A8: Unit tests in `DeckCoreTests` cover A1 to A5 and the 256-colour palette mapping.

## Decided
- Parser and palette in `DeckCore` (pure Swift, no SwiftUI), rendering in `TmuxDeck` (`PanePreview`).
- 16-colour palette: xterm default values (builder's call, documented in code).

## Known limits
- L3: palette colours 0 to 15 are fixed xterm values and can be low contrast against the system background in the other appearance mode.
- N2: string escapes other than OSC (DCS, SOS, PM, APC) are treated as two-byte sequences, so their payload shows; C1 controls (U+0080 to U+009F) are kept.
- N3: ESC followed by a multi-scalar grapheme consumes only its first scalar.
- N4: an empty RGB component in the semicolon form (`38;2;;0;0`) ends that sequence's processing instead of reading 0.
- A9: Leading and trailing lines that hold only spaces or tabs are dropped before rendering (`AnsiText.trimBlankLines`); interior blank lines and the styles of kept text stay; an all-blank capture shows an empty box, and "…" stays only for missing text.
- A10: The session header stays fixed at the top. Below it the panes fill the rest of the window height: one pane takes all of it, several share it equally. Each box scrolls inside in both directions and sits at the bottom (latest line visible) on first show and whenever the text changes. If an equal share would be under about 8 lines, the panes instead scroll as a page, each box 8 lines tall (one line when the capture is empty). There is no line cap. Text selection and pane labels are unchanged.
