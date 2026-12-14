import XCTest
@testable import DeckCore

final class ConfigEditorSummaryTests: XCTestCase {
    func testHostSummaryIncludesPathAndOnlyShowsEditedStateWhenDirty() {
        XCTAssertEqual(ConfigEditorSummary.host(displayName: "devbox", path: "~/.tmux.conf", dirty: false),
                       "devbox · ~/.tmux.conf")
        XCTAssertEqual(ConfigEditorSummary.host(displayName: "devbox", path: "~/.tmux.conf", dirty: true),
                       "devbox · ~/.tmux.conf · Edited, not saved")
    }

    func testHostSummaryWithoutAFileHasNoEmptySeparator() {
        XCTAssertEqual(ConfigEditorSummary.host(displayName: "This Mac", path: nil, dirty: false), "This Mac")
        XCTAssertEqual(ConfigEditorSummary.host(displayName: "This Mac", path: "", dirty: true),
                       "This Mac · Edited, not saved")
    }

    func testFileSummaryCountsEmptySingleAndBlankLines() {
        XCTAssertEqual(ConfigEditorSummary.file(text: "", dirty: false), "0 lines")
        XCTAssertEqual(ConfigEditorSummary.file(text: "one", dirty: false), "1 line")
        XCTAssertEqual(ConfigEditorSummary.file(text: "\n", dirty: false), "1 line")
        XCTAssertEqual(ConfigEditorSummary.file(text: "set -g mouse on", dirty: false), "1 line")
        XCTAssertEqual(ConfigEditorSummary.file(text: "one\n\ntwo", dirty: false), "3 lines")
        XCTAssertEqual(ConfigEditorSummary.file(text: "one\n", dirty: true), "1 line · Edited, not saved")
        XCTAssertEqual(ConfigEditorSummary.file(text: "one\r\ntwo\r\n", dirty: false), "2 lines")
    }
}
