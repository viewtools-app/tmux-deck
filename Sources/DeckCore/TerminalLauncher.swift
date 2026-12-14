import AppKit
import UniformTypeIdentifiers

/// Opens an ssh command in the chosen terminal.
///
/// macOS has no "default terminal" setting; "macOS Default" means the app that opens executables
/// (`public.unix-executable`, changed via Finder → Get Info → Open with → Change All). The apps that can
/// open this type are the terminal list.
///
/// - Ghostty: AppleScript, opens a TAB (Ghostty 1.3.1 cannot run an executable via `open`, tested).
/// - Terminal and others: write a self-deleting temp script and open it with that app. No Automation permission needed.
public enum TerminalLauncher {
    public static let systemChoice = "system"
    public static let defaultsKey = "terminalApp"

    public struct App: Equatable, Identifiable {
        public let bundleID: String
        public let name: String
        public let url: URL
        public var id: String { bundleID }
    }

    public static func resolve(choice: String, systemDefault: String?, installed: [String]) -> String? {
        if choice != systemChoice, installed.contains(choice) { return choice }
        return systemDefault ?? installed.first
    }

    /// Tooltip for the Attach button: names the terminal that Open Sessions In resolves to.
    public static func attachHelp(choice: String, systemDefault: App?, installed: [App]) -> String {
        let id = resolve(choice: choice, systemDefault: systemDefault?.bundleID, installed: installed.map(\.bundleID))
        let name = installed.first { $0.bundleID == id }?.name ?? (systemDefault?.bundleID == id ? systemDefault?.name : nil)
        return "Attach in \(name ?? "your terminal") (⌘↩)"
    }

    static func app(at url: URL) -> App? {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        return App(bundleID: id, name: name, url: url)
    }

    public static func installed() -> [App] {
        var seen = Set<String>()
        return NSWorkspace.shared.urlsForApplications(toOpen: .unixExecutable).compactMap(app(at:))
            .filter { seen.insert($0.bundleID).inserted }
    }

    public static func systemDefault() -> App? {
        NSWorkspace.shared.urlForApplication(toOpen: .unixExecutable).flatMap(app(at:))
    }

    /// Temp script in a private (700) dir: deletes itself then `exec`s the command, leaving nothing behind.
    static func writeScript(command: String, in dir: URL) throws -> URL {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        let url = dir.appendingPathComponent("attach-\(UUID().uuidString)")
        try "#!/bin/sh\nrm -f -- \"$0\"\nexec \(command)\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        return url
    }

    static var scriptDir: URL { FileManager.default.temporaryDirectory.appendingPathComponent("tmux-deck") }

    /// Not main-actor: the installed-apps scan and the AppleScript send both stay off the main thread.
    public static func open(command: String, choice: String) async throws {
        let apps = installed()
        guard let id = resolve(choice: choice, systemDefault: systemDefault()?.bundleID, installed: apps.map(\.bundleID)),
              let app = apps.first(where: { $0.bundleID == id }) else { throw LaunchError.noTerminal }
        if id == GhosttyLauncher.bundleID {
            try await GhosttyLauncher.openAsync(command: command)
            return
        }
        let script = try writeScript(command: command, in: scriptDir)
        do {
            _ = try await NSWorkspace.shared.open([script], withApplicationAt: app.url,
                                                  configuration: NSWorkspace.OpenConfiguration())
        } catch {
            try? FileManager.default.removeItem(at: script)
            throw LaunchError.openFailed(error.localizedDescription)
        }
    }
}
