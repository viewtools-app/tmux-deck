import Foundation

/// Spoken text of a session row: one VoiceOver element, fixed order.
public enum RowAccessibility {
    public static func name(_ status: SessionStatus) -> String {
        switch status {
        case .busy: "Busy"
        case .idle: "Idle"
        case .offline: "Offline"
        }
    }

    /// "name, host, status, \"stale\" when stale, subtitle, spoken time"; the host is left out inside a host view, an empty subtitle is skipped.
    public static func label(name: String, host: String?, status: SessionStatus, subtitle: String, spokenTime: String, stale: Bool = false) -> String {
        [name, host, self.name(status), stale ? "stale" : nil, subtitle.isEmpty ? nil : subtitle, spokenTime].compactMap { $0 }.joined(separator: ", ")
    }
}
