import XCTest
@testable import DeckCore

final class AnsiTextTests: XCTestCase {
    private func parse(_ s: String) -> [TermRun] { AnsiText.parse(s) }
    private func style(_ build: (inout TermStyle) -> Void) -> TermStyle {
        var s = TermStyle.plain
        build(&s)
        return s
    }
    private let e = "\u{1B}"

    func testPlainInputIsOnePlainRun() {
        XCTAssertEqual(parse("hello\nworld\tx"), [TermRun(text: "hello\nworld\tx", style: .plain)])
        XCTAssertEqual(parse(""), [])
    }

    func testResetForms() {
        XCTAssertEqual(parse("\(e)[1ma\(e)[0mb"), [
            TermRun(text: "a", style: style { $0.bold = true }),
            TermRun(text: "b", style: .plain)])
        XCTAssertEqual(parse("\(e)[1ma\(e)[mb").last?.style, .plain)
    }

    func testAttributesOnAndOff() {
        let pairs: [(Int, Int, WritableKeyPath<TermStyle, Bool>)] = [
            (1, 22, \.bold), (2, 22, \.dim), (3, 23, \.italic), (4, 24, \.underline),
            (7, 27, \.inverse), (9, 29, \.strikethrough), (21, 24, \.underline)]
        for (on, off, key) in pairs {
            let runs = parse("\(e)[\(on)ma\(e)[\(off)mb")
            XCTAssertTrue(runs[0].style[keyPath: key], "code \(on)")
            XCTAssertEqual(runs[1].style, .plain, "code \(off)")
        }
    }

    func testUnderlineSubParameters() {
        XCTAssertTrue(parse("\(e)[4:3ma")[0].style.underline)
        XCTAssertEqual(parse("\(e)[4ma\(e)[4:0mb")[1].style, .plain)
    }

    func testBasicAndBrightColours() {
        XCTAssertEqual(parse("\(e)[31ma")[0].style.fg, .palette(1))
        XCTAssertEqual(parse("\(e)[37ma")[0].style.fg, .palette(7))
        XCTAssertEqual(parse("\(e)[41ma")[0].style.bg, .palette(1))
        XCTAssertEqual(parse("\(e)[90ma")[0].style.fg, .palette(8))
        XCTAssertEqual(parse("\(e)[97ma")[0].style.fg, .palette(15))
        XCTAssertEqual(parse("\(e)[100ma")[0].style.bg, .palette(8))
        XCTAssertEqual(parse("\(e)[107ma")[0].style.bg, .palette(15))
        let r = parse("\(e)[31;42ma\(e)[39mb\(e)[49mc")
        XCTAssertEqual(r[1].style, style { $0.bg = .palette(2) })
        XCTAssertEqual(r[2].style, .plain)
    }

    func testExtendedColours() {
        XCTAssertEqual(parse("\(e)[38;5;200ma")[0].style.fg, .palette(200))
        XCTAssertEqual(parse("\(e)[48;5;17ma")[0].style.bg, .palette(17))
        XCTAssertEqual(parse("\(e)[38;2;1;2;3ma")[0].style.fg, .rgb(1, 2, 3))
        XCTAssertEqual(parse("\(e)[48;2;4;5;6ma")[0].style.bg, .rgb(4, 5, 6))
        XCTAssertEqual(parse("\(e)[38:5:200ma")[0].style.fg, .palette(200))
        XCTAssertEqual(parse("\(e)[38:2:1:2:3ma")[0].style.fg, .rgb(1, 2, 3))
        XCTAssertEqual(parse("\(e)[38:2::1:2:3ma")[0].style.fg, .rgb(1, 2, 3))
        XCTAssertEqual(parse("\(e)[48:2::4:5:6ma")[0].style.bg, .rgb(4, 5, 6))
        // extended colour followed by more attributes in the same sequence
        let s = parse("\(e)[38;5;9;1ma")[0].style
        XCTAssertEqual(s.fg, .palette(9))
        XCTAssertTrue(s.bold)
    }

    func testMalformedExtendedColourDoesNotCrash() {
        XCTAssertEqual(parse("\(e)[38ma"), [TermRun(text: "a", style: .plain)])
        XCTAssertEqual(parse("\(e)[38;5ma"), [TermRun(text: "a", style: .plain)])
        XCTAssertEqual(parse("\(e)[38;2;1;2ma"), [TermRun(text: "a", style: .plain)])
        XCTAssertEqual(parse("\(e)[38;9;1ma"), [TermRun(text: "a", style: .plain)])
        XCTAssertEqual(parse("\(e)[38;5;300ma"), [TermRun(text: "a", style: .plain)])
        // processing of that sequence ends: the trailing 1 is not applied
        for seq in ["38;5;300;1", "38;2;1;2;300;1"] {
            let st = parse("\(e)[\(seq)ma")[0].style
            XCTAssertFalse(st.bold, seq)
            XCTAssertNil(st.fg, seq)
        }
    }

    func testUnknownAndUnderlineColourCodesIgnored() {
        XCTAssertEqual(parse("\(e)[99999ma"), [TermRun(text: "a", style: .plain)])
        XCTAssertEqual(parse("\(e)[58;5;1ma"), [TermRun(text: "a", style: .plain)])
        XCTAssertEqual(parse("\(e)[58;2;1;2;3;1ma")[0].style.bold, true)
        XCTAssertEqual(parse("\(e)[59ma"), [TermRun(text: "a", style: .plain)])
    }

    func testStripsNonSgrEscapes() {
        XCTAssertEqual(parse("a\(e)[Kb"), [TermRun(text: "ab", style: .plain)])
        XCTAssertEqual(parse("a\(e)[2;3Hb"), [TermRun(text: "ab", style: .plain)])
        XCTAssertEqual(parse("a\(e)]8;;http://x\u{07}link\(e)]8;;\u{07}b").map(\.text).joined(), "alinkb")
        XCTAssertEqual(parse("a\(e)]8;;http://x\(e)\\link\(e)]8;;\(e)\\b").map(\.text).joined(), "alinkb")
        XCTAssertEqual(parse("a\(e)]0;title never ends"), [TermRun(text: "a", style: .plain)])
        XCTAssertEqual(parse("a\(e)"), [TermRun(text: "a", style: .plain)])
        XCTAssertEqual(parse("a\(e)(Bb"), [TermRun(text: "ab", style: .plain)])
    }

    func testAbortedCsiDoesNotSwallowNextCharacter() {
        let red = TermStyle.plain
        XCTAssertEqual(parse("a\(e)[3\(e)[0mb").map(\.text).joined(), "ab")
        XCTAssertEqual(parse("a\(e)[\nb"), [TermRun(text: "a\nb", style: red)])
        XCTAssertEqual(parse("a\(e)\nb"), [TermRun(text: "a\nb", style: red)])
        // the second ESC starts a new sequence that is applied
        XCTAssertEqual(parse("\(e)[3\(e)[1ma")[0].style.bold, true)
    }

    func testPrivatePrefixCsiIsNotSgr() {
        XCTAssertEqual(parse("x\(e)[>4;2my"), [TermRun(text: "xy", style: .plain)])
        XCTAssertEqual(parse("x\(e)[?1my"), [TermRun(text: "xy", style: .plain)])
    }

    func testHiddenAttribute() {
        XCTAssertTrue(parse("\(e)[8ma")[0].style.hidden)
        XCTAssertFalse(parse("\(e)[8m\(e)[28ma")[0].style.hidden)
        XCTAssertFalse(parse("\(e)[8m\(e)[0ma")[0].style.hidden)
        XCTAssertEqual(parse("\(e)[8mab")[0].text, "ab")
    }

    func testControlCharacters() {
        XCTAssertEqual(parse("a\rb\u{07}c\u{08}d"), [TermRun(text: "abcd", style: .plain)])
        XCTAssertEqual(parse("a\tb\nc"), [TermRun(text: "a\tb\nc", style: .plain)])
    }

    func testStyleCarriesAcrossNewlinesAndStartsFresh() {
        let runs = parse("\(e)[32mone\ntwo")
        XCTAssertEqual(runs, [TermRun(text: "one\ntwo", style: style { $0.fg = .palette(2) })])
        XCTAssertEqual(parse("plain")[0].style, .plain)
    }

    func testAdjacentEqualRunsMerge() {
        XCTAssertEqual(parse("a\(e)[31m\(e)[31mb\(e)[Kc"),
                       [TermRun(text: "a", style: .plain),
                        TermRun(text: "bc", style: style { $0.fg = .palette(1) })])
        XCTAssertEqual(parse("a\(e)[1m\(e)[22mb"), [TermRun(text: "ab", style: .plain)])
    }

    func testPalette() {
        func t(_ i: UInt8) -> [UInt8] { let c = TermPalette.rgb(i); return [c.r, c.g, c.b] }
        XCTAssertEqual(t(0), [0, 0, 0])
        XCTAssertEqual(t(9), [255, 0, 0])
        XCTAssertEqual(t(16), [0, 0, 0])
        XCTAssertEqual(t(21), [0, 0, 255])
        XCTAssertEqual(t(196), [255, 0, 0])
        XCTAssertEqual(t(231), [255, 255, 255])
        XCTAssertEqual(t(232), [8, 8, 8])
        XCTAssertEqual(t(255), [238, 238, 238])
    }
}
