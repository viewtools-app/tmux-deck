import SwiftUI
import DeckCore

/// Second column: top bar (title, summary, New Session) and the grouped list of the current view.
struct SessionListView: View {
    @EnvironmentObject var model: AppModel
    let list: SessionList
    let view: SessionList.View
    let sections: [HostSection]
    let search: String
    var threshold: TimeInterval = BusyThreshold.defaultSeconds
    var offsets: [String: TimeInterval] = [:]
    @Binding var selection: Set<SidebarItem>
    var onDelete: () -> Void = {}
    @State private var staleOpen = false

    var title: String {
        switch view {
        case .all: "All sessions"
        case .busy: "Busy"
        case .idle: "Idle"
        case .host(let host): LocalHost.displayName(host)
        case .saved: "Saved sessions"
        }
    }

    var trimmedSearch: String { search.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.title2.bold())
                    Spacer()
                    Button { model.showCreate = true } label: { Label("New Session", systemImage: "plus") }
                        .help("New Session (⌘N)")
                }
                if view == .all {
                    Text(list.summary).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.tail).help(list.summary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            Divider()
            if list.groups.isEmpty && list.savedRows.isEmpty {
                if trimmedSearch.isEmpty {
                    ContentUnavailableView("No Sessions", systemImage: "terminal")
                } else {
                    ContentUnavailableView.search(text: trimmedSearch)
                }
            } else {
                listBody
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var showHost: Bool {
        if case .host = view { return false }
        return true
    }

    private func row(_ item: SessionList.Row, onTap: (() -> Void)? = nil) -> SessionRow {
        SessionRow(item: item, showHost: showHost, threshold: threshold, offset: offsets[item.host] ?? 0,
                   multiSelection: selection.count > 1, onTap: onTap)
    }

    /// Saved rows in the Saved view grouped by host (order kept); the host view has one group.
    private var savedGroups: [(host: String, rows: [SessionList.SavedRow])] {
        var out: [(host: String, rows: [SessionList.SavedRow])] = []
        for r in list.savedRows {
            if let i = out.firstIndex(where: { $0.host == r.host }) { out[i].rows.append(r) } else { out.append((r.host, [r])) }
        }
        return out
    }

    private var listBody: some View {
        List(selection: $selection) {
            ForEach(list.groups, id: \.status) { group in
                Section {
                    ForEach(group.rows) { item in
                        row(item).tag(SidebarItem.session(item.ref))
                    }
                } header: {
                    Text("\(name(group.status)) \(group.rows.count)")
                }
            }
            if view == .all && !list.stale.isEmpty {
                Section(isExpanded: $staleOpen) {
                    ForEach(list.stale) { item in
                        row(item) { selection = [.session(item.ref)] }.id("stale-" + item.id)
                    }
                } header: {
                    Text("Stale \(list.stale.count)")
                }
            }
            ForEach(savedGroups, id: \.host) { group in
                Section {
                    ForEach(group.rows) { saved in
                        SavedRow(host: saved.host, snapshot: saved.snapshot, showHost: view == .all)
                            .tag(SidebarItem.saved(SessionRef(host: saved.host, id: saved.snapshot.name)))
                    }
                } header: {
                    SavedHeader(title: view == .saved ? LocalHost.displayName(group.host) : "Saved", host: group.host,
                                names: group.rows.map(\.snapshot.name))
                }
            }
        }
        // Right-click on a selected row passes the whole selection, on an unselected row only that row.
        .contextMenu(forSelectionType: SidebarItem.self) { items in
            SelectionMenu(resolved: ResolvedSelection.resolve(items, sections: sections))
        }
        .onDeleteCommand(perform: onDelete)   // only while the list has focus, so text fields keep ⌘⌫
    }

    private func name(_ status: SessionStatus) -> String {
        switch status {
        case .busy: "Busy"
        case .idle: "Idle"
        case .offline: "Offline"
        }
    }
}
