import Foundation
import Observation

/// An app shortcut and the app's native menu bar item have independent memberships.
struct CustomItem: Codable, Equatable {
    static let keyPrefix = "shortcut-"
    let key: String
    let url: URL
    let style: CustomItemIcon

    func item(frame: CGRect = .zero) -> MenuBarItem {
        MenuBarItem(id: key, title: style.title(url), bundleID: "", frame: frame)
    }

    static func isApplication(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "app" && Bundle(url: url)?.executableURL != nil
    }

    static func displayName(_ url: URL) -> String {
        url.pathExtension.lowercased() == "app" ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
    }

    var resolvedURL: URL? {
        guard let target = Self.destination(url), target.path == url.path else { return nil }
        return target
    }

    static func destination(_ source: URL) -> URL? {
        guard source.isFileURL, ["", "localhost"].contains(source.host ?? "") else { return nil }
        let url = source.standardizedFileURL.resolvingSymlinksInPath()
        guard let info = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
              info.isDirectory == true, info.isPackage == false || isApplication(url) else { return nil }
        return URL(fileURLWithPath: url.path, isDirectory: true)
    }
}

extension MenuBarItem {
    var isCustom: Bool { bundleID.isEmpty && Self.isShortcutKey(selectionKey) }

    static func isShortcutKey(_ key: String) -> Bool {
        let prefix = CustomItem.keyPrefix
        return key.hasPrefix(prefix) && UUID(uuidString: String(key.dropFirst(prefix.count))) != nil
    }
}

@MainActor @Observable
final class CustomItemCatalog {
    private let store: CustomItemStore
    private(set) var entries: [CustomItem]
    @ObservationIgnored var didChange: (() -> Void)?

    init(defaults: UserDefaults? = nil) {
        let storage = CustomItemStore(defaults: defaults)
        store = storage
        entries = storage.entries
    }

    var items: [MenuBarItem] { entries.map { $0.item() } }
    func entry(_ key: String) -> CustomItem? { entries.first { $0.key == key } }

    func restoring(_ rows: MenuBarRows) -> MenuBarRows { store.restoring(rows) }

    func savePlacements(in rows: MenuBarRows) -> MenuBarRows { store.savePlacements(in: rows) }

    func active(in rows: MenuBarRows, current: Int, showAll: Bool) -> [CustomItemPin] {
        if showAll { return entries.map { CustomItemPin(entry: $0, rowID: nil) } }
        guard rows.rows.indices.contains(current) else { return [] }
        let assigned = rows.selectedKeys
        let permanent = entries.filter { !assigned.contains($0.key) }
        let visible = permanent + rows.rows[current].compactMap { entry($0) }
        return visible.map { CustomItemPin(entry: $0, rowID: rows.ids[current]) }
    }

    func save(replacing original: CustomItem?, with url: URL, style: CustomItemIcon) -> String? {
        guard let target = CustomItem.destination(url) else { return L10n.text("rows.settings.customInvalid") }
        guard !entries.contains(where: { $0.url == target && $0.key != original?.key }) else {
            return L10n.text("rows.settings.customDuplicate")
        }
        let key = original?.key ?? CustomItem.keyPrefix + UUID().uuidString
        let updated = CustomItem(key: key, url: target, style: style)
        if let original {
            guard let index = entries.firstIndex(of: original) else { return L10n.text("rows.settings.customChanged") }
            entries[index] = updated
        } else {
            entries.append(updated)
        }
        persist()
        return nil
    }

    func addValidated(_ targets: [URL]) -> Bool {
        var known = Set(entries.map(\.url))
        let additions = targets.compactMap { url -> CustomItem? in
            guard known.insert(url).inserted else { return nil }
            return CustomItem(key: CustomItem.keyPrefix + UUID().uuidString, url: url, style: CustomItemIcon())
        }
        guard !additions.isEmpty else { return false }
        entries.append(contentsOf: additions)
        persist()
        return true
    }

    func remove(_ key: String) {
        entries.removeAll { $0.key == key }
        persist()
    }

    private func persist() {
        store.save(entries)
        didChange?()
    }
}
