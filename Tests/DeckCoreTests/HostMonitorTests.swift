import XCTest
@testable import DeckCore

/// Records sleep delays; after `limit` calls it sleeps until cancelled so the test can read state.
actor FakeSleeper: Sleeper {
    var delays: [TimeInterval] = []
    var sleeping = 0
    let limit: Int
    init(limit: Int) { self.limit = limit }

    func sleep(_ seconds: TimeInterval) async throws {
        delays.append(seconds)
        guard delays.count >= limit else { return }
        sleeping += 1
        defer { sleeping -= 1 }
        try await Task.sleep(nanoseconds: 3_600_000_000_000)
    }
}

final class FakeRunner: SSHRunning, @unchecked Sendable {
    let lock = NSLock()
    var pollResults: [CommandResult]
    var commands: [String] = []

    init(_ pollResults: [CommandResult]) { self.pollResults = pollResults }

    func run(host: String, command: String, timeout: TimeInterval) async -> CommandResult {
        lock.lock(); defer { lock.unlock() }
        commands.append(command)
        if command.contains("capture-pane") { return CommandResult(exit: 0, stdout: "\u{1E}%1\nhello\n", stderr: "", timedOut: false) }
        return pollResults.count > 1 ? pollResults.removeFirst() : pollResults[0]
    }

    var pollCount: Int { lock.lock(); defer { lock.unlock() }; return commands.filter { $0 == TmuxCommands.poll }.count }
    var captureCount: Int { lock.lock(); defer { lock.unlock() }; return commands.filter { $0.contains("capture-pane") }.count }
}

let ok = CommandResult(exit: 0, stdout: "$1|~|0|~|1|~|1|~|1|~|a\n---TD---\n$1|~|%1|~|0|~|0|~|1|~|0|~|zsh|~|/\n",
                       stderr: "", timedOut: false)
let down = CommandResult(exit: 255, stdout: "", stderr: "ssh: connect to host x port 22: Operation timed out\n", timedOut: false)
let noTmux = CommandResult(exit: 127, stdout: "", stderr: "bash: tmux: command not found\n", timedOut: false)

@MainActor
final class HostMonitorTests: XCTestCase {
    func waitUntil(_ condition: @escaping () async -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<300 {
            if await condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("timed out waiting for condition", file: file, line: line)
    }

    func testOnlinePollsEvery3s() async {
        let sleeper = FakeSleeper(limit: 3)
        let monitor = HostMonitor(runner: FakeRunner([ok]), sleeper: sleeper)
        monitor.setHosts(["h"])
        await waitUntil { await sleeper.sleeping == 1 }
        let delays = await sleeper.delays
        XCTAssertEqual(delays, [3, 3, 3])
        XCTAssertEqual(monitor.states["h"]?.sessions.map(\.name), ["a"])
        monitor.setHosts([])
    }

    func testBackoffThenRecovery() async {
        let sleeper = FakeSleeper(limit: 6)
        let monitor = HostMonitor(runner: FakeRunner([down, down, down, down, down, ok]), sleeper: sleeper)
        monitor.setHosts(["h"])
        await waitUntil { await sleeper.sleeping == 1 }
        let delays = await sleeper.delays
        XCTAssertEqual(delays, [3, 6, 12, 30, 30, 3])
        XCTAssertTrue(monitor.states["h"]?.isOnline == true)
        monitor.setHosts([])
    }

    func testHiddenWindowPollsEvery30s() async {
        let sleeper = FakeSleeper(limit: 2)
        let monitor = HostMonitor(runner: FakeRunner([ok]), sleeper: sleeper)
        monitor.setVisible(false)
        monitor.setHosts(["h"])
        await waitUntil { await sleeper.sleeping == 1 }
        let delays = await sleeper.delays
        XCTAssertEqual(delays, [30, 30])
        monitor.setHosts([])
    }

    func testNoTmuxPollsSlowly() async {
        let sleeper = FakeSleeper(limit: 1)
        let monitor = HostMonitor(runner: FakeRunner([noTmux]), sleeper: sleeper)
        monitor.setHosts(["h"])
        await waitUntil { await sleeper.sleeping == 1 }
        let delays = await sleeper.delays
        XCTAssertEqual(delays, [30])
        XCTAssertEqual(monitor.states["h"], .noTmux)
        monitor.setHosts([])
    }

    func testOnlyOneLoopPerHostAfterRepeatedChanges() async {
        let sleeper = FakeSleeper(limit: 1)
        let runner = FakeRunner([ok])
        let monitor = HostMonitor(runner: runner, sleeper: sleeper)
        monitor.setHosts(["h"])
        monitor.setHosts(["h"])
        monitor.setVisible(false)
        monitor.setVisible(true)
        monitor.setHosts(["h"])
        await waitUntil { await sleeper.sleeping >= 1 }
        try? await Task.sleep(nanoseconds: 100_000_000)
        let sleeping = await sleeper.sleeping
        XCTAssertEqual(sleeping, 1)
        monitor.setHosts([])
    }

    func testRemovedHostStopsAndDropsState() async {
        let sleeper = FakeSleeper(limit: 1)
        let monitor = HostMonitor(runner: FakeRunner([ok]), sleeper: sleeper)
        monitor.setHosts(["h"])
        await waitUntil { await sleeper.sleeping == 1 }
        monitor.setHosts([])
        await waitUntil { await sleeper.sleeping == 0 }
        XCTAssertNil(monitor.states["h"])
    }

    func testRefreshNowInterruptsSleep() async {
        let sleeper = FakeSleeper(limit: 1)
        let runner = FakeRunner([ok])
        let monitor = HostMonitor(runner: runner, sleeper: sleeper)
        monitor.setHosts(["h"])
        await waitUntil { await sleeper.sleeping == 1 }
        XCTAssertEqual(runner.pollCount, 1)
        monitor.refreshNow()
        await waitUntil { runner.pollCount == 2 }
        await waitUntil { await sleeper.sleeping == 1 }
        monitor.setHosts([])
    }

    func windowsPoll() throws -> CommandResult {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "windows-poll", withExtension: "txt", subdirectory: "Fixtures"))
        return CommandResult(exit: 0, stdout: try String(contentsOf: url, encoding: .utf8), stderr: "", timedOut: false)
    }

    func snapshotDir() -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-mon-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    func testOnlinePollMergesSnapshots() async throws {
        let store = SnapshotStore(directory: snapshotDir())
        let sleeper = FakeSleeper(limit: 1)
        let monitor = HostMonitor(runner: FakeRunner([try windowsPoll()]), sleeper: sleeper, snapshots: store)
        monitor.setHosts(["h"])
        await waitUntil { await sleeper.sleeping == 1 }
        XCTAssertEqual(store.saved(host: "h", live: []).map(\.name), ["solo", "web app"], "ghost has no windows")
        XCTAssertEqual(monitor.snapshotVersion, 1)
        monitor.setHosts([])
    }

    func testOfflineAndNoTmuxLeaveSnapshotsAlone() async throws {
        let dir = snapshotDir()
        let seeded = SnapshotStore(directory: dir)
        seeded.merge(host: "h", live: TmuxParser.parsePoll(try windowsPoll().stdout), now: .distantPast)
        let before = try Data(contentsOf: dir.appendingPathComponent("h.json"))
        for result in [down, noTmux] {
            let sleeper = FakeSleeper(limit: 2)
            let monitor = HostMonitor(runner: FakeRunner([result]), sleeper: sleeper, snapshots: SnapshotStore(directory: dir))
            monitor.setHosts(["h"])
            await waitUntil { await sleeper.sleeping == 1 }
            XCTAssertEqual(monitor.snapshotVersion, 0)
            monitor.setHosts([])
        }
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("h.json")), before)
    }

    func testPreviewCapturesVisibleSession() async {
        let runner = FakeRunner([ok])
        let monitor = HostMonitor(runner: runner, sleeper: FakeSleeper(limit: 1))
        let session = Session(id: "$1", name: "a", attached: 0, activity: .distantPast, created: .distantPast, windows: 1,
                              panes: [Pane(id: "%1", sessionID: "$1", window: 0, index: 0, active: true, dead: false,
                                           command: "zsh", path: "/")])
        monitor.watch(host: "h", session: session, allowed: true)
        await waitUntil { monitor.previews["%1"] == "hello" }
        monitor.watch(host: "h", session: nil, allowed: true)
    }

    func testPreviewNeverCapturesWhenNotAllowed() async {
        let runner = FakeRunner([ok])
        let monitor = HostMonitor(runner: runner, sleeper: FakeSleeper(limit: 1))
        let session = Session(id: "$1", name: "a", attached: 0, activity: .distantPast, created: .distantPast, windows: 1,
                              panes: [Pane(id: "%1", sessionID: "$1", window: 0, index: 0, active: true, dead: false,
                                           command: "zsh", path: "/")])
        monitor.watch(host: "h", session: session, allowed: false)
        try? await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(runner.captureCount, 0)
        XCTAssertTrue(monitor.previews.isEmpty)
    }
}

@MainActor
final class ListProjectsTests: XCTestCase {
    func listing(_ r: CommandResult) async -> ProjectListing {
        let monitor = HostMonitor(runner: FakeRunner([r]), sleeper: FakeSleeper(limit: 1))
        return await monitor.listProjects(host: "devbox", dir: RemotePath("~/code")!)
    }

    func testListsSubdirectoriesAndDropsTheEmptyGlob() async {
        let l = await listing(CommandResult(exit: 0, stdout: "api\nweb\n", stderr: "", timedOut: false))
        XCTAssertEqual(l.projects, ["api", "web"])
        XCTAssertNil(l.error)
        let none = await listing(CommandResult(exit: 0, stdout: "*\n", stderr: "", timedOut: false))
        XCTAssertEqual(none.projects, [])
        XCTAssertNil(none.error)
    }

    func testFailureIsAnErrorNotAnEmptyList() async {
        let l = await listing(CommandResult(exit: 1, stdout: "", stderr: "cd: ~/code: No such file or directory\n", timedOut: false))
        XCTAssertEqual(l.projects, [])
        XCTAssertEqual(l.error, "cd: ~/code: No such file or directory")
        let t = await listing(CommandResult(exit: -1, stdout: "", stderr: "", timedOut: true))
        XCTAssertEqual(t.error, "timed out (Check that devbox is reachable with ssh devbox)")
    }
}
