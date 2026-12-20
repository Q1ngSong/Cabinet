import AppKit
import Observation
import UniformTypeIdentifiers

@MainActor @Observable
final class CustomItemDraft {
    private let catalog: CustomItemCatalog
    let original: CustomItem?
    private var selection: URL?
    private var typedPath = ""
    var style: CustomItemIcon
    var error = ""
    var finish: () -> Void = {}

    init(_ catalog: CustomItemCatalog, _ original: CustomItem?, _ initial: URL?) {
        self.catalog = catalog
        self.original = original
        style = original?.style ?? CustomItemIcon()
        selection = original?.url ?? initial
    }

    // Keep the selected URL until the user edits the path. Trailing spaces can be part of a filename.
    var path: String {
        get { selection?.path ?? typedPath }
        set {
            selection = nil
            typedPath = newValue
            error = ""
        }
    }

    var url: URL? {
        if let selection { return selection }
        if typedPath.hasPrefix("file://") {
            guard let file = URL(string: typedPath), file.isFileURL,
                  ["", "localhost"].contains(file.host ?? ""),
                  file.query == nil, file.fragment == nil else { return nil }
            return file
        }
        guard typedPath.hasPrefix("/") || typedPath.hasPrefix("~/") else { return nil }
        return URL(fileURLWithPath: (typedPath as NSString).expandingTildeInPath, isDirectory: true)
    }

    var application: Bool { url.map(CustomItem.isApplication) ?? false }
    var showsAppIcon: Bool { style.useAppIcon && application }

    @discardableResult
    func accept(_ urls: [URL]) -> Bool {
        guard urls.count == 1, let target = urls.first, CustomItem.destination(target) != nil else {
            error = L10n.text("rows.settings.customInvalid")
            return false
        }
        selection = target
        error = ""
        return true
    }

    func browse() {
        let picker = NSOpenPanel()
        picker.title = L10n.text("rows.settings.customPicker")
        picker.treatsFilePackagesAsDirectories = false
        picker.allowedContentTypes = [.applicationBundle, .folder]
        picker.canChooseDirectories = true
        picker.canChooseFiles = true
        picker.allowsMultipleSelection = false
        picker.canCreateDirectories = false
        picker.directoryURL = url?.deletingLastPathComponent()
            ?? URL(fileURLWithPath: "/Applications", isDirectory: true)
        if picker.runModal() == .OK { accept(picker.urls) }
    }

    @discardableResult
    func save() -> Bool {
        guard let url else {
            error = L10n.text("rows.settings.customInvalid")
            return false
        }
        var savedStyle = style
        savedStyle.name = style.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let conflict = catalog.save(replacing: original, with: url, style: savedStyle) {
            error = conflict
            return false
        }
        finish()
        return true
    }
}
