import AppKit
import LocalAuthentication

public protocol Authenticator: AnyObject, Sendable {
    func authenticate(reason: String) async -> Bool
    /// Cancels the pending prompt (dismisses the Touch ID dialog).
    func cancel()
}

/// Touch ID, falling back to the login password (`.deviceOwnerAuthentication`, on purpose).
public final class LocalAuthenticator: Authenticator, @unchecked Sendable {
    private let lock = NSLock()
    private var current: LAContext?

    public init() {}

    public func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        lock.lock(); current = context; lock.unlock()
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }

    public func cancel() {
        lock.lock(); let c = current; current = nil; lock.unlock()
        c?.invalidate()
    }
}

/// Lock for hidden sessions. Each prompt gets a generation number: late results (after re-locking / losing focus) are dropped.
@MainActor
public final class LockGate: ObservableObject {
    @Published public private(set) var unlocked = false

    let authenticator: Authenticator
    var generation = 0
    /// Touch ID dialog is showing. It steals focus from the app, so losing focus now does NOT mean the user left.
    var authenticating = false
    var observer: NSObjectProtocol?

    public init(authenticator: Authenticator = LocalAuthenticator(), notificationCenter: NotificationCenter = .default) {
        self.authenticator = authenticator
        observer = notificationCenter.addObserver(forName: NSApplication.didResignActiveNotification,
                                                  object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.authenticating else { return }
                self.lock()
            }
        }
    }

    /// Returns whether the gate is now unlocked by this prompt (false: failed, cancelled, superseded or already running).
    @discardableResult
    public func unlock() async -> Bool {
        guard !authenticating else { return false }   // double click: don't open two Touch ID dialogs
        generation += 1
        let mine = generation
        authenticating = true
        let ok = await authenticator.authenticate(reason: "show hidden sessions")
        authenticating = false
        guard ok && mine == generation else { return false }
        unlocked = true
        return true
    }

    public func lock() {
        generation += 1
        unlocked = false
        authenticator.cancel()
    }
}
