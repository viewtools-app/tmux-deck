import Foundation

/// What restore needs to rebuild a session: structure and working directories, no commands.
public struct SessionSnapshot: Codable, Equatable, Identifiable {
    public let name: String
    public let created: Date
    public var savedAt: Date
    public let windows: [WindowSnapshot]
    public var id: String { name }

    public init(name: String, created: Date, savedAt: Date, windows: [WindowSnapshot]) {
        self.name = name; self.created = created; self.savedAt = savedAt; self.windows = windows
    }

    /// `nil` unless the poll data is complete: every window has panes and every pane belongs to a listed window.
    /// A partial poll must never replace a good snapshot.
    public init?(_ session: Session, at now: Date) {
        guard !session.windowList.isEmpty else { return nil }
        let byWindow = Dictionary(grouping: session.panes, by: \.window)
        let indexes = Set(session.windowList.map(\.index))
        guard byWindow.keys.allSatisfy(indexes.contains) else { return nil }
        var windows: [WindowSnapshot] = []
        for w in session.windowList {
            guard let panes = byWindow[w.index], !panes.isEmpty else { return nil }
            windows.append(WindowSnapshot(index: w.index, name: w.name, layout: w.layout, active: w.active,
                                          panes: panes.sorted { $0.index < $1.index }
                                              .map { PaneSnapshot(path: $0.path, active: $0.active) }))
        }
        self.init(name: session.name, created: session.created, savedAt: now, windows: windows)
    }

    /// Equal apart from `savedAt`.
    public func contentEquals(_ other: SessionSnapshot) -> Bool {
        name == other.name && created == other.created && windows == other.windows
    }

    public var paneCount: Int { windows.reduce(0) { $0 + $1.panes.count } }
}

public struct WindowSnapshot: Codable, Equatable {
    public let index: Int
    public let name: String
    public let layout: String
    public let active: Bool
    /// In pane order. Pane indexes are not kept: the host's `pane-base-index` may differ at restore time.
    public let panes: [PaneSnapshot]

    public init(index: Int, name: String, layout: String, active: Bool, panes: [PaneSnapshot]) {
        self.index = index; self.name = name; self.layout = layout; self.active = active; self.panes = panes
    }
}

public struct PaneSnapshot: Codable, Equatable {
    public let path: String
    public let active: Bool

    public init(path: String, active: Bool) {
        self.path = path; self.active = active
    }
}
