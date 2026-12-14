import XCTest
@testable import DeckCore

final class AnsiTrimTests: XCTestCase {
    private func texts(_ s: String) -> [String] { AnsiText.trimBlankLines(AnsiText.parse(s)).map(\.text) }

    func testLeadingBlankLinesDropped() { XCTAssertEqual(texts("\n  \n\t\nhello\nworld"), ["hello\nworld"]) }
    func testTrailingBlankLinesDropped() { XCTAssertEqual(texts("hello\nworld\n  \n\n"), ["hello\nworld"]) }
    func testInteriorBlankKept() { XCTAssertEqual(texts("\na\n\nb\n\n"), ["a\n\nb"]) }
    func testAllBlankIsEmpty() { XCTAssertEqual(texts("  \n\n\t\n"), []) }
    func testEmptyInput() { XCTAssertEqual(AnsiText.trimBlankLines([]), []) }
    func testIndentOfFirstTextLineKept() { XCTAssertEqual(texts("\n\n   x"), ["   x"]) }

    func testStyledTextKept() {
        let runs = AnsiText.trimBlankLines(AnsiText.parse("\n\u{1B}[31mred\u{1B}[0m plain\n\n"))
        XCTAssertEqual(runs.map(\.text), ["red", " plain"])
        XCTAssertEqual(runs[0].style.fg, .palette(1))
        XCTAssertEqual(runs[1].style, .plain)
    }

    func testLineSplitInsideRun() {
        let runs = AnsiText.trimBlankLines(AnsiText.parse("\u{1B}[1m\n\nbold\n\n\u{1B}[0m"))
        XCTAssertEqual(runs.map(\.text), ["bold"])
        XCTAssertTrue(runs[0].style.bold)
    }
}
