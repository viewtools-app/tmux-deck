import XCTest
@testable import DeckCore

final class SelectionRulesTests: XCTestCase {
    func live(_ host: String, _ name: String) -> SidebarItem { .session(SessionRef(host: host, id: "$" + name)) }
    func saved(_ host: String, _ name: String) -> SidebarItem { .saved(SessionRef(host: host, id: name)) }

    var order: [SidebarItem] {
        [live("devbox", "a"), live("devbox", "b"), saved("devbox", "old"),
         live("wslbox", "x"), live("wslbox", "y")]
    }

    func session(_ name: String) -> Session {
        Session(id: "$" + name, name: name, attached: 0, activity: .distantPast, created: .distantPast, windows: 1, panes: [])
    }

    func snap(_ name: String) -> SessionSnapshot {
        SessionSnapshot(name: name, created: .distantPast, savedAt: .distantPast, windows: [])
    }

    func section(_ host: String, live names: [String], saved: [String] = []) -> HostSection {
        var s = HostSection(host: host, state: .online(names.map(session), at: .distantPast),
                            rows: names.map { VisibleSession(session: session($0), hidden: false) })
        s.saved = saved.map(snap)
        return s
    }

    // A2
    func testCrossHostSingleAddReplaces() {
        let old: Set = [live("devbox", "a")]
        let new = old.union([live("wslbox", "x")])
        XCTAssertEqual(SelectionRules.normalize(old: old, new: new, order: order), [live("wslbox", "x")])
    }

    func testRangeAcrossHostsKeepsOldHost() {
        let old: Set = [live("devbox", "b")]
        let new: Set = [live("devbox", "b"), saved("devbox", "old"), live("wslbox", "x")]
        XCTAssertEqual(SelectionRules.normalize(old: old, new: new, order: order),
                       [live("devbox", "b"), saved("devbox", "old")])
    }

    func testNoOldSelectionKeepsFirstAddedHostInOrder() {
        let new: Set = [live("wslbox", "x"), live("devbox", "b"), live("devbox", "a")]
        XCTAssertEqual(SelectionRules.normalize(old: [], new: new, order: order),
                       [live("devbox", "a"), live("devbox", "b")])
    }

    func testSameHostPassesThrough() {
        let new: Set = [live("devbox", "a"), live("devbox", "b")]
        XCTAssertEqual(SelectionRules.normalize(old: [live("devbox", "a")], new: new, order: order), new)
    }

    // Cmd+A: the list selects every visible row; one host survives
    func testSelectAllWithNothingSelectedKeepsFirstHostInOrder() {
        XCTAssertEqual(SelectionRules.normalize(old: [], new: Set(order), order: order),
                       [live("devbox", "a"), live("devbox", "b"), saved("devbox", "old")])
    }

    func testSelectAllFromSessionSelectionKeepsItsHost() {
        let want: Set = [live("devbox", "a"), live("devbox", "b"), saved("devbox", "old")]
        XCTAssertEqual(SelectionRules.normalize(old: [live("devbox", "a")], new: Set(order), order: order), want)
    }

    func testSelectAllKeepsSelectedHostWhenItIsFullySelected() {
        let ord: [SidebarItem] = [live("A", "a"), live("B", "b")]
        XCTAssertEqual(SelectionRules.normalize(old: [live("A", "a")], new: Set(ord), order: ord, extend: false, selectAll: true),
                       [live("A", "a")])
    }

    func testRangeFromLastRowOfHostIntoNextHostKeepsOldHost() {
        // anchor is the last row of devbox (no saved rows below); range ends on the first wslbox row
        let ord: [SidebarItem] = [live("devbox", "a"), live("devbox", "b"), live("wslbox", "x"), live("wslbox", "y")]
        let old: Set = [live("devbox", "b")]
        let new: Set = [live("devbox", "b"), live("wslbox", "x")]
        XCTAssertEqual(SelectionRules.normalize(old: old, new: new, order: ord, extend: true), old)
        // the same set without Shift is a Cmd-click on another host and replaces
        XCTAssertEqual(SelectionRules.normalize(old: old, new: new, order: ord), [live("wslbox", "x")])
    }

    func testEmptyStaysEmpty() {
        XCTAssertEqual(SelectionRules.normalize(old: [], new: [], order: order), [])
        XCTAssertEqual(SelectionRules.prune([], sections: [section("devbox", live: ["a"])]), [])
    }

    // A4, A16
    func testPruneDropsVanishedAndFilteredRows() {
        let sel: Set = [live("devbox", "a"), live("devbox", "b"), live("gone", "z"), saved("devbox", "old")]
        // b vanished or filtered out, old saved no longer listed, host "gone" removed
        let out = SelectionRules.prune(sel, sections: [section("devbox", live: ["a"])])
        XCTAssertEqual(out, [live("devbox", "a")])
    }

    func testPruneDropsRelockedHiddenRow() {
        // locked sections omit the hidden row entirely
        let out = SelectionRules.prune([live("devbox", "a"), live("devbox", "secret")],
                                       sections: [section("devbox", live: ["a"])])
        XCTAssertEqual(out, [live("devbox", "a")])
    }

    func testPruneKeepsSavedRows() {
        let sel: Set = [saved("devbox", "old")]
        XCTAssertEqual(SelectionRules.prune(sel, sections: [section("devbox", live: [], saved: ["old"])]), sel)
    }

    func testSavedBecomesLiveItemOfSameName() {
        let out = SelectionRules.prune([saved("devbox", "old"), live("devbox", "a")],
                                       sections: [section("devbox", live: ["a", "old"])])
        XCTAssertEqual(out, [live("devbox", "a"), live("devbox", "old")])
    }

    func testHelpers() {
        XCTAssertEqual(SelectionRules.host(of: saved("devbox", "old")), "devbox")
    }
}
