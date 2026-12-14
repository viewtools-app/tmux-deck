import SwiftUI
import DeckCore

/// Session actions: sidebar context menu (the detail action bar uses the same rules).
struct SessionMenu: View {
    @EnvironmentObject var model: AppModel
    let host: String
    let row: VisibleSession
    let online: Bool
    // Read so the title follows the Settings picker.
    @AppStorage(EditorLauncher.defaultsKey) private var editorChoice = ""

    var body: some View {
        let editor = EditorLauncher.resolve(choice: editorChoice, installed: EditorLauncher.installed())
        let can = SessionActions.available(online: online, path: row.session.currentPath, hasEditor: editor != nil,
                                           killing: model.isKilling(host: host, name: row.session.name), hidden: row.hidden)
        Button("Attach") { model.attach(host: host, session: row.session.name) }.disabled(!can.contains(.attach))
        Divider()
        Button(EditorLauncher.menuTitle(editor)) { if let editor { model.openInEditor(editor, host: host, session: row.session) } }
            .disabled(!can.contains(.openInEditor))
            .help(EditorLauncher.disabledHelp(editor: editor) ?? "")
        Divider()
        Button("Rename…") { model.renameTarget = SessionTarget(host: host, session: row.session) }.disabled(!can.contains(.rename))
        if row.hidden {
            Button("Unhide") { model.setHidden(false, host: host, sessions: [row.session.name]) }.disabled(!can.contains(.unhide))
        } else {
            Button("Hide") { model.setHidden(true, host: host, sessions: [row.session.name]) }.disabled(!can.contains(.hide))
        }
        Divider()
        Button("Kill…", role: .destructive) { model.killTargets = [SessionTarget(host: host, session: row.session)] }
            .disabled(!can.contains(.kill))
    }
}

extension ResolvedSelection {
    /// Availability with the model's in-flight restores and kills applied.
    @MainActor func enabled(model: AppModel) -> Set<BulkAction> {
        enabled(isRestoring: { model.isRestoring(host: host, name: $0) }, isKilling: { model.isKilling(host: host, name: $0) })
    }
}

/// Sidebar context menu for a right-clicked selection. One row keeps the single-row menus unchanged.
struct SelectionMenu: View {
    @EnvironmentObject var model: AppModel
    let resolved: ResolvedSelection?

    var body: some View {
        if let r = resolved {
            if r.count == 1, let row = r.live.first {
                SessionMenu(host: r.host, row: row, online: r.online)
            } else if r.count == 1 {
                SavedMenu(host: r.host, names: r.saved)
            } else {
                let enabled = r.enabled(model: model)
                Button("Restore") { Task { await model.restore(host: r.host, names: r.saved) } }
                    .disabled(!enabled.contains(.restore))
                if BulkAvailability.showsUnhide(items: r.items) {
                    Button("Unhide") { model.setHidden(false, host: r.host, sessions: r.live.map(\.session.name)) }
                        .disabled(!enabled.contains(.unhide))
                } else {
                    Button("Hide") { model.setHidden(true, host: r.host, sessions: r.live.map(\.session.name)) }
                        .disabled(!enabled.contains(.hide))
                }
                Divider()
                Button("Kill…", role: .destructive) { model.killTargets = r.live.map { SessionTarget(host: r.host, session: $0.session) } }
                    .disabled(!enabled.contains(.kill))
                Button("Forget") { model.requestForget(host: r.host, names: r.saved) }
                    .disabled(!enabled.contains(.forget))
            }
        }
    }
}
