import XCTest
@testable import DeckCore

final class SnapshotStoreTests: XCTestCase {
    var dir: URL!
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-snap-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func session(_ name: String, path: String = "/p", windows: Bool = true) -> Session {
        var s = Session(id: "$" + name, name: name, attached: 0, activity: t0, created: t0, windows: 1,
                        panes: [Pane(id: "%" + name, sessionID: "$" + name, window: 0, index: 0, active: true,
                                     dead: false, command: "zsh", path: path)])
        if windows { s.windowList = [Window(index: 0, name: "w", layout: "L", active: true)] }
        return s
    }

    /// Fresh store on the same directory: proves data went through the file, not the cache.
    func reopened() -> SnapshotStore { SnapshotStore(directory: dir) }

    func testMergeAddsReplacesAndKeeps() {
        let store = SnapshotStore(directory: dir)
        XCTAssertTrue(store.merge(host: "h", live: [session("a"), session("b")], now: t0))
        XCTAssertTrue(store.merge(host: "h", live: [session("a", path: "/new")], now: t0))
        let r = reopened()
        XCTAssertEqual(r.snapshot(host: "h", name: "a")?.windows[0].panes[0].path, "/new")
        XCTAssertNotNil(r.snapshot(host: "h", name: "b"), "non-live entry kept")
    }

    func testUnchangedContentDoesNotWrite() {
        let store = SnapshotStore(directory: dir)
        store.merge(host: "h", live: [session("a")], now: t0)
        XCTAssertFalse(store.merge(host: "h", live: [session("a")], now: t0.addingTimeInterval(3)))
        XCTAssertEqual(reopened().snapshot(host: "h", name: "a")?.savedAt, t0)
    }

    func testIncompleteLiveSessionKeepsOldEntry() {
        let store = SnapshotStore(directory: dir)
        store.merge(host: "h", live: [session("a")], now: t0)
        XCTAssertFalse(store.merge(host: "h", live: [session("a", path: "/x", windows: false)], now: t0))
        XCTAssertEqual(reopened().snapshot(host: "h", name: "a")?.windows[0].panes[0].path, "/p")
    }

    func testForget() {
        let store = SnapshotStore(directory: dir)
        store.merge(host: "h", live: [session("a"), session("b")], now: t0)
        store.forget(host: "h", name: "a")
        store.forget(host: "h", name: "missing")
        XCTAssertEqual(reopened().saved(host: "h", live: []).map(\.name), ["b"])
    }

    func testRename() {
        let store = SnapshotStore(directory: dir)
        store.merge(host: "h", live: [session("a")], now: t0)
        store.rename(host: "h", old: "a", new: "z")
        store.rename(host: "h", old: "missing", new: "y")
        let r = reopened()
        XCTAssertEqual(r.saved(host: "h", live: []).map(\.name), ["z"])
        XCTAssertEqual(r.snapshot(host: "h", name: "z")?.windows[0].panes[0].path, "/p")
    }

    func testSavedExcludesLiveAndSortsByName() {
        let store = SnapshotStore(directory: dir)
        store.merge(host: "h", live: [session("c"), session("a"), session("b")], now: t0)
        XCTAssertEqual(store.saved(host: "h", live: [session("b")]).map(\.name), ["a", "c"])
    }

    func testHostsAreSeparate() {
        let store = SnapshotStore(directory: dir)
        store.merge(host: "h1", live: [session("a")], now: t0)
        XCTAssertEqual(reopened().saved(host: "h2", live: []), [])
    }

    func testCorruptFileIsEmptyThenOverwritten() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: dir.appendingPathComponent("h.json"))
        let store = SnapshotStore(directory: dir)
        XCTAssertEqual(store.saved(host: "h", live: []), [])
        store.merge(host: "h", live: [session("a")], now: t0)
        XCTAssertEqual(reopened().saved(host: "h", live: []).map(\.name), ["a"])
    }

    func testFileNamesAreDistinctAndSafe() {
        let hosts = ["a/b", "a%2Fb", "@local", "a b", "a_b", "..", "user@host"]
        let names = hosts.map(SnapshotStore.fileName)
        XCTAssertEqual(Set(names).count, hosts.count)
        XCTAssertFalse(names.contains { $0.contains("/") })
        let store = SnapshotStore(directory: dir)
        for h in hosts { store.merge(host: h, live: [session("s")], now: t0) }
        let r = reopened()
        for h in hosts { XCTAssertEqual(r.saved(host: h, live: []).count, 1, h) }
    }
}
