import AppKit

/// Only the process that owns the icon tells us which copy is running.
/// Looking up a bundle ID alone can return a different, installed copy.
struct MenuBarLocationWarnings {
    private var owners: [String: Set<Int32>] = [:]

    init(items: [MenuBarItem] = [], application: (Int32) -> (id: String?, url: URL?)? = { pid in
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return nil }
        return (app.bundleIdentifier, app.bundleURL)
    }) {
        let candidates = Set(items.lazy.filter { !MenuBarSystemIcons.isSystemItem($0) }.compactMap(\.inventoryOwner))
        for owner in candidates {
            guard let bundle = owner.bundleID, bundle != MenuBarItem.managerBundleID,
                  let app = application(owner.pid), app.id == bundle,
                  let url = app.url, url.isFileURL, url.pathExtension.lowercased() == "app" else { continue }
            let path = url.resolvingSymlinksInPath().standardizedFileURL.path
            guard !path.hasPrefix("/Applications/"), !path.hasPrefix("/System/Applications/"),
                  !path.hasPrefix("/System/Library/") else { continue }
            owners[bundle, default: []].insert(owner.pid)
        }
    }

    /// Discovery shows a single chip for the app. Rows show the individual icons.
    func contains(_ item: MenuBarItem, grouped: Bool = false) -> Bool {
        guard let pids = owners[item.bundleID] else { return false }
        return grouped || item.ownerPID.map(pids.contains) == true
    }

    func annotate(_ text: String, for item: MenuBarItem, grouped: Bool) -> String {
        guard contains(item, grouped: grouped) else { return text }
        return [text, L10n.text("rows.settings.locationWarning")].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    func appNames(using names: [String: String]) -> [String] {
        owners.keys.map { names[$0] ?? $0 }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}
