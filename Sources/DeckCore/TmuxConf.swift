import Foundation

/// Hand-written tmux config. Read and edited LINE BY LINE, preserving comments, order and all other lines.
///
/// Only plain assignments are understood: `set|set-option|setw|set-window-option [-g -s -w -p -q] <name> <value>`.
/// Lines with `-a`, `-u`, `-o`, `-F`, `-t <target>`, inside `%if`, or continued with `\` are left
/// untouched (edit them in the editor).
public struct TmuxConf: Equatable {
    public var text: String
    public static let marker = "# Tmux Deck"

    public init(_ text: String) { self.text = text }

    var lines: [String] { text.components(separatedBy: "\n") }

    static let setPattern = try! NSRegularExpression(
        pattern: #"^(\s*)(set-option|set-window-option|setw|set)((?:\s+-[A-Za-z]+)*)\s+([A-Za-z0-9@_-]+)(?:\s+(.*?))?\s*$"#)
    static let allowedFlags = Set("gswpq")

    struct Assignment {
        let index: Int
        let indent: String
        let command: String
        let flags: String
        let name: String
        let value: String
    }

    func assignments() -> [Assignment] {
        var result: [Assignment] = []
        var conditionalDepth = 0
        var continued = false
        for (i, line) in lines.enumerated() {
            defer { continued = line.hasSuffix("\\") }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("%if") { conditionalDepth += 1; continue }
            if trimmed.hasPrefix("%endif") { conditionalDepth = max(0, conditionalDepth - 1); continue }
            if continued || conditionalDepth > 0 || trimmed.hasPrefix("#") { continue }
            let ns = line as NSString
            guard let m = Self.setPattern.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { continue }
            func group(_ g: Int) -> String {
                m.range(at: g).location == NSNotFound ? "" : ns.substring(with: m.range(at: g))
            }
            let flags = group(3)
            let letters = flags.filter { $0 != "-" && !$0.isWhitespace }
            guard letters.allSatisfy(Self.allowedFlags.contains) else { continue }
            result.append(Assignment(index: i, indent: group(1), command: group(2), flags: flags, name: group(4),
                                     value: Self.unquote(group(5))))
        }
        return result
    }

    /// Value from the LAST assignment (tmux runs lines in order, later wins). `nil` = not set in the file.
    public func value(of name: String) -> String? {
        assignments().last { $0.name == name }?.value
    }

    public func setting(_ name: String, to value: String, scope: TmuxScope) -> TmuxConf {
        guard let a = assignments().last(where: { $0.name == name }) else {
            return appending("\(scope.setCommand) \(name) \(Self.quote(value))")
        }
        var l = lines
        l[a.index] = "\(a.indent)\(a.command)\(a.flags) \(name) \(Self.quote(value))"
        return TmuxConf(l.joined(separator: "\n"))
    }

    public func removing(_ name: String) -> TmuxConf {
        let drop = Set(assignments().filter { $0.name == name }.map(\.index))
        return TmuxConf(lines.enumerated().filter { !drop.contains($0.offset) }.map(\.element).joined(separator: "\n"))
    }

    /// Appends at the end, under a single `# Tmux Deck` marker line.
    func appending(_ line: String) -> TmuxConf {
        var t = text
        if !t.isEmpty && !t.hasSuffix("\n") { t += "\n" }
        if !lines.contains(Self.marker) { t += (t.isEmpty ? "" : "\n") + Self.marker + "\n" }
        return TmuxConf(t + line + "\n")
    }

    static let sendPrefixPattern = try! NSRegularExpression(
        pattern: #"^(\s*(?:bind-key|bind)(?:\s+-[A-Za-z]+)*\s+)(\S+)(\s+send-prefix\s*)$"#)
    static let unbindDefaultPattern = try! NSRegularExpression(pattern: #"^\s*(?:unbind-key|unbind)\s+C-b\s*$"#)

    static func matches(_ re: NSRegularExpression, _ line: String) -> NSTextCheckingResult? {
        re.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))
    }

    /// Sets `prefix` and rewrites the key in `bind <old> send-prefix`; back to C-b removes `unbind C-b`,
    /// leaving C-b adds it if missing.
    public func settingPrefix(_ key: String) -> TmuxConf {
        var conf = setting("prefix", to: key, scope: .session)
        var l = conf.lines
        var hasBind = false
        for (i, line) in l.enumerated() {
            if let m = Self.matches(Self.sendPrefixPattern, line) {
                let ns = line as NSString
                l[i] = ns.substring(with: m.range(at: 1)) + key + ns.substring(with: m.range(at: 3))
                hasBind = true
            }
        }
        if key == "C-b" { l.removeAll { Self.matches(Self.unbindDefaultPattern, $0) != nil } }
        conf = TmuxConf(l.joined(separator: "\n"))
        if key != "C-b" && !conf.lines.contains(where: { Self.matches(Self.unbindDefaultPattern, $0) != nil }) {
            conf = conf.appending("unbind C-b")
        }
        if !hasBind { conf = conf.appending("bind \(key) send-prefix") }
        return conf
    }

    /// Bare if safe, else single quotes if possible, else escaped double quotes.
    static func quote(_ value: String) -> String {
        if !value.isEmpty, value.range(of: #"^[A-Za-z0-9_@%+=,./:~-]+$"#, options: .regularExpression) != nil {
            return value
        }
        if !value.contains("'") { return "'" + value + "'" }
        var out = "\""
        for c in value {
            if c == "\\" || c == "\"" || c == "$" { out.append("\\") }
            out.append(c)
        }
        return out + "\""
    }

    static func unquote(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if s.count >= 2, s.first == "'", s.last == "'" { return String(s.dropFirst().dropLast()) }
        guard s.count >= 2, s.first == "\"", s.last == "\"" else { return s }
        var out = ""
        var escaping = false
        for c in s.dropFirst().dropLast() {
            if escaping { out.append(c); escaping = false }
            else if c == "\\" { escaping = true }
            else { out.append(c) }
        }
        return out
    }
}
