# 003 Preview colour - plan

## DeckCore
- `Sources/DeckCore/AnsiText.swift` (new):
  - `public enum TermColor: Equatable, Hashable { case palette(UInt8), rgb(UInt8, UInt8, UInt8) }`
  - `public struct TermStyle: Equatable, Hashable` with `fg: TermColor?`, `bg: TermColor?`, `bold`, `dim`, `italic`, `underline`, `strikethrough`, `inverse` (all `Bool`, default false); `static let plain`.
  - `public struct TermRun: Equatable { text: String; style: TermStyle }`.
  - `public enum AnsiText { static func parse(_ s: String) -> [TermRun] }`: one pass over unicode scalars; adjacent runs with equal style merge; empty runs dropped. Newlines stay inside run text.
  - `public enum TermPalette { static func rgb(_ index: UInt8) -> (r: UInt8, g: UInt8, b: UInt8) }`: 0-15 xterm defaults, 16-231 6x6x6 cube (levels 0, 95, 135, 175, 215, 255), 232-255 grayscale (8 + 10*i).
- `TmuxCommands.capture`: add `-e`.
- `TmuxParser.parseCapture` unchanged (it splits on the `\u{1E}` marker and trims trailing newlines; escape codes never contain `\u{1E}` or `\n`). `HostMonitor.previews` stays `[String: String]` (raw text with escapes).

## TmuxDeck
- `PanePreview`: build an `AttributedString` from `AnsiText.parse(text)` (a small helper in the same file or `PreviewText.swift`), map `TermColor` through `TermPalette` to `Color`, set `foregroundColor`, `backgroundColor`, font (monospaced caption with bold/italic), `underlineStyle`, `strikethroughStyle`. Dim = foreground at 0.5 opacity (`.secondary` when the foreground is default). Inverse swaps fg and bg (A6 for defaults).
- Docs: `DESIGN.md` Colour line and `PanePreview` row; `ARCHITECTURE.md` file map line for `AnsiText.swift`; root `spec.md` row 003.

## Tests
- `Tests/DeckCoreTests/AnsiTextTests.swift` (new): A2 to A5, palette, run merging.
- `TmuxCommandsTests.testCaptureQuotesPaneIDs`: expected argv gains `-e`.
- Existing `HostMonitorTests`/`TmuxParserTests` stay green unchanged.
