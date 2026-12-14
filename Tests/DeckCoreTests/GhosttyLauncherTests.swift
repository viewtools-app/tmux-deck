import XCTest
@testable import DeckCore
import Carbon

final class GhosttyLauncherTests: XCTestCase {
    func testScriptIsAConstantWithoutInterpolation() {
        XCTAssertFalse(GhosttyLauncher.source.contains("\\("))
        XCTAssertTrue(GhosttyLauncher.source.contains("on opentab(cmd)"))
    }

    func testCommandTravelsUnchangedAsParameter() throws {
        let nasty = "ssh -t -- 'h' 'tmux attach -t '\\''=a\"b\\c'\\'''\nsecond line"
        let event = GhosttyLauncher.event(command: nasty)
        let params = try XCTUnwrap(event.paramDescriptor(forKeyword: keyDirectObject))
        XCTAssertEqual(params.numberOfItems, 1)
        XCTAssertEqual(params.atIndex(1)?.stringValue, nasty)
        XCTAssertEqual(event.paramDescriptor(forKeyword: AEKeyword(keyASSubroutineName))?.stringValue, "opentab")
    }

    func testErrorMapping() {
        XCTAssertEqual(GhosttyLauncher.error(fromAppleScriptNumber: -1743, message: "x"), .automationDenied)
        XCTAssertEqual(GhosttyLauncher.error(fromAppleScriptNumber: -600, message: "x"), .notRunning("x"))
        XCTAssertEqual(GhosttyLauncher.error(fromAppleScriptNumber: -2700, message: "boom"), .script("boom"))
    }

    func testScriptWorkRunsOffMainThread() async throws {
        let onMain = try await GhosttyLauncher.onScriptQueue { Thread.isMainThread }
        XCTAssertFalse(onMain)
        do {
            try await GhosttyLauncher.onScriptQueue { throw LaunchError.automationDenied }
            XCTFail("expected throw")
        } catch { XCTAssertEqual(error as? LaunchError, .automationDenied) }
    }

    /// Opens a real Ghostty tab running `touch`. Only when TD_GHOSTTY=1.
    func testLiveOpensTab() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TD_GHOSTTY"] == "1")
        let marker = "/tmp/td-ghostty-launch-ok"
        try? FileManager.default.removeItem(atPath: marker)
        XCTAssertNoThrow(try GhosttyLauncher.open(command: "/usr/bin/touch '\(marker)'"))
        let deadline = Date().addingTimeInterval(5)
        while !FileManager.default.fileExists(atPath: marker), Date() < deadline { usleep(100_000) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker))
        try? FileManager.default.removeItem(atPath: marker)
    }
}
