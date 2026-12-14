import XCTest
@testable import DeckCore

final class ResolvedSelectionTests: XCTestCase {
    func live(_ host: String, _ name: String) -> SidebarItem { .session(SessionRef(host: host, id: "$" + name)) }
    func saved(_ host: String, _ name: String) -> SidebarItem { .saved(SessionRef(host: host, id: name)) }

    func session(_ name: String) -> Session {
        Session(id: "$" + name, name: name, attached: 0, activity: .distantPast, created: .distantPast, windows: 1, panes: [])
    }

    func section(_ host: String, live names: [String], saved: [String] = [], hidden: Set<String> = []) -> HostSection {
        var s = HostSection(host: host, state: .online(names.map(session), at: .distantPast),
                            rows: names.map { VisibleSession(session: session($0), hidden: hidden.contains($0)) })
        s.saved = saved.map { SessionSnapshot(name: $0, created: .distantPast, savedAt: .distantPast, windows: []) }
        return s
    }

    func testResolvesFirstHostInSidebarOrderWithLiveAndSaved() {
        let sections = [section("devbox", live: ["a", "b"], saved: ["old"], hidden: ["b"]), section("wslbox", live: ["x"])]
        let r = ResolvedSelection.resolve([live("wslbox", "x"), live("devbox", "b"), saved("devbox", "old")], sections: sections)
        XCTAssertEqual(r?.host, "devbox")
        XCTAssertEqual(r?.online, true)
        XCTAssertEqual(r?.live.map(\.session.name), ["b"])
        XCTAssertEqual(r?.saved, ["old"])
        XCTAssertEqual(r?.count, 2)
        XCTAssertEqual(r?.items, [BulkItem(name: "b", kind: .live(hidden: true)), BulkItem(name: "old", kind: .saved)])
    }

    func testNilForStaleRows() {
        let sections = [section("devbox", live: ["a"])]
        XCTAssertNil(ResolvedSelection.resolve([live("devbox", "gone")], sections: sections))
        XCTAssertNil(ResolvedSelection.resolve([], sections: sections))
    }

    func testEnabledAppliesRestoringAndKilling() {
        let sections = [section("devbox", live: ["a", "b"], saved: ["old"])]
        let liveSel = ResolvedSelection.resolve([live("devbox", "a"), live("devbox", "b")], sections: sections)!
        XCTAssertEqual(liveSel.enabled(isRestoring: { _ in false }, isKilling: { _ in false }), [.hide, .kill])
        XCTAssertEqual(liveSel.enabled(isRestoring: { _ in false }, isKilling: { $0 == "b" }), [.hide])
        let savedSel = ResolvedSelection.resolve([saved("devbox", "old")], sections: sections)!
        XCTAssertEqual(savedSel.enabled(isRestoring: { $0 == "old" }, isKilling: { _ in false }), [.forget])
    }
}
