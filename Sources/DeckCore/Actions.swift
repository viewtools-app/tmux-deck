import Foundation

/// What a kill would take down: attached clients and panes running something other than a shell.
public enum KillWarning {
    public static func lines(_ s: Session) -> [String] {
        var lines: [String] = []
        if s.attached > 0 { lines.append("\(s.attached) client\(s.attached == 1 ? "" : "s") attached") }
        for p in s.panes where !p.label.isShell && !p.dead {
            lines.append("pane \(p.target) running \(p.label.text)")
        }
        return lines
    }
}

public enum CreatePlan: Equatable {
    /// A `ws`-style workspace session on any host: name `<workspace>-<project>[-<instance>]`,
    /// dir `<base>/<project>`, window `main`, pane titles `#S  #{pane_current_path}`. Attaches if it already exists.
    case workspace(base: String, workspace: String, project: String, instance: String, makeDir: Bool)
    case plain(name: String, dir: RemotePath)

    static let titleString = "#S  #{pane_current_path}"

    /// tmux turns `.` and `:` in session names into `_`; do it up front so attach uses the real name.
    static func tmuxName(_ s: String) -> String {
        s.replacingOccurrences(of: ".", with: "_").replacingOccurrences(of: ":", with: "_")
    }

    public var sessionName: String {
        switch self {
        case .workspace(_, let w, let p, let i, _): Self.tmuxName(i.isEmpty ? "\(w)-\(p)" : "\(w)-\(p)-\(i)")
        case .plain(let n, _): n
        }
    }

    var directory: RemotePath? {
        switch self {
        case .workspace(let base, _, let p, _, _): RemotePath(base.hasSuffix("/") ? base + p : base + "/" + p)
        case .plain(_, let d): d
        }
    }

    /// Runs in the background via the runner: creates the session if missing. Exit 3 = missing directory.
    /// The app attaches a terminal only afterwards, so errors show in the app instead of a tab that flashes shut.
    public var prepareCommand: String? {
        guard let dir = directory else { return nil }
        let name = Shell.quote(sessionName), target = Shell.quote("=" + sessionName)
        // set-option takes a pane/window target: `=name` is misread ("no such session", measured on 3.4 + 3.6a),
        // so use `=name:` to make it a session.
        let optionTarget = Shell.quote("=" + sessionName + ":")
        var cmd = TmuxCommands.pathPrefix
        var create = "tmux new-session -d -s \(name) -c \(dir.shellWord)"
        var titles = ""
        if case .workspace(_, _, _, _, let makeDir) = self {
            if makeDir { cmd += "mkdir -p \(dir.shellWord) && " }
            create = "tmux new-session -d -s \(name) -n main -c \(dir.shellWord)"
            titles = "; tmux set-option -t \(optionTarget) set-titles on"
                + "; tmux set-option -t \(optionTarget) set-titles-string \(Shell.quote(Self.titleString))"
        }
        cmd += "if tmux has-session -t \(target) 2>/dev/null; then :; else "
            + "[ -d \(dir.shellWord) ] || { printf 'No such directory: %s\\n' \(dir.shellWord) >&2; exit 3; }; "
            + create + " || exit $?; fi" + titles
        return cmd
    }

    public static func validatePlain(name: String, dir: String, existing: [String]) -> String? {
        if let problem = SessionName.validate(name, existing: existing) { return problem.message }
        if RemotePath(dir) == nil { return "Directory must be an absolute path or start with ~/" }
        return nil
    }

    public static func validateWorkspace(base: String, project: String, instance: String) -> String? {
        if project.isEmpty { return "Choose or enter a project" }
        if RemotePath(base) == nil { return "Workspace directory must be an absolute path or start with ~/" }
        if project.contains("/") { return "Project name cannot contain /" }
        for part in [project, instance] where !part.isEmpty {
            if let problem = SessionName.validate(tmuxName(part), existing: []) { return problem.message }
        }
        return nil
    }
}

public struct Workspace: Codable, Equatable, Hashable {
    public var name: String
    public var dir: String
    public init(name: String, dir: String) { self.name = name; self.dir = dir }

    public var nameProblem: String? { name.isEmpty ? "Name is required" : nil }
    public var dirProblem: String? { RemotePath(dir) == nil ? "Use an absolute path or ~/" : nil }
    public var isValid: Bool { nameProblem == nil && dirProblem == nil }
}

/// Per-host workspaces, edited in Settings.
public enum Workspaces {
    public static let defaults = [Workspace(name: "work", dir: "~/Projects")]

    /// Rows that can be persisted; invalid rows are skipped (the UI flags them) so they never block other edits.
    public static func savable(_ list: [Workspace]) -> [Workspace] {
        list.indices.filter { list[$0].isValid && nameProblem(at: $0, in: list) == nil }.map { list[$0] }
    }

    /// What Settings should persist after an edit, or nil while two rows share a name: the Create picker keys on
    /// names, and saving would drop one row the user may not have touched, so the last saved list stays.
    public static func toSave(_ list: [Workspace]) -> [Workspace]? {
        let names = list.map(\.name).filter { !$0.isEmpty }
        return Set(names).count == names.count ? savable(list) : nil
    }

    /// Names must be unique per host (the Create picker keys on them); every row sharing a name is flagged.
    public static func nameProblem(at index: Int, in list: [Workspace]) -> String? {
        if let problem = list[index].nameProblem { return problem }
        return list.indices.contains { $0 != index && list[$0].name == list[index].name } ? "Name is already used" : nil
    }

    /// Default name for "Add Workspace": "new", then "new-2", "new-3", ...
    public static func newName(existing: [Workspace]) -> String {
        let taken = Set(existing.map(\.name))
        if !taken.contains("new") { return "new" }
        var n = 2
        while taken.contains("new-\(n)") { n += 1 }
        return "new-\(n)"
    }
}

public final class WorkspaceStore {
    let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func key(_ host: String) -> String { "workspaces.\(host)" }

    public func workspaces(host: String) -> [Workspace] {
        guard let data = defaults.data(forKey: key(host)),
              let list = try? JSONDecoder().decode([Workspace].self, from: data) else { return Workspaces.defaults }
        return list
    }

    public func set(_ list: [Workspace], host: String) {
        defaults.set(try? JSONEncoder().encode(list), forKey: key(host))
    }
}
