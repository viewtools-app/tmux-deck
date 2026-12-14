import Foundation

enum NoTmux {
    static func text(_ host: String) -> String {
        host == LocalHost.id ? "tmux not installed · install with brew install tmux" : "tmux not installed · install tmux on \(host)"
    }
}

public enum RelativeTime {
    static let formatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "en_US")
        f.unitsStyle = .short
        return f
    }()

    public static func text(_ date: Date, now: Date = Date()) -> String {
        now.timeIntervalSince(date) < 60 ? "just now" : formatter.localizedString(for: date, relativeTo: now)
    }

    /// Whole seconds since `date`; nan counts as 0 and huge values are clamped, so `Int(...)` cannot trap.
    static func seconds(since date: Date, now: Date) -> Int {
        let d = now.timeIntervalSince(date)
        return d.isNaN ? 0 : Int(min(max(d, -1e12), 1e12))
    }

    /// "now" (under 10 s or in the future), "12s", "5m", "2h", "1d".
    public static func compact(_ date: Date, now: Date = Date()) -> String {
        let s = seconds(since: date, now: now)
        switch s {
        case ..<10: return "now"
        case ..<60: return "\(s)s"
        case ..<3600: return "\(s / 60)m"
        case ..<86400: return "\(s / 3600)h"
        default: return "\(s / 86400)d"
        }
    }

    /// Long form for VoiceOver: "just now", "12 seconds ago", "5 minutes ago", ...
    public static func spoken(_ date: Date, now: Date = Date()) -> String {
        let s = seconds(since: date, now: now)
        func ago(_ n: Int, _ unit: String) -> String { "\(n) \(unit)\(n == 1 ? "" : "s") ago" }
        switch s {
        case ..<10: return "just now"
        case ..<60: return ago(s, "second")
        case ..<3600: return ago(s / 60, "minute")
        case ..<86400: return ago(s / 3600, "hour")
        default: return ago(s / 86400, "day")
        }
    }
}

/// "1 session", "2 sessions".
public func counted(_ n: Int, _ noun: String) -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }

/// One wording for a host's state, shared by the sidebar host rows.
public enum HostStatus {
    public static func text(_ section: HostSection, now: Date = Date()) -> String {
        switch section.state {
        case .loading:
            return "Connecting…"
        case .noTmux:
            return NoTmux.text(section.host)
        case .online(let sessions, _):
            let running = sessions.isEmpty ? "no tmux server running" : counted(section.count, "session")
            return (["Online", running] + (section.saved.isEmpty ? [] : ["\(section.saved.count) saved"])).joined(separator: " · ")
        case .offline(let reason, _, let seen):
            return "Offline · " + reason + (seen.map { " · last seen " + RelativeTime.text($0, now: now) } ?? "")
        }
    }

    /// Spoken label for a host header: the host name plus the same status text the header shows, so VoiceOver
    /// reaches the offline reason, last seen, hints and saved count (L1).
    public static func label(_ section: HostSection, now: Date = Date()) -> String {
        LocalHost.displayName(section.host) + ", " + text(section, now: now)
    }
}
