import Foundation

public protocol Sleeper: Sendable {
    func sleep(_ seconds: TimeInterval) async throws
}

public struct TaskSleeper: Sleeper {
    public init() {}
    public func sleep(_ seconds: TimeInterval) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

/// Exactly one poll loop per host. `refreshNow` / window shown again = cancel the old loop and start a new
/// one that polls immediately; results from a cancelled loop are discarded.
@MainActor
public final class HostMonitor: ObservableObject {
    /// Host clock minus this Mac's clock, from the last successful poll that carried a clock.
    @Published public private(set) var clockOffsets: [String: TimeInterval] = [:]
    @Published public private(set) var states: [String: HostState] = [:]
    /// pane_id → content, only for the session being viewed.
    @Published public private(set) var previews: [String: String] = [:]
    /// Bumped when a poll changed the saved snapshots, so views recompute saved sessions.
    @Published public private(set) var snapshotVersion = 0

    public static let pollTimeout: TimeInterval = 8
    public static let previewInterval: TimeInterval = 2

    let runner: SSHRunning
    let sleeper: Sleeper
    public let snapshots: SnapshotStore?
    var loops: [String: Task<Void, Never>] = [:]
    var failures: [String: Int] = [:]
    var visible = true
    var previewTask: Task<Void, Never>?

    public init(runner: SSHRunning = HostRouter(), sleeper: Sleeper = TaskSleeper(), snapshots: SnapshotStore? = nil) {
        self.runner = runner
        self.sleeper = sleeper
        self.snapshots = snapshots
    }

    public func setHosts(_ hosts: [String]) {
        for host in loops.keys where !hosts.contains(host) {
            loops.removeValue(forKey: host)?.cancel()
            states[host] = nil
            failures[host] = nil
            clockOffsets[host] = nil
        }
        for host in hosts where loops[host] == nil { start(host) }
    }

    public func setVisible(_ newValue: Bool) {
        guard newValue != visible else { return }
        visible = newValue
        if newValue { refreshNow() }
    }

    public func refreshNow(host: String? = nil) {
        for h in host.map({ [$0] }) ?? Array(loops.keys) where loops[h] != nil { start(h) }
    }

    func start(_ host: String) {
        loops[host]?.cancel()
        if states[host] == nil { states[host] = .loading }
        loops[host] = Task { [weak self] in await self?.loop(host) }
    }

    func loop(_ host: String) async {
        while !Task.isCancelled {
            let result = await runner.run(host: host, command: TmuxCommands.poll, timeout: Self.pollTimeout)
            if Task.isCancelled { return }
            let state = PollClassifier.classify(result, host: host, previous: states[host] ?? .loading, now: Date())
            states[host] = state
            if case .online = state, let clock = TmuxParser.parseHostClock(result.stdout) {
                clockOffsets[host] = clock.timeIntervalSince(Date())
            }
            // Only a successful poll describes the server; offline / no tmux say nothing about its sessions.
            if case .online(let sessions, let at) = state, snapshots?.merge(host: host, live: sessions, now: at) == true {
                snapshotVersion += 1
            }

            let delay: TimeInterval
            switch state {
            case .online:
                failures[host] = 0
                delay = Backoff.delay(failures: 0, visible: visible)
            case .noTmux:
                delay = 30
            case .offline, .loading:
                failures[host, default: 0] += 1
                delay = Backoff.delay(failures: failures[host]!, visible: visible)
            }
            do { try await sleeper.sleep(delay) } catch { return }
        }
    }

    /// Previews the selected session. `allowed = false` (hidden session while locked) never captures.
    public func watch(host: String, session: Session?, allowed: Bool) {
        previewTask?.cancel()
        previewTask = nil
        previews = [:]
        guard let session, allowed, !session.panes.isEmpty else { return }
        let command = TmuxCommands.capture(paneIDs: session.panes.map(\.id))
        previewTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let r = await self.runner.run(host: host, command: command, timeout: Self.pollTimeout)
                if Task.isCancelled { return }
                if r.exit == 0 { self.previews = TmuxParser.parseCapture(r.stdout) }
                do { try await self.sleeper.sleep(Self.previewInterval) } catch { return }
            }
        }
    }

    /// Runs an action (rename/kill...) then re-polls the host immediately.
    public func perform(host: String, command: String) async -> CommandResult {
        let r = await runner.run(host: host, command: command, timeout: 15)
        refreshNow(host: host)
        return r
    }

    /// Runs a command on the host without re-polling (config read/write...).
    public func execute(host: String, command: String, timeout: TimeInterval = 15) async -> CommandResult {
        await runner.run(host: host, command: command, timeout: timeout)
    }

    public func listProjects(host: String, dir: RemotePath) async -> ProjectListing {
        let r = await runner.run(host: host, command: TmuxCommands.listProjects(dir: dir), timeout: Self.pollTimeout)
        guard r.exit == 0 else { return ProjectListing(projects: [], error: CommandFailure.reason(host: host, r)) }
        return ProjectListing(projects: r.stdout.split(separator: "\n").map(String.init).filter { $0 != "*" }, error: nil)
    }
}

/// Project folders of a workspace; `error` is set when the listing failed, so that is not shown as "no projects".
public struct ProjectListing: Equatable, Sendable {
    public let projects: [String]
    public let error: String?
}
