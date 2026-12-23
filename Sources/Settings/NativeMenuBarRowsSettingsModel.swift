import AppKit
import Observation

/// Row memberships are edited locally; Apply changes native visibility without moving icons.
@MainActor @Observable
final class NativeMenuBarRowsSettingsModel {
    private(set) var draft: MenuBarRows
    private(set) var baseline: MenuBarRows
    private(set) var items: [MenuBarItem] = []
    private(set) var knownItems: [String: MenuBarItem] = [:]
    private(set) var images: [String: CGImage] = [:]
    private(set) var applicationNames: [String: String] = [:]
    private(set) var locationWarnings = MenuBarLocationWarnings()
    var locationWarningNames: [String] { locationWarnings.appNames(using: applicationNames) }
    private(set) var currentRow: Int
    var highlightedRow: Int? {
        guard let target = navigator.targetRow else { return visibilityIsSuspended ? nil : currentRow }
        return target < 0 ? nil : rowOrder.index(for: target)
    }
    private(set) var available: Bool
    private(set) var visibilityIsSuspended: Bool
    private(set) var unavailableReason: String?
    private(set) var diagnosticDetails: [String]
    private var messageKey: String?
    private(set) var loading = false
    private(set) var applying = false
    private var rowOrder: MenuBarRowOrder
    private let customController: CustomItemController
    private var catalog: CustomItemCatalog { customController.catalog }
    var search = ""
    @ObservationIgnored private let service: any MenuBarService
    @ObservationIgnored private let navigator: MenuBarRowNavigator
    @ObservationIgnored let icons: MenuBarIconCache
    @ObservationIgnored private var observation: Task<Void, Never>?
    @ObservationIgnored private var refreshPending = false
    @ObservationIgnored private let refreshResults = Broadcaster<Void>()
    @ObservationIgnored private var stopped = false
    @ObservationIgnored private var inventoryRevision: Int?
    @ObservationIgnored private var rowSelection: Task<Bool, Never>?

    init(service: any MenuBarService, icons: MenuBarIconCache? = nil,
         navigator: MenuBarRowNavigator? = nil, customController: CustomItemController? = nil) {
        self.customController = customController ?? CustomItemController(service: service, catalog: CustomItemCatalog())
        self.service = service; self.icons = icons ?? MenuBarIconCache()
        self.navigator = navigator ?? MenuBarRowNavigator(service: service)
        let rows = service.rowConfiguration
        draft = rows; baseline = rows
        rowOrder = MenuBarRowOrder(count: rows.rows.count)
        currentRow = service.currentRow; available = service.isAvailable
        visibilityIsSuspended = service.visibilityIsSuspended
        unavailableReason = service.unavailableReason
        diagnosticDetails = service.diagnosticDetails
    }

    deinit { observation?.cancel() }

    func setVisible(_ visible: Bool) {
        guard !visible || !stopped else { return }
        guard visible != (observation != nil) else { return }
        if !visible { observation?.cancel(); observation = nil; refreshPending = false; return }
        let changes = service.changes()
        observation = Task { [weak self] in
            await self?.refresh()
            for await _ in changes {
                guard !Task.isCancelled else { return }
                await self?.serviceChanged()
            }
        }
    }

    /// Pending UI work must not restart discovery after application shutdown begins.
    func stop() {
        stopped = true
        refreshResults.finish()
        rowSelection?.cancel()
        setVisible(false)
    }

    private func serviceChanged() async {
        let availabilityChanged = available != service.isAvailable
        readStatus()
        guard availabilityChanged || baseline != service.rowConfiguration || service.inventoryRevision == nil
            || inventoryRevision != service.inventoryRevision else { return }
        await refresh()
    }

    var hasChanges: Bool { draft != baseline || rowOrder.isReordered }
    var rowIDs: [UUID] { rowOrder.ids }
    var statusMessage: String? {
        if let unavailableReason { return unavailableReason }
        if let messageKey { return L10n.text(messageKey) }
        return visibilityIsSuspended && !hasChanges ? L10n.text("rows.settings.nativeResetDone") : nil
    }
    var unavailableMessage: String { unavailableReason ?? L10n.text("menuBar.native.unavailable") }
    var discoveredItemCount: Int { Set(items.map(\.selectionKey)).count }

    func iconInventory(matching query: String) -> MenuBarIconInventory {
        // Search all siblings before choosing the representative of each visibility group.
        let matching = items.filter { item in
            query.isEmpty || item.title.localizedCaseInsensitiveContains(query)
                || item.bundleID.localizedCaseInsensitiveContains(query)
                || shortName(for: item).localizedCaseInsensitiveContains(query)
        }
        let shortcuts = catalog.items.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
        return MenuBarIconInventory(discovered: matching, custom: shortcuts, assignedKeys: baseline.selectedKeys)
    }

    func image(for item: MenuBarItem, includeFallback: Bool = false) -> CGImage? {
        if item.isCustom {
            guard let entry = catalog.entry(item.selectionKey) else { return nil }
            return customController.artwork.image(for: entry)
        }
        return images[item.id] ?? (includeFallback ? icons.preview(for: item)?.image : nil)
    }

    private(set) var shortcutEditor: CustomItemDraft?

    func addCustom() { presentShortcut(nil, initial: nil) }
    func editCustom(_ key: String) {
        if let entry = catalog.entry(key) { presentShortcut(entry, initial: nil) }
    }

    func acceptCustomDrop(_ urls: [URL]) -> Bool {
        guard !stopped, !applying else { return false }
        return customController.acceptDrop(urls) { self.presentShortcut($0, initial: $1) }
    }

    @discardableResult
    private func presentShortcut(_ item: CustomItem?, initial: URL?) -> Bool {
        guard !stopped, !applying,
              let draft = customController.beginEditing(item, initial: initial) else { return false }
        shortcutEditor = draft
        draft.finish = { [weak self, weak draft] in
            guard let self, let draft, shortcutEditor === draft else { return }
            customController.finishEditing(draft)
            shortcutEditor = nil
        }
        return true
    }

    func deleteCustom(_ key: String) {
        guard !stopped, !applying, !hasChanges, catalog.entry(key) != nil,
              customController.canBeginEditing() else { return }
        guard service.rowConfiguration == baseline else { messageKey = "rows.settings.conflict"; return }
        if !baseline.selectedKeys.contains(key) { catalog.remove(key); return }
        var next = baseline
        next.remove(key)
        applying = true
        let task = navigator.configureRows(next, replacing: baseline)
        Task {
            if await task.value {
                catalog.remove(key)
                resetDraft()
                messageKey = nil
            } else {
                messageKey = "rows.settings.failed"
            }
            applying = false
            await refresh()
        }
    }
    func shortName(for item: MenuBarItem) -> String {
        if item.isCustom { return item.title }
        return MenuBarItemName.displayName(for: item, applicationName: applicationNames[item.bundleID])
    }
    func liveItems(for key: String) -> [MenuBarItem] {
        if let entry = catalog.entry(key) { return [entry.item()] }
        return items.filter { $0.selectionKey == key }
    }
    func isOffline(_ item: MenuBarItem) -> Bool { !item.isCustom && !items.contains { $0.id == item.id } }
    func itemStatus(_ item: MenuBarItem, grouped: Bool = false) -> String {
        let status = specificHint(for: item) ?? L10n.text("rows.settings.nativeLinked")
        return locationWarnings.annotate(status, for: item, grouped: grouped)
    }
    private func specificHint(for item: MenuBarItem) -> String? {
        if item.isCustom { return L10n.text("rows.settings.customHint") }
        if isOffline(item) { return L10n.text("rows.settings.nativeOffline") }
        if !item.canMove { return L10n.text("rows.settings.nativeReadOnly") }
        if MenuBarItemName.isInputMenu(item) { return L10n.text("rows.settings.nativeInputMenu") }
        if item.systemIdentifier != nil || SiriMenuBarItem.identifies(item) {
            return L10n.text("rows.settings.nativeSystemItem")
        }
        return nil
    }
    func help(for item: MenuBarItem, showsName: Bool = false) -> String {
        let hint = iconHint(for: item, showsName: showsName)
        return locationWarnings.annotate(hint, for: item, grouped: showsName)
    }
    private func iconHint(for item: MenuBarItem, showsName: Bool) -> String {
        let name = shortName(for: item)
        if showsName {
            let namedSystemItem = MenuBarItemName.isLiveActivity(item) || MenuBarItemName.isInputMenu(item)
            let title = namedSystemItem ? name + " · " + item.title : item.title
            return [title, specificHint(for: item)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
        }
        let scroll = L10n.text("rows.settings.scrollHint")
        let hint = name.isEmpty ? scroll : L10n.text("rows.settings.rowIconHelp", name, scroll)
        return isOffline(item) ? hint + "\n" + L10n.text("rows.settings.nativeOffline") : hint
    }
    func rowItems(for key: String) -> [MenuBarItem] {
        let live = liveItems(for: key)
        if !live.isEmpty { return live }
        let remembered = knownItems.values.filter { $0.selectionKey == key }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        if !remembered.isEmpty { return remembered }
        if let cached = icons.offlineItem(for: key) { return [cached] }
        let bundle = String(key.split(separator: ":", maxSplits: 1).first ?? "")
        return [MenuBarItem(id: "offline:" + key, title: bundle, bundleID: bundle,
                            frame: CGRect(x: 0, y: 0, width: 28, height: 28), selectionKey: key,
                            isVisible: false, canMove: false)]
    }

    /// Only diagnostics waits. The navigator's refresh callback must return before Apply can finish.
    func refreshForDiagnostics() async -> Bool {
        guard !stopped, !Task.isCancelled else { return false }
        while loading || applying {
            var results = refreshResults.stream(bufferingNewest: 1).makeAsyncIterator()
            if await results.next() != nil { return !stopped && !Task.isCancelled }
            // Reopening the window can replace a cancelled observation with a new scan.
            guard observation != nil, !stopped, !Task.isCancelled else { return false }
        }
        await refresh()
        return !stopped && !Task.isCancelled
    }

    func refresh() async {
        guard !stopped, !Task.isCancelled else {
            if !loading && !applying { refreshResults.finish() }
            return
        }
        guard !loading, !applying else { refreshPending = true; return }
        refreshPending = false
        loading = true
        defer {
            loading = false
            if !applying { refreshResults.finish() }
            if refreshPending {
                refreshPending = false
                Task { [weak self] in await self?.refresh() }
            }
        }
        if service.isAvailable { service.start() }
        let found = await service.inventory()
        guard !stopped, !Task.isCancelled else { return }
        inventoryRevision = service.inventoryRevision
        locationWarnings = MenuBarLocationWarnings(items: found)
        icons.rememberApplications(in: found)
        // Native discovery migrates old per-item keys; retain a draft only after a user edit.
        if !hasChanges { resetDraft() }
        readStatus()
        items = found.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        // Replace live groups in full, keeping individual icons for selected offline groups.
        var missingKeys = draft.selectedKeys.union(baseline.selectedKeys)
        missingKeys.subtract(items.lazy.map(\.selectionKey))
        var refreshedItems = knownItems.filter { missingKeys.contains($0.value.selectionKey) }
        for item in items { refreshedItems[item.id] = item }
        knownItems = refreshedItems

        let retainedBundles = Set(knownItems.values.map(\.bundleID))
        applicationNames = applicationNames.filter { retainedBundles.contains($0.key) }
        let bundles = Set(items.filter { !MenuBarSystemIcons.isSystemItem($0) }.map(\.bundleID))
        for bundle in bundles {
            if let name = MenuBarIconCache.applicationName(bundle) {
                applicationNames[bundle] = name
            }
        }

        var refreshedImages: [String: CGImage] = [:]
        for item in refreshedItems.values {
            missingKeys.remove(item.selectionKey)
            refreshedImages[item.id] = icons.preview(for: item)?.image
        }
        for key in missingKeys where !MenuBarItem.isShortcutKey(key) {
            if let item = icons.offlineItem(for: key) {
                refreshedImages[item.id] = icons.preview(for: item)?.image
            }
        }
        images = refreshedImages
        if !applying { refreshResults.send(()) }
    }

    func refreshLanguage() {
        unavailableReason = service.unavailableReason
        customController.refreshLanguage()
    }

    private func readStatus() {
        available = service.isAvailable; unavailableReason = service.unavailableReason
        diagnosticDetails = service.diagnosticDetails
        visibilityIsSuspended = service.visibilityIsSuspended
        if visibilityIsSuspended && messageKey == "rows.settings.saved" { messageKey = nil }
        currentRow = rowOrder.index(for: service.currentRow)
    }

    func resize(to count: Int) {
        guard !applying else { return }
        draft.resize(to: count); rowOrder.resize(to: draft.rows.count)
        currentRow = rowOrder.index(for: service.currentRow); messageKey = nil
    }
    func removeRow(at row: Int) {
        guard !applying, draft.rows.count > 1, draft.rows.indices.contains(row) else { return }
        draft.removeRow(at: row)
        rowOrder.remove(at: row); currentRow = rowOrder.index(for: service.currentRow); messageKey = nil
    }
    @discardableResult func moveRow(from source: Int, to destination: Int) -> Bool {
        guard !applying, rowOrder.move(from: source, to: destination) else { return false }
        draft.moveRow(from: source, to: destination)
        currentRow = rowOrder.index(for: service.currentRow); messageKey = nil
        return true
    }
    func renameRow(_ row: Int, to name: String) {
        guard !applying else { return }
        draft.rename(row, to: name); messageKey = nil
    }
    func setRowVisible(_ row: Int, _ visible: Bool) {
        guard !applying else { return }
        draft.setVisible(visible, for: row); messageKey = nil
    }
    @discardableResult func insert(_ key: String, in row: Int, before target: String? = nil) -> Bool {
        guard !applying, MenuBarRows.accepts(key), draft.rows.indices.contains(row),
              draft.selectedKeys.contains(key) || liveItems(for: key).contains(where: \.canMove) else { return false }
        draft.insert(key, in: row, before: target); messageKey = nil; return true
    }

    /// Only a completed row drop removes its source membership; inventory drags add a membership.
    @discardableResult func drop(_ item: MenuBarItemDrag, in row: Int, before target: String? = nil) -> Bool {
        guard !applying, draft.rows.indices.contains(row),
              target.map({ draft.contains($0, in: row) }) ?? true else { return false }
        guard let sourceID = item.sourceRow else { return insert(item.key, in: row, before: target) }
        guard let source = rowIDs.firstIndex(of: sourceID), draft.contains(item.key, in: source) else { return false }
        var moved = draft
        moved.insert(item.key, in: row, before: target)
        if source != row { moved.remove(item.key, from: source) }
        draft = moved; messageKey = nil
        return true
    }

    func remove(_ key: String, from row: Int) {
        guard !applying else { return }
        draft.remove(key, from: row); messageKey = nil
    }
    func revert() {
        guard !applying else { return }
        resetDraft(); messageKey = nil
    }

    private func resetDraft() {
        let rows = service.rowConfiguration
        // Inventory refreshes must not replace views (or interrupt a drag) when rows are unchanged.
        if draft != rows || rowOrder.isReordered { rowOrder = MenuBarRowOrder(count: rows.rows.count) }
        draft = rows; baseline = rows; currentRow = service.currentRow
    }

    func resetLayout() async {
        guard !applying else { return }
        applying = true; messageKey = "rows.settings.nativeResetting"
        let success = await navigator.submit(.showAll).value
        readStatus()
        messageKey = success ? nil : "tray.rows.resetFailed"
        applying = false
        await refresh()
    }

    func apply() async {
        guard !stopped, !Task.isCancelled else { return }
        guard hasChanges || visibilityIsSuspended, !applying, !loading else { return }
        guard service.rowConfiguration == baseline else { messageKey = "rows.settings.conflict"; return }
        applying = true; messageKey = nil
        let order = rowOrder
        let success = await navigator.configureRows(draft, replacing: baseline,
                                                    selecting: { order.index(for: $0) }).value
        if success { resetDraft() }
        readStatus()
        if success {
            messageKey = "rows.settings.saved"
        } else {
            messageKey = service.rowConfiguration == baseline
                ? "rows.settings.failed" : "rows.settings.conflict"
        }
        applying = false
        await refresh()
    }

    func selectRow(_ row: Int) async {
        guard !stopped, !Task.isCancelled, !hasChanges, !applying, !loading,
              service.rowConfiguration.rows.indices.contains(row) else { return }
        guard service.rowConfiguration == baseline else { messageKey = "rows.settings.conflict"; return }
        guard row != navigator.selectedRow else { readStatus(); return }
        messageKey = nil
        // Cycling skips a hidden row, but clicking its icons here shows it, like its shortcut does.
        let selection = navigator.submit(service.rowConfiguration.isVisible(row) ? .select(row) : .jump(row))
        rowSelection = selection
        let success = await selection.value
        // Rapid selections can share the same navigation task. Handle its result once.
        guard rowSelection == selection else { return }
        rowSelection = nil
        guard !stopped, !Task.isCancelled else { return }
        readStatus()
        if !success { messageKey = "tray.rows.failed" }
    }
}
