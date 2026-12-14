import XCTest
@testable import DeckCore

final class SessionListTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let day: TimeInterval = 86_400
    let threshold: TimeInterval = 120

    func session(_ name: String, ago: TimeInterval, commands: [String] = ["2.1.296"]) -> Session {
        var s = Session(id: "$" + name, name: name, attached: 0, activity: now.addingTimeInterval(-ago),
                        created: .distantPast, windows: 1,
                        panes: commands.enumerated().map { i, c in
                            Pane(id: "%\(name)\(i)", sessionID: "$" + name, window: 0, index: i, active: i == 0,
                                 dead: false, command: c, path: "/")
                        })
        s.windowActivity = now.addingTimeInterval(-ago)
        return s
    }

    func row(_ s: Session) -> VisibleSession { VisibleSession(session: s, hidden: false) }

    func online(_ host: String, _ list: [Session], saved: [SessionSnapshot] = []) -> HostSection {
        HostSection(host: host, state: .online(list, at: now), rows: list.map(row), saved: saved)
    }

    func offline(_ host: String, _ list: [Session]) -> HostSection {
        HostSection(host: host, state: .offline(reason: "refused", last: list, lastSeen: nil), rows: list.map(row))
    }

    func snap(_ name: String) -> SessionSnapshot {
        SessionSnapshot(name: name, created: .distantPast, savedAt: .distantPast, windows: [])
    }

    /// devbox: busy "b-run", idle "a-wait" (shell, 1h), stale "z-old" (shell, 5d). wslbox: busy "w1". nas offline: "n1".
    func sections() -> [HostSection] {
        [online("devbox", [session("b-run", ago: 10), session("a-wait", ago: 3600, commands: ["zsh"]),
                           session("z-old", ago: 5 * day, commands: ["zsh"])], saved: [snap("saved-d")]),
         online("wslbox", [session("w1", ago: 5)], saved: [snap("saved-w")]),
         offline("nas", [session("n1", ago: 30 * day, commands: ["zsh"])])]
    }

    func list(_ view: SessionList.View, _ secs: [HostSection]? = nil, offsets: [String: TimeInterval] = [:]) -> SessionList {
        SessionList(sections: secs ?? sections(), view: view, threshold: threshold, now: now, offsets: offsets)
    }

    func testCountsAndSummaryIgnoreSearch() {
        let all = sections()
        let filtered = all.map { sec in
            HostSection(host: sec.host, state: sec.state, rows: sec.rows.filter { $0.session.name == "w1" }, saved: [])
        }
        let l = SessionList(sections: filtered, unfiltered: all, view: .all, threshold: threshold, now: now)
        XCTAssertEqual(l.groups.flatMap { names($0) }, ["w1"], "rows stay filtered")
        XCTAssertEqual(l.visibleOrder.count, 1)
        XCTAssertEqual(l.counts, list(.all).counts)
        XCTAssertEqual(l.summary, list(.all).summary)
    }

    func names(_ g: SessionList.Group) -> [String] { g.rows.map(\.row.session.name) }

    func testAllGroupsBusyIdleOfflineLast() {
        let l = list(.all)
        XCTAssertEqual(l.groups.map(\.status), [.busy, .idle, .offline])
        XCTAssertEqual(names(l.groups[0]), ["b-run", "w1"], "host order then name")
        XCTAssertEqual(names(l.groups[1]), ["a-wait", "z-old"])
        XCTAssertEqual(names(l.groups[2]), ["n1"])
    }

    func testOrderIsHostThenNameNotActivity() {
        let secs = [online("devbox", [session("b", ago: 1), session("a", ago: 100)])]
        XCTAssertEqual(names(list(.all, secs).groups[0]), ["a", "b"])
    }

    func testFlipMovesRowBetweenGroupsOnly() {
        let busy = [online("devbox", [session("a", ago: 10), session("b", ago: 10), session("c", ago: 10)])]
        let flipped = [online("devbox", [session("a", ago: 10), session("b", ago: 500), session("c", ago: 10)])]
        XCTAssertEqual(names(list(.all, busy).groups[0]), ["a", "b", "c"])
        let l = list(.all, flipped)
        XCTAssertEqual(names(l.groups[0]), ["a", "c"])
        XCTAssertEqual(names(l.groups[1]), ["b"])
    }

    func testClockOffsetShiftsStatus() {
        let secs = [online("devbox", [session("a", ago: 10)])]
        // host clock 1000 s ahead: the activity is 1010 s old on the host
        XCTAssertEqual(list(.all, secs, offsets: ["devbox": 1000]).groups.map(\.status), [.idle])
        XCTAssertEqual(list(.all, secs, offsets: ["other": 1000]).groups.map(\.status), [.busy], "missing = 0")
    }

    func testBusyAndIdleViewsAreFlatAndSkipOffline() {
        XCTAssertEqual(list(.busy).groups.map(\.status), [.busy])
        XCTAssertEqual(list(.busy).groups.flatMap(names), ["b-run", "w1"])
        XCTAssertEqual(list(.idle).groups.flatMap(names), ["a-wait", "z-old"])
        XCTAssertTrue(list(.idle).stale.isEmpty, "Stale section is All only")
    }

    func testHostViewGroupsAndOfflineHost() {
        XCTAssertEqual(list(.host("devbox")).groups.map(\.status), [.busy, .idle])
        XCTAssertEqual(list(.host("devbox")).groups.flatMap(names), ["b-run", "a-wait", "z-old"])
        let nas = list(.host("nas"))
        XCTAssertEqual(nas.groups.map(\.status), [.offline])
        XCTAssertTrue(nas.stale.isEmpty)
        XCTAssertTrue(list(.host("nope")).groups.isEmpty)
    }

    func testHostViewEndsWithThatHostsSavedRows() {
        let l = list(.host("devbox"))
        XCTAssertEqual(l.savedRows.map(\.snapshot.name), ["saved-d"])
        XCTAssertEqual(l.visibleOrder.last, .saved(SessionRef(host: "devbox", id: "saved-d")))
        XCTAssertEqual(l.visibleOrder.count, 4, "three live rows, then the saved row")
        XCTAssertTrue(list(.host("nas")).savedRows.isEmpty)
        XCTAssertTrue(list(.all).savedRows.isEmpty)
    }

    func testRowLastActivityIsOnTheMacClock() {
        let secs = [online("devbox", [session("a", ago: 5)])]
        // host clock 120 s behind: raw stamp is now-5, on the Mac clock that is now+115
        let behind = list(.all, secs, offsets: ["devbox": -120]).groups[0].rows[0]
        XCTAssertEqual(behind.lastActivity, now.addingTimeInterval(115))
        XCTAssertEqual(RelativeTime.compact(behind.lastActivity, now: now), "now")
        // host 60 s ahead: Mac clock stamp is now-65
        let ahead = list(.all, secs, offsets: ["devbox": 60]).groups[0].rows[0]
        XCTAssertEqual(ahead.lastActivity, now.addingTimeInterval(-65))
        XCTAssertEqual(RelativeTime.compact(ahead.lastActivity, now: now), "1m")
        XCTAssertEqual(list(.all, secs).groups[0].rows[0].lastActivity, now.addingTimeInterval(-5))
    }

    func testRowLastActivityFallsBackToSessionActivity() {
        var s = session("a", ago: 10)
        s.windowActivity = nil
        let r = list(.all, [online("devbox", [s])]).groups[0].rows[0]
        XCTAssertEqual(r.lastActivity, now.addingTimeInterval(-10))
    }

    func testCounts() {
        let c = list(.all).counts
        XCTAssertEqual(c.all, 5, "All includes offline")
        XCTAssertEqual(c.busy, 2)
        XCTAssertEqual(c.idle, 2, "idle excludes the offline host")
        XCTAssertEqual(c.saved, 2)
        XCTAssertEqual(c.hosts, ["devbox": 3, "wslbox": 1, "nas": 1])
    }

    func testStaleSectionAllViewOnlyAndAlsoInGroup() {
        let l = list(.all)
        XCTAssertEqual(l.stale.map(\.row.session.name), ["z-old"], "offline host never stale")
        XCTAssertTrue(l.stale.allSatisfy(\.stale))
        let inGroup = l.groups[1].rows.first { $0.row.session.name == "z-old" }
        XCTAssertEqual(inGroup?.stale, true)
        XCTAssertEqual(l.groups[1].rows.first { $0.row.session.name == "a-wait" }?.stale, false)
        XCTAssertTrue(list(.host("devbox")).stale.isEmpty)
    }

    func testStaleRuleShared() {
        XCTAssertTrue(DashboardSummary.isStale(session("x", ago: 4 * day, commands: ["zsh"]), now: now))
        XCTAssertFalse(DashboardSummary.isStale(session("x", ago: 4 * day), now: now), "running program")
        XCTAssertFalse(DashboardSummary.isStale(session("x", ago: 2 * day, commands: ["zsh"]), now: now))
    }

    func testRowSubtitleAndStatus() {
        let r = list(.all).groups[0].rows[0]
        XCTAssertEqual(r.status, .busy)
        XCTAssertEqual(r.subtitle, RowText.subtitle(r.row.session))
        XCTAssertEqual(r.host, "devbox")
    }

    func testSummary() {
        XCTAssertEqual(list(.all).summary, "2 hosts online · 2 busy · 2 idle · 1 host offline")
        let one = [online("devbox", [session("a", ago: 10)])]
        XCTAssertEqual(list(.all, one).summary, "1 host online · 1 busy · 0 idle")
        let two = [offline("a", []), offline("b", []), online("c", [])]
        XCTAssertEqual(list(.all, two).summary, "1 host online · 0 busy · 0 idle · 2 hosts offline")
    }

    func testSavedView() {
        let l = list(.saved)
        XCTAssertTrue(l.groups.isEmpty)
        XCTAssertEqual(l.savedRows.map(\.snapshot.name), ["saved-d", "saved-w"])
        XCTAssertEqual(l.savedRows.map(\.host), ["devbox", "wslbox"])
        XCTAssertEqual(l.visibleOrder, [.saved(SessionRef(host: "devbox", id: "saved-d")),
                                        .saved(SessionRef(host: "wslbox", id: "saved-w"))])
    }

    func testVisibleOrderMatchesGroups() {
        func ref(_ h: String, _ n: String) -> SidebarItem { .session(SessionRef(host: h, id: "$" + n)) }
        XCTAssertEqual(list(.all).visibleOrder, [ref("devbox", "b-run"), ref("wslbox", "w1"), ref("devbox", "a-wait"),
                                                 ref("devbox", "z-old"), ref("nas", "n1")])
        XCTAssertEqual(list(.busy).visibleOrder, [ref("devbox", "b-run"), ref("wslbox", "w1")])
    }

    func testHiddenSessionsAbsentWhileLocked() {
        let suite = "td-list-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "devbox", session: "b-run")
        let secs = SidebarModel.sections(hosts: ["devbox"], states: ["devbox": .online(sections()[0].rows.map(\.session), at: now)],
                                         hidden: store, unlocked: false, search: "")
        let l = list(.all, secs)
        XCTAssertFalse(l.visibleOrder.contains(.session(SessionRef(host: "devbox", id: "$b-run"))))
        XCTAssertEqual(l.counts.all, 2)
        let searched = SidebarModel.sections(hosts: ["devbox"], states: ["devbox": .online(sections()[0].rows.map(\.session), at: now)],
                                             hidden: store, unlocked: false, search: "a-wait")
        let s = SessionList(sections: searched, unfiltered: secs, view: .all, threshold: threshold, now: now)
        XCTAssertEqual(s.counts.all, 2, "hidden stays out of totals")
        XCTAssertEqual(s.visibleOrder.count, 1)
    }
}
