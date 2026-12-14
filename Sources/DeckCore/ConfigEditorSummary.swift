/// Plain-value text for the config window's option and file headers.
public enum ConfigEditorSummary {
    public static func host(displayName: String, path: String?, dirty: Bool) -> String {
        var parts = [displayName]
        if let path, !path.isEmpty { parts.append(path) }
        if dirty { parts.append("Edited, not saved") }
        return parts.joined(separator: " · ")
    }

    /// Count newline-terminated lines plus a final unterminated line; empty text has no lines.
    public static func file(text: String, dirty: Bool) -> String {
        let lines = text.filter(\.isNewline).count + (text.last.map { $0.isNewline ? 0 : 1 } ?? 0)
        let summary = "\(lines) \(lines == 1 ? "line" : "lines")"
        return dirty ? summary + " · Edited, not saved" : summary
    }
}
