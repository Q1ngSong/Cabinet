import Foundation

/// The tray's backdrop follows the theme, light or dark. Each theme can keep its own frost level, but the
/// frost slider is not offered for now and the tray is always solid.
enum MenuBarTrayStyle: String, CaseIterable {
    case glass, darkGlass
    var dark: Bool { self == .darkGlass }
    static func current(dark: Bool) -> Self { dark ? .darkGlass : .glass }

    var frostKey: String { "Cabinet.Tray.Frost.\(rawValue)" }
    /// 1 is a solid surface. The defaults keep the earlier light glass and solid dark tray.
    var defaultFrost: Double { dark ? 1 : 0.8 }
    /// Off: Settings hides the frost slider and the tray paints fully opaque (owner, 2026-12-19). Stored
    /// values are kept, so turning this back on restores each theme's frost.
    static let offersFrost = false
    /// The frost the tray paints with.
    var frost: Double { Self.offersFrost ? storedFrost : 1 }
    /// The frost kept for this theme, within 0...1.
    var storedFrost: Double {
        let stored = UserDefaults.standard.object(forKey: frostKey) as? Double ?? defaultFrost
        return min(1, max(0, stored))
    }
}
