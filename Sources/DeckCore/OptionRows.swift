import Foundation

/// One config form row: option plus effective value (from the file, or the tmux default).
public struct OptionRow: Equatable, Identifiable {
    public let option: TmuxOption
    public let value: String
    public let isSet: Bool
    /// Set in the file but unknown to this host's tmux (e.g. copied from a newer version).
    public let unknown: Bool
    public var id: String { option.name }
}

public enum OptionRows {
    public static func make(catalog: [TmuxOption], conf: TmuxConf, search: String, onlyChanged: Bool) -> [OptionRow] {
        let known = Set(catalog.map(\.name))
        // Parse once; later lines win.
        let assignments = conf.assignments()
        let fileValues = Dictionary(assignments.map { ($0.name, $0.value) }, uniquingKeysWith: { _, last in last })
        var rows = catalog.map { option -> OptionRow in
            let set = option.kind == .array ? nil : fileValues[option.name]
            return OptionRow(option: option, value: set ?? option.defaultValue, isSet: set != nil, unknown: false)
        }
        var seen = Set<String>()
        for a in assignments where !known.contains(a.name) && !a.name.hasPrefix("@") && seen.insert(a.name).inserted {
            rows.append(OptionRow(option: TmuxOption(scope: .session, name: a.name, defaultValue: "", kind: .text),
                                  value: fileValues[a.name] ?? "", isSet: true, unknown: true))
        }
        let query = search.trimmingCharacters(in: .whitespaces)
        return rows.filter { row in
            (!onlyChanged || row.isSet) && (query.isEmpty || row.option.name.range(of: query, options: .caseInsensitive) != nil)
        }
    }
}
