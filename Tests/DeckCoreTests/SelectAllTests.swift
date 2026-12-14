import XCTest
@testable import DeckCore

final class SelectAllTests: XCTestCase {
    func live(_ host: String, _ name: String) -> SidebarItem { .session(SessionRef(host: host, id: "$" + name)) }

    func testSelectAllWithOldHostFullySelectedKeepsOldHost() {
        let ord = [live("A", "a"), live("B", "b")]
        XCTAssertEqual(SelectionRules.normalize(old: [live("A", "a")], new: Set(ord), order: ord, extend: false, selectAll: true),
                       [live("A", "a")])
    }

    func testSelectAllSelectsEveryRowOfAnchorHost() {
        let ord = [live("A", "a1"), live("A", "a2"), live("B", "b")]
        XCTAssertEqual(SelectionRules.normalize(old: [live("A", "a1")], new: Set(ord), order: ord, selectAll: true),
                       [live("A", "a1"), live("A", "a2")])
    }

    func testCmdClickOnOtherHostRowStillReplaces() {
        let ord = [live("A", "a1"), live("A", "a2"), live("B", "b1"), live("B", "b2")]
        let old: Set = [live("A", "a1")]
        XCTAssertEqual(SelectionRules.normalize(old: old, new: old.union([live("B", "b1")]), order: ord),
                       [live("B", "b1")])
    }

    func testSelectAllWithNothingSelectedPicksFirstHost() {
        let ord = [live("A", "a"), live("B", "b")]
        XCTAssertEqual(SelectionRules.normalize(old: [], new: Set(ord), order: ord, selectAll: true), [live("A", "a")])
    }

    func testCmdClickCompletingTheVisibleSetOnAnotherHostReplaces() {
        let ord = [live("A", "a1"), live("B", "b1")]
        XCTAssertEqual(SelectionRules.normalize(old: [live("A", "a1")], new: Set(ord), order: ord, selectAll: false),
                       [live("B", "b1")])
    }
}
