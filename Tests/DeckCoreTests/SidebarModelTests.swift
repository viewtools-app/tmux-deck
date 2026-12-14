import XCTest
@testable import DeckCore

final class SidebarModelTests: XCTestCase {
    var defaults: UserDefaults!
    let suite = "td-sidebar-\(UUID().uuidString)"
    override func setUp() { defaults = UserDefaults(suiteName: suite) }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func session(_ name: String) -> Session {
        Session(id: "$" + name, name: name, attached: 0, activity: .distantPast, created: .distantPast, windows: 1, panes: [])
    }

    func states() -> [String: HostState] {
        ["devbox": .online([session("acme-a"), session("secret-acme")], at: .distantPast),
         "wslbox": .online([], at: .distantPast)]
    }

    func testHostsKeepConfiguredOrder() {
        let store = HiddenStore(defaults: defaults)
        let sections = SidebarModel.sections(hosts: ["wslbox", "devbox"], states: states(), hidden: store,
                                             unlocked: false, search: "")
        XCTAssertEqual(sections.map(\.host), ["wslbox", "devbox"])
    }

    func testLockedHiddenSessionNotInSearchNorCount() {
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "devbox", session: "secret-acme")
        let sections = SidebarModel.sections(hosts: ["devbox"], states: states(), hidden: store,
                                             unlocked: false, search: "acme")
        XCTAssertEqual(sections[0].rows.map(\.session.name), ["acme-a"])
        XCTAssertEqual(sections[0].count, 1)
    }

    func testUnlockedHiddenSessionIsSearchable() {
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "devbox", session: "secret-acme")
        let sections = SidebarModel.sections(hosts: ["devbox"], states: states(), hidden: store,
                                             unlocked: true, search: "secret")
        XCTAssertEqual(sections[0].rows.map(\.session.name), ["secret-acme"])
        XCTAssertEqual(sections[0].rows[0].hidden, true)
    }

    func testSearchIsCaseAndDiacriticInsensitive() {
        let store = HiddenStore(defaults: defaults)
        let st: [String: HostState] = ["h": .online([session("Tình-Project")], at: .distantPast)]
        let sections = SidebarModel.sections(hosts: ["h"], states: st, hidden: store, unlocked: false, search: "tinh")
        XCTAssertEqual(sections[0].rows.count, 1)
    }

    func snapshotStore(_ names: [String], host: String = "devbox") -> SnapshotStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-sb-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let store = SnapshotStore(directory: dir)
        store.merge(host: host, live: names.map { name in
            var s = Session(id: "$" + name, name: name, attached: 0, activity: .distantPast, created: .distantPast, windows: 1,
                            panes: [Pane(id: "%" + name, sessionID: "$" + name, window: 0, index: 0, active: true,
                                         dead: false, command: "zsh", path: "/")])
            s.windowList = [Window(index: 0, name: "w", layout: "L", active: true)]
            return s
        }, now: .distantPast)
        return store
    }

    func testSavedExcludesLiveAndKeepsCountLiveOnly() {
        let snaps = snapshotStore(["acme-a", "old-one"])
        let sections = SidebarModel.sections(hosts: ["devbox"], states: states(), hidden: HiddenStore(defaults: defaults),
                                             unlocked: false, search: "", snapshots: snaps)
        XCTAssertEqual(sections[0].saved.map(\.name), ["old-one"])
        XCTAssertEqual(sections[0].count, 2)
    }

    func testSavedOnlyForOnlineHost() {
        let snaps = snapshotStore(["old-one"])
        for state in [HostState.loading, .noTmux, .offline(reason: "x", last: [], lastSeen: nil)] {
            let sections = SidebarModel.sections(hosts: ["devbox"], states: ["devbox": state],
                                                 hidden: HiddenStore(defaults: defaults), unlocked: true, search: "",
                                                 snapshots: snaps)
            XCTAssertEqual(sections[0].saved, [], "\(state)")
        }
    }

    func testSavedHiddenWhileLockedAndSearchable() {
        let snaps = snapshotStore(["old-one", "secret-old"])
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "devbox", session: "secret-old")
        let locked = SidebarModel.sections(hosts: ["devbox"], states: states(), hidden: store, unlocked: false,
                                           search: "", snapshots: snaps)
        XCTAssertEqual(locked[0].saved.map(\.name), ["old-one"])
        let unlocked = SidebarModel.sections(hosts: ["devbox"], states: states(), hidden: store, unlocked: true,
                                             search: "SECRET", snapshots: snaps)
        XCTAssertEqual(unlocked[0].saved.map(\.name), ["secret-old"])
    }

    func testMissingStateIsLoading() {
        let sections = SidebarModel.sections(hosts: ["x"], states: [:], hidden: HiddenStore(defaults: defaults),
                                             unlocked: false, search: "")
        XCTAssertEqual(sections[0].state, .loading)
    }
}
