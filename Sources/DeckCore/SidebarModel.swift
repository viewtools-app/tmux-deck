import Foundation

public struct HostSection: Equatable, Identifiable {
    public let host: String
    public let state: HostState
    public let rows: [VisibleSession]
    /// Saved sessions not running now. Only for an online host (offline already shows its last known list).
    public var saved: [SessionSnapshot] = []
    public init(host: String, state: HostState, rows: [VisibleSession] = [], saved: [SessionSnapshot] = []) {
        self.host = host
        self.state = state
        self.rows = rows
        self.saved = saved
    }

    public var count: Int { rows.count }
    public var id: String { host }
}

/// Hidden sessions are filtered BEFORE search and counts, so nothing leaks while locked.
public enum SidebarModel {
    public static func sections(hosts: [String], states: [String: HostState], hidden: HiddenStore,
                                unlocked: Bool, search: String, snapshots: SnapshotStore? = nil) -> [HostSection] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return hosts.map { host in
            let state = states[host] ?? .loading
            func contains(_ text: String) -> Bool {
                text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
            // Name, host display name, a pane command or its label ("claude" for Claude Code, whose command is a version).
            let hostMatches = query.isEmpty || contains(LocalHost.displayName(host))
            func matches(_ name: String, commands: [String] = []) -> Bool {
                hostMatches || contains(name) || commands.contains(where: contains)
            }
            let rows = hidden.visible(state.sessions, host: host, unlocked: unlocked).filter {
                matches($0.session.name, commands: $0.session.panes.flatMap { [$0.command, $0.label.text] })
            }
            var section = HostSection(host: host, state: state, rows: rows)
            if state.isOnline, let snapshots {
                section.saved = snapshots.saved(host: host, live: state.sessions).filter {
                    (unlocked || !hidden.isHidden(host: host, session: $0.name)) && matches($0.name)
                }
            }
            return section
        }
    }
}
