import AppKit

public enum Editor: String, CaseIterable, Identifiable {
    case zed, zedPreview, vscode

    public var id: String { bundleID }
    public var bundleID: String {
        switch self {
        case .zed: "dev.zed.Zed"
        case .zedPreview: "dev.zed.Zed-Preview"
        case .vscode: "com.microsoft.VSCode"
        }
    }
    /// Short name for menus.
    public var name: String {
        switch self {
        case .zed: "Zed"
        case .zedPreview: "Zed Preview"
        case .vscode: "VS Code"
        }
    }
    var appName: String { self == .vscode ? "Visual Studio Code" : name }
}

public enum EditorLaunchError: Error, Equatable {
    case notInstalled
    case openFailed(String)
}

/// Opens a session's directory in an editor. This Mac: the folder itself. Remote hosts: the editor's own ssh URL
/// (VS Code Remote-SSH, Zed `zed://ssh`), with the host being the same ssh alias the app polls. The URL is always
/// opened with the chosen app, because Zed and Zed Preview both register `zed://`.
public enum EditorLauncher {
    static let noFolder = "no known folder"
    public static let defaultsKey = "editorApp"

    /// What the editor is asked to open; nil unless `path` is absolute.
    public static func url(editor: Editor, host: String, path: String) -> URL? {
        guard path.hasPrefix("/") else { return nil }
        if host == LocalHost.id { return URL(fileURLWithPath: path, isDirectory: true) }
        // The host is encoded strictly: VS Code's `+` and the URL authority both need it.
        guard let h = host.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._@"))),
              let p = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        switch editor {
        case .vscode: return URL(string: "vscode://vscode-remote/ssh-remote+\(h)\(p)")
        case .zed, .zedPreview: return URL(string: "zed://ssh/\(h)\(p)")
        }
    }

    static func appURL(_ editor: Editor) -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: editor.bundleID) }

    public static func installed() -> [Editor] { Editor.allCases.filter { appURL($0) != nil } }

    /// The chosen editor when installed, else the first installed in Zed, Zed Preview, VS Code order.
    public static func resolve(choice: String?, installed: [Editor]) -> Editor? {
        installed.first { $0.bundleID == choice } ?? Editor.allCases.first { installed.contains($0) }
    }

    /// Editor for the stored choice (`defaultsKey`); nil when none is installed.
    public static func current() -> Editor? {
        resolve(choice: UserDefaults.standard.string(forKey: defaultsKey), installed: installed())
    }

    public static func menuTitle(_ editor: Editor?) -> String { "Open in \(editor?.name ?? "Editor")" }

    /// Tooltip for the disabled item when no editor is installed.
    public static func disabledHelp(editor: Editor?) -> String? {
        editor == nil ? "Install Zed or VS Code, or pick an editor in Settings" : nil
    }

    /// Shared by the row menu and the menu bar command.
    public static func canOpen(online: Bool, path: String, editor: Editor?) -> Bool { online && !path.isEmpty && editor != nil }

    @MainActor
    public static func open(editor: Editor, host: String, path: String) async throws {
        guard let app = appURL(editor) else { throw EditorLaunchError.notInstalled }
        guard let url = url(editor: editor, host: host, path: path) else { throw EditorLaunchError.openFailed(Self.noFolder) }
        do {
            _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        } catch {
            throw EditorLaunchError.openFailed(error.localizedDescription)
        }
    }

    /// "Failed to open <session> in <editor> on <host>: <reason>" plus a next step on its own line. Only a missing app
    /// is called "not installed"; any other error keeps its own text.
    public static func failureMessage(editor: Editor, host: String, session: String, path: String = "", error: EditorLaunchError) -> String {
        let name = LocalHost.displayName(host)
        let reason: String
        let hint: String?
        switch error {
        case .notInstalled:
            reason = "\(editor.appName) is not installed"
            hint = "Install it, then try again"
        case .openFailed(let text):
            reason = text
            if text == Self.noFolder { hint = nil }
            else if host == LocalHost.id { hint = "Check that \(path) still exists." }
            else if editor == .vscode { hint = "Check that the Remote-SSH extension is installed and that \(name) is reachable with ssh \(name)" }
            else { hint = "Check that \(name) is reachable with ssh \(name)" }
        }
        let base = "Failed to open \(session) in \(editor.name) on \(name): \(reason)"
        return hint.map { base + "\n" + $0 } ?? base
    }
}
