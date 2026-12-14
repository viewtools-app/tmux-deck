import AppKit
import Carbon

/// Opens a Ghostty tab running one command via AppleScript (Ghostty >= 1.3 ships `Ghostty.sdef`).
///
/// Measured on Ghostty 1.3.1: the surface configuration's `command` runs through a shell but wrapped as
/// `exec -l <command>`, so only the FIRST command runs and anything after `;` is dropped. Pass a single
/// command (e.g. `SSHCommand.interactive`). `>` and POSIX quoting work.
///
/// The script is a constant; the command goes in as a handler PARAMETER, never spliced into AppleScript source.
public enum LaunchError: Error, Equatable {
    case notInstalled
    case automationDenied
    case notRunning(String)
    case script(String)
    case noTerminal
    case openFailed(String)
}

public enum GhosttyLauncher {
    public static let bundleID = "com.mitchellh.ghostty"

    static let source = """
    on opentab(cmd)
        tell application id "com.mitchellh.ghostty"
            activate
            set cfg to new surface configuration
            set command of cfg to cmd
            if (count of windows) > 0 then
                new tab in front window with configuration cfg
            else
                new window with configuration cfg
            end if
        end tell
    end opentab
    """

    static func event(command: String) -> NSAppleEventDescriptor {
        let params = NSAppleEventDescriptor.list()
        params.insert(NSAppleEventDescriptor(string: command), at: 1)
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kASAppleScriptSuite),
                                           eventID: AEEventID(kASSubroutineEvent),
                                           targetDescriptor: .currentProcess(),
                                           returnID: AEReturnID(kAutoGenerateReturnID),
                                           transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(NSAppleEventDescriptor(string: "opentab"), forKeyword: AEKeyword(keyASSubroutineName))
        event.setParam(params, forKeyword: keyDirectObject)
        return event
    }

    static func error(fromAppleScriptNumber number: Int, message: String) -> LaunchError {
        switch number {
        case -1743: .automationDenied          // errAEEventNotPermitted: Automation permission denied
        case -600, -609: .notRunning(message)  // app not running / connection lost
        default: .script(message)
        }
    }

    public static func open(command: String) throws {
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil else {
            throw LaunchError.notInstalled
        }
        guard let script = NSAppleScript(source: source) else { throw LaunchError.script("could not build script") }
        var info: NSDictionary?
        script.executeAppleEvent(event(command: command), error: &info)
        if let info {
            let number = info[NSAppleScript.errorNumber] as? Int ?? 0
            let message = info[NSAppleScript.errorMessage] as? String ?? "AppleScript error \(number)"
            throw error(fromAppleScriptNumber: number, message: message)
        }
    }

    /// One serial queue for all AppleScript work; each call builds its own NSAppleScript (never shared).
    private static let scriptQueue = DispatchQueue(label: "tmux-deck.applescript")

    static func onScriptQueue<T>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { cont in
            scriptQueue.async { cont.resume(with: Result { try work() }) }
        }
    }

    /// Same as `open`, but the blocking AppleEvent (permission prompt, Ghostty launching) stays off the main thread.
    public static func openAsync(command: String) async throws {
        try await onScriptQueue { try open(command: command) }
    }

    public static let automationSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!
}
