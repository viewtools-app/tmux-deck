import XCTest
@testable import DeckCore

final class HostChoiceTests: XCTestCase {
    func testOnlineKeepsCurrentWhileEnabledEvenIfOffline() {
        XCTAssertEqual(HostChoice.online(current: "b", enabled: ["a", "b"], online: ["a", "b"]), "b")
        XCTAssertEqual(HostChoice.online(current: "b", enabled: ["a", "b"], online: ["a"]), "b")   // one failed poll
        XCTAssertEqual(HostChoice.online(current: "b", enabled: ["a", "b"], online: []), "b")
    }

    func testOnlinePicksFirstOnlineWhenEmptyOrNoLongerEnabled() {
        XCTAssertEqual(HostChoice.online(current: "", enabled: ["a", "b"], online: ["b"]), "b")
        XCTAssertEqual(HostChoice.online(current: "c", enabled: ["a", "b"], online: ["a", "b"]), "a")
        XCTAssertEqual(HostChoice.online(current: "c", enabled: ["a", "b"], online: []), "")
        XCTAssertEqual(HostChoice.online(current: "", enabled: [], online: []), "")
    }

    func testEnabledHostsMoveToFirstOnlyWhenGoneAndClean() {
        XCTAssertEqual(HostChoice.enabled(current: "b", hosts: ["a", "b"], dirty: false), "b")
        XCTAssertEqual(HostChoice.enabled(current: "c", hosts: ["a", "b"], dirty: false), "a")
        XCTAssertEqual(HostChoice.enabled(current: "c", hosts: ["a", "b"], dirty: true), "c")
        XCTAssertEqual(HostChoice.enabled(current: "c", hosts: [], dirty: false), "c")
        XCTAssertEqual(HostChoice.enabled(current: "", hosts: ["a"], dirty: false), "a")
    }
}
