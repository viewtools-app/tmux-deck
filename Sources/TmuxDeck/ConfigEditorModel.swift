import SwiftUI
import DeckCore

@MainActor
final class ConfigEditorModel: ObservableObject {
    struct CopyTarget: Identifiable {
        let host: String
        let file: TmuxConfFile
        var id: String { host }
        var diff: [LineDiff.Line]
        var result: String?
        var failed = false
    }

    let monitor: HostMonitor
    @Published var host = ""
    /// Host that `file`/`text`/`catalog` were read from; Save refuses to write to any other host.
    private(set) var loadedHost: String?
    private var loadID = 0
    @Published var file: TmuxConfFile?
    @Published var original = ""
    @Published var text = ""
    @Published var catalog: [TmuxOption] = []
    @Published var loading = false
    @Published var busy = false
    @Published var status: (text: String, isError: Bool)?
    @Published var copyTargets: [CopyTarget] = []
    /// "Reading <host>…" while Copy To reads the target files.
    @Published var copyProgress: String?
    /// A form change waiting for confirmation because it would kill detached sessions.
    @Published var pendingHazard: (option: TmuxOption, value: String, reason: String)?
    /// Hazards in the draft at save time (also catches ones typed into the file editor).
    @Published var saveHazards: [ConfHazard] = []

    init(monitor: HostMonitor) { self.monitor = monitor }

    var dirty: Bool { text != original }
    var conf: TmuxConf { TmuxConf(text) }

    func load() async {
        guard !host.isEmpty else { return }
        let h = host
        loadID += 1
        let id = loadID
        if loadedHost != h { clearLoaded() }   // never show the previous host's file under the new host
        loading = true
        status = nil
        async let readResult = monitor.execute(host: h, command: TmuxConfCommands.read)
        async let catalogResult = monitor.execute(host: h, command: TmuxOptionCatalog.fetchCommand)
        let (r, c) = await (readResult, catalogResult)
        guard ConfHostGuard.shouldApply(startedFor: h, current: host, loadID: id, latestID: loadID,
                                        cancelled: Task.isCancelled) else {
            if id == loadID { loading = false }   // cancelled with no newer load: do not leave the spinner on
            return
        }
        loading = false
        guard r.exit == 0 else {
            clearLoaded()
            status = ("Couldn't read config on \(LocalHost.displayName(h)): " + CommandFailure.reason(host: h, r), true)
            return
        }
        let f = TmuxConfFile.parse(r.stdout)
        file = f
        loadedHost = h
        original = f.content
        text = f.content
        catalog = c.exit == 0 ? TmuxOptionCatalog.parse(c.stdout) : []
        if c.exit != 0 {
            status = (c.exit == 127 ? "tmux is not installed on \(LocalHost.displayName(h)). " + (CommandFailure.hint(host: h, c) ?? "")
                      : "Couldn't load option list on \(LocalHost.displayName(h)): " + CommandFailure.reason(host: h, c), true)
        }
    }

    private func clearLoaded() {
        file = nil
        loadedHost = nil
        original = ""
        text = ""
        catalog = []
    }

    func set(_ option: TmuxOption, to value: String) {
        if let reason = ConfHazard.reason(name: option.name, value: value) {
            pendingHazard = (option, value, reason)
            return
        }
        apply(option, value)
    }

    func confirmPendingHazard() {
        if let p = pendingHazard { apply(p.option, p.value) }
        pendingHazard = nil
    }

    /// Bumped when a hazardous value is refused, so the field that showed it goes back to the file's value.
    @Published private(set) var rejectedCount = 0

    func cancelPendingHazard() {
        guard pendingHazard != nil else { return }
        pendingHazard = nil
        rejectedCount += 1
    }

    private func apply(_ option: TmuxOption, _ value: String) {
        text = option.name == "prefix" ? conf.settingPrefix(value).text : conf.setting(option.name, to: value, scope: option.scope).text
    }

    func reset(_ option: TmuxOption) {
        text = conf.removing(option.name).text
    }

    /// Saves, or asks first if the draft contains a hazard.
    func requestSave() async {
        let hazards = conf.hazards()
        if hazards.isEmpty { await save() } else { saveHazards = hazards }
    }

    func save() async {
        guard let file else { return }
        guard ConfHostGuard.canSave(loadedHost: loadedHost, selected: host) else {
            status = ("The loaded config belongs to a different host. Reload before saving.", true)
            return
        }
        busy = true
        let content = text
        let r = await monitor.execute(host: host, command: TmuxConfCommands.apply(path: file.path, content: content, reload: true))
        busy = false
        if let failure = ApplyFailure(exit: r.exit) {
            status = (failure.message + detail(r), true)
            if failure == .reload { original = content }   // file was written
        } else if r.exit != 0 {
            status = (CommandFailure.message("save config", session: nil, host: host, r), true)
        } else {
            original = content
            self.file = TmuxConfFile(path: file.path, content: content, exists: true)
            status = ("Saved. Old file backed up next to \(file.path); running tmux reloaded.", false)
        }
    }

    func detail(_ r: CommandResult) -> String {
        let s = r.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? "" : ":\n" + s
    }

    /// Reads each target host's file and diffs it against the current draft.
    /// Cancelling the calling task stops after the host being read and leaves `copyTargets` untouched.
    func prepareCopy(to hosts: [String]) async {
        busy = true
        defer { busy = false; copyProgress = nil }
        var targets: [CopyTarget] = []
        for h in hosts {
            copyProgress = "Reading \(LocalHost.displayName(h))…"
            let r = await monitor.execute(host: h, command: TmuxConfCommands.read)
            if Task.isCancelled { return }
            let f = TmuxConfFile.parse(r.stdout)
            var t = CopyTarget(host: h, file: f, diff: LineDiff.diff(f.content, text))
            if r.exit != 0 { t.result = "Couldn't read: " + CommandFailure.reason(host: h, r); t.failed = true }
            targets.append(t)
        }
        copyTargets = targets
    }

    func performCopy() async {
        busy = true
        for i in copyTargets.indices where !copyTargets[i].failed {
            let t = copyTargets[i]
            let r = await monitor.execute(host: t.host, command: TmuxConfCommands.apply(path: t.file.path, content: text, reload: true))
            if let failure = ApplyFailure(exit: r.exit) {
                copyTargets[i].result = failure.message + detail(r)
                copyTargets[i].failed = failure != .reload
            } else {
                copyTargets[i].result = r.exit == 0 ? "Wrote \(t.file.path)" : CommandFailure.message("write config", session: nil, host: t.host, r)
                copyTargets[i].failed = r.exit != 0
            }
        }
        busy = false
    }
}
