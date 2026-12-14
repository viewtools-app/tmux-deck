import XCTest
@testable import DeckCore

final class RestoreCommandTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-restore-\(UUID().uuidString)")
        let bin = dir.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        // Fake tmux: appends each call's argv (NUL-separated, one call per line), answers `display` with
        // $TD_DISPLAY, fails the call whose 1-based number is $TD_FAIL_AT.
        try write(bin.appendingPathComponent("tmux"), """
        #!/bin/sh
        n=$(( $(cat "$TD_OUT/count" 2>/dev/null || echo 0) + 1 )); echo $n > "$TD_OUT/count"
        printf '%s\\0' "$@" >> "$TD_OUT/calls"; echo >> "$TD_OUT/calls"
        [ "$n" = "$TD_FAIL_AT" ] && { echo "fake failure at $n" >&2; exit 1; }
        [ "$1" = display ] && echo "$TD_DISPLAY"
        exit 0
        """)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func write(_ url: URL, _ s: String) throws {
        try s.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    struct Run { let status: Int32; let stderr: String; let calls: [[String]] }

    func run(_ cmd: String, display: String = "0", failAt: Int = 0) throws -> Run {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", cmd]
        p.environment = ["PATH": dir.appendingPathComponent("bin").path + ":/usr/bin:/bin", "TD_OUT": dir.path,
                         "HOME": "/home/fake", "TD_DISPLAY": display, "TD_FAIL_AT": String(failAt)]
        let err = Pipe()
        p.standardError = err
        try p.run(); p.waitUntilExit()
        let raw = (try? String(contentsOf: dir.appendingPathComponent("calls"), encoding: .utf8)) ?? ""
        let calls = raw.split(separator: "\n").map { $0.split(separator: "\0").map(String.init) }
        return Run(status: p.terminationStatus, stderr: String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self),
                   calls: calls)
    }

    func snap(_ name: String = "web app", firstIndex: Int = 0, path: String = "/tmp") -> SessionSnapshot {
        SessionSnapshot(name: name, created: .distantPast, savedAt: .distantPast, windows: [
            WindowSnapshot(index: firstIndex, name: "edit", layout: "LAYOUT", active: false,
                           panes: [PaneSnapshot(path: path, active: false), PaneSnapshot(path: "/usr", active: true)]),
            WindowSnapshot(index: firstIndex + 3, name: "logs", layout: "L2", active: true,
                           panes: [PaneSnapshot(path: "/var", active: true)]),
        ])
    }

    func testCallSequence() throws {
        let r = try run(TmuxCommands.restore(snap()), display: "0")
        XCTAssertEqual(r.status, 0, r.stderr)
        XCTAssertEqual(r.calls, [
            ["new-session", "-d", "-s", "web app", "-n", "edit", "-c", "/tmp"],
            ["display", "-p", "-t", "=web app:", "#{window_index}"],
            ["display", "-p", "-t", "=web app:", "#{pane_index}"],
            ["split-window", "-d", "-t", "=web app:0.0", "-c", "/usr"],
            ["new-window", "-d", "-t", "=web app:3", "-n", "logs", "-c", "/var"],
            ["select-layout", "-t", "=web app:0", "LAYOUT"],
            ["select-pane", "-t", "=web app:0.1"],
            ["select-window", "-t", "=web app:3"],
        ])
    }

    func testBaseIndexDifferenceMovesFirstWindowAndOffsetsPanes() throws {
        // Server says base-index / pane-base-index = 1, snapshot window starts at 0.
        let r = try run(TmuxCommands.restore(snap()), display: "1")
        XCTAssertEqual(r.status, 0, r.stderr)
        XCTAssertTrue(r.calls.contains(["move-window", "-s", "=web app:", "-t", "=web app:0"]))
        XCTAssertTrue(r.calls.contains(["split-window", "-d", "-t", "=web app:0.1", "-c", "/usr"]))
        XCTAssertTrue(r.calls.contains(["select-pane", "-t", "=web app:0.2"]))
    }

    func testMissingDirectoryFallsBackToHome() throws {
        let r = try run(TmuxCommands.restore(snap(path: "/definitely/not/here")))
        XCTAssertEqual(r.calls.first?.last, "/home/fake")
    }

    func testOddNamesAndPathsStayOneArgument() throws {
        for name in ["it's", "$(touch /tmp/td-pwned)", "`id`", "a b;c", "Tình 🎮", "\"q\"\\"] {
            let path = dir.appendingPathComponent(name.replacingOccurrences(of: "/", with: "_")).path
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: dir.appendingPathComponent("calls"))
            try? FileManager.default.removeItem(at: dir.appendingPathComponent("count"))
            let r = try run(TmuxCommands.restore(snap(name, path: path)))
            XCTAssertEqual(r.status, 0, name)
            XCTAssertEqual(r.calls.first, ["new-session", "-d", "-s", name, "-n", "edit", "-c", path], name)
            XCTAssertTrue(r.calls.contains(["select-pane", "-t", "=\(name):0.1"]), name)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: "/tmp/td-pwned"))
    }

    func testMiddleFailureRollsBack() throws {
        // Call 4 = split-window.
        let r = try run(TmuxCommands.restore(snap()), failAt: 4)
        XCTAssertEqual(r.status, 1)
        XCTAssertEqual(r.stderr.trimmingCharacters(in: .whitespacesAndNewlines), "fake failure at 4")
        XCTAssertEqual(r.calls.count, 5)
        XCTAssertEqual(r.calls.last, ["kill-session", "-t", "=web app"])
    }

    func testBestEffortStepsDoNotFail() throws {
        // Call 6 = select-layout.
        let r = try run(TmuxCommands.restore(snap()), failAt: 6)
        XCTAssertEqual(r.status, 0)
        XCTAssertEqual(r.stderr, "")
        XCTAssertEqual(r.calls.count, 8)
        XCTAssertFalse(r.calls.contains { $0.first == "kill-session" })
    }

    func testSinglePaneSession() throws {
        let s = SessionSnapshot(name: "solo", created: .distantPast, savedAt: .distantPast, windows: [
            WindowSnapshot(index: 0, name: "w", layout: "L", active: true, panes: [PaneSnapshot(path: "/tmp", active: true)]),
        ])
        let r = try run(TmuxCommands.restore(s))
        XCTAssertEqual(r.status, 0)
        XCTAssertEqual(r.calls.map(\.first), ["new-session", "display", "display", "select-window"])
    }

    func testSyntaxUnderSh() throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-n", "-c", TmuxCommands.restore(snap("x'y"))]
        try p.run(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0)
    }
}

/// Real tmux on a private socket directory. `TD_LIVE=1 swift test --filter RestoreLiveTests`
final class RestoreLiveTests: XCTestCase {
    func tmux(_ env: [String: String], _ cmd: String) throws -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", cmd]
        p.environment = env
        let out = Pipe()
        p.standardOutput = out
        p.standardError = out
        try p.run(); p.waitUntilExit()
        return (p.terminationStatus, String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }

    func testRestoreOnRealTmux() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TD_LIVE"] == "1")
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("td-live-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let env = ["PATH": "/usr/bin:/bin", "HOME": tmp.path, "TMUX_TMPDIR": tmp.path]
        defer {
            _ = try? tmux(env, TmuxCommands.pathPrefix + "tmux kill-server")
            try? FileManager.default.removeItem(at: tmp)
        }
        let poll = { () throws -> [Session] in TmuxParser.parsePoll(try self.tmux(env, TmuxCommands.poll).1) }

        // Build a session, snapshot it, kill the server, restore under pane-base-index 1.
        let setup = TmuxCommands.pathPrefix + """
        tmux new-session -d -s 'a b' -n edit -c /tmp -x 120 -y 40 && tmux split-window -h -t '=a b:0' -c /usr \
        && tmux split-window -v -t '=a b:0.1' -c /var && tmux new-window -t '=a b:4' -n 'my logs' -c /tmp \
        && tmux select-window -t '=a b:0' && tmux select-pane -t '=a b:0.1'
        """
        XCTAssertEqual(try tmux(env, setup).0, 0)
        let before = try XCTUnwrap(poll().first)
        let snap = try XCTUnwrap(SessionSnapshot(before, at: Date()))
        _ = try tmux(env, TmuxCommands.pathPrefix + "tmux kill-server")

        let gone = tmp.appendingPathComponent("gone").path
        let edited = SessionSnapshot(name: snap.name, created: snap.created, savedAt: snap.savedAt, windows: [
            snap.windows[0],
            WindowSnapshot(index: 4, name: "my logs", layout: snap.windows[1].layout, active: false,
                           panes: [PaneSnapshot(path: gone, active: true)]),
        ])
        try "set -g pane-base-index 1\nset -g base-index 1\n".write(to: tmp.appendingPathComponent(".tmux.conf"),
                                                                     atomically: true, encoding: .utf8)
        let r = try tmux(env, TmuxCommands.restore(edited))
        XCTAssertEqual(r.0, 0, r.1)

        let after = try XCTUnwrap(poll().first)
        XCTAssertEqual(after.name, "a b")
        XCTAssertEqual(after.windowList.map(\.index), [0, 4])
        XCTAssertEqual(after.windowList.map(\.name), ["edit", "my logs"])
        XCTAssertEqual(after.windowList.map(\.active), [true, false])
        let w0 = after.panes.filter { $0.window == 0 }.sorted { $0.index < $1.index }
        XCTAssertEqual(w0.map(\.index), [1, 2, 3], "pane-base-index 1 applied")
        XCTAssertEqual(w0.map { URL(fileURLWithPath: $0.path).resolvingSymlinksInPath().path },
                       ["/private/tmp", "/usr", "/private/var"].map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path })
        XCTAssertEqual(w0.map(\.active), [false, true, false])
        XCTAssertEqual(after.panes.first { $0.window == 4 }.map { URL(fileURLWithPath: $0.path).resolvingSymlinksInPath().path },
                       tmp.resolvingSymlinksInPath().path, "missing dir → $HOME")
        // Same split geometry (pane sizes) as before.
        let geometry = TmuxCommands.pathPrefix + "tmux list-panes -t '=a b:0' -F '#{pane_width}x#{pane_height}'"
        XCTAssertEqual(try tmux(env, geometry).1, "60x40\n59x20\n59x19\n")
    }
}
