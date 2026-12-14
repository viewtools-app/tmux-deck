import AppKit
import DeckCore

/// Session being renamed or killed.
struct SessionTarget: Identifiable {
    let host: String
    let session: Session
    var id: String { host + "\u{0}" + session.id }
}

struct LaunchFailure: Identifiable {
    let error: LaunchError
    let command: String
    let id = UUID()
}

@MainActor
final class AppModel: ObservableObject {
    static let defaultHosts = [LocalHost.id]

    #if DEBUG
    // Demo mode keeps its snapshots inside the demo directory, away from real ones.
    let monitor = DemoRunner.fromEnvironment().map {
        HostMonitor(runner: $0, snapshots: SnapshotStore(directory: $0.root.appendingPathComponent("snapshots")))
    } ?? HostMonitor(snapshots: SnapshotStore())
    #else
    let monitor = HostMonitor(snapshots: SnapshotStore())
    #endif
    var snapshots: SnapshotStore { monitor.snapshots! }
    let gate = LockGate()
    let hidden = HiddenStore()
    #if DEBUG
    /// Under `TD_DEMO` workspaces come from a throwaway defaults domain, never the user's real ones.
    let workspaces: WorkspaceStore = {
        guard ProcessInfo.processInfo.environment["TD_DEMO"] != nil, let d = UserDefaults(suiteName: "TmuxDeckDemo") else { return WorkspaceStore() }
        d.removePersistentDomain(forName: "TmuxDeckDemo")
        return WorkspaceStore(defaults: d)
    }()
    #else
    let workspaces = WorkspaceStore()
    #endif
    /// Bumped on hide/unhide so views recompute (HiddenStore doesn't publish changes).
    @Published var hiddenVersion = 0
    /// Bumped on forget/rename of saved sessions (polls bump `monitor.snapshotVersion`).
    @Published var savedVersion = 0
    @Published var hosts: [String] {
        didSet {
            UserDefaults.standard.set(hosts, forKey: "enabledHosts")
            monitor.setHosts(hosts)
        }
    }

    @Published var renameTarget: SessionTarget?
    /// Sessions awaiting the kill confirmation (all on one host); empty = no alert.
    @Published var killTargets: [SessionTarget] = []
    /// Saved sessions awaiting the Forget confirmation; nil = no alert.
    @Published var forgetRequest: ForgetRequest?
    struct ForgetRequest: Equatable { let host: String; let names: [String] }
    @Published var showCreate = false
    @Published var launchFailure: LaunchFailure?
    @Published var actionError: String?
    /// "Not unlocked" shows in the toolbar for a moment after a failed or cancelled prompt.
    @Published var unlockFailed = false
    private var unlocking = false

    /// The one unlock path (toolbar and View menu): ignores a second request while a prompt is open.
    func tryUnlock() async {
        guard !unlocking else { return }
        unlocking = true
        let ok = await gate.unlock()
        unlocking = false
        guard !ok, !gate.unlocked else { return }
        unlockFailed = true
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        unlockFailed = false
    }

    // MARK: Update check (opt-in, spec 006)

    /// Settings toggle. Off by default; every request path below checks it first.
    @Published var updateChecksEnabled: Bool {
        didSet {
            UserDefaults.standard.set(updateChecksEnabled, forKey: UpdateCheck.enabledKey)
            if updateChecksEnabled {
                if updateTask == nil { startUpdateSchedule() }
            } else {
                updateTask?.cancel()
                updateTask = nil
                manualCheck?.cancel()
                manualCheck = nil
                updateState = .idle
                manualCheckFailed = false
            }
        }
    }
    @Published private(set) var updateState: UpdateState = .idle
    /// A failed manual check only shows in the Settings status line; it never replaces a known update.
    @Published private(set) var manualCheckFailed = false
    @Published private(set) var updateDismissed: String? = UserDefaults.standard.string(forKey: UpdateCheck.dismissedKey)
    private var updateTask: Task<Void, Never>?
    private var manualCheck: Task<Void, Never>?

    /// Debug builds run without an Info.plist version; "0.0.0" keeps the indicator logic exercisable.
    static let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"

    var updateRelease: ReleaseInfo? { UpdateCheck.indicatorRelease(updateState, dismissed: updateDismissed) }

    func dismissUpdate() {
        guard case .available(let r) = updateState else { return }
        updateDismissed = r.tagName
        UserDefaults.standard.set(r.tagName, forKey: UpdateCheck.dismissedKey)
    }

    /// Waits a few seconds (the first refresh is already running, startup is not blocked), then checks whenever due.
    private func startUpdateSchedule() {
        updateTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            while !Task.isCancelled {
                guard let self, self.updateChecksEnabled else { return }
                let last = UserDefaults.standard.object(forKey: UpdateCheck.lastCheckKey) as? Date
                if UpdateCheck.isCheckDue(lastCheck: last, now: Date()) { await self.checkForUpdate(manual: false) }
                try? await Task.sleep(nanoseconds: 3600 * 1_000_000_000)
            }
        }
    }

    /// "Check now": ignored while the toggle is off.
    func checkNow() {
        guard updateChecksEnabled else { return }
        manualCheck?.cancel()
        manualCheckFailed = false
        manualCheck = Task { await checkForUpdate(manual: true) }
    }

    /// The only place that touches the network for updates. Automatic failures leave the state alone.
    private func checkForUpdate(manual: Bool) async {
        guard updateChecksEnabled, let url = URL(string: UpdateCheck.apiURL) else { return }
        var request = URLRequest(url: url, timeoutInterval: UpdateCheck.timeout)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("TmuxDeck/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = UpdateCheck.timeout
        config.httpCookieStorage = nil
        config.urlCache = nil
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var result: UpdateState = .failed
        var status: Int?
        do {
            let (data, response) = try await session.data(for: request)
            status = (response as? HTTPURLResponse)?.statusCode
            result = UpdateCheck.evaluate(status: status ?? 0, body: data, current: Self.currentVersion)
        } catch {
            if Task.isCancelled { return }
        }
        // The toggle may have been switched off while the request was in flight.
        guard updateChecksEnabled, !Task.isCancelled else { return }
        // Any HTTP answer counts as done; only a missing response is retried by the hourly tick.
        if UpdateCheck.shouldRecordCheck(statusCode: status) { UserDefaults.standard.set(Date(), forKey: UpdateCheck.lastCheckKey) }
        if result == .failed {
            if manual { manualCheckFailed = true }
            return
        }
        manualCheckFailed = false
        updateState = result
    }

    private var observers: [NSObjectProtocol] = []

    init() {
        updateChecksEnabled = UserDefaults.standard.bool(forKey: UpdateCheck.enabledKey)
        hosts = UserDefaults.standard.stringArray(forKey: "enabledHosts") ?? Self.defaultHosts
        monitor.setHosts(hosts)
        if updateChecksEnabled { startUpdateSchedule() }
        let names: [Notification.Name] = [
            NSApplication.didHideNotification, NSApplication.didUnhideNotification,
            NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
            NSWindow.didChangeOcclusionStateNotification,
        ]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateVisibility() }
            })
        }
    }

    /// Window occluded, minimized or app hidden ⇒ poll every 30 s.
    func updateVisibility() {
        monitor.setVisible(NSApp.windows.contains { $0.isVisible && $0.occlusionState.contains(.visible) })
    }

    func attach(host: String, session: String) {
        launch(HostCommand.interactive(host: host, remote: TmuxCommands.attach(session)))
    }

    func openInEditor(_ editor: Editor, host: String, session: Session) {
        Task {
            do {
                try await EditorLauncher.open(editor: editor, host: host, path: session.currentPath)
            } catch let error as EditorLaunchError {
                actionError = EditorLauncher.failureMessage(editor: editor, host: host, session: session.name, path: session.currentPath, error: error)
            } catch {
                actionError = EditorLauncher.failureMessage(editor: editor, host: host, session: session.name, path: session.currentPath, error: .openFailed(error.localizedDescription))
            }
        }
    }

    /// Creates the session via the runner first so errors show in-app, then opens a terminal to attach.
    func create(host: String, plan: CreatePlan) {
        guard let command = plan.prepareCommand else {
            actionError = "Invalid directory"
            return
        }
        Task {
            let r = await monitor.perform(host: host, command: command)
            if r.exit == 0 {
                attach(host: host, session: plan.sessionName)
            } else {
                actionError = CommandFailure.message("create session", session: plan.sessionName, host: host, r)
            }
        }
    }

    func launch(_ command: String) {
        let choice = UserDefaults.standard.string(forKey: TerminalLauncher.defaultsKey) ?? TerminalLauncher.systemChoice
        Task {
            do {
                try await TerminalLauncher.open(command: command, choice: choice)
            } catch let error as LaunchError {
                launchFailure = LaunchFailure(error: error, command: command)
            } catch {
                launchFailure = LaunchFailure(error: .script(error.localizedDescription), command: command)
            }
        }
    }

    func rename(_ target: SessionTarget, to newName: String) async {
        let r = await monitor.perform(host: target.host, command: TmuxCommands.rename(old: target.session.name, new: newName))
        if r.exit == 0 {
            hidden.rename(host: target.host, old: target.session.name, new: newName)
            hiddenVersion += 1
            snapshots.rename(host: target.host, old: target.session.name, new: newName)
            savedVersion += 1
        } else {
            actionError = CommandFailure.message("rename session", session: target.session.name, host: target.host, r)
        }
    }

    /// host + name pairs being killed right now; kill buttons disable themselves while one is running.
    @Published private(set) var killing = InFlight()

    func isKilling(host: String, name: String) -> Bool { killing.contains(host: host, name: name) }

    /// One tmux command per session; failures do not stop the run, successes are applied (A12, A14).
    func kill(_ targets: [SessionTarget]) async {
        guard let host = targets.first?.host else { return }
        // Names already being killed by another trigger (Delete plus menu, double confirm) stay with that run.
        let mine = killing.claim(host: host, names: targets.map(\.session.name))
        guard !mine.isEmpty else { return }
        defer { for name in mine { killing.release(host: host, name: name) } }
        let result = await BulkRun.run(names: mine) { name in
            let r = await monitor.execute(host: host, command: TmuxCommands.kill(name))
            guard r.exit != 0 else { return nil }
            return CommandFailure.reason(host: host, r)
        }
        for name in result.done {
            hidden.unhide(host: host, session: name)
            // Killed on purpose: never offer it as saved.
            snapshots.forget(host: host, name: name)
        }
        if !result.done.isEmpty {
            hiddenVersion += 1
            savedVersion += 1
        }
        monitor.refreshNow(host: host)
        if !result.isClean { actionError = result.message(action: .kill, host: host) }
    }

    /// host + name pairs being restored right now; the menu and the button disable themselves while one is running.
    @Published private(set) var restoringKeys: Set<String> = []

    func isRestoring(host: String, name: String) -> Bool { restoringKeys.contains(host + "\u{0}" + name) }

    func restore(host: String, names: [String]) async {
        // Mark every name up front so an overlapping run cannot start while later names wait; names already
        // in flight elsewhere are skipped and stay owned by that run.
        let mine = names.filter { restoringKeys.insert(host + "\u{0}" + $0).inserted }
        let result = await BulkRun.run(names: names) { name -> BulkStep in
            guard mine.contains(name) else { return .skipped }
            defer { restoringKeys.remove(host + "\u{0}" + name) }
            guard let snap = snapshots.snapshot(host: host, name: name) else { return .skipped }
            let r = await monitor.execute(host: host, command: TmuxCommands.restore(snap))
            if r.timedOut { return .failed("timed out; check whether the session was created") }
            guard r.exit != 0 else { return .done }
            return .failed(CommandFailure.reason(host: host, r))
        }
        monitor.refreshNow(host: host)
        if !result.isClean { actionError = result.message(action: .restore, host: host) }
    }

    /// Forgetting is permanent, so every entry point asks first (one name or several).
    func requestForget(host: String, names: [String]) {
        guard !names.isEmpty else { return }
        forgetRequest = ForgetRequest(host: host, names: names)
    }

    func forgetSaved(host: String, names: [String]) {
        for name in names { snapshots.forget(host: host, name: name) }
        savedVersion += 1
    }

    /// The gate relocked: close any rename sheet, kill alert or forget alert that still shows a hidden session's name.
    func dismissHiddenTargets() {
        func isHidden(_ t: SessionTarget) -> Bool { hidden.isHidden(host: t.host, session: t.session.name) }
        if let t = renameTarget, isHidden(t) { renameTarget = nil }
        if killTargets.contains(where: isHidden) { killTargets = killTargets.filter { !isHidden($0) } }
        if let f = forgetRequest {
            let kept = hidden.dropHidden(f.names, host: f.host)
            if kept.count != f.names.count { forgetRequest = kept.isEmpty ? nil : ForgetRequest(host: f.host, names: kept) }
        }
    }

    func otherNames(host: String, except: String? = nil) -> [String] {
        (monitor.states[host]?.sessions ?? []).map(\.name).filter { $0 != except }
    }

    func setHidden(_ isHidden: Bool, host: String, sessions: [String]) {
        for session in sessions {
            if isHidden { hidden.hide(host: host, session: session) } else { hidden.unhide(host: host, session: session) }
        }
        hiddenVersion += 1
    }
}
