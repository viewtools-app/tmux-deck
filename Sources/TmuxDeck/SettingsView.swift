import SwiftUI
import DeckCore

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: HostMonitor
    #if DEBUG
    /// Under `TD_DEMO` the Hosts tab lists the demo hosts, never the real ~/.ssh/config.
    @State private var configHosts = ProcessInfo.processInfo.environment["TD_DEMO"] != nil
        ? ["devbox", "wslbox", "nas"] : SSHConfigReader.hosts()
    /// `TD_SETTINGS=general|hosts|workspace|terminal|editor` starts on that tab (screenshots).
    @State private var tab = ProcessInfo.processInfo.environment["TD_SETTINGS"] ?? "general"
    #else
    @State private var configHosts = SSHConfigReader.hosts()
    @State private var tab = "general"
    #endif

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag("general")

            Form {
                Section {
                    ForEach([LocalHost.id] + configHosts, id: \.self) { host in
                        Toggle(isOn: binding(for: host)) {
                            HostStatusView(host: host, section: model.hosts.contains(host)
                                ? monitor.states[host].map { HostSection(host: host, state: $0) } : nil)
                                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                        }
                    }
                } header: {
                    SettingsHeader(title: "Hosts", summary: SettingsSummary.hosts(
                        listed: [LocalHost.id] + configHosts, polled: model.hosts,
                        online: model.hosts.filter { monitor.states[$0]?.isOnline == true }))
                } footer: {
                    Text("\"This Mac\" runs tmux locally. Other hosts come from ~/.ssh/config and connect via /usr/bin/ssh, sharing its keys and settings.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .formStyle(.grouped)
            .contentMargins(.top, 0, for: .scrollContent)
            .tabItem { Label("Hosts", systemImage: "server.rack") }
            .tag("hosts")

            WorkspaceSettings()
            .tabItem { Label("Workspace", systemImage: "folder") }
                .tag("workspace")

            TerminalSettings()
                .tabItem { Label("Terminal", systemImage: "terminal") }
                .tag("terminal")

            EditorSettings()
                .tabItem { Label("Editor", systemImage: "chevron.left.forwardslash.chevron.right") }
                .tag("editor")
        }
        .frame(width: 600, height: 480)
    }

    /// Keeps ~/.ssh/config order; enabled hosts no longer in the config stay at the end.
    func binding(for host: String) -> Binding<Bool> {
        Binding(
            get: { model.hosts.contains(host) },
            set: { on in
                var enabled = Set(model.hosts)
                if on { enabled.insert(host) } else { enabled.remove(host) }
                let order = [LocalHost.id] + configHosts
                model.hosts = order.filter(enabled.contains) + model.hosts.filter { enabled.contains($0) && !order.contains($0) }
            })
    }
}

private struct SettingsHeader: View {
    let title: String
    let summary: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.bold())
            Text(summary).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textCase(nil)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }
}

/// UI-only wrapper: stable ids keep focus and delete correct (the stored format is unchanged).
struct WorkspaceRow: Identifiable, Equatable {
    let id = UUID()
    var ws: Workspace
}

/// Per-host workspaces (replaces `ws`): name + root directory; each project is a subdirectory.
struct WorkspaceSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var host = ""
    @State private var list: [WorkspaceRow] = []

    var body: some View {
        Form {
            Section {
                Picker("Host", selection: $host) {
                    ForEach(model.hosts, id: \.self) { Text(LocalHost.displayName($0)).tag($0) }
                }
            } header: {
                SettingsHeader(title: "Workspace", summary: SettingsSummary.workspaces(
                    count: list.count, host: LocalHost.displayName(host)))
            }
            Section {
                ForEach($list) { (row: Binding<WorkspaceRow>) in
                    let nameProblem = list.firstIndex { $0.id == row.wrappedValue.id }
                        .flatMap { Workspaces.nameProblem(at: $0, in: list.map(\.ws)) }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            TextField("Name", text: row.ws.name, prompt: Text("Name"))
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                            TextField("Root Directory", text: row.ws.dir, prompt: Text("Root Directory"))
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                            Button(role: .destructive) { list.removeAll { $0.id == row.wrappedValue.id } } label: {
                                Label("Remove Workspace", systemImage: "minus.circle")
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .help("Remove Workspace")
                        }
                        if let problem = nameProblem ?? row.wrappedValue.ws.dirProblem {
                            Text(problem + (nameProblem == problem && problem.hasSuffix("used")
                                        ? ". Nothing is saved until the names differ."
                                        : ". This row is not saved until fixed.")).font(.callout).foregroundStyle(.red)
                        }
                    }
                }
                Button("Add Workspace") { list.append(WorkspaceRow(ws: Workspace(name: Workspaces.newName(existing: list.map(\.ws)), dir: "~/"))) }
            } footer: {
                Text("Sessions are named <workspace>-<project>[-<instance>].")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .onAppear { if host.isEmpty { host = model.hosts.first ?? "" } }
        .onChange(of: host, initial: true) { list = model.workspaces.workspaces(host: host).map { WorkspaceRow(ws: $0) } }
        .onChange(of: list.map(\.ws)) {
            if let rows = Workspaces.toSave(list.map(\.ws)) { model.workspaces.set(rows, host: host) }
        }
    }
}

struct GeneralSettings: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(BusyThreshold.key) private var seconds = BusyThreshold.defaultSeconds
    static let presets: [TimeInterval] = [10, 30, 60, 120, 300, 600, 1800, 3600]

    var body: some View {
        let current = BusyThreshold.clamp(seconds)
        Form {
            Section {
                Picker("Busy While Output Within", selection: Binding(get: { current }, set: { seconds = BusyThreshold.clamp($0) })) {
                    // A stored value outside the presets stays visible instead of selecting nothing.
                    if !Self.presets.contains(current) { Text(BusyThreshold.label(current)).tag(current) }
                    ForEach(Self.presets, id: \.self) { Text(BusyThreshold.label($0)).tag($0) }
                }
            } header: {
                SettingsHeader(title: "General", summary: SettingsSummary.general(threshold: current))
            } footer: {
                Text("A session counts as Busy when it printed output within this time.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Check for Updates", isOn: $model.updateChecksEnabled)
                HStack {
                    Button("Check Now") { model.checkNow() }
                        .disabled(!model.updateChecksEnabled)
                    if let line = model.manualCheckFailed ? UpdateCheck.statusLine(.failed, current: AppModel.currentVersion)
                        : UpdateCheck.statusLine(model.updateState, current: AppModel.currentVersion) {
                        Text(line).font(.callout).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("Off by default. When on, Tmux Deck asks GitHub for the latest release at most once a day. It sends no identifiers and never downloads anything.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .contentMargins(.top, 0, for: .scrollContent)
    }
}

struct TerminalSettings: View {
    @AppStorage(TerminalLauncher.defaultsKey) private var choice = TerminalLauncher.systemChoice
    @State private var apps: [TerminalLauncher.App] = []
    @State private var system: TerminalLauncher.App?

    var body: some View {
        Form {
            Section {
                Picker("Open Sessions In", selection: $choice) {
                    Text("macOS Default (\(system?.name ?? "unknown"))").tag(TerminalLauncher.systemChoice)
                    Divider()
                    ForEach(apps) { Text($0.name).tag($0.bundleID) }
                }
            } header: {
                SettingsHeader(title: "Terminal", summary: SettingsSummary.terminal(
                    name: SettingsSummary.terminalName(choice: choice, systemName: system?.name,
                        apps: Dictionary(apps.map { ($0.bundleID, $0.name) }, uniquingKeysWith: { first, _ in first }))))
            } footer: {
                Text("\"macOS Default\" is the app that opens executables; change it via Finder → Get Info → Open with → Change All. "
                     + "Ghostty opens a new tab; other terminals follow their own settings.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .onAppear {
            apps = TerminalLauncher.installed()
            system = TerminalLauncher.systemDefault()
        }
    }
}

struct EditorSettings: View {
    @AppStorage(EditorLauncher.defaultsKey) private var choice = ""
    @State private var editors: [Editor] = []

    var body: some View {
        Form {
            Section {
                if editors.isEmpty {
                    Text("No supported editor found. Install Zed or VS Code.").foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Picker("Open Folders In", selection: Binding(
                        get: { EditorLauncher.resolve(choice: choice, installed: editors)?.bundleID ?? "" },
                        set: { choice = $0 })) {
                        ForEach(editors) { Text($0.name).tag($0.bundleID) }
                    }
                }
            } header: {
                SettingsHeader(title: "Editor", summary: SettingsSummary.editor(
                    name: EditorLauncher.resolve(choice: choice, installed: editors)?.name))
            } footer: {
                Text("Used by Open in Editor on a session. Remote hosts open over ssh with the host's alias from ~/.ssh/config: "
                     + "Zed connects itself, VS Code needs the Remote-SSH extension. Without a choice the first installed of Zed, Zed Preview and VS Code is used.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .onAppear { editors = EditorLauncher.installed() }
    }
}
