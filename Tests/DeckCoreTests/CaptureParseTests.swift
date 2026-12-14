import XCTest
@testable import DeckCore

/// `parseCapture` with `capture-pane -e` output: escapes stay in the pane body untouched.
final class CaptureParseTests: XCTestCase {
    func testCaptureKeepsEscapesInBodies() {
        let e = "\u{1B}"
        let out = "\u{1E}%1\n\(e)[31mred\(e)[0m\n\(e)[1mbold\n\n\n\u{1E}%2\n\n\n"
        XCTAssertEqual(TmuxParser.parseCapture(out), ["%1": "\(e)[31mred\(e)[0m\n\(e)[1mbold", "%2": ""])
    }
}
