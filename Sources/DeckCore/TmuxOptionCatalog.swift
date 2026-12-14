import Foundation

public enum TmuxScope: String, CaseIterable {
    case server, session, window

    /// Command used when appending a new line to the config.
    public var setCommand: String {
        switch self {
        case .server: "set -s"
        case .session: "set -g"
        case .window: "setw -g"
        }
    }

    public var title: String {
        switch self {
        case .server: "Server"
        case .session: "Session"
        case .window: "Window and pane"
        }
    }
}

public struct TmuxOption: Equatable, Identifiable {
    public enum Kind: Equatable {
        case flag, number, text, array
        case choice([String])
    }

    public let scope: TmuxScope
    public let name: String
    /// Default for that host's tmux version. Arrays: elements joined by newlines.
    public let defaultValue: String
    public let kind: Kind
    public var id: String { name }
}

/// Option catalog read from the host's own tmux (a separate `-f /dev/null` server yields the defaults),
/// since versions differ (3.6a has 159, 3.4 has 136). tmux does not expose types, so they are
/// guessed from the default value, except for the fixed-choice options declared below.
public enum TmuxOptionCatalog {
    /// Temp server socket in its own `mktemp -d` dir: parallel fetches don't collide (previously
    /// "duplicate session: probe"), and the socket can be removed (tmux does NOT remove it on kill-server).
    public static var fetchCommand: String {
        TmuxCommands.pathPrefix
            + #"sd=$(mktemp -d "${TMPDIR:-/tmp}/tmux-deck.XXXXXX") || exit 1; trap 'tmux -S "$sd/s" kill-server 2>/dev/null; rm -rf "$sd"' EXIT; "#
            + #"tmux -S "$sd/s" -f /dev/null new-session -d -s probe || exit $?; "#
            + #"for sc in -s -g -gw; do echo "---TD $sc"; tmux -S "$sd/s" show-options $sc; done"#
    }

    /// From the tmux 3.4-3.6 man page. Used only when the default is in the list (older versions may differ).
    static let choices: [String: [String]] = [
        "set-clipboard": ["on", "external", "off"],
        "extended-keys": ["on", "off", "always"],
        "extended-keys-format": ["csi-u", "xterm"],
        "activity-action": ["any", "none", "current", "other"],
        "bell-action": ["any", "none", "current", "other"],
        "silence-action": ["any", "none", "current", "other"],
        "destroy-unattached": ["off", "on", "keep-last", "keep-group"],
        "detach-on-destroy": ["off", "on", "no-detached", "previous", "next"],
        "status": ["off", "on", "2", "3", "4", "5"],
        "status-justify": ["left", "centre", "right", "absolute-centre"],
        "status-keys": ["vi", "emacs"],
        "status-position": ["top", "bottom"],
        "visual-activity": ["on", "off", "both"],
        "visual-bell": ["on", "off", "both"],
        "visual-silence": ["on", "off", "both"],
        "mode-keys": ["emacs", "vi"],
        "window-size": ["largest", "smallest", "manual", "latest"],
        "pane-border-status": ["off", "top", "bottom"],
        "pane-border-indicators": ["off", "colour", "arrows", "both"],
        "pane-border-lines": ["single", "double", "heavy", "simple", "number"],
        "popup-border-lines": ["single", "rounded", "double", "heavy", "simple", "padded", "none"],
        "menu-border-lines": ["single", "rounded", "double", "heavy", "simple", "padded", "none"],
        "clock-mode-style": ["12", "24"],
        "remain-on-exit": ["on", "off", "failed"],
        "allow-passthrough": ["on", "off", "all"],
        "cursor-style": ["default", "blinking-block", "block", "blinking-underline", "underline",
                         "blinking-bar", "bar"],
    ]

    public static func parse(_ output: String) -> [TmuxOption] {
        var scope: TmuxScope?
        var order: [(TmuxScope, String)] = []
        var values: [String: [String]] = [:]
        var arrays: Set<String> = []
        for raw in output.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(raw)
            if line.hasPrefix("---TD ") {
                switch line.dropFirst(6) {
                case "-s": scope = .server
                case "-g": scope = .session
                case "-gw": scope = .window
                default: scope = nil
                }
                continue
            }
            guard let scope else { continue }
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
            var name = String(parts[0])
            let value = parts.count > 1 ? unquote(String(parts[1])) : nil
            if let bracket = name.firstIndex(of: "[") {
                name = String(name[..<bracket])
                arrays.insert(name)
            } else if value == nil {
                arrays.insert(name)    // empty array: tmux prints just the name
            }
            if values[name] == nil {
                order.append((scope, name))
                values[name] = []
            }
            if let value { values[name]!.append(value) }
        }
        return order.map { scope, name in
            let vals = values[name] ?? []
            if arrays.contains(name) {
                return TmuxOption(scope: scope, name: name, defaultValue: vals.joined(separator: "\n"), kind: .array)
            }
            let value = vals.first ?? ""
            return TmuxOption(scope: scope, name: name, defaultValue: value, kind: kind(name: name, value: value))
        }
    }

    static func kind(name: String, value: String) -> TmuxOption.Kind {
        if let list = choices[name], list.contains(value) { return .choice(list) }
        if value == "on" || value == "off" { return .flag }
        if Int(value) != nil { return .number }
        return .text
    }

    /// Unquotes `show-options` output: `"..."` with `\"` `\\`, or `''` for empty.
    static func unquote(_ s: String) -> String {
        if s == "''" { return "" }
        guard s.count >= 2, s.first == "\"", s.last == "\"" else { return s }
        var out = ""
        var escaping = false
        for c in s.dropFirst().dropLast() {
            if escaping { out.append(c); escaping = false }
            else if c == "\\" { escaping = true }
            else { out.append(c) }
        }
        return out
    }
}
