import XCTest
@testable import DeckCore

final class LocalHostTests: XCTestCase {
    func testDisplayName() {
        XCTAssertEqual(LocalHost.displayName(LocalHost.id), "This Mac")
        XCTAssertEqual(LocalHost.displayName("devbox"), "devbox")
    }

    func testLocalRunnerRunsShellCommand() async {
        let r = await LocalRunner().run(host: LocalHost.id, command: "echo hi; echo err >&2; exit 4", timeout: 5)
        XCTAssertEqual(r, CommandResult(exit: 4, stdout: "hi\n", stderr: "err\n", timedOut: false))
    }

    func testLocalMissingTmuxIsExit127() async {
        let r = await LocalRunner(path: "/usr/bin:/bin").run(host: LocalHost.id, command: "PATH=/nonexistent; tmux ls", timeout: 5)
        XCTAssertEqual(r.exit, 127)
    }

    func testRoutingRunnerSendsLocalToShellAndOthersToSSH() async {
        let ssh = FakeRunner([CommandResult(exit: 0, stdout: "remote", stderr: "", timedOut: false)])
        let router = HostRouter(ssh: ssh, local: LocalRunner())
        let local = await router.run(host: LocalHost.id, command: "echo local", timeout: 5)
        XCTAssertEqual(local.stdout, "local\n")
        XCTAssertTrue(ssh.commands.isEmpty)
        let remote = await router.run(host: "devbox", command: "x", timeout: 5)
        XCTAssertEqual(remote.stdout, "remote")
        XCTAssertEqual(ssh.commands, ["x"])
    }

    /// Local attach must be a SINGLE command (Ghostty wraps it in `exec -l`) and pass tmux the right args.
    func testInteractiveLocalIsSingleCommandWithCorrectArgs() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-local-\(UUID().uuidString)")
        let bin = dir.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let tmux = bin.appendingPathComponent("tmux")
        try "#!/bin/sh\nprintf '%s\\0' \"$@\" > \"$TD_OUT\"\n".write(to: tmux, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmux.path)

        let name = "it's $(touch /tmp/td-pwned3)"
        let command = HostCommand.interactive(host: LocalHost.id, remote: TmuxCommands.attach(name))
        XCTAssertTrue(command.hasPrefix("/bin/sh -c '"))
        // Emulate Ghostty: bash -c "exec -l <command>" only works for a single command.
        let out = dir.appendingPathComponent("argv")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", "exec -l " + command]
        p.environment = ["PATH": bin.path + ":/usr/bin:/bin", "TD_OUT": out.path, "HOME": dir.path]
        try p.run(); p.waitUntilExit()
        let argv = String(decoding: try Data(contentsOf: out), as: UTF8.self).split(separator: "\0").map(String.init)
        XCTAssertEqual(argv, ["attach", "-t", "=" + name])
        XCTAssertFalse(FileManager.default.fileExists(atPath: "/tmp/td-pwned3"))
    }

    func testInteractiveRemoteStillUsesSSH() {
        XCTAssertEqual(HostCommand.interactive(host: "devbox", remote: "x"), SSHCommand.interactive(host: "devbox", remote: "x"))
    }
}
