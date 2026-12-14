import AppKit
import SwiftUI
import DeckCore

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: HostMonitor
    @EnvironmentObject var gate: LockGate
    @State private var selectionSet: Set<SidebarItem> = []
    @State private var listView: SessionList.View = .all
    @AppStorage(BusyThreshold.key) private var busySeconds = BusyThreshold.defaultSeconds
    @State private var search = ""
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    func hostSections(search: String) -> [HostSection] {
        _ = (model.hiddenVersion, model.savedVersion, monitor.snapshotVersion)
        return SidebarModel.sections(hosts: model.hosts, states: monitor.states, hidden: model.hidden,
                                     unlocked: gate.unlocked, search: search, snapshots: model.snapshots)
    }

    var sections: [HostSection] { hostSections(search: search) }

    /// A host view whose host left the config shows All sessions.
    func effectiveView(_ sections: [HostSection]) -> SessionList.View {
        if case .host(let h) = listView, !sections.contains(where: { $0.host == h }) { return .all }
        return listView
    }

    /// Counts and summary use the unfiltered sections, so the search never changes them.
    func sessionList(_ sections: [HostSection], unfiltered: [HostSection], view: SessionList.View) -> SessionList {
        SessionList(sections: sections, unfiltered: unfiltered, view: view,
                    threshold: BusyThreshold.clamp(TimeInterval(busySeconds)), now: Date(), offsets: monitor.clockOffsets)
    }

    /// Every change goes through `normalize` (one host), ordered like the list.
    func selection(order: [SidebarItem]) -> Binding<Set<SidebarItem>> {
        Binding(get: { selectionSet },
                set: { selectionSet = SelectionRules.normalize(old: selectionSet, new: $0, order: order,
                                                               extend: NSEvent.modifierFlags.contains(.shift),
                                                               selectAll: Self.isSelectAllEvent) })
    }

    /// `List` gets Cmd+A as a key equivalent, so the current event is that keyDown. Select All chosen with the
    /// mouse from the Edit menu is not detected and follows the normal one-host rule instead.
    static var isSelectAllEvent: Bool {
        guard let e = NSApp.currentEvent, e.type == .keyDown else { return false }
        return e.modifierFlags.intersection([.command, .shift, .option, .control]) == .command
            && e.charactersIgnoringModifiers?.lowercased() == "a"
    }

    /// The single selected item; nil for none or several.
    var single: SidebarItem? { selectionSet.count == 1 ? selectionSet.first : nil }

    func resolved(in sections: [HostSection]) -> ResolvedSelection? { ResolvedSelection.resolve(selectionSet, sections: sections) }

    /// Delete: Kill every selected live session when Kill is enabled for the selection.
    func deleteSelection() {
        guard let r = resolved(in: sections), r.enabled(model: model).contains(.kill) else { return }
        model.killTargets = r.live.map { SessionTarget(host: r.host, session: $0.session) }
    }

    /// Gone once restored (it becomes live) or forgotten.
    func selectedSaved(_ resolved: ResolvedSelection?) -> (host: String, snapshot: SessionSnapshot)? {
        guard single != nil, let r = resolved, let snapshot = r.savedSnapshots.first else { return nil }
        return (r.host, snapshot)
    }

    /// Looked up in the filtered data so a hidden session drops out of selection when relocked.
    func selected(_ resolved: ResolvedSelection?) -> (host: String, row: VisibleSession, online: Bool)? {
        guard single != nil, let r = resolved, let row = r.live.first else { return nil }
        return (r.host, row, r.online)
    }

    /// Changes only when the session or its pane list changes (not on every poll), re-running the preview.
    func watchKey(_ selected: (host: String, row: VisibleSession, online: Bool)?) -> String {
        guard let s = selected else { return "" }
        return s.host + "\u{0}" + s.row.session.id + "\u{0}" + s.row.session.panes.map(\.id).joined(separator: ",")
    }

    var body: some View {
        // Built once per render; everything below reads these.
        let sections = self.sections
        let view = effectiveView(sections)
        let unfilteredSections = hostSections(search: "")
        let list = sessionList(sections, unfiltered: unfilteredSections, view: view)
        let resolved = resolved(in: sections)
        let selected = selected(resolved)
        let selectedSaved = selectedSaved(resolved)
        return NavigationSplitView {
            SidebarView(sections: unfilteredSections, counts: list.counts, view: $listView)
                .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 220)
        } content: {
            SessionListView(list: list, view: view, sections: sections, search: search,
                            threshold: BusyThreshold.clamp(TimeInterval(busySeconds)), offsets: monitor.clockOffsets,
                            selection: selection(order: list.visibleOrder)) { deleteSelection() }
                .navigationSplitViewColumnWidth(min: 300, ideal: 340)
        } detail: {
            DetailColumn(selected: selected, selectedSaved: selectedSaved, selectionSet: selectionSet, resolved: resolved,
                         previews: selected.map { s in s.row.session.panes.reduce(into: [:]) { $0[$1.id] = monitor.previews[$1.id] } } ?? [:])
                .navigationSplitViewColumnWidth(min: 380, ideal: 460)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let release = model.updateRelease { UpdateIndicator(release: release) }
        }
        .searchable(text: $search, placement: .sidebar, prompt: "Search Sessions")
        .toolbar {
            ToolbarItemGroup { MainToolbarButtons() }
        }
        .task(id: watchKey(selected)) {
            if let s = selected {
                monitor.watch(host: s.host, session: s.row.session, allowed: !s.row.hidden || gate.unlocked)
            } else {
                monitor.watch(host: "", session: nil, allowed: false)
            }
        }
        .focusedSceneValue(\.sessionContext, SessionContext(resolved: resolved))
        .onAppear { model.updateVisibility() }
        .onChange(of: sections) { selectionSet = SelectionRules.prune(selectionSet, sections: sections) }
        .onChange(of: listView) { _, new in
            // The new view's rows, not the `list` captured by the previous render.
            let order = sessionList(sections, unfiltered: unfilteredSections, view: new).visibleOrder
            selectionSet.formIntersection(order)
        }
        .onChange(of: gate.unlocked) { if !gate.unlocked { model.dismissHiddenTargets() } }
        .sheet(item: $model.renameTarget) { RenameSheet(target: $0) }
        .sheet(isPresented: $model.showCreate) { CreateSheet() }
        .modifier(ConfirmAlerts(model: model))
        .alert("Couldn't Open Terminal", isPresented: launchPresented, presenting: model.launchFailure) { failure in
            if case .automationDenied = failure.error {
                Button("Open System Settings") { NSWorkspace.shared.open(GhosttyLauncher.automationSettingsURL) }
            }
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(launchMessage(failure))
        }
        .alert("Action Failed", isPresented: errorPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionError ?? "")
        }
        #if DEBUG
        .onChange(of: sections) { selectFromEnvironmentOnce(); openSheetsFromEnvironmentOnce() }
        .onAppear {
            let env = ProcessInfo.processInfo.environment
            if env["TD_OPEN"] == "settings" || env["TD_SETTINGS"] != nil {
                openSettings()
            } else if let id = env["TD_OPEN"] { openWindow(id: id) }
            if env["TD_CREATE"] != nil { model.showCreate = true }
        }
        #endif
    }

    var launchPresented: Binding<Bool> {
        Binding(get: { model.launchFailure != nil }, set: { if !$0 { model.launchFailure = nil } })
    }

    var errorPresented: Binding<Bool> {
        Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })
    }

    func launchMessage(_ failure: LaunchFailure) -> String {
        let reason: String
        switch failure.error {
        case .notInstalled: reason = "Ghostty is not installed."
        case .automationDenied:
            reason = "Tmux Deck isn't allowed to control Ghostty. Enable it in System Settings → Privacy & Security → Automation."
        case .noTerminal: reason = "No terminal app found on this Mac."
        case .notRunning(let m), .script(let m), .openFailed(let m): reason = m
        }
        return reason + "\n\nRun manually:\n" + failure.command
    }

    #if DEBUG
    /// Debug only, for screenshots. `TD_VIEW=all|busy|idle|saved|host:<name>` sets the list view;
    /// `TD_SELECT=host/a,host/b` selects those sessions (live or saved) once all of them appear.
    @State private var debugSelected = false
    @State private var debugRenamed = false

    /// `TD_RENAME=<host>/<session>` opens the Rename sheet once that session appears; `TD_CREATE=1` opens New Session.
    func openSheetsFromEnvironmentOnce() {
        guard !debugRenamed, let spec = ProcessInfo.processInfo.environment["TD_RENAME"],
              let slash = spec.firstIndex(of: "/") else { return }
        let host = String(spec[..<slash]), name = String(spec[spec.index(after: slash)...])
        guard let row = sections.first(where: { $0.host == host })?.rows.first(where: { $0.session.name == name }) else { return }
        model.renameTarget = SessionTarget(host: host, session: row.session)
        debugRenamed = true
    }

    func selectFromEnvironmentOnce() {
        let env = ProcessInfo.processInfo.environment
        guard !debugSelected, env["TD_SELECT"] != nil || env["TD_VIEW"] != nil else { return }
        var items: Set<SidebarItem> = []
        for target in (env["TD_SELECT"] ?? "").split(separator: ",") {
            guard let slash = target.firstIndex(of: "/") else { continue }
            let host = String(target[..<slash]), name = String(target[target.index(after: slash)...])
            let section = sections.first(where: { $0.host == host })
            if let row = section?.rows.first(where: { $0.session.name == name }) {
                items.insert(.session(SessionRef(host: host, id: row.session.id)))
            } else if section?.saved.contains(where: { $0.name == name }) == true {
                items.insert(.saved(SessionRef(host: host, id: name)))
            } else {
                return // not there yet: retry on the next change
            }
        }
        switch env["TD_VIEW"] ?? "all" {
        case "busy": listView = .busy
        case "idle": listView = .idle
        case "saved": listView = .saved
        case let v where v.hasPrefix("host:"): listView = .host(String(v.dropFirst(5)))
        default: listView = .all
        }
        let list = sessionList(sections, unfiltered: hostSections(search: ""), view: listView)
        selectionSet = SelectionRules.normalize(old: [], new: items, order: list.visibleOrder)
        debugSelected = true
    }
    #endif
}

/// Kill and Forget confirmations. The text comes from the presented value (`presenting:`), so it stays
/// stable while the alert dismisses instead of flashing "0 sessions".
private struct ConfirmAlerts: ViewModifier {
    @ObservedObject var model: AppModel
    // Last titles shown: the title argument is not covered by `presenting:`, so it must not fall back to "" on dismiss.
    @State private var killTitle = ""
    @State private var forgetTitle = ""

    private var killConfirm: ConfirmText? {
        guard !model.killTargets.isEmpty else { return nil }
        return BulkConfirm.kill(names: model.killTargets.map(\.session.name),
                                host: model.killTargets.first?.host ?? "",
                                warnings: model.killTargets.map { KillWarning.lines($0.session) })
    }

    private var forgetConfirm: ConfirmText? { model.forgetRequest.map { BulkConfirm.forget(names: $0.names) } }

    private var killPresented: Binding<Bool> {
        Binding(get: { !model.killTargets.isEmpty }, set: { if !$0 { model.killTargets = [] } })
    }

    private var forgetPresented: Binding<Bool> {
        Binding(get: { model.forgetRequest != nil }, set: { if !$0 { model.forgetRequest = nil } })
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: killConfirm) { _, new in if let new { killTitle = new.title } }
            .onChange(of: forgetConfirm) { _, new in if let new { forgetTitle = new.title } }
            .alert(killConfirm?.title ?? killTitle, isPresented: killPresented, presenting: killConfirm) { _ in
                Button("Kill", role: .destructive) { let t = model.killTargets; Task { await model.kill(t) } }
                Button("Cancel", role: .cancel) {}
            } message: { confirm in
                Text(confirm.message)
            }
            .alert(forgetConfirm?.title ?? forgetTitle, isPresented: forgetPresented, presenting: forgetConfirm) { _ in
                Button("Forget", role: .destructive) {
                    if let r = model.forgetRequest { model.forgetSaved(host: r.host, names: r.names) }
                    model.forgetRequest = nil
                }
                Button("Cancel", role: .cancel) { model.forgetRequest = nil }
            } message: { confirm in
                Text(confirm.message)
            }
    }
}

