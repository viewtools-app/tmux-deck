import Foundation

public struct Session: Equatable, Identifiable {
    public let id: String          // "$9", stable across renames
    public let name: String
    public let attached: Int
    public let activity: Date
    public let created: Date
    public let windows: Int
    public var panes: [Pane]
    /// Sorted by index. Empty for output without the windows section.
    public var windowList: [Window] = []
    /// Newest `window_activity` of its windows (host clock); nil without the windows section.
    public var windowActivity: Date? = nil

    /// Active pane of the active window, else that window's first pane, else the first pane.
    public var activePane: Pane? {
        let window = windowList.first(where: \.active)?.index ?? panes.first?.window
        let inWindow = panes.filter { $0.window == window }
        return inWindow.first(where: \.active) ?? inWindow.first ?? panes.first
    }

    /// Current directory of the active pane in the active window; "" when unknown.
    public var currentPath: String { activePane?.path ?? "" }
}

public struct Window: Equatable {
    public let index: Int
    public let name: String
    /// Opaque: classic (`b25d,80x24,...`) before tmux 3.8, JSON from 3.8 (which accepts both in `select-layout`).
    public let layout: String
    public let active: Bool
}

public struct Pane: Equatable, Identifiable {
    public let id: String          // "%9"
    public let sessionID: String
    public let window: Int
    public let index: Int
    public let active: Bool
    public let dead: Bool
    public let command: String
    public let path: String
    /// Title set by the program (OSC 0/2), e.g. "✳ Claude Code". tmux defaults it to the hostname.
    public var title = ""

    public var target: String { "\(window).\(index)" }
    public var label: PaneLabel { PaneLabel(command) }
}

/// Display label only, not a state: just a friendlier name.
public enum PaneLabel: Equatable {
    case idleShell(String)
    case claude(String?)
    case command(String)

    static let shells: Set<String> = ["zsh", "bash", "sh", "fish", "dash", "ksh"]

    public init(_ raw: String) {
        let cmd = raw.hasPrefix("-") ? String(raw.dropFirst()) : raw   // login shell: "-zsh"
        if Self.shells.contains(cmd) {
            self = .idleShell(cmd)
        } else if cmd == "claude" {
            self = .claude(nil)
        } else if cmd.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil {
            self = .claude(cmd)    // Claude Code names its process after its version
        } else {
            self = .command(cmd)
        }
    }

    public var text: String {
        switch self {
        case .idleShell: "idle shell"
        case .claude(let v): v.map { "claude \($0)" } ?? "claude"
        case .command(let c): c
        }
    }

    public var isShell: Bool { if case .idleShell = self { true } else { false } }
}
