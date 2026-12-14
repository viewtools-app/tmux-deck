import Foundation

/// Which host a picker should show after the host list changes.
public enum HostChoice {
    /// New Session: keep the current host while it is still enabled, even if one poll marked it offline (a flap must
    /// not move the sheet); re-pick the first online host only when it is empty or no longer enabled ("" when none).
    public static func online(current: String, enabled: [String], online: [String]) -> String {
        !current.isEmpty && enabled.contains(current) ? current : (online.first ?? "")
    }

    /// Tmux Config: move to the first enabled host when the current one was disabled, but never while the draft
    /// has unsaved edits (the loaded file still belongs to the old host).
    public static func enabled(current: String, hosts: [String], dirty: Bool) -> String {
        guard !dirty, !hosts.isEmpty, !hosts.contains(current) else { return current }
        return hosts[0]
    }
}
