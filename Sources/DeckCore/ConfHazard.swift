import Foundation

/// An option value that makes tmux kill detached sessions. Tmux Deck (like `ws` and `tmux new -d`) creates
/// sessions detached, so with one of these set the server exits right after starting and every host
/// shows "no server running". A single toggle in the form is enough to cause it.
public struct ConfHazard: Equatable, Identifiable {
    public let name: String
    public let value: String
    public let reason: String
    public var id: String { name }

    public static func reason(name: String, value: String) -> String? {
        switch (name, value) {
        case ("exit-unattached", "on"):
            "The tmux server exits as soon as no client is attached, so detached sessions (everything Tmux Deck creates) die immediately."
        case ("destroy-unattached", let v) where v != "off":
            "tmux destroys a session once no client is attached to it, so detached sessions (everything Tmux Deck creates) die immediately."
        default:
            nil
        }
    }
}

extension TmuxConf {
    /// Hazardous values in effect (the last assignment of each option wins), in file order.
    public func hazards() -> [ConfHazard] {
        var last: [String: Assignment] = [:]
        for a in assignments() { last[a.name] = a }
        return last.values.sorted { $0.index < $1.index }.compactMap { a in
            ConfHazard.reason(name: a.name, value: a.value).map { ConfHazard(name: a.name, value: a.value, reason: $0) }
        }
    }
}
