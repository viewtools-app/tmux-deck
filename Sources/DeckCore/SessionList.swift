import Foundation

/// The main list: groups, rows, counts, summary and visible order for one view. Pure; built on the
/// `SidebarModel.sections` output, so hidden filtering, saved sessions and search stay in one place.
public struct SessionList: Equatable {
    public enum View: Hashable {
        case all, busy, idle, host(String), saved
    }

    public struct Row: Equatable, Identifiable {
        public let host: String
        public let row: VisibleSession
        public let status: SessionStatus
        public let subtitle: String
        /// Last output (`windowActivity`, else session activity) on the Mac clock, so
        /// `RelativeTime.compact(lastActivity, now: now)` needs no offset at the call site.
        public let lastActivity: Date
        /// Idle shell untouched for 3 days (online hosts only).
        public let stale: Bool
        /// Note: a row in the Stale section has the same `id` as its row in the normal group. Use a prefixed
        /// identity in a `ForEach` and one selection tag per item (`ref`), so selecting one does not highlight both.
        public var ref: SessionRef { SessionRef(host: host, id: row.session.id) }
        public var id: String { host + "\u{0}" + row.session.id }
    }

    public struct Group: Equatable {
        public let status: SessionStatus
        public let rows: [Row]
    }

    public struct SavedRow: Equatable, Identifiable {
        public let host: String
        public let snapshot: SessionSnapshot
        public var id: String { host + "\u{0}" + snapshot.name }
    }

    public struct Counts: Equatable {
        public let all: Int
        public let busy: Int
        public let idle: Int
        public let saved: Int
        public let hosts: [String: Int]
    }

    /// Busy, Idle, Offline (empty groups left out). Flat (one group) in the Busy and Idle views; empty for Saved.
    public let groups: [Group]
    /// Cleanup candidates, All view only. These rows are also in their normal group.
    public let stale: [Row]
    /// Saved view: every host's saved sessions. Host view: that host's. Empty otherwise.
    public let savedRows: [SavedRow]
    public let counts: Counts
    public let summary: String
    /// Selectable items in rendered order: live groups, then saved rows (the Stale section repeats rows, so it is not part of it).
    public let visibleOrder: [SidebarItem]

    /// `unfiltered` is the same sections built with an empty search; counts and the summary use it, so they are
    /// totals independent of the search text. Absent: they follow `sections`.
    public init(sections: [HostSection], unfiltered: [HostSection]? = nil, view: View, threshold: TimeInterval,
                now: Date, offsets: [String: TimeInterval] = [:]) {
        func build(_ secs: [HostSection]) -> [Row] {
            var rows: [Row] = []
            for section in secs {
                let online = section.state.isOnline
                let offset = offsets[section.host] ?? 0
                for r in section.rows {
                    rows.append(Row(
                        host: section.host, row: r,
                        status: ActivityStatus.status(r.session, online: online, now: now, offset: offset, threshold: threshold),
                        subtitle: RowText.subtitle(r.session),
                        lastActivity: (r.session.windowActivity ?? r.session.activity).addingTimeInterval(-offset),
                        stale: online && DashboardSummary.isStale(r.session, now: now.addingTimeInterval(offset))))
                }
            }
            return rows
        }
        let rows = build(sections)
        let totalSections = unfiltered ?? sections
        let totalRows = unfiltered == nil ? rows : build(totalSections)
        let hostIndex = Dictionary(sections.enumerated().map { ($1.host, $0) }, uniquingKeysWith: { a, _ in a })
        func sorted(_ rows: [Row]) -> [Row] {
            rows.sorted { a, b in
                let (ha, hb) = (hostIndex[a.host] ?? 0, hostIndex[b.host] ?? 0)
                if ha != hb { return ha < hb }
                let order = a.row.session.name.localizedStandardCompare(b.row.session.name)
                return order == .orderedSame ? a.row.session.id < b.row.session.id : order == .orderedAscending
            }
        }
        func group(_ status: SessionStatus, _ from: [Row]) -> Group? {
            let matching = from.filter { $0.status == status }
            return matching.isEmpty ? nil : Group(status: status, rows: sorted(matching))
        }

        let busy = totalRows.filter { $0.status == .busy }.count
        let idle = totalRows.filter { $0.status == .idle }.count
        var hostCounts: [String: Int] = [:]
        for section in totalSections { hostCounts[section.host] = section.rows.count }
        counts = Counts(all: totalRows.count, busy: busy, idle: idle,
                        saved: totalSections.reduce(0) { $0 + $1.saved.count }, hosts: hostCounts)

        let hostsOnline = totalSections.filter(\.state.isOnline).count
        let hostsOffline = totalSections.filter { if case .offline = $0.state { true } else { false } }.count
        summary = ["\(counted(hostsOnline, "host")) online", "\(busy) busy", "\(idle) idle"]
            .joined(separator: " · ")
            + (hostsOffline > 0 ? " · \(counted(hostsOffline, "host")) offline" : "")

        switch view {
        case .all:
            groups = [.busy, .idle, .offline].compactMap { group($0, rows) }
            stale = sorted(rows.filter(\.stale))
        case .host(let host):
            groups = [.busy, .idle, .offline].compactMap { group($0, rows.filter { $0.host == host }) }
            stale = []
        case .busy:
            groups = group(.busy, rows).map { [$0] } ?? []
            stale = []
        case .idle:
            groups = group(.idle, rows).map { [$0] } ?? []
            stale = []
        case .saved:
            groups = []
            stale = []
        }
        let savedHosts: [HostSection]
        switch view {
        case .saved: savedHosts = sections
        case .host(let host): savedHosts = sections.filter { $0.host == host }
        default: savedHosts = []
        }
        savedRows = savedHosts.flatMap { s in
            s.saved.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                .map { SavedRow(host: s.host, snapshot: $0) }
        }
        visibleOrder = groups.flatMap(\.rows).map { SidebarItem.session($0.ref) }
            + savedRows.map { SidebarItem.saved(SessionRef(host: $0.host, id: $0.snapshot.name)) }
    }
}
