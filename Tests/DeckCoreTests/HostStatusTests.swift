import XCTest
@testable import DeckCore

final class HostStatusTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    func session(_ n: String) -> Session {
        Session(id: "$" + n, name: n, attached: 0, activity: now, created: now, windows: 1, panes: [])
    }
    func snap(_ n: String) -> SessionSnapshot {
        SessionSnapshot(name: n, created: now, savedAt: now, windows: [])
    }
    func section(_ state: HostState, host: String = "devbox", saved: [SessionSnapshot] = []) -> HostSection {
        var s = HostSection(host: host, state: state, rows: state.sessions.map { VisibleSession(session: $0, hidden: false) })
        s.saved = saved
        return s
    }

    func testHeaderLabelNamesHostAndStatus() {
        let online = HostState.online([session("a"), session("b")], at: now)
        XCTAssertEqual(HostStatus.label(section(online), now: now), "devbox, Online · 2 sessions")
        XCTAssertEqual(HostStatus.label(section(online, saved: [snap("c")]), now: now), "devbox, Online · 2 sessions · 1 saved")
        XCTAssertEqual(HostStatus.label(section(.loading), now: now), "devbox, Connecting…")
        XCTAssertEqual(HostStatus.label(section(.offline(reason: "timed out", last: [], lastSeen: nil)), now: now),
                       "devbox, Offline · timed out")
    }

    func testHeaderLabelIncludesStatusText() {
        let seen = now.addingTimeInterval(-3600)
        let off = section(.offline(reason: "Permission denied (publickey).", last: [], lastSeen: seen))
        XCTAssertEqual(HostStatus.label(off, now: now),
                       "devbox, Offline · Permission denied (publickey). · last seen " + RelativeTime.text(seen, now: now))
        XCTAssertEqual(HostStatus.label(section(.noTmux), now: now), "devbox, tmux not installed · install tmux on devbox")
    }

    func testLoading() {
        XCTAssertEqual(HostStatus.text(section(.loading), now: now), "Connecting…")
    }

    func testOnlineCountsSessionsAndSaved() {
        let online = HostState.online([session("a"), session("b")], at: now)
        XCTAssertEqual(HostStatus.text(section(online), now: now), "Online · 2 sessions")
        XCTAssertEqual(HostStatus.text(section(online, saved: [snap("c")]), now: now), "Online · 2 sessions · 1 saved")
    }

    func testOnlineWithoutServerSaysSo() {
        XCTAssertEqual(HostStatus.text(section(.online([], at: now)), now: now), "Online · no tmux server running")
        XCTAssertEqual(HostStatus.text(section(.online([], at: now), saved: [snap("c")]), now: now),
                       "Online · no tmux server running · 1 saved")
    }

    func testNoTmuxHintDiffersForThisMac() {
        XCTAssertEqual(HostStatus.text(section(.noTmux, host: LocalHost.id), now: now),
                       "tmux not installed · install with brew install tmux")
        XCTAssertEqual(HostStatus.text(section(.noTmux), now: now), "tmux not installed · install tmux on devbox")
    }

    func testOfflineShowsReasonAndLastSeen() {
        XCTAssertEqual(HostStatus.text(section(.offline(reason: "timeout", last: [], lastSeen: nil)), now: now),
                       "Offline · timeout")
        let seen = now.addingTimeInterval(-3600)
        let text = HostStatus.text(section(.offline(reason: "timeout", last: [], lastSeen: seen)), now: now)
        XCTAssertEqual(text, "Offline · timeout · last seen " + RelativeTime.text(seen, now: now))
    }
}
