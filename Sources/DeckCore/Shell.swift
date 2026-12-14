import Foundation

/// POSIX sh quoting: wrap in single quotes, `'` becomes `'\''`. Always yields exactly one shell word.
public enum Shell {
    public static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// Directory on a remote host. Accepts only absolute paths or `~` / `~/...`
/// (`~` is not expanded inside single quotes, so `"$HOME"` stays outside them).
public struct RemotePath: Equatable {
    public let raw: String
    public let shellWord: String

    public init?(_ input: String) {
        raw = input
        if input == "~" {
            shellWord = "\"$HOME\""
        } else if input.hasPrefix("~/") {
            shellWord = "\"$HOME\"/" + Shell.quote(String(input.dropFirst(2)))
        } else if input.hasPrefix("/") {
            shellWord = Shell.quote(input)
        } else {
            return nil
        }
    }
}

/// ssh command for the LOCAL shell (run by Ghostty). The remote string is quoted once as a whole;
/// ssh hands it verbatim to the remote shell.
public enum SSHCommand {
    public static func interactive(host: String, remote: String) -> String {
        "ssh -t -- \(Shell.quote(host)) \(Shell.quote(remote))"
    }
}
