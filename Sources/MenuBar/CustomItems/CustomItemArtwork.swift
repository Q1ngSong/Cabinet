import SwiftUI

/// Settings, the tray, the drag preview and the status button use the same artwork.
@MainActor final class CustomItemArtwork {
    private var cache: [String: (entry: CustomItem, image: CGImage)] = [:]

    func image(for entry: CustomItem) -> CGImage? {
        if let cached = cache[entry.key], cached.entry == entry { return cached.image }
        let image: CGImage?
        if entry.style.useAppIcon && CustomItem.isApplication(entry.url) {
            image = MenuBarIconCache.previewImage(NSWorkspace.shared.icon(forFile: entry.url.path))
        } else {
            let renderer = ImageRenderer(content: CustomItemMark(style: entry.style, size: 24))
            renderer.scale = 2
            image = renderer.cgImage
        }
        if let image { cache[entry.key] = (entry, image) }
        return image
    }

    func retain(_ entries: [CustomItem]) {
        let keys = Set(entries.map(\.key))
        cache = cache.filter { keys.contains($0.key) }
    }
}
