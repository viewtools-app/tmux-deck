import XCTest
@testable import DeckCore

final class SearchMatchTests: XCTestCase {
    var defaults: UserDefaults!
    let suite = "td-search-\(UUID().uuidString)"
    override func setUp() { defaults = UserDefaults(suiteName: suite) }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func session(_ name: String, command: String = "zsh") -> Session {
        Session(id: "$" + name, name: name, attached: 0, activity: .distantPast, created: .distantPast, windows: 1,
                panes: [Pane(id: "%" + name, sessionID: "$" + name, window: 0, index: 0, active: true, dead: false,
                             command: command, path: "/")])
    }

    func names(_ search: String) -> [String] {
        let states: [String: HostState] = [
            LocalHost.id: .online([session("alpha", command: "vim")], at: .distantPast),
            "devbox": .online([session("beta", command: "Café"), session("gamma")], at: .distantPast),
        ]
        return SidebarModel.sections(hosts: [LocalHost.id, "devbox"], states: states,
                                     hidden: HiddenStore(defaults: defaults), unlocked: false, search: search)
            .flatMap { $0.rows.map(\.session.name) }
    }

    func testMatchesName() { XCTAssertEqual(names("alp"), ["alpha"]) }
    func testMatchesHost() { XCTAssertEqual(names("devb"), ["beta", "gamma"]) }
    func testMatchesLocalDisplayName() { XCTAssertEqual(names("this mac"), ["alpha"]) }
    func testMatchesCommandCaseAndDiacriticInsensitive() {
        XCTAssertEqual(names("VIM"), ["alpha"])
        XCTAssertEqual(names("cafe"), ["beta"])
    }
    func testMatchesPaneLabel() {
        // Claude Code's process name is its version; the label text is "claude <version>"
        let states: [String: HostState] = [
            "devbox": .online([session("w", command: "2.1.296"), session("x")], at: .distantPast)]
        let found = SidebarModel.sections(hosts: ["devbox"], states: states, hidden: HiddenStore(defaults: defaults),
                                          unlocked: false, search: "claude").flatMap { $0.rows.map(\.session.name) }
        XCTAssertEqual(found, ["w"])
    }
    func testNoMatch() { XCTAssertEqual(names("zzz"), []) }
}
