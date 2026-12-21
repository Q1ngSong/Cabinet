import SwiftUI

/// Synchronize Cabinet's own buttons only after the native row service accepts a change.
@MainActor final class CustomItemController: NSObject, NSWindowDelegate {
    let catalog: CustomItemCatalog
    let artwork = CustomItemArtwork()
    let buttons = CustomItemStatusButtons()
    var revealEmbeddedEditor: () -> Void = {}
    private let service: any MenuBarService
    private var observation: Task<Void, Never>?
    private var window: NSWindow?
    private(set) var draft: CustomItemDraft?

    init(service: any MenuBarService, catalog: CustomItemCatalog) {
        self.service = service
        self.catalog = catalog
    }

    func start() {
        guard observation == nil else { return }
        let stream = service.changes()
        catalog.didChange = { [weak self] in
            guard let self else { return }
            artwork.retain(catalog.entries)
            syncButtons()
        }
        buttons.onOpen = { [weak self] entry in self?.open(entry) }
        buttons.onEdit = { [weak self] entry in self?.edit(entry) }
        syncButtons()
        observation = Task { [weak self] in
            for await _ in stream {
                guard !Task.isCancelled, let self else { break }
                self.syncButtons()
            }
        }
    }

    func stop() {
        observation?.cancel()
        observation = nil
        catalog.didChange = nil
        buttons.sync([], artwork: artwork)
        window?.close()
    }

    private func syncButtons() {
        let pins = catalog.active(in: service.rowConfiguration, current: service.currentRow,
                                  showAll: service.visibilityIsSuspended)
        buttons.sync(pins, artwork: artwork)
    }

    private func open(_ entry: CustomItem) {
        guard let target = entry.resolvedURL, NSWorkspace.shared.open(target) else {
            NSSound.beep()
            edit(entry)
            return
        }
    }

    func acceptDrop(_ urls: [URL], present: ((CustomItem?, URL) -> Bool)? = nil) -> Bool {
        let valid = urls.compactMap(CustomItem.destination)
        guard !valid.isEmpty else { return false }
        if valid.count > 1 { return canBeginEditing() && catalog.addValidated(valid) }
        let entry = catalog.entries.first { $0.url == valid[0] }
        return present?(entry, valid[0]) ?? edit(entry, initial: valid[0])
    }

    // Never acknowledge a second drop or replace an unfinished edit with a different target.
    func canBeginEditing() -> Bool {
        guard let draft else { return true }
        draft.error = L10n.text("rows.settings.customBusy")
        if let window {
            window.makeKeyAndOrderFront(nil)
        } else {
            revealEmbeddedEditor()
        }
        return false
    }

    func beginEditing(_ entry: CustomItem?, initial: URL?) -> CustomItemDraft? {
        guard canBeginEditing() else { return nil }
        let draft = CustomItemDraft(catalog, entry, initial)
        self.draft = draft
        return draft
    }

    func finishEditing(_ editor: CustomItemDraft) {
        if draft === editor { draft = nil }
    }

    @discardableResult
    func edit(_ entry: CustomItem? = nil, initial: URL? = nil) -> Bool {
        guard let draft = beginEditing(entry, initial: initial) else { return false }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: CustomItemEditor.size),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        self.window = window
        draft.finish = { [weak window] in window?.close() }
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.title = title
        window.contentView = NSHostingView(rootView: CustomItemEditor(draft: draft))
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        return true
    }

    private var title: String {
        L10n.text(draft?.original == nil ? "rows.settings.customAdd" : "rows.settings.customEdit")
            .trimmingCharacters(in: CharacterSet(charactersIn: "…"))
    }

    func refreshLanguage() {
        buttons.refreshLanguage()
        window?.title = title
    }

    func windowWillClose(_ notification: Notification) {
        draft = nil
        window = nil
    }
}
