import XCTest
@testable import DeckCore

final class TerminalResolveTests: XCTestCase {
    let installed = ["com.mitchellh.ghostty", "com.apple.Terminal"]

    func testSystemFollowsMacOSDefault() {
        XCTAssertEqual(TerminalLauncher.resolve(choice: TerminalLauncher.systemChoice,
                                                systemDefault: "com.apple.Terminal", installed: installed),
                       "com.apple.Terminal")
    }

    func testExplicitChoiceWins() {
        XCTAssertEqual(TerminalLauncher.resolve(choice: "com.apple.Terminal",
                                                systemDefault: "com.mitchellh.ghostty", installed: installed),
                       "com.apple.Terminal")
    }

    func testUninstalledChoiceFallsBackToSystem() {
        XCTAssertEqual(TerminalLauncher.resolve(choice: "com.googlecode.iterm2",
                                                systemDefault: "com.mitchellh.ghostty", installed: installed),
                       "com.mitchellh.ghostty")
    }

    func testNoSystemDefaultUsesFirstInstalled() {
        XCTAssertEqual(TerminalLauncher.resolve(choice: TerminalLauncher.systemChoice, systemDefault: nil,
                                                installed: installed), "com.mitchellh.ghostty")
    }

    func testNothingInstalled() {
        XCTAssertNil(TerminalLauncher.resolve(choice: TerminalLauncher.systemChoice, systemDefault: nil, installed: []))
    }
}

/// Runs the real script (as Terminal would) with a fake `ssh` logging argv: it must delete itself and pass the right args.
final class TerminalScriptTests: XCTestCase {
    func testScriptRunsCommandAndDeletesItself() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-script-\(UUID().uuidString)")
        let bin = dir.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let fakeSSH = bin.appendingPathComponent("ssh")
        try "#!/bin/sh\nprintf '%s\\0' \"$@\" > \"$TD_OUT\"\n".write(to: fakeSSH, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeSSH.path)

        let name = "it's $(touch /tmp/td-pwned2) \"q\""
        let command = SSHCommand.interactive(host: "devbox", remote: TmuxCommands.attach(name))
        let script = try TerminalLauncher.writeScript(command: command, in: dir)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: script.path)[.posixPermissions] as? Int, 0o700)

        let out = dir.appendingPathComponent("argv")
        let p = Process()
        p.executableURL = script
        p.environment = ["PATH": bin.path + ":/usr/bin:/bin", "TD_OUT": out.path]
        try p.run(); p.waitUntilExit()

        XCTAssertEqual(p.terminationStatus, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: script.path), "script deletes itself")
        let argv = String(decoding: try Data(contentsOf: out), as: UTF8.self).split(separator: "\0").map(String.init)
        XCTAssertEqual(argv, ["-t", "--", "devbox", TmuxCommands.attach(name)])
        XCTAssertFalse(FileManager.default.fileExists(atPath: "/tmp/td-pwned2"))
    }

    func testScriptDirectoryIsPrivate() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-script-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        _ = try TerminalLauncher.writeScript(command: "true", in: dir)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as? Int, 0o700)
    }
}

/// Opens the real Terminal.app running `touch`. Runs only with TD_TERMINAL=1.
final class TerminalLauncherLiveTests: XCTestCase {
    func testLiveOpensTerminal() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TD_TERMINAL"] == "1")
        let marker = "/tmp/td-terminal-launch-ok"
        try? FileManager.default.removeItem(atPath: marker)
        try await TerminalLauncher.open(command: "/usr/bin/touch '\(marker)'", choice: "com.apple.Terminal")
        let deadline = Date().addingTimeInterval(8)
        while !FileManager.default.fileExists(atPath: marker), Date() < deadline { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker))
        try? FileManager.default.removeItem(atPath: marker)
    }
}

final class TerminalAttachHelpTests: XCTestCase {
    func app(_ id: String, _ name: String) -> TerminalLauncher.App {
        .init(bundleID: id, name: name, url: URL(fileURLWithPath: "/Applications/\(name).app"))
    }

    func testHelpNamesTheChosenTerminal() {
        let apps = [app("com.mitchellh.ghostty", "Ghostty"), app("com.apple.Terminal", "Terminal")]
        XCTAssertEqual(TerminalLauncher.attachHelp(choice: "com.apple.Terminal", systemDefault: apps[0], installed: apps),
                       "Attach in Terminal (⌘↩)")
        XCTAssertEqual(TerminalLauncher.attachHelp(choice: TerminalLauncher.systemChoice, systemDefault: apps[0], installed: apps),
                       "Attach in Ghostty (⌘↩)")
    }

    func testHelpFallsBackWhenNothingResolves() {
        XCTAssertEqual(TerminalLauncher.attachHelp(choice: TerminalLauncher.systemChoice, systemDefault: nil, installed: []),
                       "Attach in your terminal (⌘↩)")
    }
}
