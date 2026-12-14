import Foundation

/// "This Mac": runs the same tmux commands as remote hosts, but via local `/bin/sh -c` instead of ssh.
public enum LocalHost {
    /// The `@` keeps it from colliding with an alias in ~/.ssh/config.
    public static let id = "@local"

    public static func displayName(_ host: String) -> String {
        host == id ? "This Mac" : host
    }
}

public struct LocalRunner: SSHRunning {
    let path: String?

    /// `path`: PATH override (tests only). By default inherits the app's environment; `TmuxCommands.pathPrefix`
    /// already adds /opt/homebrew/bin since an app launched from Finder gets a minimal PATH.
    public init(path: String? = nil) { self.path = path }

    public func run(host: String, command: String, timeout: TimeInterval) async -> CommandResult {
        var env: [String: String]?
        if let path {
            env = ProcessInfo.processInfo.environment
            env?["PATH"] = path
        }
        return await ProcessRunner.run("/bin/sh", ["-c", command], timeout: timeout, environment: env)
    }
}

public struct HostRouter: SSHRunning {
    let ssh: SSHRunning
    let local: SSHRunning

    public init(ssh: SSHRunning = SSHRunner(), local: SSHRunning = LocalRunner()) {
        self.ssh = ssh
        self.local = local
    }

    public func run(host: String, command: String, timeout: TimeInterval) async -> CommandResult {
        await (host == LocalHost.id ? local : ssh).run(host: host, command: command, timeout: timeout)
    }
}

public enum HostCommand {
    /// Terminal command. Always a SINGLE command: Ghostty wraps it in `exec -l <command>`, dropping anything after `;`.
    public static func interactive(host: String, remote: String) -> String {
        host == LocalHost.id ? "/bin/sh -c " + Shell.quote(remote) : SSHCommand.interactive(host: host, remote: remote)
    }
}
