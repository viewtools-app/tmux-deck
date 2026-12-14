/// Command strings for the REMOTE shell. User data always goes through `Shell.quote`;
/// structure (PATH prefix, formats) is constant.
public enum TmuxCommands {
    /// Non-interactive ssh skips the profile, so /opt/homebrew/bin and ~/bin are not on PATH.
    public static let pathPrefix = "PATH=\"$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/bin:$HOME/.local/bin\"; export PATH; "

    /// tmux escapes control chars in -F output (`\x1f` → `_`, tab → `\t`), so use printable ASCII.
    /// Free-form fields (name, command, path) always go LAST so values containing the separator still parse.
    public static let fieldSeparator = "|~|"
    public static let sectionMarker = "---TD---"
    /// Starts each pane's output in `capture`: `\u{1E}<pane_id>\n`.
    public static let paneMarker: Character = "\u{1E}"

    static func format(_ vars: [String]) -> String {
        Shell.quote(vars.map { "#{\($0)}" }.joined(separator: fieldSeparator))
    }

    public static let sessionFields = ["session_id", "session_attached", "session_activity",
                                       "session_created", "session_windows", "session_name"]
    /// `q:pane_title`: tmux escapes `|` and special chars with `\`, so a program-set title (e.g. Claude Code's
    /// "✳ <current task>") can never produce the separator. Available since tmux 3.4 (tested 3.4 + 3.6a).
    public static let paneFields = ["session_id", "pane_id", "window_index", "pane_index",
                                    "pane_active", "pane_dead", "q:pane_title", "pane_current_command",
                                    "pane_current_path"]

    /// `window_layout` never contains the separator (classic or JSON form); the name goes last.
    public static let windowFields = ["session_id", "window_index", "window_active", "window_layout", "window_activity",
                                     "window_name"]

    public static var poll: String {
        pathPrefix
            + "tmux list-sessions -F \(format(sessionFields))"
            + " && echo \(sectionMarker)"
            + " && tmux list-panes -a -F \(format(paneFields))"
            + " && echo \(sectionMarker)"
            + " && tmux list-windows -a -F \(format(windowFields))"
            + " && echo \(sectionMarker)"
            + " && date +%s"
    }

    public static func capture(paneIDs: [String]) -> String {
        pathPrefix + paneIDs.map { id in
            "printf '\\036%s\\n' \(Shell.quote(id)); tmux capture-pane -p -e -J -S -40 -t \(Shell.quote(id))"
        }.joined(separator: "; ")
    }

    static func target(_ name: String) -> String { Shell.quote("=" + name) }

    public static func attach(_ name: String) -> String {
        pathPrefix + "tmux attach -t \(target(name))"
    }

    public static func rename(old: String, new: String) -> String {
        pathPrefix + "tmux rename-session -t \(target(old)) \(Shell.quote(new))"
    }

    public static func kill(_ name: String) -> String {
        pathPrefix + "tmux kill-session -t \(target(name))"
    }

    public static func newSession(name: String, dir: RemotePath) -> String {
        pathPrefix + "tmux new-session -A -s \(Shell.quote(name)) -c \(dir.shellWord)"
    }

    /// Rebuilds a saved session: windows, panes, layout, cwd, active window/pane; every pane is an empty shell.
    /// The structure steps are one `&&` chain; if any fails, the partial session is killed and the command exits 1
    /// with that step's stderr. Layout and selection are best-effort. POSIX sh only.
    public static func restore(_ s: SessionSnapshot) -> String {
        let session = target(s.name)
        func win(_ i: Int) -> String { Shell.quote("=\(s.name):\(i)") }
        /// k-th pane (0-based) of a window, offset by the new session's pane-base-index.
        func pane(_ i: Int, _ k: Int) -> String { Shell.quote("=\(s.name):\(i).") + "\"$((pb + \(k)))\"" }
        // A deleted directory falls back to $HOME instead of failing the restore.
        func cwd(_ path: String) -> String { "\"$(td_dir \(Shell.quote(path)))\"" }
        guard let first = s.windows.first else { return pathPrefix + "exit 1" }

        // The new session's own indexes: base-index / pane-base-index may differ from when it was saved,
        // and the server may not exist before new-session, so they can't be read earlier.
        var build = ["tmux new-session -d -s \(Shell.quote(s.name)) -n \(Shell.quote(first.name)) -c \(cwd(first.panes[0].path))",
                     // `=NAME:` not `=NAME`: as a pane target, `=NAME` resolves to nothing (empty output, exit 0).
                     "bi=$(tmux display -p -t \(Shell.quote("=\(s.name):")) '#{window_index}')",
                     "pb=$(tmux display -p -t \(Shell.quote("=\(s.name):")) '#{pane_index}')",
                     "{ [ \"$bi\" = \(first.index) ] || tmux move-window -s \(Shell.quote("=\(s.name):")) -t \(win(first.index)); }"]
        for (n, w) in s.windows.enumerated() {
            if n > 0 {
                build.append("tmux new-window -d -t \(win(w.index)) -n \(Shell.quote(w.name)) -c \(cwd(w.panes[0].path))")
            }
            // Split the last pane each time: splitting the (unchanged) active pane would insert in reverse order.
            for (k, p) in w.panes.enumerated().dropFirst() {
                build.append("tmux split-window -d -t \(pane(w.index, k - 1)) -c \(cwd(p.path))")
            }
        }
        var finish: [String] = []
        for w in s.windows {
            if w.panes.count > 1 {
                finish.append("tmux select-layout -t \(win(w.index)) \(Shell.quote(w.layout))")
            }
            if let k = w.panes.firstIndex(where: \.active), w.panes.count > 1 {
                finish.append("tmux select-pane -t \(pane(w.index, k))")
            }
        }
        if let active = s.windows.first(where: \.active) {
            finish.append("tmux select-window -t \(win(active.index))")
        }
        return pathPrefix
            + "td_dir() { if [ -d \"$1\" ]; then printf '%s' \"$1\"; else printf '%s' \"$HOME\"; fi; }; "
            + "{ " + build.joined(separator: " && ") + "; } || { tmux kill-session -t \(session) 2>/dev/null; exit 1; }"
            + finish.map { "; \($0) 2>/dev/null || true" }.joined()
    }

    /// Subdirectories (no files or dot-dirs), one name per line.
    public static func listProjects(dir: RemotePath) -> String {
        pathPrefix + "cd \(dir.shellWord) && for d in */; do printf '%s\\n' \"${d%/}\"; done"
    }
}
