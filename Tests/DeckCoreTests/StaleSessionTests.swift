import XCTest
@testable import DeckCore

final class StaleSessionTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let day: TimeInterval = 86_400

    func session(_ name: String, ago: TimeInterval, commands: [String] = ["zsh"], dead: Bool = false) -> Session {
        Session(id: "$" + name, name: name, attached: 0, activity: now.addingTimeInterval(-ago),
                created: .distantPast, windows: 1,
                panes: commands.enumerated().map { i, c in
                    Pane(id: "%\(name)\(i)", sessionID: "$" + name, window: 0, index: i, active: i == 0, dead: dead,
                         command: c, path: "/")
                })
    }

    func testOnlyShellSessionsOlderThanThresholdAreStale() {
        XCTAssertTrue(DashboardSummary.isStale(session("test", ago: 3.5 * day), now: now))
        XCTAssertFalse(DashboardSummary.isStale(session("demo", ago: 5 * 3600, commands: ["2.1.292"]), now: now), "recent and running")
        XCTAssertFalse(DashboardSummary.isStale(session("run", ago: 30 * day, commands: ["2.1.292"]), now: now), "old but running a program")
        XCTAssertFalse(DashboardSummary.isStale(session("fresh", ago: 2 * day), now: now), "shell but under 3 days")
    }

    func testDeadPanesAndCustomThreshold() {
        XCTAssertTrue(DashboardSummary.isStale(session("dead", ago: 4 * day, commands: ["vim"], dead: true), now: now))
        XCTAssertTrue(DashboardSummary.isStale(session("x", ago: 2 * day), now: now, after: day))
    }
}
