import Foundation

public struct TmuxConfFile: Equatable {
    public let path: String
    public let content: String
    public let exists: Bool

    public init(path: String, content: String, exists: Bool) {
        self.path = path; self.content = content; self.exists = exists
    }

    /// Output of `TmuxConfCommands.read`: first line `1 <path>` (exists) or `0 <path>` (missing), then the content.
    public static func parse(_ output: String) -> TmuxConfFile {
        let parts = output.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let head = parts.first.map(String.init) ?? "0 "
        return TmuxConfFile(path: String(head.dropFirst(2)), content: parts.count > 1 ? String(parts[1]) : "",
                            exists: head.hasPrefix("1 "))
    }
}

/// Guards against a config load or save landing on a different host than the one it was started for.
public enum ConfHostGuard {
    /// A finished load may be applied only if it is the latest one and the host picker still shows its host.
    public static func shouldApply(startedFor: String, current: String, loadID: Int, latestID: Int, cancelled: Bool) -> Bool {
        !cancelled && startedFor == current && loadID == latestID
    }

    /// Save & Apply may write only content that was loaded from the selected host.
    public static func canSave(loadedHost: String?, selected: String) -> Bool {
        loadedHost != nil && loadedHost == selected
    }
}

/// Failed `apply` step, by exit code.
public enum ApplyFailure: Int, Equatable {
    case decode = 10, invalidConfig = 11, backup = 12, write = 13, reload = 14

    public init?(exit: Int32) { self.init(rawValue: Int(exit)) }

    public var message: String {
        switch self {
        case .decode: "Could not decode the content on the host (missing base64?)"
        case .invalidConfig: "Invalid config, nothing was written"
        case .backup: "Could not back up the old file, nothing was written"
        case .write: "Could not write the file"
        case .reload: "File saved, but reloading the running tmux failed"
        }
    }
}

public enum TmuxConfCommands {
    /// tmux looks for ~/.tmux.conf first, then $XDG_CONFIG_HOME/tmux/tmux.conf.
    public static var read: String {
        TmuxCommands.pathPrefix
            + #"for f in "$HOME/.tmux.conf" "${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf"; do "#
            + #"if [ -f "$f" ]; then printf '1 %s\n' "$f"; cat "$f"; exit 0; fi; done; "#
            + #"printf '0 %s\n' "$HOME/.tmux.conf""#
    }

    /// Validate (source into a SEPARATE tmux server) → backup → overwrite → (optionally) reload the running server.
    /// Content goes through base64, so no quoting needed. A failed check never touches the real file.
    public static func apply(path: String, content: String, reload: Bool) -> String {
        let b64 = Data(content.utf8).base64EncodedString()
        let p = Shell.quote(path)
        // Check server socket lives in a private temp dir (tmux does not remove its socket on kill-server).
        let c = #"tmux -S "$sd/s""#
        var cmd = TmuxCommands.pathPrefix
            + #"sd=$(mktemp -d "${TMPDIR:-/tmp}/tmux-deck.XXXXXX") || exit 10; tmp="$sd/conf"; "#
            + #"trap 'tmux -S "$sd/s" kill-server 2>/dev/null; rm -rf "$sd"' EXIT; "#
            + "{ printf %s '\(b64)' | base64 -d > \"$tmp\" 2>/dev/null || printf %s '\(b64)' | base64 -D > \"$tmp\"; } || exit 10; "
            + "\(c) -f /dev/null new-session -d -s check || exit 11; "
            + "out=$(\(c) source-file \"$tmp\" 2>&1); rc=$?; \(c) kill-server 2>/dev/null; "
            + #"if [ $rc -ne 0 ]; then printf '%s\n' "$out" >&2; exit 11; fi; "#
            + "if [ -f \(p) ]; then cp -p \(p) \(p).bak-$(date +%Y%m%d-%H%M%S) || exit 12; fi; "
            + "mkdir -p \"$(dirname \(p))\" && cat \"$tmp\" > \(p) || exit 13"
        if reload {
            cmd += "; if tmux list-sessions >/dev/null 2>&1; then tmux source-file \(p) || exit 14; fi"
        }
        return cmd
    }
}
