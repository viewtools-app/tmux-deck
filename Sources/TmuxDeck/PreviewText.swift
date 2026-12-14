import SwiftUI
import AppKit
import DeckCore

/// Builds the pane preview text from `capture-pane -e` output. Default colours get no attribute, so the
/// system text colour and no background show through (light and dark mode as before).
/// Remembers the last attributed text so a redraw with unchanged pane text does not re-parse it.
final class PreviewCache {
    private var raw: String?
    private var value = AttributedString()
    private(set) var lineCount = 1

    func attributed(_ text: String) -> AttributedString {
        if raw != text {
            let runs = AnsiText.trimBlankLines(AnsiText.parse(text))
            value = PreviewText.attributed(runs)
            lineCount = max(1, runs.reduce(1) { $0 + $1.text.filter { $0 == "\n" }.count })
            raw = text
        }
        return value
    }
}

enum PreviewText {
    static let baseFont = Font.system(.caption, design: .monospaced)

    /// Height of one line of `baseFont` (caption, monospaced).
    static let lineHeight: CGFloat = {
        let size = NSFont.preferredFont(forTextStyle: .caption1).pointSize
        return NSLayoutManager().defaultLineHeight(for: .monospacedSystemFont(ofSize: size, weight: .regular))
    }()

    static func attributed(_ runs: [TermRun]) -> AttributedString {
        var out = AttributedString()
        for run in runs {
            var piece = AttributedString(run.text)
            apply(run.style, to: &piece)
            out += piece
        }
        return out
    }

    static func apply(_ style: TermStyle, to piece: inout AttributedString) {
        var fg = style.fg.map(color)
        var bg = style.bg.map(color)
        if style.inverse {
            let newFg = bg ?? Color(nsColor: .windowBackgroundColor)
            let newBg = fg ?? Color.primary
            fg = newFg
            bg = newBg
        }
        if style.dim {
            fg = fg.map { $0.opacity(0.5) } ?? Color.secondary
        }
        if style.hidden { fg = .clear }
        if let fg { piece.foregroundColor = fg }
        if let bg { piece.backgroundColor = bg }
        var font = baseFont
        if style.bold { font = font.bold() }
        if style.italic { font = font.italic() }
        piece.font = font
        if style.underline { piece.underlineStyle = .single }
        if style.strikethrough { piece.strikethroughStyle = .single }
    }

    static func color(_ c: TermColor) -> Color {
        let (r, g, b): (UInt8, UInt8, UInt8)
        switch c {
        case .palette(let i): (r, g, b) = TermPalette.rgb(i)
        case .rgb(let rr, let gg, let bb): (r, g, b) = (rr, gg, bb)
        }
        return Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
    }
}
