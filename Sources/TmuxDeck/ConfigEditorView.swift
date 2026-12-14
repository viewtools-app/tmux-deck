import SwiftUI
import DeckCore

/// Option form (catalog from the host's tmux) and raw file editor, kept in sync both ways.
struct ConfigEditorView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var editor: ConfigEditorModel
    @State private var search = ""
    @State private var onlyChanged = false
    #if DEBUG
    /// `TD_COPY=1` opens Copy To once, `TD_CONFIG_HOST=<host>` picks the host (screenshots).
    @State private var showCopy = ProcessInfo.processInfo.environment["TD_COPY"] != nil
    #else
    @State private var showCopy = false
    #endif
    @State private var confirmReload = false

    init(monitor: HostMonitor) {
        _editor = StateObject(wrappedValue: ConfigEditorModel(monitor: monitor))
    }

    var rows: [OptionRow] {
        OptionRows.make(catalog: editor.catalog, conf: editor.conf, search: search, onlyChanged: onlyChanged)
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                VStack(alignment: .leading) {
                    Text("Tmux Config").font(.title2.bold())
                    let summary = ConfigEditorSummary.host(
                        displayName: LocalHost.displayName(editor.host),
                        path: editor.file?.path, dirty: editor.dirty)
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if editor.file?.exists == false {
                        Text("(doesn't exist, will be created)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Toggle("Only Options Set in File", isOn: $onlyChanged)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 8)
                Divider()
                optionsList
            }
            .frame(minWidth: 360, idealWidth: 440, maxWidth: 440)
            .layoutPriority(1)
            VStack(spacing: 0) {
                VStack(alignment: .leading) {
                    Text(editor.file.map { ($0.path as NSString).lastPathComponent } ?? "tmux.conf")
                        .fontWeight(.semibold)
                    Text(ConfigEditorSummary.file(text: editor.text, dirty: editor.dirty))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 8)
                Divider()
                TextEditor(text: $editor.text)
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled()
                    .accessibilityLabel("tmux.conf text")
                    .padding(8)
                    .frame(maxHeight: .infinity)
            }
            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            if let status = editor.status {
                Text(status.text)
                    .font(.callout)
                    .foregroundStyle(status.isError ? .red : .secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(.bar)
            }
        }
        .navigationTitle("Tmux Config")
        .navigationSubtitle(LocalHost.displayName(editor.host))
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("Host", selection: $editor.host) {
                    if !model.hosts.contains(editor.host) { Text(editor.host.isEmpty ? "No Host" : LocalHost.displayName(editor.host) + " (disabled)").tag(editor.host) }
                    ForEach(model.hosts, id: \.self) { Text(LocalHost.displayName($0)).tag($0) }
                }
                .disabled(editor.dirty)
                .help(editor.dirty ? "Save or reload before switching hosts" : "Host whose tmux config is edited")
            }
            ToolbarItemGroup {
                Button { if editor.dirty { confirmReload = true } else { Task { await editor.load() } } } label: {
                    Label("Reload", systemImage: "arrow.clockwise")
                }
                .labelStyle(.titleAndIcon)
                .disabled(editor.loading || editor.busy)
                .help("Reload from host, discarding unsaved changes")
                Button { showCopy = true } label: { Label("Copy To…", systemImage: "square.on.square") }
                    .labelStyle(.titleAndIcon)
                    .disabled(editor.file == nil || editor.busy || editor.loading)
                Button { Task { await editor.requestSave() } } label: { Label("Save and Apply", systemImage: "checkmark.circle") }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.borderedProminent)
                    .disabled(!editor.dirty || editor.busy || editor.loading || editor.file == nil)
                    .keyboardShortcut("s")
                    .help("Save and Apply: validate on a scratch tmux server, back up, write, and reload (⌘S)")
            }
        }
        .searchable(text: $search, placement: .toolbar, prompt: "Search Options")
        .overlay { if editor.loading || editor.busy { ProgressView().controlSize(.large) } }
        .sheet(isPresented: $showCopy) { CopySheet(editor: editor) }
        .confirmationDialog("Discard Unsaved Changes?", isPresented: $confirmReload) {
            Button("Discard and Reload", role: .destructive) { Task { await editor.load() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Reloading replaces your edits with the file on the host.")
        }
        .background(UnsavedCloseGuard(isDirty: { editor.dirty }))
        .confirmationDialog(
            "Set \(editor.pendingHazard?.option.name ?? "") to \(editor.pendingHazard?.value ?? "")?",
            isPresented: Binding(get: { editor.pendingHazard != nil }, set: { if !$0 { editor.cancelPendingHazard() } })
        ) {
            Button("Set Anyway", role: .destructive) { editor.confirmPendingHazard() }
            Button("Cancel", role: .cancel) { editor.cancelPendingHazard() }
        } message: {
            Text(editor.pendingHazard?.reason ?? "")
        }
        .confirmationDialog(
            "This config kills detached sessions",
            isPresented: Binding(get: { !editor.saveHazards.isEmpty }, set: { if !$0 { editor.saveHazards = [] } })
        ) {
            Button("Save Anyway", role: .destructive) { editor.saveHazards = []; Task { await editor.save() } }
            Button("Cancel", role: .cancel) { editor.saveHazards = [] }
        } message: {
            Text(editor.saveHazards.map { "\($0.name) \($0.value): \($0.reason)" }.joined(separator: "\n\n"))
        }
        // At app launch no host is online yet, so fall back to the first host.
        .onAppear {
            if editor.host.isEmpty {
                #if DEBUG
                if let h = ProcessInfo.processInfo.environment["TD_CONFIG_HOST"] { editor.host = h; return }
                #endif
                editor.host = model.hosts.first { model.monitor.states[$0]?.isOnline == true } ?? model.hosts.first ?? ""
            }
        }
        .onChange(of: model.hosts) {
            editor.host = HostChoice.enabled(current: editor.host, hosts: model.hosts, dirty: editor.dirty)
        }
        // After Save or Discard of a draft that belonged to a now-disabled host, move to an enabled one.
        .onChange(of: editor.dirty) {
            editor.host = HostChoice.enabled(current: editor.host, hosts: model.hosts, dirty: editor.dirty)
        }
        .task(id: editor.host) {
            await editor.load()
            #if DEBUG
            // `TD_CONFIG_EDIT=1`: one small draft edit so shots show the edited state and an enabled Save and Apply.
            if ProcessInfo.processInfo.environment["TD_CONFIG_EDIT"] != nil, !editor.dirty, editor.file != nil {
                editor.text += "set -g status-interval 15\n"
            }
            #endif
        }
        .frame(minWidth: 900, minHeight: 560)
    }

    var optionsList: some View {
        List {
            ForEach(TmuxScope.allCases, id: \.self) { scope in
                let scoped = rows.filter { $0.option.scope == scope && !$0.unknown }
                if !scoped.isEmpty {
                    Section {
                        ForEach(scoped) { OptionRowView(row: $0, editor: editor) }
                    } header: {
                        Text("\(scope.title) (\(scoped.count))").font(.caption)
                    }
                }
            }
            let unknown = rows.filter(\.unknown)
            if !unknown.isEmpty {
                Section {
                    ForEach(unknown) { OptionRowView(row: $0, editor: editor) }
                } header: {
                    Text("Unknown to This Host's tmux (\(unknown.count))").font(.caption)
                }
            }
        }
        .environment(\.defaultMinListRowHeight, 28)
        .textCase(nil)
    }
}

struct OptionRowView: View {
    let row: OptionRow
    @ObservedObject var editor: ConfigEditorModel

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(row.isSet ? Color.accentColor : .clear).frame(width: 6, height: 6)
                .help(row.isSet ? "Set in file" : "tmux default")
                .accessibilityLabel(row.isSet ? "Set in file" : "tmux default")
            Text(row.option.name).font(.system(.body, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
                .help(row.option.name)
                .fontWeight(row.isSet ? .semibold : .regular)
                .foregroundStyle(row.unknown ? .red : .primary)
            if row.isSet, let reason = ConfHazard.reason(name: row.option.name, value: row.value) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).help(reason)
                    .accessibilityLabel("Risky value: \(reason)")
            }
            Spacer()
            control
                .frame(width: 200, alignment: .trailing)
                .opacity(row.isSet ? 1 : 0.6)
            Button { editor.reset(row.option) } label: { Image(systemName: "arrow.uturn.backward") }
                .buttonStyle(.borderless)
                .accessibilityLabel("Reset \(row.option.name) to default")
                .help("Reset to default (removes the line from the file)")
                .opacity(row.isSet ? 1 : 0)
                .disabled(!row.isSet)
        }
    }

    @ViewBuilder var control: some View {
        switch row.option.kind {
        case .flag:
            Toggle(row.option.name, isOn: Binding(get: { row.value == "on" }, set: { editor.set(row.option, to: $0 ? "on" : "off") }))
                .labelsHidden().toggleStyle(.switch).controlSize(.small)
        case .choice(let list):
            Picker(row.option.name, selection: Binding(get: { row.value }, set: { editor.set(row.option, to: $0) })) {
                ForEach(list.contains(row.value) ? list : list + [row.value], id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().fixedSize()
        case .array:
            Text(row.value.isEmpty ? "(empty)" : row.value.replacingOccurrences(of: "\n", with: " · "))
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                .help("Array option: edit in the file editor")
        case .number, .text:
            CommitField(label: row.option.name, value: row.value, numeric: row.option.kind == .number, rejected: editor.rejectedCount) { editor.set(row.option, to: $0) }
        }
    }
}

/// Commits on Enter or focus loss, not on every keystroke.
struct CommitField: View {
    let label: String
    let value: String
    let numeric: Bool
    /// Changes when a committed value was refused; the draft then goes back to `value`.
    let rejected: Int
    let commit: (String) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var invalid: Bool { numeric && Int(draft) == nil }

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            TextField(label, text: $draft)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .multilineTextAlignment(numeric ? .trailing : .leading)
                .foregroundStyle(invalid ? .red : .primary)
                .focused($focused)
                .onAppear { draft = value }
                .onChange(of: value) { if !focused { draft = value } }
                .onChange(of: rejected) { draft = value }
                .onSubmit(save)
                .onChange(of: focused) { if !focused { save() } }
            if invalid { Text("Enter a whole number").font(.caption).foregroundStyle(.red) }
        }
    }

    func save() {
        if draft != value && !invalid { commit(draft) }
    }
}

struct CopySheet: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var editor: ConfigEditorModel
    @Environment(\.dismiss) var dismiss
    @State private var selected: Set<String> = []
    @State private var stage = 0   // 0 pick hosts, 1 review diff, 2 done
    /// The read of the target files; Cancel and dismissing the sheet cancel it.
    @State private var prepareTask: Task<Void, Never>?
    var preparing: Bool { prepareTask != nil }

    var candidates: [String] {
        model.hosts.filter { $0 != editor.host && model.monitor.states[$0]?.isOnline == true }
    }

    var body: some View {
        SheetLayout(title: "Copy Tmux Config",
                    secondary: "From \(LocalHost.displayName(editor.host)) to other online hosts",
                    width: .wide) {
            VStack(alignment: .leading, spacing: 8) {
                if stage == 0 {
                    if candidates.isEmpty { Text("No other hosts are online.").foregroundStyle(.secondary) }
                    ForEach(candidates, id: \.self) { h in
                        Toggle(LocalHost.displayName(h), isOn: Binding(
                            get: { selected.contains(h) },
                            set: { if $0 { selected.insert(h) } else { selected.remove(h) } }))
                    }
                    Text("The current draft, including unsaved changes, will overwrite each target host's file after validation and backup.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    if !editor.conf.hazards().isEmpty {
                        Label("The draft sets \(editor.conf.hazards().map { "\($0.name) \($0.value)" }.joined(separator: ", ")), which kills detached sessions on every target host.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange).font(.callout)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(editor.copyTargets) { t in
                                GroupBox {
                                    if let result = t.result {
                                        Label(result, systemImage: t.failed ? "xmark.octagon.fill" : "checkmark.circle.fill")
                                            .foregroundStyle(t.failed ? .red : .green)
                                            .textSelection(.enabled)
                                    } else if !t.diff.contains(where: { $0.kind != .same }) {
                                        Text("Identical, no changes").foregroundStyle(.secondary)
                                    } else {
                                        DiffView(lines: t.diff)
                                    }
                                } label: {
                                    Text("\(LocalHost.displayName(t.host))  \(t.file.path)").font(.callout.weight(.medium))
                                }
                            }
                        }
                    }
                    .frame(minHeight: 260)
                }
            }
            .padding(.horizontal, 20)
        } actions: {
            if stage == 2 {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .background {
                        Button("") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                            .opacity(0)
                            .accessibilityHidden(true)
                    }
            } else {
                Button("Cancel") { prepareTask?.cancel(); dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(editor.busy && !preparing)
                if stage == 0 {
                    Button("Review Changes") {
                        let hosts = candidates.filter(selected.contains)
                        prepareTask = Task {
                            await editor.prepareCopy(to: hosts)
                            if !Task.isCancelled { stage = 1 }
                            prepareTask = nil
                        }
                    }
                    .disabled(selected.isEmpty || editor.busy)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                } else if stage == 1 {
                    Button("Overwrite \(counted(editor.copyTargets.filter { !$0.failed }.count, "Host"))", role: .destructive) {
                        Task { await editor.performCopy(); stage = 2 }
                    }
                    .disabled(editor.busy || editor.copyTargets.allSatisfy(\.failed))
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .overlay { if editor.busy { ProgressView(editor.copyProgress ?? "") } }
        .interactiveDismissDisabled(editor.busy && !preparing)
        .onDisappear { prepareTask?.cancel() }
    }
}

/// Uses +/- markers, not just color.
struct DiffView: View {
    let lines: [LineDiff.Line]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(prefix(line.kind) + line.text)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(line.kind == .added ? .green : line.kind == .removed ? .red : .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .textSelection(.enabled)
    }

    func prefix(_ kind: LineDiff.Line.Kind) -> String {
        switch kind {
        case .same: "  "
        case .added: "+ "
        case .removed: "- "
        }
    }
}

/// Asks before the window closes (⌘W or close button) while the draft has unsaved edits.
/// Wraps the SwiftUI-owned window delegate and forwards everything else to it.
struct UnsavedCloseGuard: NSViewRepresentable {
    let isDirty: () -> Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async { context.coordinator.attach(to: v.window) }
        return v
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.isDirty = isDirty
        context.coordinator.attach(to: view.window)
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.detach() }

    final class Coordinator: NSObject, NSWindowDelegate {
        var isDirty: () -> Bool = { false }
        private weak var window: NSWindow?
        private weak var original: NSWindowDelegate?

        func attach(to window: NSWindow?) {
            guard let window, window.delegate !== self else { return }
            self.window = window
            original = window.delegate
            window.delegate = self
        }

        func detach() {
            if let window, window.delegate === self { window.delegate = original }
        }

        override func responds(to aSelector: Selector!) -> Bool {
            super.responds(to: aSelector) || (original as AnyObject?)?.responds(to: aSelector) == true
        }

        override func forwardingTarget(for aSelector: Selector!) -> Any? { original }

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            guard isDirty() else { return original?.windowShouldClose?(sender) ?? true }
            let alert = NSAlert()
            alert.messageText = "Discard Unsaved Changes?"
            alert.informativeText = "Your edits to the tmux config have not been saved."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Discard")
            alert.buttons[1].hasDestructiveAction = true
            alert.beginSheetModal(for: sender) { response in
                if response == .alertSecondButtonReturn { sender.close() }   // close() skips windowShouldClose
            }
            return false
        }
    }
}
