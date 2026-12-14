import XCTest
@testable import DeckCore

final class PollClassifierTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let earlier = Date(timeIntervalSince1970: 1_999_999_000)
    let s = Session(id: "$1", name: "a", attached: 0, activity: Date(timeIntervalSince1970: 1), created: Date(timeIntervalSince1970: 1), windows: 1, panes: [])

    func classify(_ exit: Int32, _ out: String = "", _ err: String = "", timedOut: Bool = false,
                  previous: HostState = .loading, host: String = LocalHost.id) -> HostState {
        PollClassifier.classify(CommandResult(exit: exit, stdout: out, stderr: err, timedOut: timedOut),
                                host: host, previous: previous, now: now)
    }

    func testSuccessParsesSessions() throws {
        let out = "$1|~|0|~|1|~|1|~|1|~|a\n---TD---\n"
        XCTAssertEqual(classify(0, out), .online([s], at: now))
    }

    func testNoServerOnDevbox() {
        XCTAssertEqual(classify(1, "", "no server running on /private/tmp/tmux-501/default\n"), .online([], at: now))
    }

    func testErrorConnectingOnWSLBox() {
        XCTAssertEqual(classify(1, "", "error connecting to /tmp/tmux-1000/default (No such file or directory)\n"),
                       .online([], at: now))
    }

    func testOtherTmuxFailureIsNotHealthy() {
        XCTAssertEqual(classify(1, "", "server exited unexpectedly\n"),
                       .offline(reason: "server exited unexpectedly", last: [], lastSeen: nil))
    }

    func testNoServerTextWithWrongExitIsNotHealthy() {
        XCTAssertEqual(classify(255, "", "no server running on /x\n"),
                       .offline(reason: "no server running on /x", last: [], lastSeen: nil))
    }

    func testCommandNotFoundOnDocker() {
        XCTAssertEqual(classify(127, "", "bash: line 1: tmux: command not found\n"), .noTmux)
    }

    func testSSHRefusedKeepsLastSessions() {
        let prev = HostState.online([s], at: earlier)
        XCTAssertEqual(classify(255, "", "ssh: connect to host 192.0.2.10 port 22: Connection refused\n", previous: prev),
                       .offline(reason: "ssh: connect to host 192.0.2.10 port 22: Connection refused",
                                last: [s], lastSeen: earlier))
    }

    func testOfflineStaysOfflineWithOriginalLastSeen() {
        let prev = HostState.offline(reason: "x", last: [s], lastSeen: earlier)
        XCTAssertEqual(classify(255, "", "y\n", previous: prev), .offline(reason: "y", last: [s], lastSeen: earlier))
    }

    func testTimeout() {
        XCTAssertEqual(classify(15, "", "", timedOut: true), .offline(reason: "timed out", last: [], lastSeen: nil))
    }

    func testRemoteUnreachableReasonCarriesNextStep() {
        XCTAssertEqual(classify(15, "", "", timedOut: true, host: "devbox"),
                       .offline(reason: "timed out (Check that devbox is reachable with ssh devbox)", last: [], lastSeen: nil))
        XCTAssertEqual(classify(255, "", "ssh: connect to host x port 22: Connection refused\n", host: "devbox"),
                       .offline(reason: "ssh: connect to host x port 22: Connection refused (Check that devbox is reachable with ssh devbox)",
                                last: [], lastSeen: nil))
    }

    func testOtherFailureHasNoHint() {
        XCTAssertEqual(classify(2, "", "boom\n", host: "devbox"), .offline(reason: "boom", last: [], lastSeen: nil))
    }

    func testReasonIsLastNonEmptyStderrLine() {
        XCTAssertEqual(classify(255, "", "warning: x\nPermission denied (publickey).\n\n"),
                       .offline(reason: "Permission denied (publickey).", last: [], lastSeen: nil))
    }

    func testEmptyStderrHasFallbackReason() {
        XCTAssertEqual(classify(255), .offline(reason: "exit 255", last: [], lastSeen: nil))
    }
}

final class BackoffTests: XCTestCase {
    func testVisibleSchedule() {
        XCTAssertEqual([0, 1, 2, 3, 4, 9].map { Backoff.delay(failures: $0, visible: true) }, [3, 3, 6, 12, 30, 30])
    }

    func testHiddenIsAlways30() {
        XCTAssertEqual([0, 2, 9].map { Backoff.delay(failures: $0, visible: false) }, [30, 30, 30])
    }
}
