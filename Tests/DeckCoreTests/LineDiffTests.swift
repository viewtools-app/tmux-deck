import XCTest
@testable import DeckCore

final class LineDiffTests: XCTestCase {
    func testIdentical() {
        XCTAssertTrue(LineDiff.diff("a\nb\n", "a\nb\n").allSatisfy { $0.kind == .same })
        XCTAssertFalse(LineDiff.hasChanges("a\nb\n", "a\nb\n"))
    }

    func testChangedLineIsRemoveThenAdd() {
        XCTAssertEqual(LineDiff.diff("a\nb\nc", "a\nB\nc"), [
            .init(kind: .same, text: "a"), .init(kind: .removed, text: "b"), .init(kind: .added, text: "B"),
            .init(kind: .same, text: "c"),
        ])
    }

    func testFromEmpty() {
        XCTAssertEqual(LineDiff.diff("", "x\ny").map(\.kind), [.added, .added])
        XCTAssertTrue(LineDiff.hasChanges("", "x"))
    }

    func testAppendAtEnd() {
        XCTAssertEqual(LineDiff.diff("a\nb", "a\nb\nc").map(\.kind), [.same, .same, .added])
    }
}
