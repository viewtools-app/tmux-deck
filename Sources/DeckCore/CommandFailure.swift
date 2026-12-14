import Foundation

/// Error text for a failed host command: what failed, why, and what to try next.
public enum CommandFailure {
    /// Trimmed stderr, else "timed out" or "exit N" so the message never ends in a dangling colon.
    public static func detail(_ r: CommandResult) -> String {
        let err = r.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        if !err.isEmpty { return err }
        return r.timedOut ? "timed out" : "exit \(r.exit)"
    }

    /// A next step for the two failures the user can fix: an unreachable host (ssh exit 255 or timeout) and no tmux.
    public static func hint(host: String, _ r: CommandResult) -> String? {
        let isLocal = host == LocalHost.id
        if r.exit == 127 && !r.timedOut {
            return isLocal ? "Install tmux, for example with brew install tmux" : "Install tmux on \(host)"
        }
        if !isLocal && (r.timedOut || r.exit == 255) { return "Check that \(host) is reachable with ssh \(host)" }
        return nil
    }

    /// One line for a per-session failure list: the detail, then the next step in parentheses.
    public static func reason(host: String, _ r: CommandResult) -> String {
        hint(host: host, r).map { detail(r) + " (" + $0 + ")" } ?? detail(r)
    }

    /// "Failed to <action> [session] on <host>: <detail>" plus the hint on its own line.
    public static func message(_ action: String, session: String?, host: String, _ r: CommandResult) -> String {
        let subject = session.map { action + " " + $0 } ?? action
        let base = "Failed to \(subject) on \(LocalHost.displayName(host)): \(detail(r))"
        return hint(host: host, r).map { base + "\n" + $0 } ?? base
    }
}
