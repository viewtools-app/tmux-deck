import Foundation

public enum TermColor: Equatable, Hashable {
    case palette(UInt8)
    case rgb(UInt8, UInt8, UInt8)
}

public struct TermStyle: Equatable, Hashable {
    public var fg: TermColor?
    public var bg: TermColor?
    public var bold = false
    public var dim = false
    public var italic = false
    public var underline = false
    public var strikethrough = false
    public var inverse = false
    public var hidden = false

    public init() {}
    public static let plain = TermStyle()
}

public struct TermRun: Equatable {
    public var text: String
    public var style: TermStyle

    public init(text: String, style: TermStyle) {
        self.text = text
        self.style = style
    }
}

public enum AnsiText {
    /// Drops leading and trailing lines that hold only spaces or tabs. Interior blank lines and the styles of
    /// kept text stay. All-blank input gives an empty array.
    public static func trimBlankLines(_ runs: [TermRun]) -> [TermRun] {
        func blank(_ c: Unicode.Scalar) -> Bool { c == " " || c == "\t" || c == "\n" || c == "\r" }
        let all = runs.flatMap { $0.text.unicodeScalars }
        guard let first = all.firstIndex(where: { !blank($0) }),
              let last = all.lastIndex(where: { !blank($0) }) else { return [] }
        let start = (all[..<first].lastIndex(of: "\n")).map { $0 + 1 } ?? 0
        let end = all[last...].firstIndex(of: "\n") ?? all.count
        var out: [TermRun] = []
        var pos = 0
        for run in runs {
            let scalars = Array(run.text.unicodeScalars)
            let lo = max(start - pos, 0), hi = min(end - pos, scalars.count)
            pos += scalars.count
            guard lo < hi else { continue }
            var view = String.UnicodeScalarView()
            view.append(contentsOf: scalars[lo..<hi])
            out.append(TermRun(text: String(view), style: run.style))
        }
        return out
    }

    /// Splits `tmux capture-pane -e` output into styled runs. SGR sequences change the style; every other
    /// escape sequence and C0 control character (except `\n` and `\t`) is dropped.
    public static func parse(_ s: String) -> [TermRun] {
        var runs: [TermRun] = []
        var style = TermStyle.plain
        var buf = String.UnicodeScalarView()

        func flush() {
            guard !buf.isEmpty else { return }
            let text = String(buf)
            buf = String.UnicodeScalarView()
            if let last = runs.last, last.style == style {
                runs[runs.count - 1].text += text
            } else {
                runs.append(TermRun(text: text, style: style))
            }
        }

        let u = Array(s.unicodeScalars)
        var i = 0
        while i < u.count {
            let c = u[i]
            i += 1
            if c == "\u{1B}" {
                guard i < u.count else { break }
                let next = u[i]
                if next != "[" && (next.value < 0x20 || next.value == 0x7F) {
                    // ESC followed by a control (another ESC, newline): drop only this ESC.
                    continue
                }
                i += 1
                if next == "[" {
                    var params = String.UnicodeScalarView()
                    while i < u.count, (0x30...0x3F).contains(u[i].value) { params.append(u[i]); i += 1 }
                    while i < u.count, (0x20...0x2F).contains(u[i].value) { i += 1 }
                    guard i < u.count else { break }
                    let final = u[i]
                    // A byte that cannot end a CSI abandons it without being consumed.
                    guard (0x40...0x7E).contains(final.value) else { continue }
                    i += 1
                    if final == "m", !"<=>?".unicodeScalars.contains(params.first ?? " ") {
                        flush()
                        applySGR(String(params), to: &style)
                    }
                } else if next == "]" {
                    // OSC: ends at BEL or ESC \, or runs to the end of input.
                    while i < u.count {
                        if u[i] == "\u{07}" { i += 1; break }
                        if u[i] == "\u{1B}", i + 1 < u.count, u[i + 1] == "\\" { i += 2; break }
                        i += 1
                    }
                } else {
                    // Other ESC sequence: skip intermediates (0x20-0x2F) and one final byte.
                    var n = next
                    while (0x20...0x2F).contains(n.value), i < u.count { n = u[i]; i += 1 }
                }
            } else if c == "\n" || c == "\t" || (c.value >= 0x20 && c.value != 0x7F) {
                buf.append(c)
            }
        }
        flush()
        return runs
    }

    private static func applySGR(_ params: String, to st: inout TermStyle) {
        // Each ';' separated group holds ':' separated sub-parameters. Empty means 0.
        let groups: [[Int?]] = params.split(separator: ";", omittingEmptySubsequences: false).map { g in
            g.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        }
        var gi = 0
        func value(_ g: [Int?], _ k: Int = 0) -> Int? { k < g.count ? g[k] : nil }

        while gi < groups.count {
            let g = groups[gi]
            gi += 1
            let code = value(g) ?? 0
            switch code {
            case 0: st = .plain
            case 1: st.bold = true
            case 2: st.dim = true
            case 3: st.italic = true
            case 4: st.underline = value(g, 1) != 0
            case 7: st.inverse = true
            case 8: st.hidden = true
            case 9: st.strikethrough = true
            case 21: st.underline = true
            case 24: st.underline = false
            case 22: st.bold = false; st.dim = false
            case 23: st.italic = false
            case 27: st.inverse = false
            case 28: st.hidden = false
            case 29: st.strikethrough = false
            case 30...37: st.fg = .palette(UInt8(code - 30))
            case 39: st.fg = nil
            case 40...47: st.bg = .palette(UInt8(code - 40))
            case 49: st.bg = nil
            case 90...97: st.fg = .palette(UInt8(code - 90 + 8))
            case 100...107: st.bg = .palette(UInt8(code - 100 + 8))
            case 38, 48, 58:
                guard let colour = extended(g, groups: groups, next: &gi) else { return }
                if code == 38 { st.fg = colour } else if code == 48 { st.bg = colour }
            default: break
            }
        }
    }

    /// Reads the colour after a 38/48/58 code, either from sub-parameters (`38:2::R:G:B`) or from the
    /// following groups (`38;2;R;G;B`). Returns nil when malformed.
    private static func extended(_ g: [Int?], groups: [[Int?]], next gi: inout Int) -> TermColor? {
        var args: [Int?]
        if g.count > 1 {
            args = Array(g.dropFirst())
        } else {
            // semicolon form: take the mode, then as many groups as it needs
            guard gi < groups.count, let mode = groups[gi].first ?? nil else { return nil }
            let need = mode == 5 ? 1 : mode == 2 ? 3 : 0
            guard need > 0, gi + need <= groups.count - 1 else { return nil }
            args = [mode] + groups[(gi + 1)...(gi + need)].map { $0.first ?? nil }
            gi += need + 1
        }
        guard let mode = args.first ?? nil else { return nil }
        func byte(_ v: Int?) -> UInt8? { if let v, (0...255).contains(v) { return UInt8(v) } else { return nil } }
        switch mode {
        case 5:
            guard args.count >= 2, let n = byte(args[1]) else { return nil }
            return .palette(n)
        case 2:
            // colon form may carry an empty colour-space id before R:G:B
            let rgb = args.count >= 5 ? Array(args[2...4]) : Array(args.dropFirst())
            guard rgb.count == 3, let r = byte(rgb[0]), let gg = byte(rgb[1]), let b = byte(rgb[2]) else { return nil }
            return .rgb(r, gg, b)
        default:
            return nil
        }
    }
}

public enum TermPalette {
    // xterm default 0-15 values.
    private static let base: [(UInt8, UInt8, UInt8)] = [
        (0, 0, 0), (205, 0, 0), (0, 205, 0), (205, 205, 0), (0, 0, 238), (205, 0, 205), (0, 205, 205), (229, 229, 229),
        (127, 127, 127), (255, 0, 0), (0, 255, 0), (255, 255, 0), (92, 92, 255), (255, 0, 255), (0, 255, 255), (255, 255, 255),
    ]
    private static let levels: [UInt8] = [0, 95, 135, 175, 215, 255]

    public static func rgb(_ index: UInt8) -> (r: UInt8, g: UInt8, b: UInt8) {
        let i = Int(index)
        if i < 16 { return base[i] }
        if i < 232 {
            let n = i - 16
            return (levels[n / 36], levels[(n / 6) % 6], levels[n % 6])
        }
        let v = UInt8(8 + 10 * (i - 232))
        return (v, v, v)
    }
}
