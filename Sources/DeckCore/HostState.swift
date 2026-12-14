import Foundation

public struct CommandResult: Equatable, Sendable {
    public let exit: Int32
    public let stdout: String
    public let stderr: String
    public let timedOut: Bool

    public init(exit: Int32, stdout: String, stderr: String, timedOut: Bool) {
        self.exit = exit; self.stdout = stdout; self.stderr = stderr; self.timedOut = timedOut
    }
}

public enum HostState: Equatable {
    case loading
    case online([Session], at: Date)
    case noTmux
    /// `last` is the last list seen (shown greyed out), `lastSeen` is when.
    case offline(reason: String, last: [Session], lastSeen: Date?)

    public var sessions: [Session] {
        switch self {
        case .online(let s, _): s
        case .offline(_, let s, _): s
        case .loading, .noTmux: []
        }
    }

    public var isOnline: Bool { if case .online = self { true } else { false } }
}

public enum PollClassifier {
    /// The two "no server" messages measured: tmux 3.6a and 3.4. Only counted on exit 1.
    static let noServerPrefixes = ["no server running on ", "error connecting to "]

    public static func classify(_ r: CommandResult, host: String = LocalHost.id, previous: HostState, now: Date) -> HostState {
        if r.timedOut { return offline(reason(r, host: host, detail: "timed out"), previous) }
        switch r.exit {
        case 0:
            return .online(TmuxParser.parsePoll(r.stdout), at: now)
        case 1 where noServerPrefixes.contains(where: { lastLine(r.stderr)?.hasPrefix($0) == true }):
            return .online([], at: now)
        case 127:
            return .noTmux
        default:
            return offline(reason(r, host: host, detail: lastLine(r.stderr) ?? "exit \(r.exit)"), previous)
        }
    }

    /// The failure detail plus the next step the user can take (same hint as action failures, L12).
    static func reason(_ r: CommandResult, host: String, detail: String) -> String {
        CommandFailure.hint(host: host, r).map { detail + " (" + $0 + ")" } ?? detail
    }

    static func offline(_ reason: String, _ previous: HostState) -> HostState {
        switch previous {
        case .online(let s, let at): .offline(reason: reason, last: s, lastSeen: at)
        case .offline(_, let s, let seen): .offline(reason: reason, last: s, lastSeen: seen)
        case .loading, .noTmux: .offline(reason: reason, last: [], lastSeen: nil)
        }
    }

    static func lastLine(_ s: String) -> String? {
        s.split(separator: "\n").last { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map(String.init)
    }
}

public enum Backoff {
    /// Consecutive failures: 3 → 6 → 12 → 30 s. Hidden window: always 30 s.
    public static func delay(failures: Int, visible: Bool) -> TimeInterval {
        guard visible else { return 30 }
        switch failures {
        case ...1: return 3
        case 2: return 6
        case 3: return 12
        default: return 30
        }
    }
}
