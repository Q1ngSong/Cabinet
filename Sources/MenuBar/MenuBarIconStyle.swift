import AppKit

/// The same vector artwork drives the menu bar, settings grid and design gallery.
enum MenuBarIconStyle: String, CaseIterable, Identifiable {
    case drawers, cabinet, shelves, trays, tabs, stack, steps, slots, sliding, next, cycle, fold, accordion, index, rail, exchange, shutter, space, archive, rows
    var id: String { rawValue }
    static let preferenceKey = "Cabinet.MenuBar.IconStyle"
    static var current: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: preferenceKey) ?? "") ?? .drawers
    }
    var title: String { L10n.text("icons.\(rawValue)") }
    var resourceURL: URL? { Bundle.module.url(forResource: rawValue, withExtension: "svg", subdirectory: "MenuBarIcons") }
    @MainActor private static var artwork: [Self: NSImage] = [:]
    @MainActor var image: NSImage {
        if let cached = Self.artwork[self] { return cached }
        let image = resourceURL.flatMap(NSImage.init(contentsOf:))
            ?? NSImage(systemSymbolName: "rectangle.stack", accessibilityDescription: title)!
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        Self.artwork[self] = image
        return image
    }
}
