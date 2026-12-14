import XCTest
@testable import DeckCore

final class ProcessRunnerTests: XCTestCase {
    func sh(_ script: String, timeout: TimeInterval = 5) async -> CommandResult {
        await ProcessRunner.run("/bin/sh", ["-c", script], timeout: timeout)
    }

    func testCapturesStdoutStderrAndExit() async {
        let r = await sh("echo out; echo err >&2; exit 3")
        XCTAssertEqual(r, CommandResult(exit: 3, stdout: "out\n", stderr: "err\n", timedOut: false))
    }

    func testLargeOutputOnBothPipesDoesNotDeadlock() async {
        let r = await sh("head -c 1500000 /dev/zero | tr '\\0' a; head -c 1500000 /dev/zero | tr '\\0' b >&2")
        XCTAssertEqual(r.stdout.utf8.count, 1_500_000)
        XCTAssertEqual(r.stderr.utf8.count, 1_500_000)
        XCTAssertEqual(r.exit, 0)
    }

    func testTimeoutKillsAndReturnsQuickly() async {
        let start = Date()
        let r = await sh("echo started; sleep 30", timeout: 1)
        XCTAssertTrue(r.timedOut)
        XCTAssertEqual(r.stdout, "started\n")
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testProcessIgnoringSIGTERMIsKilled() async {
        let start = Date()
        let r = await sh("trap '' TERM; while :; do sleep 0.1; done", timeout: 1)
        XCTAssertTrue(r.timedOut)
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
    }

    /// Like ssh ControlPersist: a background master keeps the pipe open, so EOF never comes.
    func testBackgroundChildHoldingPipeDoesNotHang() async {
        let start = Date()
        let r = await sh("echo hi; sleep 20 &", timeout: 10)
        XCTAssertEqual(r.stdout, "hi\n")
        XCTAssertFalse(r.timedOut)
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testMissingExecutable() async {
        let r = await ProcessRunner.run("/nonexistent/x", [], timeout: 1)
        XCTAssertEqual(r.exit, -1)
        XCTAssertFalse(r.stderr.isEmpty)
    }
}

final class SSHRunnerTests: XCTestCase {
    func testArguments() {
        XCTAssertEqual(SSHRunner.arguments(host: "devbox", command: "tmux ls"), [
            "-o", "ControlMaster=auto", "-o", "ControlPersist=60s", "-o", "ControlPath=~/.ssh/cm-td-%C",
            "-o", "BatchMode=yes", "-o", "ConnectTimeout=5", "-T", "--", "devbox", "tmux ls",
        ])
    }

    func testOnlyOwnSocketsMayBeDeleted() {
        let home = "/Users/me"
        XCTAssertTrue(SSHRunner.isOwnSocketPath("/Users/me/.ssh/cm-td-abc123", home: home))
        XCTAssertFalse(SSHRunner.isOwnSocketPath("none", home: home))
        XCTAssertFalse(SSHRunner.isOwnSocketPath("", home: home))
        XCTAssertFalse(SSHRunner.isOwnSocketPath("/Users/me/.ssh/cm-other", home: home))
        XCTAssertFalse(SSHRunner.isOwnSocketPath("/tmp/cm-td-x", home: home))
        XCTAssertFalse(SSHRunner.isOwnSocketPath("/Users/me/.ssh/cm-td-x/../config", home: home))
        XCTAssertFalse(SSHRunner.isOwnSocketPath("/Users/me/.ssh/sub/cm-td-x", home: home))
    }

    func testParsesControlPathFromSSHG() {
        let g = "user me\ncontrolpath /Users/me/.ssh/cm-td-ff00\ncontrolmaster auto\n"
        XCTAssertEqual(SSHRunner.controlPath(fromSSHG: g), "/Users/me/.ssh/cm-td-ff00")
    }

    func testStaleSocketDetection() {
        XCTAssertTrue(SSHRunner.isStaleSocketError("Control socket connect(/Users/me/.ssh/cm-td-x): Connection refused"))
        XCTAssertFalse(SSHRunner.isStaleSocketError("ssh: connect to host x port 22: Connection refused"))
    }
}

/// Hits real hosts; runs only with TD_LIVE=1 (+ TD_LIVE_HOSTS / TD_LIVE_NO_TMUX_HOST per test).
final class SSHRunnerLiveTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TD_LIVE"] == "1", "set TD_LIVE=1 to run")
    }

    func testPollLiveHost() async throws {
        let host = try LiveHosts.first()
        let start = Date()
        let r = await SSHRunner().run(host: host, command: TmuxCommands.poll, timeout: 8)
        print("poll \(host) #1: \(Date().timeIntervalSince(start)) s")
        XCTAssertEqual(r.exit, 0, r.stderr)
        XCTAssertFalse(TmuxParser.parsePoll(r.stdout).isEmpty)

        let check = await ProcessRunner.run("/usr/bin/ssh", ["-o", "ControlPath=~/.ssh/cm-td-%C", "-O", "check", host], timeout: 5)
        XCTAssertTrue(check.stderr.contains("Master running"), check.stderr)

        let start2 = Date()
        _ = await SSHRunner().run(host: host, command: TmuxCommands.poll, timeout: 8)
        print("poll \(host) #2: \(Date().timeIntervalSince(start2)) s")
    }

    func testUnknownHostFailsFast() async {
        let start = Date()
        let r = await SSHRunner().run(host: "td-nonexistent.invalid", command: "true", timeout: 8)
        XCTAssertEqual(r.exit, 255)
        XCTAssertLessThan(Date().timeIntervalSince(start), 8)
    }

    func testNoTmuxHostReports127() async throws {
        let host = try LiveHosts.env("TD_LIVE_NO_TMUX_HOST", "set TD_LIVE_NO_TMUX_HOST=<ssh alias without tmux> to run")
        let r = await SSHRunner().run(host: host, command: TmuxCommands.poll, timeout: 8)
        XCTAssertEqual(r.exit, 127, r.stderr)
    }
}

/// Create → rename (name with space, ', $) → kill a throwaway `td-test-*` session on the first TD_LIVE_HOSTS host's real tmux
/// (the remote login shell, unlike the fake tests' /bin/sh). Runs only with TD_LIVE=1 and TD_LIVE_HOSTS set.
final class TmuxActionsLiveTests: XCTestCase {
    func testCreateRenameKillOnLiveHost() async throws {
        let host = try LiveHosts.first()
        let ssh = SSHRunner()
        let name = "td-test-\(Int(Date().timeIntervalSince1970))"
        let renamed = name + " it's $HOME"

        func names() async -> [String] {
            TmuxParser.parsePoll(await ssh.run(host: host, command: TmuxCommands.poll, timeout: 8).stdout).map(\.name)
        }

        let create = TmuxCommands.pathPrefix + "tmux new-session -d -s \(Shell.quote(name)) -c \"$HOME\""
        let created = await ssh.run(host: host, command: create, timeout: 8)
        XCTAssertEqual(created.exit, 0, created.stderr)
        let afterCreate = await names()
        XCTAssertTrue(afterCreate.contains(name))

        let r = await ssh.run(host: host, command: TmuxCommands.rename(old: name, new: renamed), timeout: 8)
        XCTAssertEqual(r.exit, 0, r.stderr)
        let afterRename = await names()
        XCTAssertTrue(afterRename.contains(renamed), "\(afterRename)")

        let k = await ssh.run(host: host, command: TmuxCommands.kill(renamed), timeout: 8)
        XCTAssertEqual(k.exit, 0, k.stderr)
        let afterKill = await names()
        XCTAssertFalse(afterKill.contains { $0.hasPrefix("td-test-") })
        XCTAssertEqual(afterKill.count, afterCreate.count - 1, "only the throwaway session was killed")
    }
}

/// Workspace session (base /tmp, throwaway project with mkdir) on the first TD_LIVE_HOSTS host's real tmux: checks window `main`
/// + title, then kills it and removes the dir. Runs only with TD_LIVE=1 and TD_LIVE_HOSTS set.
final class CreateSessionLiveTests: XCTestCase {
    func testWorkspaceCreateOnLiveHost() async throws {
        let host = try LiveHosts.first()
        let ssh = SSHRunner()
        let project = "td-test-\(Int(Date().timeIntervalSince1970))"
        let plan = CreatePlan.workspace(base: "/tmp", workspace: "td", project: project, instance: "", makeDir: true)
        let created = await ssh.run(host: host, command: try XCTUnwrap(plan.prepareCommand), timeout: 8)
        XCTAssertEqual(created.exit, 0, created.stderr)

        let check = TmuxCommands.pathPrefix
            + "tmux display-message -p -t \(Shell.quote("=" + plan.sessionName + ":")) '#{window_name}|#{set-titles}|#{set-titles-string}'"
        let info = await ssh.run(host: host, command: check, timeout: 8)
        XCTAssertEqual(info.stdout, "main|1|#S  #{pane_current_path}\n", info.stderr)

        let again = await ssh.run(host: host, command: try XCTUnwrap(plan.prepareCommand), timeout: 8)
        XCTAssertEqual(again.exit, 0, "re-running with an existing session succeeds")

        let k = await ssh.run(host: host, command: TmuxCommands.kill(plan.sessionName), timeout: 8)
        XCTAssertEqual(k.exit, 0, k.stderr)
        _ = await ssh.run(host: host, command: "rmdir /tmp/\(project)", timeout: 8)
    }
}

/// tmux config on real hosts (temp files in /tmp only, NEVER ~/.tmux.conf). Runs on every TD_LIVE_HOSTS host; only with TD_LIVE=1.
final class TmuxConfLiveTests: XCTestCase {
    var hosts: [String] = []
    let nasty = ["a b", "it's", #"say "hi""#, "$HOME", "#[fg=red]#S", "", #"back\slash"#, "Tình 🎮", "C-a"]

    override func setUpWithError() throws {
        hosts = try LiveHosts.list()
    }

    func testCatalogFromRealTmux() async {
        for host in hosts {
            let r = await SSHRunner().run(host: host, command: TmuxOptionCatalog.fetchCommand, timeout: 10)
            XCTAssertEqual(r.exit, 0, "\(host): \(r.stderr)")
            let list = TmuxOptionCatalog.parse(r.stdout)
            XCTAssertGreaterThan(list.count, 100, host)
            XCTAssertEqual(list.first { $0.name == "mouse" }?.kind, .flag, host)
        }
    }

    /// Quoted values must read back identically from REAL tmux (not just our own unquote).
    func testQuotedValuesRoundTripThroughRealTmux() async throws {
        for host in hosts {
            let dir = "/tmp/td-test-conf-\(Int(Date().timeIntervalSince1970))"
            var conf = TmuxConf("")
            for (i, v) in nasty.enumerated() { conf = conf.setting("@td\(i)", to: v, scope: .session) }
            let path = dir + "/tmux.conf"
            let applied = await SSHRunner().run(host: host, command: TmuxConfCommands.apply(path: path, content: conf.text, reload: false), timeout: 10)
            XCTAssertEqual(applied.exit, 0, "\(host): \(applied.stderr)")

            let read = await SSHRunner().run(host: host, command: TmuxConfCommands.read.replacingOccurrences(of: "$HOME/.tmux.conf", with: path), timeout: 10)
            XCTAssertEqual(TmuxConfFile.parse(read.stdout).content, conf.text, "\(host): reads back byte-for-byte")

            let show = TmuxCommands.pathPrefix + #"sd=$(mktemp -d); tmux -S "$sd/s" -f "# + Shell.quote(path) + " new-session -d -s x; "
                + nasty.indices.map { #"tmux -S "$sd/s" show-options -gv @td\#($0); echo '---'"# }.joined(separator: "; ")
                + #"; tmux -S "$sd/s" kill-server; rm -rf "$sd""#
            let r = await SSHRunner().run(host: host, command: show, timeout: 10)
            // tmux 3.4 STORES `$HOME` correctly (#{n:} = 5 chars) but PRINTS it with `\` before `$`; 3.6a prints it as is.
            let values = r.stdout.components(separatedBy: "\n---\n").map { $0.hasSuffix("\n---") ? String($0.dropLast(4)) : $0 }
                .map { $0.replacingOccurrences(of: "\\$", with: "$") }
            XCTAssertEqual(Array(values.prefix(nasty.count)), nasty, "\(host): \(r.stdout) \(r.stderr)")

            let bad = await SSHRunner().run(host: host, command: TmuxConfCommands.apply(path: path, content: "set -g td-no-such-option on\n", reload: false), timeout: 10)
            XCTAssertEqual(ApplyFailure(exit: bad.exit), .invalidConfig, "\(host): \(bad.stderr)")
            XCTAssertFalse(bad.stderr.isEmpty, "\(host): tmux error message expected")
            let after = await SSHRunner().run(host: host, command: "cat \(path); ls \(dir) | grep -c bak", timeout: 10)
            XCTAssertTrue(after.stdout.hasPrefix(conf.text), "\(host): file untouched on invalid config")
            _ = await SSHRunner().run(host: host, command: "rm -rf \(dir)", timeout: 10)
        }
    }
}

/// Live-test hosts come from the environment, never hardcoded:
/// `TD_LIVE=1 TD_LIVE_HOSTS=alias1,alias2 swift test` (ssh aliases whose remote has tmux).
enum LiveHosts {
    static func env(_ key: String, _ hint: String) throws -> String {
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["TD_LIVE"] == "1", "set TD_LIVE=1 to run")
        let value = (env[key] ?? "").trimmingCharacters(in: .whitespaces)
        try XCTSkipIf(value.isEmpty, hint)
        return value
    }

    static func list() throws -> [String] {
        let raw = try env("TD_LIVE_HOSTS", "set TD_LIVE_HOSTS=alias1,alias2 (comma-separated ssh aliases with tmux) to run")
        let hosts = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        try XCTSkipIf(hosts.isEmpty, "TD_LIVE_HOSTS has no host names")
        return hosts
    }

    static func first() throws -> String { try list()[0] }
}
