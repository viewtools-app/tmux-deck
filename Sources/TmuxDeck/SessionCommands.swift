import SwiftUI
import DeckCore

/// What the menu bar can act on: the resolved selection (one host) of the focused window.
struct SessionContext {
    var resolved: ResolvedSelection?
}

private struct SessionContextKey: FocusedValueKey { typealias Value = SessionContext }

extension FocusedValues {
    var sessionContext: SessionContext? {
        get { self[SessionContextKey.self] }
        set { self[SessionContextKey.self] = newValue }
    }
}

/// Session menu: every action is disabled unless a matching session is selected. Kill still confirms (alert in ContentView).
struct SessionCommands: Commands {
    @ObservedObject var model: AppModel
    @AppStorage(EditorLauncher.defaultsKey) private var editorChoice = ""
    @FocusedValue(\.sessionContext) private var context

    var body: some Commands {
        CommandMenu("Session") {
            let r = context?.resolved
            let enabled = r?.enabled(model: model) ?? []
            let items = r?.items ?? []
            let one = r?.count == 1
            let allSaved = r != nil && r!.live.isEmpty
            let live = one ? r?.live.first : nil
            let editor = EditorLauncher.resolve(choice: editorChoice, installed: EditorLauncher.installed())
            // Single live session: the shared rules (nil otherwise, then the bulk rules apply).
            let can: Set<SessionAction>? = live.map {
                SessionActions.available(online: r?.online == true, path: $0.session.currentPath, hasEditor: editor != nil,
                                         killing: model.isKilling(host: r?.host ?? "", name: $0.session.name), hidden: $0.hidden)
            }
            // One item, one shortcut: a saved session restores, a live one attaches. With 2+ rows only Restore of saved rows applies.
            Button(allSaved ? "Restore" : "Attach") {
                guard let r else { return }
                if allSaved { Task { await model.restore(host: r.host, names: r.saved) } }
                else if let live { model.attach(host: r.host, session: live.session.name) }
            }
            .keyboardShortcut(one ? KeyboardShortcut(.return, modifiers: .command) : nil)
            .disabled(allSaved ? !enabled.contains(.restore) : !(can?.contains(.attach) ?? false))
            Button(EditorLauncher.menuTitle(editor)) {
                if let r, let live, let editor { model.openInEditor(editor, host: r.host, session: live.session) }
            }
            .disabled(!(can?.contains(.openInEditor) ?? false))
            .help(EditorLauncher.disabledHelp(editor: editor) ?? "")
            Divider()
            Button("Rename…") {
                if let r, let live { model.renameTarget = SessionTarget(host: r.host, session: live.session) }
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(!(can?.contains(.rename) ?? false))
            if BulkAvailability.showsUnhide(items: items) {
                Button("Unhide") { if let r { model.setHidden(false, host: r.host, sessions: r.live.map(\.session.name)) } }
                    .disabled(!(can?.contains(.unhide) ?? enabled.contains(.unhide)))
            } else {
                Button("Hide") { if let r { model.setHidden(true, host: r.host, sessions: r.live.map(\.session.name)) } }
                    .disabled(!(can?.contains(.hide) ?? enabled.contains(.hide)))
            }
            Divider()
            Button("Kill…") {
                if let r { model.killTargets = r.live.map { SessionTarget(host: r.host, session: $0.session) } }
            }
            .disabled(!(can?.contains(.kill) ?? enabled.contains(.kill)))
            Button("Forget") { if let r { model.requestForget(host: r.host, names: r.saved) } }
                .disabled(!enabled.contains(.forget))
        }
    }
}
