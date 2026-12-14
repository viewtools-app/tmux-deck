import XCTest
@testable import DeckCore

final class PollActivityTests: XCTestCase {
    func fixture(_ name: String) throws -> String {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    // A8: one round trip, window_activity before window_name, date +%s after a marker, no new tmux command.
    func testPollStringShape() {
        let poll = TmuxCommands.poll
        XCTAssertTrue(poll.contains("#{window_layout}|~|#{window_activity}|~|#{window_name}'"))
        XCTAssertTrue(poll.hasSuffix(" && echo ---TD--- && date +%s"))
        XCTAssertEqual(poll.components(separatedBy: "tmux ").count - 1, 3)
        XCTAssertEqual(poll.components(separatedBy: "---TD---").count - 1, 3)
    }

    func testWindowActivityIsNewestOfWindows() throws {
        let sessions = TmuxParser.parsePoll(try fixture("windows-poll"))
        let byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        XCTAssertEqual(byID["$0"]?.windowActivity, Date(timeIntervalSince1970: 1_700_000_300))
        XCTAssertEqual(byID["$1"]?.windowActivity, Date(timeIntervalSince1970: 1_700_000_200))
    }

    func testWindowActivityNilWithoutWindowsSection() throws {
        let sessions = TmuxParser.parsePoll(try fixture("devbox-poll"))
        XCTAssertFalse(sessions.isEmpty)
        XCTAssertTrue(sessions.allSatisfy { $0.windowActivity == nil })
    }

    func testBadActivityLineIsDropped() {
        let out = "$0|~|0|~|1|~|1|~|1|~|a\n---TD---\n---TD---\n$0|~|0|~|1|~|L|~|soon|~|w\n"
        XCTAssertNil(TmuxParser.parsePoll(out)[0].windowActivity)
    }

    func testParseHostClock() throws {
        XCTAssertEqual(TmuxParser.parseHostClock(try fixture("clock-poll")), Date(timeIntervalSince1970: 1_700_000_123))
        XCTAssertNil(TmuxParser.parseHostClock(try fixture("windows-poll")))
        XCTAssertNil(TmuxParser.parseHostClock("a\n---TD---\nb\n---TD---\nc\n---TD---\nnow\n"))
        XCTAssertNil(TmuxParser.parseHostClock("a\n---TD---\nb\n---TD---\nc\n---TD---\n\n"))
    }

    func testNonFiniteNumbersAreRejected() {
        for bad in ["nan", "inf", "-inf", "infinity"] {
            XCTAssertNil(TmuxParser.parseHostClock("a\n---TD---\nb\n---TD---\nc\n---TD---\n\(bad)\n"), bad)
            let win = "$0|~|0|~|1|~|1|~|1|~|a\n---TD---\n---TD---\n$0|~|0|~|1|~|L|~|\(bad)|~|w\n"
            let s = TmuxParser.parsePoll(win)
            XCTAssertNil(s[0].windowActivity, bad)
            XCTAssertEqual(s[0].windowList.map(\.name), ["w"], "the window stays, only its activity is skipped")
            XCTAssertTrue(TmuxParser.parsePoll("$0|~|0|~|1|~|\(bad)|~|1|~|1|~|a\n").isEmpty, bad)
            XCTAssertTrue(TmuxParser.parsePoll("$0|~|0|~|1|~|1|~|\(bad)|~|1|~|a\n").isEmpty, bad)
        }
    }

    func testRelativeTimeSurvivesAnyInput() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let odd = [Date(timeIntervalSince1970: .infinity), Date(timeIntervalSince1970: -.infinity),
                   Date(timeIntervalSince1970: .nan), Date(timeIntervalSince1970: 1e300),
                   Date(timeIntervalSince1970: -1e300)]
        for d in odd {
            _ = RelativeTime.compact(d, now: now)
            _ = RelativeTime.spoken(d, now: now)
        }
        XCTAssertEqual(RelativeTime.compact(Date(timeIntervalSince1970: .nan), now: now), "now")
        XCTAssertEqual(RelativeTime.compact(Date(timeIntervalSince1970: -1e300), now: now), "11574074d")
    }

    func testClockFixtureStillParsesSessions() throws {
        let sessions = TmuxParser.parsePoll(try fixture("clock-poll"))
        XCTAssertEqual(sessions.map(\.name), ["main"])
        XCTAssertEqual(sessions[0].windowList.map(\.name), ["main"])
    }

    func testSnapshotJSONHasNoActivityKey() throws {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        var s = Session(id: "$1", name: "s", attached: 0, activity: t, created: t, windows: 1,
                        panes: [Pane(id: "%1", sessionID: "$1", window: 0, index: 0, active: true, dead: false,
                                     command: "zsh", path: "/p")])
        s.windowList = [Window(index: 0, name: "w", layout: "L", active: true)]
        s.windowActivity = t
        let snap = try XCTUnwrap(SessionSnapshot(s, at: t))
        let json = String(decoding: try JSONEncoder().encode(snap), as: UTF8.self).lowercased()
        XCTAssertFalse(json.contains("activity"))
    }

    @MainActor
    func testClockOffsetsFromPoll() async throws {
        let host = Date().timeIntervalSince1970 + 100
        let out = "$1|~|0|~|1|~|1|~|1|~|a\n---TD---\n---TD---\n---TD---\n\(Int(host))\n"
        let runner = FakeRunner([CommandResult(exit: 0, stdout: out, stderr: "", timedOut: false)])
        let monitor = HostMonitor(runner: runner, sleeper: FakeSleeper(limit: 1))
        monitor.setHosts(["h"])
        for _ in 0..<300 where monitor.clockOffsets["h"] == nil { try await Task.sleep(nanoseconds: 10_000_000) }
        let offset = try XCTUnwrap(monitor.clockOffsets["h"])
        XCTAssertEqual(offset, 100, accuracy: 3)
        monitor.setHosts([])
        XCTAssertNil(monitor.clockOffsets["h"])
    }

    @MainActor
    func testNoClockSectionLeavesNoOffset() async throws {
        let monitor = HostMonitor(runner: FakeRunner([ok]), sleeper: FakeSleeper(limit: 1))
        monitor.setHosts(["h"])
        for _ in 0..<300 where monitor.states["h"]?.sessions.isEmpty != false { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertNotNil(monitor.states["h"]?.sessions.first)
        XCTAssertNil(monitor.clockOffsets["h"])
    }
}
