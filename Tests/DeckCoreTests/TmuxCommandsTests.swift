import XCTest
@testable import DeckCore

final class ShellQuoteTests: XCTestCase {
    func testPlain() { XCTAssertEqual(Shell.quote("abc"), "'abc'") }
    func testApostrophe() { XCTAssertEqual(Shell.quote("it's"), "'it'\\''s'") }
    func testEmpty() { XCTAssertEqual(Shell.quote(""), "''") }
}

final class RemotePathTests: XCTestCase {
    func testAbsolute() { XCTAssertEqual(RemotePath("/srv/a b")?.shellWord, "'/srv/a b'") }
    func testHome() { XCTAssertEqual(RemotePath("~/Working/x")?.shellWord, "\"$HOME\"/'Working/x'") }
    func testBareHome() { XCTAssertEqual(RemotePath("~")?.shellWord, "\"$HOME\"") }
    func testRejected() {
        XCTAssertNil(RemotePath("~other/x"))
        XCTAssertNil(RemotePath("relative/x"))
        XCTAssertNil(RemotePath(""))
    }
}

/// Runs the FINAL ssh command via /bin/sh as Ghostty would, with fake `ssh` and `tmux`.
/// Fake ssh runs its last arg (the remote command) with /bin/sh; fake tmux writes argv (NUL-separated) to a file.
/// This proves both quoting layers: local shell and remote shell.
final class TwoLayerQuotingTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-\(UUID().uuidString)")
        let bin = dir.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try write(bin.appendingPathComponent("ssh"), """
        #!/bin/sh
        printf '%s\\0' "$@" > "$TD_OUT/ssh-argv"
        for a; do last="$a"; done
        TD_VIA_SSH=1 exec /bin/sh -c "$last"
        """)
        try write(bin.appendingPathComponent("tmux"), """
        #!/bin/sh
        [ "$TD_VIA_SSH" = 1 ] || exit 99
        printf '%s\\0' "$@" > "$TD_OUT/tmux-argv"
        """)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func write(_ url: URL, _ s: String) throws {
        try s.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    /// Runs the command and checks ssh got exactly 4 args [-t, --, host, remote]: the remote command is ONE arg.
    func run(_ cmd: String) throws {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("ssh-argv"))
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", cmd]
        p.environment = ["PATH": dir.appendingPathComponent("bin").path + ":/usr/bin:/bin",
                         "TD_OUT": dir.path, "HOME": "/tmp/fakehome"]
        try p.run(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0, cmd)
        XCTAssertEqual(try argv("ssh-argv").count, 4, cmd)
    }

    func argv(_ name: String) throws -> [String] {
        let data = try Data(contentsOf: dir.appendingPathComponent(name))
        return String(decoding: data, as: UTF8.self).split(separator: "\0", omittingEmptySubsequences: false)
            .dropLast().map(String.init)
    }

    let nasty = ["plain", "it's", "$(touch /tmp/td-pwned)", "`id`", "a b;c", "line1\nline2", "Tình 🎮", "\"q\"\\"]

    func testAttach() throws {
        for name in nasty {
            try run(SSHCommand.interactive(host: "devbox", remote: TmuxCommands.attach(name)))
            XCTAssertEqual(try argv("tmux-argv"), ["attach", "-t", "=" + name], name)
            XCTAssertEqual(try argv("ssh-argv").prefix(3), ["-t", "--", "devbox"])
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: "/tmp/td-pwned"))
    }

    func testRenameKill() throws {
        for name in nasty {
            try run(SSHCommand.interactive(host: "h", remote: TmuxCommands.rename(old: name, new: name + "2")))
            XCTAssertEqual(try argv("tmux-argv"), ["rename-session", "-t", "=" + name, name + "2"])
            try run(SSHCommand.interactive(host: "h", remote: TmuxCommands.kill(name)))
            XCTAssertEqual(try argv("tmux-argv"), ["kill-session", "-t", "=" + name])
        }
    }

    func testNewSession() throws {
        try run(SSHCommand.interactive(host: "h", remote: TmuxCommands.newSession(name: "x'y", dir: RemotePath("~/a b/$c")!)))
        XCTAssertEqual(try argv("tmux-argv"), ["new-session", "-A", "-s", "x'y", "-c", "/tmp/fakehome/a b/$c"])
    }

    func testPathPrefixPresent() {
        for cmd in [TmuxCommands.poll, TmuxCommands.attach("x")] {
            XCTAssertTrue(cmd.hasPrefix(TmuxCommands.pathPrefix))
        }
    }

    func testPollListsWindows() {
        XCTAssertTrue(TmuxCommands.poll.hasSuffix(
            " && echo ---TD--- && tmux list-windows -a -F "
            + "'#{session_id}|~|#{window_index}|~|#{window_active}|~|#{window_layout}|~|#{window_activity}|~|#{window_name}'"
            + " && echo ---TD--- && date +%s"))
    }

    func testTargetsAlwaysExact() {
        XCTAssertTrue(TmuxCommands.kill("x").contains("'=x'"))
        XCTAssertTrue(TmuxCommands.attach("x").contains("'=x'"))
        XCTAssertTrue(TmuxCommands.rename(old: "x", new: "y").contains("'=x'"))
    }

    func testCaptureQuotesPaneIDs() throws {
        try run(SSHCommand.interactive(host: "h", remote: TmuxCommands.capture(paneIDs: ["%12"])))
        XCTAssertEqual(try argv("tmux-argv"), ["capture-pane", "-p", "-e", "-J", "-S", "-40", "-t", "%12"])
    }
}
