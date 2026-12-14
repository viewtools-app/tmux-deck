import Foundation

/// The selected rows of one host, resolved against the filtered sections. The only place that turns a
/// `Set<SidebarItem>` into host, online, live and saved rows and into `BulkAvailability` results.
public struct ResolvedSelection {
    public let host: String
    public let online: Bool
    public let live: [VisibleSession]
    public let savedSnapshots: [SessionSnapshot]

    public var saved: [String] { savedSnapshots.map(\.name) }
    public var count: Int { live.count + savedSnapshots.count }
    public var items: [BulkItem] {
        live.map { BulkItem(name: $0.session.name, kind: .live(hidden: $0.hidden)) } + saved.map { BulkItem(name: $0, kind: .saved) }
    }

    /// First host with a selected row, in sidebar order; nil when nothing resolves (stale ids).
    public static func resolve(_ selection: Set<SidebarItem>, sections: [HostSection]) -> ResolvedSelection? {
        for section in sections {
            let live = section.rows.filter { selection.contains(.session(SessionRef(host: section.host, id: $0.session.id))) }
            let saved = section.saved.filter { selection.contains(.saved(SessionRef(host: section.host, id: $0.name))) }
            if !live.isEmpty || !saved.isEmpty {
                return ResolvedSelection(host: section.host, online: section.state.isOnline, live: live, savedSnapshots: saved)
            }
        }
        return nil
    }

    /// `isRestoring` and `isKilling` tell which of this selection's names have an action in flight.
    public func enabled(isRestoring: (String) -> Bool, isKilling: (String) -> Bool) -> Set<BulkAction> {
        BulkAvailability.enabled(items: items, hostOnline: online,
                                 restoring: Set(saved.filter(isRestoring)),
                                 killing: Set(live.map(\.session.name).filter(isKilling)))
    }
}
