import XCTest
@testable import DeckCore

/// Hangs until the test calls `resolve`.
final class FakeAuthenticator: Authenticator, @unchecked Sendable {
    let lock = NSLock()
    var pending: CheckedContinuation<Bool, Never>?
    var cancelCount = 0

    func authenticate(reason: String) async -> Bool {
        await withCheckedContinuation { c in lock.lock(); pending = c; lock.unlock() }
    }

    func cancel() { lock.lock(); cancelCount += 1; lock.unlock() }

    var isPending: Bool { lock.lock(); defer { lock.unlock() }; return pending != nil }

    func resolve(_ ok: Bool) {
        lock.lock(); let c = pending; pending = nil; lock.unlock()
        c?.resume(returning: ok)
    }
}

@MainActor
final class LockGateTests: XCTestCase {
    func waitPending(_ auth: FakeAuthenticator) async {
        for _ in 0..<200 where !auth.isPending { try? await Task.sleep(nanoseconds: 5_000_000) }
    }

    func testStartsLocked() {
        XCTAssertFalse(LockGate(authenticator: FakeAuthenticator(), notificationCenter: NotificationCenter()).unlocked)
    }

    func testSuccessUnlocks() async {
        let auth = FakeAuthenticator()
        let gate = LockGate(authenticator: auth, notificationCenter: NotificationCenter())
        let task = Task { await gate.unlock() }
        await waitPending(auth)
        auth.resolve(true)
        await task.value
        XCTAssertTrue(gate.unlocked)
    }

    func testFailureOrCancelStaysLocked() async {
        let auth = FakeAuthenticator()
        let gate = LockGate(authenticator: auth, notificationCenter: NotificationCenter())
        let task = Task { await gate.unlock() }
        await waitPending(auth)
        auth.resolve(false)
        await task.value
        XCTAssertFalse(gate.unlocked)
    }

    func testUnlockReportsOutcome() async {
        let auth = FakeAuthenticator()
        let gate = LockGate(authenticator: auth, notificationCenter: NotificationCenter())
        let failed = Task { await gate.unlock() }
        await waitPending(auth)
        auth.resolve(false)
        let failedResult = await failed.value
        XCTAssertFalse(failedResult)
        let passed = Task { await gate.unlock() }
        await waitPending(auth)
        auth.resolve(true)
        let passedResult = await passed.value
        XCTAssertTrue(passedResult)
    }

    func testLateSuccessAfterLockStaysLocked() async {
        let auth = FakeAuthenticator()
        let gate = LockGate(authenticator: auth, notificationCenter: NotificationCenter())
        let task = Task { await gate.unlock() }
        await waitPending(auth)
        gate.lock()
        auth.resolve(true)
        await task.value
        XCTAssertFalse(gate.unlocked)
        XCTAssertEqual(auth.cancelCount, 1)
    }

    func testAppDeactivationLocks() async {
        let auth = FakeAuthenticator()
        let center = NotificationCenter()
        let gate = LockGate(authenticator: auth, notificationCenter: center)
        let task = Task { await gate.unlock() }
        await waitPending(auth)
        auth.resolve(true)
        await task.value
        XCTAssertTrue(gate.unlocked)
        center.post(name: NSApplication.didResignActiveNotification, object: nil)
        XCTAssertFalse(gate.unlocked)
    }

    /// Regression: the Touch ID dialog takes focus, the app gets didResignActive, and used to lock and cancel the dialog.
    func testDeactivationCausedByTouchIDDialogDoesNotCancelIt() async {
        let auth = FakeAuthenticator()
        let center = NotificationCenter()
        let gate = LockGate(authenticator: auth, notificationCenter: center)
        let task = Task { await gate.unlock() }
        await waitPending(auth)
        center.post(name: NSApplication.didResignActiveNotification, object: nil)
        XCTAssertEqual(auth.cancelCount, 0)
        auth.resolve(true)
        await task.value
        XCTAssertTrue(gate.unlocked)
    }
}
