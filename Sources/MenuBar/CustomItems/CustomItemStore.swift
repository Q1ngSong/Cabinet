import Foundation

/// MenuBarRows is the only editable layout. Persist shortcuts separately so older Cabinet versions
/// can still read the original native rows, and restore their positions by stable row ID.
@MainActor
final class CustomItemStore {
    private struct Placement: Codable, Equatable {
        let index: Int
        let key: String
    }

    private struct Snapshot: Codable {
        var entries: [CustomItem] = []
        var placements: [String: [Placement]] = [:]
    }

    private static let storageKey = "customMenuBarShortcuts.v1"
    private let defaults: UserDefaults?
    private var snapshot = Snapshot()
    var entries: [CustomItem] { snapshot.entries }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        guard let data = defaults?.data(forKey: Self.storageKey),
              let saved = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        var seen = Set<String>()
        snapshot = saved
        snapshot.entries = saved.entries.filter {
            MenuBarItem.isShortcutKey($0.key) && $0.url.isFileURL && seen.insert($0.key).inserted
        }
    }

    func restoring(_ rows: MenuBarRows) -> MenuBarRows {
        let known = Set(entries.map(\.key))
        var result = rows
        for (row, rowID) in rows.ids.enumerated() {
            for position in snapshot.placements[rowID] ?? [] where known.contains(position.key) {
                let keys = result.rows[row]
                let before = keys.indices.contains(position.index) ? keys[position.index] : nil
                result.insert(position.key, in: row, before: before)
            }
        }
        return result
    }

    func save(_ items: [CustomItem]) {
        let known = Set(items.map(\.key))
        snapshot.entries = items
        snapshot.placements = snapshot.placements.compactMapValues { positions in
            let retained = positions.filter { known.contains($0.key) }
            return retained.isEmpty ? nil : retained
        }
        persist()
    }

    func savePlacements(in rows: MenuBarRows) -> MenuBarRows {
        var placements: [String: [Placement]] = [:]
        let known = Set(entries.map(\.key))
        var native = rows
        for (row, keys) in rows.rows.enumerated() {
            for (index, key) in keys.enumerated() where MenuBarItem.isShortcutKey(key) {
                native.remove(key, from: row)
                if known.contains(key) {
                    placements[rows.ids[row], default: []].append(Placement(index: index, key: key))
                }
            }
        }
        if placements != snapshot.placements {
            snapshot.placements = placements
            persist()
        }
        return native
    }

    private func persist() {
        if let defaults, let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}
