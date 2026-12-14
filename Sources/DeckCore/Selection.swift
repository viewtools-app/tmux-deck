import Foundation

public struct SessionRef: Hashable {
    public let host: String
    public let id: String
    public init(host: String, id: String) {
        self.host = host
        self.id = id
    }
}

public enum SidebarItem: Hashable {
    case session(SessionRef)
    /// Saved (not running) session; `id` is the session name.
    case saved(SessionRef)
}

/// Pure rules that keep a multi-selection valid: one host, only rows that still exist.
public enum SelectionRules {
    public static func host(of item: SidebarItem) -> String? {
        switch item {
        case .session(let ref), .saved(let ref): return ref.host
        }
    }

    /// `order` is the list's visible order (`SessionList.visibleOrder`); it decides "first added row".
    /// `selectAll` is true only for the Select All command (Cmd+A): it keeps the anchor host.
    /// `extend` is true while Shift is held (a range): a range never switches host, whatever rows it adds (A2).
    public static func normalize(old: Set<SidebarItem>, new: Set<SidebarItem>, order: [SidebarItem], extend: Bool = false, selectAll: Bool = false) -> Set<SidebarItem> {
        let added = new.subtracting(old)
        let hosts = Set(new.compactMap(host(of:)))
        guard hosts.count > 1 else { return new }
        // A2: keep one host only.
        func rank(_ item: SidebarItem) -> Int { order.firstIndex(of: item) ?? Int.max }
        let oldHost = old.compactMap { item in host(of: item).map { (rank(item), $0) } }.min { $0.0 < $1.0 }?.1
        let addedHosts = Set(added.compactMap(host(of:)))
        let keep: String
        if let oldHost, !extend, !selectAll, addedHosts.count == 1, let only = addedHosts.first, only != oldHost {
            keep = only // a single other-host add replaces the selection with the added rows
        } else if let oldHost {
            keep = oldHost
        } else {
            keep = added.sorted { rank($0) < rank($1) }.compactMap(host(of:)).first
                ?? new.sorted { rank($0) < rank($1) }.compactMap(host(of:)).first ?? ""
        }
        return new.filter { host(of: $0) == keep }
    }

    /// Drops items missing from the filtered sections; a saved item whose name is now live becomes the live item.
    public static func prune(_ selection: Set<SidebarItem>, sections: [HostSection]) -> Set<SidebarItem> {
        var result = Set<SidebarItem>()
        for item in selection {
            switch item {
            case .session(let ref):
                if sections.first(where: { $0.host == ref.host })?.rows.contains(where: { $0.session.id == ref.id }) == true {
                    result.insert(item)
                }
            case .saved(let ref):
                guard let section = sections.first(where: { $0.host == ref.host }) else { continue }
                if section.saved.contains(where: { $0.name == ref.id }) {
                    result.insert(item)
                } else if let row = section.rows.first(where: { $0.session.name == ref.id }) {
                    result.insert(.session(SessionRef(host: ref.host, id: row.session.id)))
                }
            }
        }
        return result
    }
}
