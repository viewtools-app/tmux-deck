import SwiftUI
import DeckCore

struct DetailView: View {
    @EnvironmentObject var model: AppModel
    let host: String
    let session: Session
    let hidden: Bool
    let online: Bool
    /// Preview text by pane id, only for this session's panes.
    let previews: [String: String]
    @AppStorage(EditorLauncher.defaultsKey) private var editorChoice = ""
    @AppStorage(TerminalLauncher.defaultsKey) private var terminalChoice = TerminalLauncher.systemChoice
    @State private var attachHelp = "Attach in your terminal (⌘↩)"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.name).font(.title2.bold()).textSelection(.enabled)
                if let title = activeTitle {
                    Text(title).font(.title3).textSelection(.enabled)
                }
                Text(subtitle).foregroundStyle(.secondary)
                if !session.currentPath.isEmpty {
                    Text(session.currentPath).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
            actionBar
            if !online {
                Label("Host is offline. Showing last known data.", systemImage: "wifi.slash")
                    .foregroundStyle(.secondary)
            }
            panes
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .navigationTitle(session.name)
        .navigationSubtitle(LocalHost.displayName(host))
        .task(id: terminalChoice) {
            attachHelp = TerminalLauncher.attachHelp(choice: terminalChoice, systemDefault: TerminalLauncher.systemDefault(),
                                                     installed: TerminalLauncher.installed())
        }
    }

    private func can(_ editor: Editor?) -> Set<SessionAction> {
        SessionActions.available(online: online, path: session.currentPath, hasEditor: editor != nil,
                                 killing: model.isKilling(host: host, name: session.name), hidden: hidden)
    }

    /// Labels are always visible: one row when it fits, else Attach + editor over Rename / Hide / Kill.
    private var actionBar: some View {
        // Resolved once per render (a Launch Services lookup), shared by both layouts.
        let editor = EditorLauncher.resolve(choice: editorChoice, installed: EditorLauncher.installed())
        let can = can(editor)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { primaryButtons(editor, can); secondaryButtons(can); Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { primaryButtons(editor, can); Spacer(minLength: 0) }
                HStack(spacing: 8) { secondaryButtons(can); Spacer(minLength: 0) }
            }
        }
        .controlSize(.small)
    }

    @ViewBuilder private func primaryButtons(_ editor: Editor?, _ can: Set<SessionAction>) -> some View {
        Group {
            Button { model.attach(host: host, session: session.name) } label: {
                Label("Attach", systemImage: "terminal")
            }
            .buttonStyle(.borderedProminent)
            .disabled(!can.contains(.attach))
            .help(attachHelp)
            Button { if let editor { model.openInEditor(editor, host: host, session: session) } } label: {
                Label(EditorLauncher.menuTitle(editor), systemImage: "chevron.left.forwardslash.chevron.right")
            }
            .disabled(!can.contains(.openInEditor))
            .buttonStyle(.bordered)
            .help(EditorLauncher.disabledHelp(editor: editor) ?? EditorLauncher.menuTitle(editor))
        }
    }

    @ViewBuilder private func secondaryButtons(_ can: Set<SessionAction>) -> some View {
        Group {
            Button { model.renameTarget = SessionTarget(host: host, session: session) } label: {
                Label("Rename…", systemImage: "pencil")
            }
            .disabled(!can.contains(.rename))
            .buttonStyle(.bordered)
            .help("Rename (⇧⌘R)")
            Button { model.setHidden(!hidden, host: host, sessions: [session.name]) } label: {
                Label(hidden ? "Unhide" : "Hide", systemImage: hidden ? "eye" : "eye.slash")
            }
            .disabled(!can.contains(hidden ? .unhide : .hide))
            .buttonStyle(.bordered)
            .help(hidden ? "Unhide this session" : "Hide this session")
            Button(role: .destructive) { model.killTargets = [SessionTarget(host: host, session: session)] } label: {
                Label("Kill…", systemImage: "xmark.circle")
            }
            .disabled(!can.contains(.kill))
            .buttonStyle(.bordered)
            .help("Kill this session (asks first)")
        }
    }

    private static let paneSpacing: CGFloat = 16
    /// Smallest box height (8 text lines plus label and padding) before the panes scroll as a page.
    private static let minBoxHeight = 8 * PreviewText.lineHeight + 60

    /// Panes share the height left under the header; when an equal share is too small they scroll as a page.
    private var panes: some View {
        GeometryReader { geo in
            let count = CGFloat(max(session.panes.count, 1))
            let share = (geo.size.height - Self.paneSpacing * (count - 1)) / count
            if share >= Self.minBoxHeight {
                paneStack(fill: true)
            } else {
                ScrollView { paneStack(fill: false).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
    }

    private func paneStack(fill: Bool) -> some View {
        VStack(alignment: .leading, spacing: Self.paneSpacing) {
            ForEach(session.panes) { pane in
                // With a single pane its title is already shown under the session name.
                PanePreview(pane: pane, text: previews[pane.id], showTitle: session.panes.count > 1, fill: fill)
            }
        }
    }

    /// Terminal title of the active pane (e.g. set by Claude Code).
    var activeTitle: String? {
        let title = (session.panes.first(where: \.active) ?? session.panes.first)?.title ?? ""
        return title.isEmpty ? nil : title
    }

    var subtitle: String {
        let created = session.created.formatted(.dateTime.day().month().year().hour().minute()
            .locale(Locale(identifier: "en_US")))
        return "\(LocalHost.displayName(host)) · \(counted(session.windows, "window")) · created \(created)"
            + (session.attached > 0 ? " · \(counted(session.attached, "client")) attached" : "")
    }
}

struct PanePreview: View {
    let pane: Pane
    let text: String?
    let showTitle: Bool
    /// true: the box takes all the height it is offered; false: 8 lines tall (1 when empty), inside a page scroll.
    let fill: Bool
    @State private var cache = PreviewCache()
    static let scrollLines = 8

    var body: some View {
        GroupBox {
            let content = text.map(cache.attributed) ?? AttributedString("…")
            let empty = text == nil || content.characters.isEmpty
            ScrollViewReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    Text(content)
                        .font(PreviewText.baseFont)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: true)
                        .padding(4)
                        .id("preview-text")
                }
                .frame(height: fill ? nil : CGFloat(empty ? 1 : Self.scrollLines) * PreviewText.lineHeight + 8)
                .onAppear { proxy.scrollTo("preview-text", anchor: .bottomLeading) }
                .onChange(of: text) { _ in proxy.scrollTo("preview-text", anchor: .bottomLeading) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                if showTitle && !pane.title.isEmpty {
                    Text(pane.title).font(.callout.weight(.medium)).lineLimit(1)
                }
                header
            }
        }
        .frame(maxHeight: fill ? .infinity : nil)
    }

    var header: some View {
        HStack {
            Text("pane \(pane.target)").monospacedDigit().layoutPriority(1)
            Text(pane.label.text).foregroundStyle(.secondary).layoutPriority(1)
            if pane.dead { Text("dead").foregroundStyle(.red).layoutPriority(1) }
            Spacer(minLength: 4)
            Text(pane.path).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
        .font(.caption)
    }
}

/// Structure of a saved session; no preview (nothing is running).
struct SavedDetailView: View {
    @EnvironmentObject var model: AppModel
    let host: String
    let snapshot: SessionSnapshot

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(snapshot.name).font(.title2.bold()).textSelection(.enabled)
                        Text("\(LocalHost.displayName(host)) · \(counted(snapshot.windows.count, "window")) · "
                             + "\(counted(snapshot.paneCount, "pane")) · saved \(RelativeTime.text(snapshot.savedAt))")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Task { await model.restore(host: host, names: [snapshot.name]) }
                    } label: {
                        Label("Restore", systemImage: "clock.arrow.circlepath")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isRestoring(host: host, name: snapshot.name))
                    .help("Rebuild windows and panes with empty shells (⌘↩)")
                    Button(role: .destructive) { model.requestForget(host: host, names: [snapshot.name]) } label: {
                        Label("Forget", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                    .help("Remove this saved session")
                }
                Label("Not running. Commands are not restored; each pane starts an empty shell in its directory.",
                      systemImage: "info.circle")
                    .foregroundStyle(.secondary)
                ForEach(snapshot.windows, id: \.index) { window in
                    GroupBox {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(window.panes.enumerated()), id: \.offset) { k, pane in
                                HStack {
                                    Text("pane \(k + 1)").monospacedDigit()
                                    if pane.active && window.panes.count > 1 { Text("active").foregroundStyle(.secondary) }
                                    Spacer()
                                    Text(pane.path).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                                        .textSelection(.enabled)
                                }
                                .font(.caption)
                            }
                        }
                        .padding(4)
                    } label: {
                        HStack {
                            Text("window \(window.index)").monospacedDigit()
                            Text(window.name).foregroundStyle(.secondary)
                            if window.active { Text("active").foregroundStyle(.secondary) }
                        }
                        .font(.callout)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(snapshot.name)
        .navigationSubtitle(LocalHost.displayName(host))
    }
}
