import SwiftUI
import DeckCore

struct RenameSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    let target: SessionTarget
    @State private var name: String

    init(target: SessionTarget) {
        self.target = target
        _name = State(initialValue: target.session.name)
    }

    var problem: String? {
        name == target.session.name
            ? nil
            : SessionName.validate(name, existing: model.otherNames(host: target.host, except: target.session.name))?.message
    }

    var body: some View {
        SheetLayout(title: "Rename Session",
                    secondary: "\(LocalHost.displayName(target.host)) · \(target.session.name)",
                    width: .small) {
            Form {
                TextField("New Name", text: $name, prompt: Text(target.session.name))
                    .textFieldStyle(.roundedBorder)
                if let problem { Text(problem).foregroundStyle(.red).font(.callout) }
            }
            .formStyle(.grouped)
            .contentMargins(.top, 0, for: .scrollContent)
        } actions: {
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Rename") {
                let newName = name
                dismiss()
                Task { await model.rename(target, to: newName) }
            }
            .disabled(problem != nil || name == target.session.name)
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
        }
    }
}

struct CreateSheet: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: HostMonitor
    @Environment(\.dismiss) var dismiss

    enum Mode: String, CaseIterable { case workspace = "Workspace", free = "Custom" }
    static let newProject = "\u{0}new"

    @State private var host = ""
    @State private var mode = Mode.workspace
    @State private var workspaceName = ""
    @State private var projects: [String] = []
    @State private var loadingProjects = false
    @State private var projectsError: String?
    @State private var project = ""
    @State private var newProjectName = ""
    @State private var instance = ""
    @State private var name = ""
    @State private var dir = "~"
    /// A text field was typed in; until then an input problem is a hint, not a red error (L6).
    @State private var edited = false

    var onlineHosts: [String] { model.hosts.filter { monitor.states[$0]?.isOnline == true } }
    var workspaces: [Workspace] { model.workspaces.workspaces(host: host) }
    var workspace: Workspace? { workspaces.first { $0.name == workspaceName } ?? workspaces.first }
    var isNewProject: Bool { project == Self.newProject }
    var projectName: String { isNewProject ? newProjectName.trimmingCharacters(in: .whitespaces) : project }

    var plan: CreatePlan? {
        switch mode {
        case .workspace:
            guard let workspace else { return nil }
            return .workspace(base: workspace.dir, workspace: workspace.name, project: projectName,
                              instance: instance, makeDir: isNewProject)
        case .free:
            return RemotePath(dir).map { .plain(name: name, dir: $0) }
        }
    }

    var problem: String? {
        if host.isEmpty { return "No hosts are online" }
        if !onlineHosts.contains(host) { return "\(LocalHost.displayName(host)) is offline" }
        switch mode {
        case .workspace:
            guard let workspace else { return "No workspaces for this host. Add one in Settings (⌘,)" }
            return CreatePlan.validateWorkspace(base: workspace.dir, project: projectName, instance: instance)
        case .free:
            return CreatePlan.validatePlain(name: name, dir: dir, existing: model.otherNames(host: host))
        }
    }

    /// Nothing the user typed is wrong: no host online, no workspace, projects still loading. Always `.secondary`.
    var problemIsState: Bool { host.isEmpty || !onlineHosts.contains(host) || (mode == .workspace && (workspace == nil || loadingProjects)) }

    var missingHostLabel: String { host.isEmpty ? "No Host Online" : LocalHost.displayName(host) + " (offline)" }

    var typedText: [String] { [name, dir, newProjectName, instance] }
    var problemColor: Color { problemIsState || !edited ? .secondary : .red }

    var body: some View {
        SheetLayout(title: "New Session",
                    secondary: "Starts a tmux session and opens it in your terminal",
                    width: .wide) {
            Form {
                Picker("Host", selection: $host) {
                    if !onlineHosts.contains(host) { Text(missingHostLabel).tag(host) }
                    ForEach(onlineHosts, id: \.self) { Text(LocalHost.displayName($0)).tag($0) }
                }
                Picker("Type", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                switch mode {
                case .workspace:
                    Picker("Workspace", selection: $workspaceName) {
                        if !workspaces.contains(where: { $0.name == workspaceName }) { Text("None").tag(workspaceName) }
                        ForEach(workspaces, id: \.name) { Text($0.name) + Text(" " + $0.dir).foregroundStyle(.secondary) }
                    }
                    Picker("Project", selection: $project) {
                        if !projects.contains(project) && !isNewProject { Text(loadingProjects ? "Loading…" : "None").tag(project) }
                        ForEach(projects, id: \.self) { Text($0).tag($0) }
                        Divider()
                        Text("New Project…").tag(Self.newProject)
                    }
                    if let projectsError {
                        Text(projectsError).foregroundStyle(.secondary).font(.callout)
                    }
                    if isNewProject {
                        TextField("New Project Name", text: $newProjectName, prompt: Text("Creates a directory"))
                            .textFieldStyle(.roundedBorder)
                    }
                    TextField("Instance", text: $instance, prompt: Text("Optional"))
                        .textFieldStyle(.roundedBorder)
                case .free:
                    TextField("Name", text: $name, prompt: Text("Session name"))
                        .textFieldStyle(.roundedBorder)
                    TextField("Directory", text: $dir, prompt: Text("~/Projects/app"))
                        .textFieldStyle(.roundedBorder)
                }
                if let problem {
                    Text(problem).foregroundStyle(problemColor).font(.callout)
                } else if let plan {
                    Text("Opens \(plan.sessionName) on \(LocalHost.displayName(host)), creating it if needed")
                        .foregroundStyle(.secondary).font(.callout)
                }
            }
            .formStyle(.grouped)
            .contentMargins(.top, 0, for: .scrollContent)
        } actions: {
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Create and Open") {
                if let plan { model.create(host: host, plan: plan) }
                dismiss()
            }
            .disabled(problem != nil)
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
        }
        .onAppear { host = HostChoice.online(current: host, enabled: model.hosts, online: onlineHosts) }
        .onChange(of: onlineHosts) { host = HostChoice.online(current: host, enabled: model.hosts, online: onlineHosts) }
        .onChange(of: typedText) { edited = true }
        .onChange(of: host) { workspaceName = workspaces.first?.name ?? "" }
        .task(id: mode == .workspace ? host + "\u{0}" + (workspace?.dir ?? "") : "") {
            projectsError = nil
            guard mode == .workspace, let base = workspace?.dir, let path = RemotePath(base) else { return }
            loadingProjects = true
            let listing = await monitor.listProjects(host: host, dir: path)
            projects = listing.projects
            projectsError = listing.error.map { "Couldn't list projects in \(base): \($0)" }
            loadingProjects = false
            if !projects.contains(project) && !isNewProject { project = projects.first ?? Self.newProject }
        }
    }
}
