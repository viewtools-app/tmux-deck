import Foundation

public struct VisibleSession: Equatable, Identifiable {
    public let session: Session
    public let hidden: Bool
    public var id: String { session.id }

    public init(session: Session, hidden: Bool) {
        self.session = session
        self.hidden = hidden
    }
}

/// Hidden sessions per host. Stored locally (UserDefaults) only, never synced.
public final class HiddenStore {
    let defaults: UserDefaults
    let key: String

    public init(defaults: UserDefaults = .standard, key: String = "hiddenSessions") {
        self.defaults = defaults
        self.key = key
    }

    var all: [String: [String]] {
        get { defaults.dictionary(forKey: key) as? [String: [String]] ?? [:] }
        set { defaults.set(newValue, forKey: key) }
    }

    public func isHidden(host: String, session: String) -> Bool {
        all[host]?.contains(session) == true
    }

    /// `names` without the hidden ones: what a confirmation may still show after the gate relocks.
    public func dropHidden(_ names: [String], host: String) -> [String] {
        names.filter { !isHidden(host: host, session: $0) }
    }

    public func hide(host: String, session: String) {
        guard !isHidden(host: host, session: session) else { return }
        all[host, default: []].append(session)
    }

    public func unhide(host: String, session: String) {
        all[host]?.removeAll { $0 == session }
    }

    /// Call AFTER tmux renamed successfully, so a hidden session doesn't resurface under its new name.
    public func rename(host: String, old: String, new: String) {
        guard isHidden(host: host, session: old) else { return }
        unhide(host: host, session: old)
        hide(host: host, session: new)
    }

    /// While locked, hidden sessions are dropped entirely (no UI, no search, no capture).
    public func visible(_ sessions: [Session], host: String, unlocked: Bool) -> [VisibleSession] {
        let hidden = Set(all[host] ?? [])
        return sessions.compactMap { s in
            let isHidden = hidden.contains(s.name)
            return isHidden && !unlocked ? nil : VisibleSession(session: s, hidden: isHidden)
        }
    }
}

public enum SessionName {
    public enum Problem: Equatable {
        case empty, forbiddenCharacter, controlCharacter, duplicate

        public var message: String {
            switch self {
            case .empty: "Name cannot be empty"
            case .forbiddenCharacter: "tmux does not allow . or : in names"
            case .controlCharacter: "Name cannot contain tabs, newlines or control characters"
            case .duplicate: "A session with this name already exists"
            }
        }
    }

    /// `existing`: other session names on the same host (excluding itself when renaming).
    public static func validate(_ name: String, existing: [String]) -> Problem? {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return .empty }
        if name.contains(".") || name.contains(":") { return .forbiddenCharacter }
        // tmux prints control characters escaped, so the listed name differs from the real one and attach/kill by name misses.
        if name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) { return .controlCharacter }
        if existing.contains(name) { return .duplicate }
        return nil
    }
}
