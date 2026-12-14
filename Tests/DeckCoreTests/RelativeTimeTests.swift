import XCTest
@testable import DeckCore

final class RelativeTimeTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)
    func ago(_ s: TimeInterval) -> Date { now.addingTimeInterval(-s) }

    func testCompact() {
        let cases: [(TimeInterval, String)] = [
            (0, "now"), (9, "now"), (10, "10s"), (59, "59s"), (60, "1m"), (59 * 60, "59m"),
            (3600, "1h"), (23 * 3600, "23h"), (86400, "1d"), (-30, "now"),
        ]
        for (s, want) in cases { XCTAssertEqual(RelativeTime.compact(ago(s), now: now), want, "\(s)s") }
    }

    func testSpoken() {
        let cases: [(TimeInterval, String)] = [
            (0, "just now"), (9, "just now"), (10, "10 seconds ago"), (59, "59 seconds ago"),
            (60, "1 minute ago"), (5 * 60, "5 minutes ago"), (59 * 60, "59 minutes ago"),
            (3600, "1 hour ago"), (23 * 3600, "23 hours ago"), (86400, "1 day ago"),
            (3 * 86400, "3 days ago"), (-30, "just now"),
        ]
        for (s, want) in cases { XCTAssertEqual(RelativeTime.spoken(ago(s), now: now), want, "\(s)s") }
    }

    func testTextUnchanged() {
        XCTAssertEqual(RelativeTime.text(ago(30), now: now), "just now")
    }
}
