import Foundation

/// Line diff (LCS), fine for config files of a few hundred lines. Used to preview a config copy.
public enum LineDiff {
    public struct Line: Equatable, Identifiable {
        public enum Kind: Equatable { case same, added, removed }
        public let kind: Kind
        public let text: String
        public var id: String { "\(kind)\(text)" }
        public init(kind: Kind, text: String) { self.kind = kind; self.text = text }
    }

    static func split(_ s: String) -> [String] {
        s.isEmpty ? [] : s.components(separatedBy: "\n")
    }

    public static func hasChanges(_ old: String, _ new: String) -> Bool {
        diff(old, new).contains { $0.kind != .same }
    }

    public static func diff(_ old: String, _ new: String) -> [Line] {
        let a = split(old), b = split(new)
        var lcs = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                lcs[i][j] = a[i] == b[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
            }
        }
        var out: [Line] = []
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, j < b.count, a[i] == b[j] {
                out.append(Line(kind: .same, text: a[i])); i += 1; j += 1
            } else if j < b.count, i == a.count || lcs[i][j + 1] > lcs[i + 1][j] {
                out.append(Line(kind: .added, text: b[j])); j += 1
            } else {
                out.append(Line(kind: .removed, text: a[i])); i += 1
            }
        }
        return out
    }
}
