import XCTest
@testable import DeckCore

final class RowAccessibilityTests: XCTestCase {
    func testOrderWithHost() {
        XCTAssertEqual(RowAccessibility.label(name: "api", host: "devbox", status: .busy, subtitle: "claude", spokenTime: "5 minutes ago"),
                       "api, devbox, Busy, claude, 5 minutes ago")
    }

    func testHostAndEmptySubtitleLeftOut() {
        XCTAssertEqual(RowAccessibility.label(name: "api", host: nil, status: .offline, subtitle: "", spokenTime: "just now"),
                       "api, Offline, just now")
    }

    func testStatusNames() {
        XCTAssertEqual([SessionStatus.busy, .idle, .offline].map(RowAccessibility.name), ["Busy", "Idle", "Offline"])
    }

    func testStaleMarkerSpokenAfterStatus() {
        XCTAssertEqual(RowAccessibility.label(name: "api", host: nil, status: .idle, subtitle: "claude", spokenTime: "5 days ago", stale: true),
                       "api, Idle, stale, claude, 5 days ago")
    }
}
