import Foundation

/// Plain-value summaries shared by the Settings tabs.
public enum SettingsSummary {
    /// Listed hosts include This Mac, even when no SSH hosts are configured.
    public static func hosts(listed: Int, polled: Int, online: Int) -> String {
        let counts = "\(counted(listed, "host")) · \(polled) polled · \(online) online"
        return listed <= 1 ? counts + " · No hosts in ~/.ssh/config" : counts
    }

    /// Poll and online counts include only hosts with a listed row; disabled rows are not online.
    public static func hosts(listed: [String], polled: [String], online: [String]) -> String {
        let listedHosts = Set(listed)
        let polledHosts = listedHosts.intersection(polled)
        return hosts(listed: listedHosts.count, polled: polledHosts.count,
                     online: polledHosts.intersection(online).count)
    }

    public static func general(threshold: TimeInterval) -> String {
        "Busy while output arrived within the last " + BusyThreshold.label(threshold)
    }

    public static func workspaces(count: Int, host: String) -> String {
        count == 0 ? "No workspaces for this host" : "\(counted(count, "workspace")) on \(host)"
    }

    public static func terminalName(choice: String, systemName: String?, apps: [String: String]) -> String {
        (choice == TerminalLauncher.systemChoice ? systemName : apps[choice]) ?? "macOS Default"
    }

    public static func terminal(name: String) -> String {
        "Sessions open in " + name
    }

    public static func editor(name: String?) -> String {
        name.map { "Folders open in " + $0 } ?? "No supported editor found"
    }
}
