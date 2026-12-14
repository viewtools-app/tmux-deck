import Foundation

/// Last known structure of every session per host, kept so sessions lost to a reboot or a dead server can be rebuilt.
/// One JSON file per host; local only. Keyed by session name (what restore recreates).
public final class SnapshotStore {
    let directory: URL
    var cache: [String: [String: SessionSnapshot]] = [:]

    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TmuxDeck/snapshots", isDirectory: true)
    }

    public init(directory: URL = SnapshotStore.defaultDirectory) {
        self.directory = directory
    }

    /// Reversible, so two host ids never share a file.
    static func fileName(_ host: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        return (host.addingPercentEncoding(withAllowedCharacters: allowed) ?? host) + ".json"
    }

    func url(_ host: String) -> URL { directory.appendingPathComponent(Self.fileName(host)) }

    /// Unreadable or corrupt file = empty; it gets overwritten on the next change.
    func entries(_ host: String) -> [String: SessionSnapshot] {
        if let cached = cache[host] { return cached }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let list = (try? Data(contentsOf: url(host))).flatMap { try? decoder.decode([SessionSnapshot].self, from: $0) }
        let loaded = Dictionary((list ?? []).map { ($0.name, $0) }, uniquingKeysWith: { _, b in b })
        cache[host] = loaded
        return loaded
    }

    func save(_ host: String, _ entries: [String: SessionSnapshot]) {
        cache[host] = entries
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(entries.values.sorted { $0.name < $1.name }) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url(host), options: .atomic)
    }

    /// Live sessions replace their entry; others are kept. Sessions with incomplete data keep their old entry.
    /// Returns true if anything changed (and the file was written).
    @discardableResult
    public func merge(host: String, live: [Session], now: Date) -> Bool {
        var all = entries(host)
        var changed = false
        for session in live {
            guard let snap = SessionSnapshot(session, at: now) else { continue }
            if let old = all[snap.name], old.contentEquals(snap) { continue }
            all[snap.name] = snap
            changed = true
        }
        if changed { save(host, all) }
        return changed
    }

    public func forget(host: String, name: String) {
        var all = entries(host)
        guard all.removeValue(forKey: name) != nil else { return }
        save(host, all)
    }

    /// Call AFTER tmux renamed successfully.
    public func rename(host: String, old: String, new: String) {
        var all = entries(host)
        guard let snap = all.removeValue(forKey: old) else { return }
        all[new] = SessionSnapshot(name: new, created: snap.created, savedAt: snap.savedAt, windows: snap.windows)
        save(host, all)
    }

    /// Entries with no live session of the same name, by name.
    public func saved(host: String, live: [Session]) -> [SessionSnapshot] {
        let liveNames = Set(live.map(\.name))
        return entries(host).values.filter { !liveNames.contains($0.name) }.sorted { $0.name < $1.name }
    }

    public func snapshot(host: String, name: String) -> SessionSnapshot? {
        entries(host)[name]
    }
}
