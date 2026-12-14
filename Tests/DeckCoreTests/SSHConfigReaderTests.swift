import XCTest
@testable import DeckCore

final class SSHConfigReaderTests: XCTestCase {
    let config = """
    # comment Host fake
    Host devbox
        HostName 10.0.0.1
        User me
    Host desktop winbox windows
      Port 22
    host lower-case
    \tHost\tindented-tab
    Host=equals-form
    Host *
        ServerAliveInterval 30
    Host *.lan bad? !negated real-one
    Match host foo
    Host devbox
    Host wslbox devbox2
    """

    func testFirstAliasPerLineInOrderWithoutPatternsOrDuplicates() {
        XCTAssertEqual(SSHConfigReader.hosts(in: config),
                       ["devbox", "desktop", "lower-case", "indented-tab", "equals-form", "real-one", "wslbox"])
    }

    func testEmpty() {
        XCTAssertEqual(SSHConfigReader.hosts(in: ""), [])
    }

    func testHostNameDirectiveIsNotAHost() {
        XCTAssertEqual(SSHConfigReader.hosts(in: "Host a\n  HostName b\n  HostKeyAlias c\n"), ["a"])
    }
}
