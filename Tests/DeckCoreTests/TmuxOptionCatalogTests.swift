import XCTest
@testable import DeckCore

final class TmuxOptionCatalogTests: XCTestCase {
    func fixture(_ name: String) throws -> String {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    func catalog(_ name: String) throws -> [TmuxOption] { TmuxOptionCatalog.parse(try fixture(name)) }

    func option(_ list: [TmuxOption], _ name: String) throws -> TmuxOption {
        try XCTUnwrap(list.first { $0.name == name }, name)
    }

    func testCountsPerScopeDevbox() throws {
        let list = try catalog("devbox-options")
        XCTAssertEqual(Set(list.map(\.name)).count, list.count, "each option once (arrays merged)")
        XCTAssertGreaterThan(list.filter { $0.scope == .server }.count, 15)
        XCTAssertGreaterThan(list.filter { $0.scope == .session }.count, 40)
        XCTAssertGreaterThan(list.filter { $0.scope == .window }.count, 50)
    }

    func testOlderTmuxHasFewerOptions() throws {
        XCTAssertLessThan(try catalog("wslbox-options").count, try catalog("devbox-options").count)
    }

    func testKindsAndDefaults() throws {
        let list = try catalog("devbox-options")
        XCTAssertEqual(try option(list, "mouse"), TmuxOption(scope: .session, name: "mouse", defaultValue: "off", kind: .flag))
        XCTAssertEqual(try option(list, "history-limit").kind, .number)
        XCTAssertEqual(try option(list, "history-limit").defaultValue, "2000")
        XCTAssertEqual(try option(list, "prefix").kind, .text)
        XCTAssertEqual(try option(list, "mode-keys").kind, .choice(["emacs", "vi"]))
        XCTAssertEqual(try option(list, "mode-keys").scope, .window)
        XCTAssertEqual(try option(list, "status-position").kind, .choice(["top", "bottom"]))
        XCTAssertEqual(try option(list, "set-clipboard").kind, .choice(["on", "external", "off"]))
        XCTAssertEqual(try option(list, "set-clipboard").scope, .server)
    }

    func testQuotedAndEmptyValues() throws {
        let list = try catalog("devbox-options")
        XCTAssertEqual(try option(list, "status-left").defaultValue, "[#{session_name}] ")
        XCTAssertEqual(try option(list, "word-separators").defaultValue, ##"!"#$%&'()*+,-./:;<=>?@[\]^`{|}~"##)
        XCTAssertEqual(try option(list, "default-command").defaultValue, "")
        XCTAssertEqual(try option(list, "default-command").kind, .text)
    }

    func testArraysAreReadOnly() throws {
        let list = try catalog("devbox-options")
        let env = try option(list, "update-environment")
        XCTAssertEqual(env.kind, .array)
        XCTAssertTrue(env.defaultValue.hasPrefix("DISPLAY\nKRB5CCNAME"))
        XCTAssertEqual(try option(list, "user-keys").kind, .array, "empty array prints just the name")
    }

    func testUnquote() {
        XCTAssertEqual(TmuxOptionCatalog.unquote(#""a \"b\" \\c""#), #"a "b" \c"#)
        XCTAssertEqual(TmuxOptionCatalog.unquote("''"), "")
        XCTAssertEqual(TmuxOptionCatalog.unquote("plain"), "plain")
    }
}
