import Foundation

public enum BulkAction: Hashable { case kill, restore, hide, unhide, forget }

public struct BulkItem: Hashable {
    public enum Kind: Hashable { case live(hidden: Bool), saved }
    public let name: String
    public let kind: Kind
    public init(name: String, kind: Kind) {
        self.name = name
        self.kind = kind
    }
}

/// host + name pairs with an action running; a second trigger for the same pair is skipped, not repeated.
public struct InFlight: Equatable {
    public private(set) var keys: Set<String> = []
    public init() {}

    public static func key(host: String, name: String) -> String { host + "\u{0}" + name }

    public func contains(host: String, name: String) -> Bool { keys.contains(Self.key(host: host, name: name)) }

    /// Marks every name not already in flight and returns those; the caller owns releasing them.
    public mutating func claim(host: String, names: [String]) -> [String] {
        names.filter { keys.insert(Self.key(host: host, name: $0)).inserted }
    }

    public mutating func release(host: String, name: String) { keys.remove(Self.key(host: host, name: name)) }
}

public enum BulkAvailability {
    public static func enabled(items: [BulkItem], hostOnline: Bool, restoring: Set<String>, killing: Set<String> = []) -> Set<BulkAction> {
        guard !items.isEmpty else { return [] }
        var hiddenFlags: [Bool] = []
        for item in items { if case .live(let hidden) = item.kind { hiddenFlags.append(hidden) } }
        let allSaved = hiddenFlags.isEmpty
        var result = Set<BulkAction>()
        if allSaved {
            result.insert(.forget)
            if hostOnline, items.allSatisfy({ !restoring.contains($0.name) }) { result.insert(.restore) }
        } else if hiddenFlags.count == items.count {
            result.insert(.hide)
            if hostOnline, items.allSatisfy({ !killing.contains($0.name) }) { result.insert(.kill) }
            if !hiddenFlags.contains(false) { result.insert(.unhide) }
        }
        return result
    }

    public static func showsUnhide(items: [BulkItem]) -> Bool {
        !items.isEmpty && items.allSatisfy { if case .live(true) = $0.kind { return true } else { return false } }
    }

    /// A7: Delete is Kill when Kill is enabled, otherwise nothing.
    public static func deleteAction(items: [BulkItem], hostOnline: Bool, restoring: Set<String>, killing: Set<String> = []) -> BulkAction? {
        enabled(items: items, hostOnline: hostOnline, restoring: restoring, killing: killing).contains(.kill) ? .kill : nil
    }
}

public struct BulkResult: Equatable {
    public var done: [String]
    public var failed: [Failure]
    /// Names that needed no work (already in flight, no snapshot); not counted as done or in N.
    public var skipped: [String] = []
    public struct Failure: Equatable {
        public let name: String
        public let reason: String
        public init(name: String, reason: String) {
            self.name = name
            self.reason = reason
        }
    }
    public init(done: [String] = [], failed: [Failure] = []) {
        self.done = done
        self.failed = failed
    }
    public var isClean: Bool { failed.isEmpty }

    /// Text for the single "Action Failed" alert; only call when not clean. `host` adds where it happened.
    public func message(action: BulkAction, host: String? = nil) -> String {
        let total = done.count + failed.count
        let (infinitive, past) = Self.verbs(action)
        let on = host.map { " on " + LocalHost.displayName($0) } ?? ""
        if total == 1, let f = failed.first {
            // Single-session wording is what the app showed before multi-select.
            return action == .restore ? "Failed to restore session\(on):\n\(f.name): \(f.reason)"
                                      : "Failed to \(infinitive) session\(host == nil ? "" : " " + f.name)\(on): \(f.reason)"
        }
        return "\(done.count) of \(total) \(past)\(on). Failed:\n" + failed.map { "\($0.name): \($0.reason)" }.joined(separator: "\n")
    }

    private static func verbs(_ a: BulkAction) -> (String, String) {
        switch a {
        case .kill: return ("kill", "killed")
        case .restore: return ("restore", "restored")
        case .hide: return ("hide", "hidden")
        case .unhide: return ("unhide", "unhidden")
        case .forget: return ("forget", "forgotten")
        }
    }
}

public enum BulkStep: Equatable {
    case done, skipped
    case failed(String)
}

@MainActor
public enum BulkRun {
    public static func run(names: [String], perform: (String) async -> String?) async -> BulkResult {
        await run(names: names) { name -> BulkStep in
            if let reason = await perform(name) { return .failed(reason) }
            return .done
        }
    }

    public static func run(names: [String], perform: (String) async -> BulkStep) async -> BulkResult {
        var result = BulkResult()
        for name in names {
            switch await perform(name) {
            case .done: result.done.append(name)
            case .skipped: result.skipped.append(name)
            case .failed(let reason): result.failed.append(.init(name: name, reason: reason))
            }
        }
        return result
    }
}

public struct ConfirmText: Equatable {
    public let title: String
    public let message: String
}

public enum BulkConfirm {
    /// `warnings[i]` belongs to `names[i]`.
    public static func kill(names: [String], host: String, warnings: [[String]]) -> ConfirmText {
        if names.count == 1 {
            let w = warnings.first ?? []
            return ConfirmText(
                title: "Kill session \(names[0])?",
                message: w.isEmpty ? "The session on \(host) will be terminated."
                                   : "This will stop:\n" + w.map { "• " + $0 }.joined(separator: "\n"))
        }
        var lines: [String] = []
        for (i, name) in names.enumerated() {
            lines.append("• " + name)
            for w in i < warnings.count ? warnings[i] : [] { lines.append("   - " + w) }
        }
        return ConfirmText(title: "Kill \(names.count) sessions?",
                           message: "The sessions on \(host) will be terminated:\n" + lines.joined(separator: "\n"))
    }

    public static func forget(names: [String]) -> ConfirmText {
        if names.count == 1 {
            return ConfirmText(title: "Forget \(names[0])?", message: "Its saved layout will be deleted.")
        }
        return ConfirmText(title: "Forget \(names.count) saved sessions?",
                    message: "These saved sessions will be removed and can't be restored:\n" + names.map { "• " + $0 }.joined(separator: "\n"))
    }
}
