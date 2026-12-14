import XCTest
@testable import DeckCore

/// Runs the read/apply commands via /bin/sh with a fake `tmux`:
/// `source-file` fails if the file contains BAD; `list-sessions` succeeds if TD_RUNNING=1; every call is logged.
final class TmuxConfCommandsTests: XCTestCase {
    var dir: URL!
    var home: URL { dir.appendingPathComponent("home") }
    var log: URL { dir.appendingPathComponent("log") }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-conf-\(UUID().uuidString)")
        let bin = dir.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let tmux = bin.appendingPathComponent("tmux")
        try """
        #!/bin/sh
        echo "$*" >> "$TD_LOG"
        while [ "$1" = -L ] || [ "$1" = -S ] || [ "$1" = -f ]; do shift 2; done
        case "$1" in
          source-file) grep -q BAD "$2" && { echo "$2:1: unknown option: BAD"; exit 1; }; exit 0 ;;
          list-sessions) [ "$TD_RUNNING" = 1 ]; exit $? ;;
          *) exit 0 ;;
        esac
        """.write(to: tmux, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmux.path)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func run(_ command: String, running: Bool = true) throws -> CommandResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command]
        p.environment = ["PATH": dir.appendingPathComponent("bin").path + ":/usr/bin:/bin", "HOME": home.path,
                         "TMPDIR": dir.path, "TD_LOG": log.path, "TD_RUNNING": running ? "1" : "0"]
        let out = Pipe(), err = Pipe()
        p.standardOutput = out; p.standardError = err
        try p.run(); p.waitUntilExit()
        return CommandResult(exit: p.terminationStatus,
                             stdout: String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self),
                             stderr: String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self),
                             timedOut: false)
    }

    var logLines: [String] { ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
    var conf: URL { home.appendingPathComponent(".tmux.conf") }
    func backups() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: home.path).filter { $0.hasPrefix(".tmux.conf.bak-") }
    }

    func testReadPrefersHomeTmuxConf() throws {
        try "set -g mouse on\n".write(to: conf, atomically: true, encoding: .utf8)
        let file = TmuxConfFile.parse(try run(TmuxConfCommands.read).stdout)
        XCTAssertEqual(file, TmuxConfFile(path: conf.path, content: "set -g mouse on\n", exists: true))
    }

    func testReadFallsBackToXDGThenDefault() throws {
        let xdg = home.appendingPathComponent(".config/tmux")
        try FileManager.default.createDirectory(at: xdg, withIntermediateDirectories: true)
        try "x\n".write(to: xdg.appendingPathComponent("tmux.conf"), atomically: true, encoding: .utf8)
        XCTAssertEqual(TmuxConfFile.parse(try run(TmuxConfCommands.read).stdout).path, xdg.path + "/tmux.conf")
        try FileManager.default.removeItem(at: xdg.appendingPathComponent("tmux.conf"))
        XCTAssertEqual(TmuxConfFile.parse(try run(TmuxConfCommands.read).stdout),
                       TmuxConfFile(path: conf.path, content: "", exists: false))
    }

    func testApplyBacksUpWritesExactBytesAndReloads() throws {
        try "old\n".write(to: conf, atomically: true, encoding: .utf8)
        let content = "# Tình 🎮 'q' \"d\" $HOME\nset -g mouse on\n"
        let r = try run(TmuxConfCommands.apply(path: conf.path, content: content, reload: true))
        XCTAssertEqual(r.exit, 0, r.stderr)
        XCTAssertEqual(try String(contentsOf: conf, encoding: .utf8), content)
        XCTAssertEqual(try backups().count, 1)
        XCTAssertTrue(logLines.contains("source-file \(conf.path)"), "\(logLines)")
        XCTAssertTrue(logLines.contains { $0.hasPrefix("-S \(dir.path)/tmux-deck.") }, "checked on a separate server: \(logLines)")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("tmux-deck.") }, [],
                       "temp dir (file + socket) removed")
    }

    func testInvalidConfigStopsBeforeTouchingFile() throws {
        try "old\n".write(to: conf, atomically: true, encoding: .utf8)
        let r = try run(TmuxConfCommands.apply(path: conf.path, content: "set -g BAD on\n", reload: true))
        XCTAssertEqual(ApplyFailure(exit: r.exit), .invalidConfig)
        XCTAssertTrue(r.stderr.contains("unknown option: BAD"), r.stderr)
        XCTAssertEqual(try String(contentsOf: conf, encoding: .utf8), "old\n")
        XCTAssertEqual(try backups(), [])
    }

    func testNoReloadWhenServerNotRunningOrNotRequested() throws {
        _ = try run(TmuxConfCommands.apply(path: conf.path, content: "a\n", reload: true), running: false)
        XCTAssertFalse(logLines.contains("source-file \(conf.path)"))
        try? FileManager.default.removeItem(at: log)
        _ = try run(TmuxConfCommands.apply(path: conf.path, content: "a\n", reload: false))
        XCTAssertFalse(logLines.contains { $0.hasPrefix("list-sessions") })
    }

    func testNewFileNeedsNoBackupAndCreatesParentDir() throws {
        let path = home.path + "/.config/tmux/tmux.conf"
        let r = try run(TmuxConfCommands.apply(path: path, content: "x\n", reload: false))
        XCTAssertEqual(r.exit, 0, r.stderr)
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), "x\n")
    }

    func testFailureMessages() {
        XCTAssertEqual(ApplyFailure(exit: 11), .invalidConfig)
        XCTAssertNil(ApplyFailure(exit: 0))
        XCTAssertEqual(ApplyFailure(exit: 14)?.message, "File saved, but reloading the running tmux failed")
    }
}

final class ConfHostGuardTests: XCTestCase {
    func testStaleLoadIsDropped() {
        // host switched A -> B while A's load was in flight
        XCTAssertFalse(ConfHostGuard.shouldApply(startedFor: "a", current: "b", loadID: 1, latestID: 2, cancelled: false))
        // same host but a newer reload superseded it
        XCTAssertFalse(ConfHostGuard.shouldApply(startedFor: "a", current: "a", loadID: 1, latestID: 2, cancelled: false))
        XCTAssertFalse(ConfHostGuard.shouldApply(startedFor: "a", current: "a", loadID: 2, latestID: 2, cancelled: true))
        XCTAssertTrue(ConfHostGuard.shouldApply(startedFor: "a", current: "a", loadID: 2, latestID: 2, cancelled: false))
    }

    func testSaveRefusesOtherHost() {
        XCTAssertFalse(ConfHostGuard.canSave(loadedHost: nil, selected: "b"))
        XCTAssertFalse(ConfHostGuard.canSave(loadedHost: "a", selected: "b"))
        XCTAssertTrue(ConfHostGuard.canSave(loadedHost: "b", selected: "b"))
    }
}
