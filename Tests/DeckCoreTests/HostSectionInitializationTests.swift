import XCTest
import DeckCore

final class HostSectionInitializationTests: XCTestCase {
    func testPublicInitializerDefaultsToNoRowsOrSavedSessions() {
        let section = HostSection(host: "devbox", state: .loading)
        XCTAssertEqual(section.host, "devbox")
        XCTAssertEqual(section.state, .loading)
        XCTAssertTrue(section.rows.isEmpty)
        XCTAssertTrue(section.saved.isEmpty)
        XCTAssertEqual(section.count, 0)
        XCTAssertEqual(section.id, "devbox")
        XCTAssertEqual(HostSection(host: "devbox", state: .loading, rows: [], saved: []), section)
    }
}
