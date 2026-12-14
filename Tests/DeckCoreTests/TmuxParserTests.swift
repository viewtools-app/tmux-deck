import XCTest
@testable import DeckCore

final class TmuxParserTests: XCTestCase {
    func fixture(_ name: String) throws -> String {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    func testRealDevboxOutput() throws {
        let sessions = TmuxParser.parsePoll(try fixture("devbox-poll"))
        XCTAssertEqual(sessions.map(\.name),
                       ["acme-web_frontend-fixbug", "acme-web_frontend-fixbug2", "acme-web_frontend-test",
                        "personal-demo-project"])
        let fixbug = sessions[0]
        XCTAssertEqual(fixbug.id, "$9")
        XCTAssertEqual(fixbug.attached, 1)
        XCTAssertEqual(fixbug.windows, 1)
        XCTAssertEqual(fixbug.activity, Date(timeIntervalSince1970: 1791865923))
        XCTAssertEqual(fixbug.panes.map(\.id), ["%9"])
        XCTAssertEqual(fixbug.panes[0].label, .claude("2.1.296"))
        XCTAssertEqual(fixbug.panes[0].path, "/Users/me/Working/acme/web_frontend")
        XCTAssertEqual(sessions[2].panes[0].label, .idleShell("zsh"))
    }

    func testFreeFormFieldsKeepSeparator() throws {
        let sessions = TmuxParser.parsePoll(try fixture("edge-poll"))
        XCTAssertEqual(sessions.map(\.name), ["Tình 🎮 it's", "weird|~|name"])
        XCTAssertEqual(sessions[0].panes.map(\.path), ["/home/k/a b", "/home/k/x|~|y"])
    }

    func testMalformedAndOrphanLinesAreDropped() throws {
        let sessions = TmuxParser.parsePoll(try fixture("edge-poll"))
        XCTAssertFalse(sessions.contains { $0.id == "$3" })
        XCTAssertEqual(sessions.flatMap(\.panes).map(\.id), ["%1", "%2", "%3"])
    }

    func testPaneFlagsAndTarget() throws {
        let panes = TmuxParser.parsePoll(try fixture("edge-poll"))[0].panes
        XCTAssertEqual(panes[1].target, "1.0")
        XCTAssertFalse(panes[1].active)
        XCTAssertTrue(panes[1].dead)
    }

    func testPaneTitleIsUnescaped() throws {
        let panes = TmuxParser.parsePoll(try fixture("edge-poll"))[0].panes
        XCTAssertEqual(panes.map(\.title), ["✳ Bài tập a|~|b \\z", ""])
        XCTAssertEqual(panes.map(\.command), ["claude", "bash"])
    }

    func testRealDevboxTitles() throws {
        let titles = TmuxParser.parsePoll(try fixture("devbox-poll")).flatMap(\.panes).map(\.title)
        XCTAssertTrue(titles.contains("✳ Claude Code"), "\(titles)")
    }

    func testUnescape() {
        XCTAssertEqual(TmuxParser.unescapeQuoted(#"a\|~\|b\ \$x\ \"q\"\ \\z"#), #"a|~|b $x "q" \z"#)
        XCTAssertEqual(TmuxParser.unescapeQuoted("plain"), "plain")
        XCTAssertEqual(TmuxParser.unescapeQuoted(#"end\"#), #"end\"#)
    }

    func testWindowsSection() throws {
        let sessions = TmuxParser.parsePoll(try fixture("windows-poll"))
        XCTAssertEqual(sessions.map(\.name), ["ghost", "solo", "web app"])
        let web = sessions[2]
        XCTAssertEqual(web.windowList.map(\.index), [0, 3])
        XCTAssertEqual(web.windowList.map(\.name), ["edit|~|x", "logs"])
        XCTAssertEqual(web.windowList.map(\.active), [false, true])
        XCTAssertTrue(web.windowList[0].layout.hasPrefix(#"{"V":2,"L":{"t":"h""#))
        XCTAssertEqual(sessions[1].windowList, [Window(index: 1, name: "my shell", layout: "b25d,80x24,0,0,3", active: true)])
    }

    func testMalformedAndOrphanWindowLinesAreDropped() throws {
        let sessions = TmuxParser.parsePoll(try fixture("windows-poll"))
        XCTAssertEqual(sessions[0].windowList, [])
        XCTAssertEqual(sessions.flatMap(\.windowList).count, 3)
    }

    func testOutputWithoutWindowsSection() throws {
        XCTAssertTrue(TmuxParser.parsePoll(try fixture("devbox-poll")).allSatisfy(\.windowList.isEmpty))
    }

    func testEmptyOutput() {
        XCTAssertEqual(TmuxParser.parsePoll(""), [])
    }

    func testLabels() {
        XCTAssertEqual(PaneLabel("zsh"), .idleShell("zsh"))
        XCTAssertEqual(PaneLabel("-zsh"), .idleShell("zsh"))
        XCTAssertEqual(PaneLabel("fish"), .idleShell("fish"))
        XCTAssertEqual(PaneLabel("2.1.296"), .claude("2.1.296"))
        XCTAssertEqual(PaneLabel("claude"), .claude(nil))
        XCTAssertEqual(PaneLabel("vim"), .command("vim"))
        XCTAssertEqual(PaneLabel("2.1.296").text, "claude 2.1.296")
        XCTAssertEqual(PaneLabel("zsh").text, "idle shell")
    }

    func testCaptureSplitsByPane() {
        let out = "\u{1E}%1\nline a\nline b\n\u{1E}%2\n\n\u{1E}%3\nx\n"
        XCTAssertEqual(TmuxParser.parseCapture(out), ["%1": "line a\nline b", "%2": "", "%3": "x"])
    }
}
