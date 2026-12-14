import XCTest
@testable import DeckCore

final class SessionSnapshotTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func sessions() throws -> [Session] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "windows-poll", withExtension: "txt", subdirectory: "Fixtures"))
        return TmuxParser.parsePoll(try String(contentsOf: url, encoding: .utf8))
    }

    func pane(_ id: String, window: Int, index: Int, active: Bool = false, path: String = "/p") -> Pane {
        Pane(id: id, sessionID: "$1", window: window, index: index, active: active, dead: false, command: "zsh", path: path)
    }

    func session(panes: [Pane], windows: [Int]) -> Session {
        var s = Session(id: "$1", name: "s", attached: 0, activity: now, created: now, windows: windows.count, panes: panes)
        s.windowList = windows.map { Window(index: $0, name: "w\($0)", layout: "L\($0)", active: $0 == windows.first) }
        return s
    }

    func testFromFixture() throws {
        let web = try XCTUnwrap(SessionSnapshot(try sessions()[2], at: now))
        XCTAssertEqual(web.name, "web app")
        XCTAssertEqual(web.savedAt, now)
        XCTAssertEqual(web.windows.map(\.index), [0, 3])
        XCTAssertEqual(web.windows[0].name, "edit|~|x")
        XCTAssertEqual(web.windows[0].panes, [PaneSnapshot(path: "/tmp", active: false),
                                              PaneSnapshot(path: "/usr/a b", active: true)])
        XCTAssertEqual(web.windows[1].panes, [PaneSnapshot(path: "/var", active: true)])
        XCTAssertEqual(web.paneCount, 3)
    }

    func testPanesSortedByIndexWithinWindow() throws {
        let s = session(panes: [pane("%2", window: 0, index: 2, path: "/c"), pane("%0", window: 0, index: 0, path: "/a"),
                                pane("%1", window: 0, index: 1, path: "/b")], windows: [0])
        XCTAssertEqual(SessionSnapshot(s, at: now)?.windows[0].panes.map(\.path), ["/a", "/b", "/c"])
    }

    func testIncompleteDataIsRejected() throws {
        XCTAssertNil(SessionSnapshot(try sessions()[0], at: now), "no windows section")
        XCTAssertNil(SessionSnapshot(session(panes: [pane("%0", window: 0, index: 0)], windows: [0, 1]), at: now),
                     "window without panes")
        XCTAssertNil(SessionSnapshot(session(panes: [pane("%0", window: 0, index: 0), pane("%1", window: 2, index: 0)],
                                             windows: [0]), at: now), "pane in unknown window")
    }

    func testContentEqualsIgnoresSavedAt() throws {
        let a = try XCTUnwrap(SessionSnapshot(try sessions()[2], at: now))
        var b = a
        b.savedAt = now.addingTimeInterval(60)
        XCTAssertTrue(a.contentEquals(b))
        XCTAssertNotEqual(a, b)
        XCTAssertFalse(a.contentEquals(try XCTUnwrap(SessionSnapshot(try sessions()[1], at: now))))
    }

    func testCodableRoundTrip() throws {
        let a = try XCTUnwrap(SessionSnapshot(try sessions()[2], at: now))
        XCTAssertEqual(try JSONDecoder().decode(SessionSnapshot.self, from: JSONEncoder().encode(a)), a)
    }
}
