import XCTest
@testable import DeckCore

final class TmuxConfTests: XCTestCase {
    func sampleConf() throws -> TmuxConf {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "devbox-tmux", withExtension: "conf", subdirectory: "Fixtures"))
        return TmuxConf(try String(contentsOf: url, encoding: .utf8))
    }

    func testReadsSampleConf() throws {
        let conf = try sampleConf()
        XCTAssertEqual(conf.value(of: "prefix"), "C-a")
        XCTAssertEqual(conf.value(of: "mouse"), "on")
        XCTAssertEqual(conf.value(of: "history-limit"), "200000")
        XCTAssertEqual(conf.value(of: "set-clipboard"), "on")
        XCTAssertNil(conf.value(of: "mode-keys"))
        XCTAssertNil(conf.value(of: "terminal-features"), "set -as (append) is not a plain assignment")
    }

    func testChangingAnExistingValueTouchesOnlyThatLine() throws {
        let conf = try sampleConf()
        let changed = conf.setting("mouse", to: "off", scope: .session)
        let before = conf.text.components(separatedBy: "\n"), after = changed.text.components(separatedBy: "\n")
        XCTAssertEqual(before.count, after.count)
        let diff = zip(before, after).filter { $0 != $1 }
        XCTAssertEqual(diff.map(\.1), ["set -g mouse off"])
        XCTAssertEqual(changed.value(of: "mouse"), "off")
    }

    func testNewOptionIsAppendedUnderMarkerOnce() throws {
        let conf = try sampleConf().setting("mode-keys", to: "vi", scope: .window).setting("base-index", to: "1", scope: .session)
        XCTAssertTrue(conf.text.hasSuffix("\n# Tmux Deck\nsetw -g mode-keys vi\nset -g base-index 1\n"), conf.text)
        XCTAssertEqual(conf.text.components(separatedBy: "# Tmux Deck").count, 2)
        XCTAssertEqual(conf.value(of: "mode-keys"), "vi")
    }

    func testSettingSameValueIsIdempotent() throws {
        let once = try sampleConf().setting("status-left", to: "[#S] ", scope: .session)
        XCTAssertEqual(once.setting("status-left", to: "[#S] ", scope: .session), once)
    }

    func testRemovingDeletesLinesButKeepsComments() throws {
        let conf = try sampleConf().removing("history-limit")
        XCTAssertNil(conf.value(of: "history-limit"))
        XCTAssertTrue(conf.text.contains("# navigation chuẩn"))
        XCTAssertEqual(conf.text.components(separatedBy: "\n").count, try sampleConf().text.components(separatedBy: "\n").count - 1)
    }

    func testRoundTripNastyValues() {
        for value in ["a b", "it's", #"say "hi""#, "$HOME", "#[fg=red]#S", "", #"back\slash"#, "C-a"] {
            let conf = TmuxConf("").setting("status-right", to: value, scope: .session)
            XCTAssertEqual(conf.value(of: "status-right"), value, conf.text)
        }
    }

    func testQuotedValuesInExistingFile() {
        let conf = TmuxConf("""
        set -g status-right "a \\"b\\" c"
        set -g status-left 'x y'
        # set -g mouse on
        set -t mysession mouse on
        set-option -g -q visual-bell both
        """)
        XCTAssertEqual(conf.value(of: "status-right"), #"a "b" c"#)
        XCTAssertEqual(conf.value(of: "status-left"), "x y")
        XCTAssertNil(conf.value(of: "mouse"), "comments and -t are ignored")
        XCTAssertEqual(conf.value(of: "visual-bell"), "both")
        XCTAssertEqual(conf.setting("visual-bell", to: "off", scope: .session).text.components(separatedBy: "\n")[4],
                       "set-option -g -q visual-bell off", "keeps command and flags")
    }

    func testLastAssignmentWins() {
        let conf = TmuxConf("set -g mouse on\nset -g mouse off\n")
        XCTAssertEqual(conf.value(of: "mouse"), "off")
        XCTAssertEqual(conf.setting("mouse", to: "on", scope: .session).text, "set -g mouse on\nset -g mouse on\n")
    }

    func testPrefixChangeUpdatesSendPrefixBinding() throws {
        let conf = try sampleConf().settingPrefix("C-Space")
        XCTAssertEqual(conf.value(of: "prefix"), "C-Space")
        XCTAssertTrue(conf.text.contains("\nbind C-Space send-prefix\n"))
        XCTAssertFalse(conf.text.contains("bind C-a send-prefix"))
        XCTAssertTrue(conf.text.contains("unbind C-b"))
    }

    func testPrefixBackToDefaultDropsUnbind() throws {
        let conf = try sampleConf().settingPrefix("C-b")
        XCTAssertFalse(conf.text.contains("unbind C-b"))
        XCTAssertTrue(conf.text.contains("bind C-b send-prefix"))
    }

    func testPrefixOnEmptyFileAddsUnbindAndBind() {
        let conf = TmuxConf("").settingPrefix("C-a")
        XCTAssertEqual(conf.value(of: "prefix"), "C-a")
        XCTAssertTrue(conf.text.contains("unbind C-b\n"))
        XCTAssertTrue(conf.text.contains("bind C-a send-prefix\n"))
    }
}
