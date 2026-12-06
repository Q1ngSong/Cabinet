import Foundation

/// Ordered references to original status items. One original may belong to several rows.
public struct MenuBarRows: Equatable, Sendable {
    public private(set) var rows: [[String]]
    public private(set) var names: [String]
    public var selectedKeys: Set<String> { Set(rows.flatMap { $0 }) }

    public init(_ rows: [[String]] = [[], [], []], names: [String] = []) {
        self.rows = (rows.isEmpty ? [[]] : rows).map { row in
            var seen = Set<String>()
            return row.filter { Self.accepts($0) && seen.insert($0).inserted }
        }
        self.names = self.rows.indices.map { names.indices.contains($0) ? Self.cleanName(names[$0]) : "" }
    }

    public func title(for row: Int) -> String {
        names.indices.contains(row) && !names[row].isEmpty ? names[row] : L10n.text("tray.rows.number", String(row + 1))
    }

    public mutating func rename(_ row: Int, to name: String) {
        guard names.indices.contains(row) else { return }
        names[row] = Self.cleanName(name)
    }

    private static func cleanName(_ name: String) -> String {
        name.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Cabinet's controls must stay outside the rows they control.
    public static func accepts(_ key: String) -> Bool {
        !key.isEmpty && key != MenuBarItem.managerBundleID && !key.hasPrefix(MenuBarItem.managerBundleID + ":")
    }

    /// Migration from the original three-row, single-membership format.
    public init(assignments: [String: Int]) {
        self.init((0..<3).map { row in assignments.keys.filter { assignments[$0] == row }.sorted() })
    }

    public func contains(_ key: String, in row: Int) -> Bool {
        rows.indices.contains(row) && rows[row].contains(key)
    }

    public mutating func resize(to count: Int) {
        let count = max(1, count)
        rows = Array(rows.prefix(count)) + Array(repeating: [], count: max(0, count - rows.count))
        names = Array(names.prefix(count)) + Array(repeating: "", count: max(0, count - names.count))
    }

    public mutating func removeRow(at row: Int) {
        guard rows.count > 1, rows.indices.contains(row) else { return }
        rows.remove(at: row); names.remove(at: row)
    }

    public mutating func moveRow(from source: Int, to destination: Int) {
        guard rows.indices.contains(source), rows.indices.contains(destination), source != destination else { return }
        rows.insert(rows.remove(at: source), at: destination)
        names.insert(names.remove(at: source), at: destination)
    }

    /// Inserting an existing reference reorders it in this row; other rows are untouched.
    public mutating func insert(_ key: String, in row: Int, before target: String? = nil) {
        guard rows.indices.contains(row), Self.accepts(key), key != target else { return }
        rows[row].removeAll { $0 == key }
        let index = target.flatMap { rows[row].firstIndex(of: $0) } ?? rows[row].endIndex
        rows[row].insert(key, at: index)
    }

    /// Adopt observed ordering without enrolling neighbours or dropping offline references.
    public mutating func reorder(_ keys: [String], in row: Int) {
        guard rows.indices.contains(row), Set(keys).count == keys.count,
              Set(keys).isSubset(of: Set(rows[row])) else { return }
        let observed = Set(keys)
        var remaining = keys.makeIterator()
        rows[row] = rows[row].map { observed.contains($0) ? remaining.next()! : $0 }
    }

    public mutating func remove(_ key: String, from row: Int) {
        guard rows.indices.contains(row) else { return }
        rows[row].removeAll { $0 == key }
    }

    public mutating func remove(_ key: String) {
        for row in rows.indices { remove(key, from: row) }
    }
}
