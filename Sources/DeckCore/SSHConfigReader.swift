import Foundation

/// Aliases from `~/.ssh/config`: the first concrete alias of each `Host` line (skipping `*` `?`
/// patterns and `!` negations), in order, deduplicated. `Include` is not followed.
public enum SSHConfigReader {
    public static func hosts(in text: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let parts = line.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" || $0 == "=" })
            guard parts.count == 2, parts[0].lowercased() == "host" else { continue }
            let aliases = parts[1].split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let alias = aliases.first(where: { !$0.contains(where: "*?!".contains) }),
                  seen.insert(alias).inserted else { continue }
            result.append(alias)
        }
        return result
    }

    public static func hosts(fileAt url: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".ssh/config")) -> [String] {
        (try? String(contentsOf: url, encoding: .utf8)).map(hosts(in:)) ?? []
    }
}
