import Foundation

/// A dotted numeric version such as "1.2.3" or "v1.2.3" (1 to 4 components, missing ones are 0).
public struct AppVersion: Comparable, Equatable, Sendable {
    public let components: [Int]

    public init?(_ text: String) {
        var s = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if s.first == "v" || s.first == "V" { s = s.dropFirst() }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(parts.count) else { return nil }
        var nums: [Int] = []
        for p in parts {
            guard !p.isEmpty, p.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(p) else { return nil }
            nums.append(n)
        }
        while nums.count < 4 { nums.append(0) }
        components = nums
    }

    public static func < (a: AppVersion, b: AppVersion) -> Bool { a.components.lexicographicallyPrecedes(b.components) }
}

/// The fields of GitHub's releases/latest response the app uses.
public struct ReleaseInfo: Decodable, Equatable, Sendable {
    public let tagName: String
    public let htmlURL: String
    public let draft: Bool
    public let prerelease: Bool

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name", htmlURL = "html_url", draft, prerelease
    }
}

public enum UpdateCheck {
    public static let apiURL = "https://api.github.com/repos/viewtools-app/tmux-deck/releases/latest"
    public static let timeout: TimeInterval = 10

    /// The release when it is a published, stable release newer than `current`; nil otherwise.
    public static func availableUpdate(releaseJSON: Data, current: String) -> ReleaseInfo? {
        guard let release = try? JSONDecoder().decode(ReleaseInfo.self, from: releaseJSON),
              !release.draft, !release.prerelease,
              let latest = AppVersion(release.tagName), let cur = AppVersion(current),
              latest > cur else { return nil }
        return release
    }

    /// The last-check time is saved whenever GitHub answered (any HTTP status); only a request
    /// without an HTTP response (offline, timeout, cancelled) is retried by the hourly tick.
    public static func shouldRecordCheck(statusCode: Int?) -> Bool { statusCode != nil }

    /// Due when never checked, when the interval has passed, or when the clock went backwards.
    public static func isCheckDue(lastCheck: Date?, now: Date, interval: TimeInterval = 24 * 3600) -> Bool {
        guard let last = lastCheck, last <= now else { return true }
        return now.timeIntervalSince(last) >= interval
    }
}

/// What the app knows about updates. `failed` is only ever set by a manual check.
public enum UpdateState: Equatable, Sendable {
    case idle
    case available(ReleaseInfo)
    case upToDate
    case failed
}

extension UpdateCheck {
    /// Turns an HTTP answer into a state: a non-200 status or a body that is not a release is `failed`.
    public static func evaluate(status: Int, body: Data, current: String) -> UpdateState {
        guard status == 200, (try? JSONDecoder().decode(ReleaseInfo.self, from: body)) != nil else { return .failed }
        if let release = availableUpdate(releaseJSON: body, current: current) { return .available(release) }
        return .upToDate
    }

    /// The Settings status line; "Could not check" is only shown for a failed (manual) check.
    public static func statusLine(_ state: UpdateState, current: String) -> String? {
        switch state {
        case .idle: return nil
        case .upToDate: return "Up to date, version \(current)"
        case .available(let r): return "Version \(displayVersion(r.tagName)) is available"
        case .failed: return "Could not check"
        }
    }

    /// "v1.2.3" -> "1.2.3".
    public static func displayVersion(_ tag: String) -> String {
        tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
    }

    /// The indicator shows for an available release the user has not dismissed (dismissal is per version).
    public static func indicatorRelease(_ state: UpdateState, dismissed: String?) -> ReleaseInfo? {
        guard case .available(let r) = state else { return nil }
        if let d = dismissed, let dv = AppVersion(d), let rv = AppVersion(r.tagName), dv == rv { return nil }
        return r
    }

    /// Only an https github.com release page may be opened from the indicator.
    public static func safeReleaseURL(_ text: String) -> URL? {
        guard let url = URL(string: text), url.scheme == "https", url.host?.lowercased() == "github.com" else { return nil }
        return url
    }

    public static let enabledKey = "checkForUpdates"
    public static let lastCheckKey = "updateLastCheck"
    public static let dismissedKey = "updateDismissedVersion"
    public static let installCommand = "brew upgrade tmux-deck"
}
