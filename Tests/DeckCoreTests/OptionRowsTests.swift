import XCTest
@testable import DeckCore

final class OptionRowsTests: XCTestCase {
    let catalog = [
        TmuxOption(scope: .server, name: "set-clipboard", defaultValue: "external", kind: .choice(["on", "external", "off"])),
        TmuxOption(scope: .session, name: "mouse", defaultValue: "off", kind: .flag),
        TmuxOption(scope: .session, name: "history-limit", defaultValue: "2000", kind: .number),
        TmuxOption(scope: .window, name: "mode-keys", defaultValue: "emacs", kind: .choice(["emacs", "vi"])),
    ]
    let conf = TmuxConf("set -g mouse on\nset -s set-clipboard on\n")

    func testEffectiveValueAndIsSet() {
        let rows = OptionRows.make(catalog: catalog, conf: conf, search: "", onlyChanged: false)
        XCTAssertEqual(rows.map(\.option.name), ["set-clipboard", "mouse", "history-limit", "mode-keys"])
        XCTAssertEqual(rows.map(\.value), ["on", "on", "2000", "emacs"])
        XCTAssertEqual(rows.map(\.isSet), [true, true, false, false])
    }

    func testOnlyChanged() {
        XCTAssertEqual(OptionRows.make(catalog: catalog, conf: conf, search: "", onlyChanged: true).map(\.option.name),
                       ["set-clipboard", "mouse"])
    }

    func testSearchByName() {
        XCTAssertEqual(OptionRows.make(catalog: catalog, conf: conf, search: "MODE", onlyChanged: false).map(\.option.name),
                       ["mode-keys"])
    }

    func testFileOnlyOptionsUnknownToThisTmuxAreListed() {
        let rows = OptionRows.make(catalog: catalog, conf: TmuxConf("set -g no-such-opt 1\n"), search: "", onlyChanged: true)
        XCTAssertEqual(rows.map(\.option.name), ["no-such-opt"])
        XCTAssertEqual(rows.first?.unknown, true)
    }
}
