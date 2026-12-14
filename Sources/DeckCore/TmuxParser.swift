import Foundation

public enum TmuxParser {
    /// Splits off the first `fixed` fields; the rest (may contain the separator) is the trailing free-form field.
    static func fields(_ line: Substring, fixed: Int) -> [String]? {
        let parts = line.components(separatedBy: TmuxCommands.fieldSeparator)
        guard parts.count > fixed else { return nil }
        return Array(parts[..<fixed]) + [parts[fixed...].joined(separator: TmuxCommands.fieldSeparator)]
    }

    public static func parsePoll(_ output: String) -> [Session] {
        let sections = output.components(separatedBy: TmuxCommands.sectionMarker + "\n")
        var sessions: [Session] = []
        for line in (sections.first ?? "").split(separator: "\n") {
            guard let f = fields(line, fixed: 5),
                  let attached = Int(f[1]), let activity = finiteSeconds(f[2]),
                  let created = finiteSeconds(f[3]), let windows = Int(f[4]) else { continue }
            sessions.append(Session(id: f[0], name: f[5], attached: attached,
                                    activity: Date(timeIntervalSince1970: activity),
                                    created: Date(timeIntervalSince1970: created),
                                    windows: windows, panes: []))
        }
        if sections.count > 1 {
            let index = Dictionary(uniqueKeysWithValues: sessions.enumerated().map { ($1.id, $0) })
            for line in sections[1].split(separator: "\n") {
                // pane: session_id, pane_id, window, pane, active, dead, title(q:), command, path(free-form)
                guard let f = fields(line, fixed: 7), let window = Int(f[2]), let idx = Int(f[3]) else { continue }
                let rest = f[7].components(separatedBy: TmuxCommands.fieldSeparator)
                guard rest.count >= 2, let i = index[f[0]] else { continue }
                sessions[i].panes.append(Pane(id: f[1], sessionID: f[0], window: window, index: idx,
                                              active: f[4] == "1", dead: f[5] == "1", command: rest[0],
                                              path: rest[1...].joined(separator: TmuxCommands.fieldSeparator),
                                              title: unescapeQuoted(f[6])))
            }
        }
        if sections.count > 2 {
            let index = Dictionary(uniqueKeysWithValues: sessions.enumerated().map { ($1.id, $0) })
            for line in sections[2].split(separator: "\n") {
                // window: session_id, index, active, layout, activity (epoch s), name(free-form)
                guard let f = fields(line, fixed: 5), let idx = Int(f[1]),
                      let i = index[f[0]] else { continue }
                sessions[i].windowList.append(Window(index: idx, name: f[5], layout: f[3], active: f[2] == "1"))
                // A bad activity value keeps the window and only skips the activity.
                guard let activity = finiteSeconds(f[4]) else { continue }
                let at = Date(timeIntervalSince1970: activity)
                if sessions[i].windowActivity.map({ at > $0 }) ?? true { sessions[i].windowActivity = at }
            }
            for i in sessions.indices { sessions[i].windowList.sort { $0.index < $1.index } }
        }
        return sessions.sorted { $0.name < $1.name }
    }

    /// The host's `date +%s` (fourth poll section); nil when missing or not a number.
    public static func parseHostClock(_ output: String) -> Date? {
        let sections = output.components(separatedBy: TmuxCommands.sectionMarker + "\n")
        guard sections.count > 3,
              let seconds = finiteSeconds(sections[3].trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    /// Epoch seconds from tmux or `date`; nil for nan/inf, which would trap later in `Int(...)`.
    static func finiteSeconds<S: StringProtocol>(_ s: S) -> Double? {
        Double(s).flatMap { $0.isFinite ? $0 : nil }
    }

    /// Inverse of `#{q:...}`: drops the `\` before each char (`\\` → `\`). A trailing `\` is kept.
    static func unescapeQuoted(_ s: String) -> String {
        var out = ""
        var escaping = false
        for c in s {
            if escaping { out.append(c); escaping = false }
            else if c == "\\" { escaping = true }
            else { out.append(c) }
        }
        if escaping { out.append("\\") }
        return out
    }

    /// Output of `TmuxCommands.capture`: each pane starts with `\u{1E}<pane_id>\n`.
    public static func parseCapture(_ output: String) -> [String: String] {
        var result: [String: String] = [:]
        for chunk in output.split(separator: TmuxCommands.paneMarker) {
            let lines = chunk.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            let id = String(lines[0])
            let body = lines.count > 1 ? String(lines[1]) : ""
            result[id] = String(body.reversed().drop { $0 == "\n" }.reversed())
        }
        return result
    }
}
