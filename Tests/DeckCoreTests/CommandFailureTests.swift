import XCTest
@testable import DeckCore

final class CommandFailureTests: XCTestCase {
    func result(_ exit: Int32, _ err: String = "", timedOut: Bool = false) -> CommandResult {
        CommandResult(exit: exit, stdout: "", stderr: err, timedOut: timedOut)
    }

    func testDetailTrimsStderr() {
        XCTAssertEqual(CommandFailure.detail(result(1, "  boom\n\n")), "boom")
    }

    func testDetailFallsBackToExitCode() {
        XCTAssertEqual(CommandFailure.detail(result(2, " \n")), "exit 2")
    }

    func testDetailNamesATimeout() {
        XCTAssertEqual(CommandFailure.detail(result(-1, "", timedOut: true)), "timed out")
    }

    func testRemoteConnectionFailureSuggestsSSH() {
        XCTAssertEqual(CommandFailure.hint(host: "devbox", result(255, "x")), "Check that devbox is reachable with ssh devbox")
        XCTAssertEqual(CommandFailure.hint(host: "devbox", result(-1, "", timedOut: true)),
                       "Check that devbox is reachable with ssh devbox")
    }

    func testMissingTmuxSuggestsInstall() {
        XCTAssertEqual(CommandFailure.hint(host: "devbox", result(127)), "Install tmux on devbox")
        XCTAssertEqual(CommandFailure.hint(host: LocalHost.id, result(127)), "Install tmux, for example with brew install tmux")
    }

    func testNoHintForOrdinaryFailureOrLocalTimeout() {
        XCTAssertNil(CommandFailure.hint(host: "devbox", result(1, "duplicate session")))
        XCTAssertNil(CommandFailure.hint(host: LocalHost.id, result(255)))
    }

    func testMessageNamesHostSessionAndNextStep() {
        XCTAssertEqual(CommandFailure.message("rename session", session: "api", host: "devbox", result(255, "ssh: no route\n")),
                       "Failed to rename session api on devbox: ssh: no route\nCheck that devbox is reachable with ssh devbox")
    }

    func testMessageWithoutSessionOrHint() {
        XCTAssertEqual(CommandFailure.message("create session", session: nil, host: LocalHost.id, result(1, "")),
                       "Failed to create session on This Mac: exit 1")
    }

    func testReasonAppendsHintInParentheses() {
        XCTAssertEqual(CommandFailure.reason(host: "devbox", result(255, "")), "exit 255 (Check that devbox is reachable with ssh devbox)")
        XCTAssertEqual(CommandFailure.reason(host: "devbox", result(1, "no")), "no")
    }
}
