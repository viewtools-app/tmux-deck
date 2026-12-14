import XCTest
@testable import DeckCore

final class ConfHazardTests: XCTestCase {
    func testExitUnattachedOnKillsDetachedSessions() {
        XCTAssertNotNil(ConfHazard.reason(name: "exit-unattached", value: "on"))
        XCTAssertNil(ConfHazard.reason(name: "exit-unattached", value: "off"))
    }

    func testDestroyUnattachedAnythingButOff() {
        for value in ["on", "keep-last", "keep-group"] {
            XCTAssertNotNil(ConfHazard.reason(name: "destroy-unattached", value: value), value)
        }
        XCTAssertNil(ConfHazard.reason(name: "destroy-unattached", value: "off"))
    }

    func testOtherOptionsAreSafe() {
        XCTAssertNil(ConfHazard.reason(name: "mouse", value: "on"))
        XCTAssertNil(ConfHazard.reason(name: "exit-empty", value: "on"))
    }

    /// What one toggle in the form produces: appended under the marker, and every `new -d` server exits at once.
    func testFindsHazardAppendedByForm() {
        let conf = TmuxConf("set -g mouse on\n").setting("exit-unattached", to: "on", scope: .server)
        XCTAssertEqual(conf.hazards().map(\.name), ["exit-unattached"])
    }

    func testLaterLineWins() {
        XCTAssertEqual(TmuxConf("set -s exit-unattached on\nset -s exit-unattached off\n").hazards(), [])
        XCTAssertEqual(TmuxConf("set -s exit-unattached off\nset -s exit-unattached on\n").hazards().map(\.value), ["on"])
    }

    func testCommentedOutIsIgnored() {
        XCTAssertEqual(TmuxConf("# set -s exit-unattached on\n").hazards(), [])
    }

    func testEachOptionReportedOnce() {
        let conf = TmuxConf("set -g destroy-unattached on\nset -g destroy-unattached keep-last\nset -s exit-unattached on\n")
        XCTAssertEqual(conf.hazards().map(\.name), ["destroy-unattached", "exit-unattached"])
    }
}
