import SwiftUI
import DeckCore

/// A live session row, about 28 pt: status icon, name, host chip, subtitle, compact time. Only the icon and the
/// time sit in a 1 s `TimelineView`; the VoiceOver label is built with the list, so a tick never announces.
struct SessionRow: View {
    @EnvironmentObject var model: AppModel
    let item: SessionList.Row
    let showHost: Bool
    let threshold: TimeInterval
    let offset: TimeInterval
    let multiSelection: Bool
    /// Stale rows carry no selection tag; a tap selects the matching group row instead.
    var onTap: (() -> Void)?
    @AppStorage(EditorLauncher.defaultsKey) private var editorChoice = ""
    @State private var hovering = false

    private var online: Bool { item.status != .offline }
    private var session: Session { item.row.session }

    var body: some View {
        HStack(spacing: 6) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                StatusIcon(status: ActivityStatus.status(session, online: online, now: context.date, offset: offset, threshold: threshold))
            }
            if item.row.hidden { Image(systemName: "lock.fill").font(.caption2) }
            Text(session.name).italic(item.row.hidden).lineLimit(1)
            if showHost { HostChip(host: item.host) }
            if item.stale && onTap == nil { Text("stale").font(.caption2).foregroundStyle(.secondary) }
            Text(item.subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            if session.attached > 0 {
                Image(systemName: "person.fill").font(.caption).help("\(counted(session.attached, "client")) attached")
            }
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(RelativeTime.compact(item.lastActivity, now: context.date))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 28)
        .opacity(online ? 1 : 0.7)
        .overlay(alignment: .trailing) {
            // Overlay, not an HStack child, so hovering never reflows the row.
            if hovering && !multiSelection {
                HStack(spacing: 6) { hoverButtons }
                    .controlSize(.small)
                    .fixedSize()
                    .padding(.leading, 8)
                    .background(.background)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .modifier(OptionalTap(action: onTap))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RowAccessibility.label(
            name: session.name, host: showHost ? LocalHost.displayName(item.host) : nil, status: item.status,
            subtitle: item.subtitle, spokenTime: RelativeTime.spoken(item.lastActivity), stale: item.stale))
        .accessibilityAction(named: "Attach") { if online { model.attach(host: item.host, session: session.name) } }
        .accessibilityAction(named: "Open in editor") { openInEditor() }
    }

    private func can(_ editor: Editor?) -> Set<SessionAction> {
        SessionActions.available(online: online, path: session.currentPath, hasEditor: editor != nil,
                                 killing: model.isKilling(host: item.host, name: session.name), hidden: item.row.hidden)
    }

    private func openInEditor() {
        let editor = EditorLauncher.resolve(choice: editorChoice, installed: EditorLauncher.installed())
        if let editor, can(editor).contains(.openInEditor) {
            model.openInEditor(editor, host: item.host, session: session)
        }
    }

    @ViewBuilder private var hoverButtons: some View {
        let editor = EditorLauncher.resolve(choice: editorChoice, installed: EditorLauncher.installed())
        let can = can(editor)
        Button("Attach") { model.attach(host: item.host, session: session.name) }
            .disabled(!can.contains(.attach))
        Button(EditorLauncher.menuTitle(editor)) { openInEditor() }
            .disabled(!can.contains(.openInEditor))
            .help(EditorLauncher.disabledHelp(editor: editor) ?? "")
    }
}

/// A tap handler only when there is one: a plain `onTapGesture` on every row would compete with `List` selection.
private struct OptionalTap: ViewModifier {
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action { content.onTapGesture(perform: action) } else { content }
    }
}

private struct StatusIcon: View {
    let status: SessionStatus

    var body: some View {
        Group {
            switch status {
            case .busy: Image(systemName: "circle.fill").foregroundStyle(.green)
            case .idle: Image(systemName: "circle.dashed").foregroundStyle(.secondary)
            case .offline: Image(systemName: "circle.slash").foregroundStyle(.tertiary)
            }
        }
        .font(.caption)
        .accessibilityLabel(RowAccessibility.name(status))
    }
}

struct HostChip: View {
    let host: String

    var body: some View {
        Text(LocalHost.displayName(host))
            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(.quaternary, in: Capsule())
    }
}

/// A session that existed before the server stopped; restorable.
struct SavedRow: View {
    @EnvironmentObject var model: AppModel
    let host: String
    let snapshot: SessionSnapshot
    let showHost: Bool

    private var restoring: Bool { model.isRestoring(host: host, name: snapshot.name) }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "clock.arrow.circlepath").font(.caption).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(snapshot.name).lineLimit(1)
                    if showHost { HostChip(host: host) }
                }
                Text("\(counted(snapshot.windows.count, "window")) · saved \(RelativeTime.text(snapshot.savedAt))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button("Restore") { Task { await model.restore(host: host, names: [snapshot.name]) } }
                .disabled(restoring)
            Button("Forget") { model.requestForget(host: host, names: [snapshot.name]) }
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .frame(minHeight: 36)
        .help("Not running. Restore rebuilds its windows and panes with empty shells.")
        .accessibilityElement(children: .contain)
    }
}

/// Section header for saved rows: title plus "Restore All (N)", disabled while any of them is restoring.
struct SavedHeader: View {
    @EnvironmentObject var model: AppModel
    let title: String
    let host: String
    let names: [String]

    var body: some View {
        HStack {
            Text("\(title) \(names.count)")
            Spacer()
            Button("Restore All (\(names.count))") { Task { await model.restore(host: host, names: names) } }
                .buttonStyle(.borderless)
                .disabled(names.contains { model.isRestoring(host: host, name: $0) })
        }
    }
}

/// A saved row's Restore / Forget menu items (context menu and detail "..." menu).
struct SavedMenu: View {
    @EnvironmentObject var model: AppModel
    let host: String
    let names: [String]

    /// Any of these names already has a restore running (L8).
    var restoring: Bool { names.contains { model.isRestoring(host: host, name: $0) } }

    var body: some View {
        Button("Restore") { Task { await model.restore(host: host, names: names) } }
            .disabled(restoring)
        Divider()
        Button("Forget") { model.requestForget(host: host, names: [names[0]]) }
    }
}
