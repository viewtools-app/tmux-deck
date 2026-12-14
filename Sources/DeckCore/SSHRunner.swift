import Foundation

public protocol SSHRunning: Sendable {
    func run(host: String, command: String, timeout: TimeInterval) async -> CommandResult
}

/// Uses the system `/usr/bin/ssh` (reusing `~/.ssh/config`, keys, ProxyJump).
/// App-specific ControlPath so it never touches the user's other ssh sessions.
public struct SSHRunner: SSHRunning {
    static let controlPath = "~/.ssh/cm-td-%C"
    static let socketPrefix = "cm-td-"
    static let options = [
        "-o", "ControlMaster=auto", "-o", "ControlPersist=60s", "-o", "ControlPath=\(controlPath)",
        "-o", "BatchMode=yes", "-o", "ConnectTimeout=5",
    ]

    public init() {}

    public static func arguments(host: String, command: String) -> [String] {
        options + ["-T", "--", host, command]
    }

    public func run(host: String, command: String, timeout: TimeInterval) async -> CommandResult {
        let first = await ProcessRunner.run("/usr/bin/ssh", Self.arguments(host: host, command: command), timeout: timeout)
        guard first.exit == 255, Self.isStaleSocketError(first.stderr) else { return first }
        // Dead master socket (e.g. after sleep): remove our own socket and retry once.
        let g = await ProcessRunner.run("/usr/bin/ssh", Self.options + ["-G", "--", host], timeout: 5)
        guard let path = Self.controlPath(fromSSHG: g.stdout),
              Self.isOwnSocketPath(path, home: NSHomeDirectory()) else { return first }
        try? FileManager.default.removeItem(atPath: path)
        return await ProcessRunner.run("/usr/bin/ssh", Self.arguments(host: host, command: command), timeout: timeout)
    }

    static func isStaleSocketError(_ stderr: String) -> Bool {
        stderr.contains("Control socket connect")
    }

    static func controlPath(fromSSHG output: String) -> String? {
        output.split(separator: "\n")
            .first { $0.lowercased().hasPrefix("controlpath ") }
            .map { String($0.dropFirst("controlpath ".count)) }
    }

    /// Only files directly in `~/.ssh/` named `cm-td-*` may be deleted.
    static func isOwnSocketPath(_ path: String, home: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        return !path.contains("..")
            && url.deletingLastPathComponent().path == home + "/.ssh"
            && url.lastPathComponent.hasPrefix(socketPrefix)
    }
}
