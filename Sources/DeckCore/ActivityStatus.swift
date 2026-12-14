import Foundation

public enum SessionStatus: Equatable {
    case busy, idle, offline
}

public enum ActivityStatus {
    /// Busy when the newest window activity (host clock) is within `threshold` of the host's now (`now + offset`).
    /// Future activity (clock skew left over) counts as busy.
    public static func status(_ session: Session, online: Bool, now: Date, offset: TimeInterval,
                              threshold: TimeInterval) -> SessionStatus {
        guard online else { return .offline }
        let last = session.windowActivity ?? session.activity
        return now.addingTimeInterval(offset).timeIntervalSince(last) <= threshold ? .busy : .idle
    }
}

public enum BusyThreshold {
    public static let defaultSeconds: TimeInterval = 120
    public static let range: ClosedRange<TimeInterval> = 10...3600
    public static let key = "busyThresholdSeconds"

    /// Picker and summary wording for a busy threshold in seconds.
    public static func label(_ seconds: TimeInterval) -> String {
        seconds < 60 ? "\(Int(seconds)) seconds" : seconds < 3600 ? "\(Int(seconds / 60)) min" : "1 hour"
    }

    public static func clamp(_ seconds: TimeInterval) -> TimeInterval {
        min(max(seconds, range.lowerBound), range.upperBound)
    }

    public static func load(defaults: UserDefaults = .standard) -> TimeInterval {
        guard defaults.object(forKey: key) != nil else { return defaultSeconds }
        return clamp(defaults.double(forKey: key))
    }

    public static func save(_ seconds: TimeInterval, defaults: UserDefaults = .standard) {
        defaults.set(clamp(seconds), forKey: key)
    }
}

public enum RowText {
    /// Idle shell: its label. Claude Code: its pane title when set, else its label. Any other program: the command
    /// label (tmux defaults the title to the hostname, so a plain title is not trusted).
    public static func subtitle(_ session: Session) -> String {
        guard let pane = session.activePane else { return "" }
        let label = pane.label
        if label.isShell { return label.text }
        if case .claude = label, !pane.title.isEmpty { return pane.title }
        return label.text
    }
}
