import AppKit

/// Native rows use application and system artwork; no screen capture or on-disk image cache.
@MainActor
final class MenuBarIconCache {
    struct Preview { let image: CGImage }
    private var remembered: [String: MenuBarItem] = [:]
    private var images: [String: CGImage] = [:]

    func rememberApplications(in items: [MenuBarItem]) {
        for item in items { remembered[item.selectionKey] = item }
    }

    func preview(for item: MenuBarItem) -> Preview? {
        let system = MenuBarSystemIcons.icon(for: item)
        let key = system?.key ?? item.bundleID
        if let image = images[key] { return Preview(image: image) }
        guard let artwork = system?.image ?? AppIconProvider.shared.icon(pid: nil, bundleID: item.bundleID)
            ?? NSImage(systemSymbolName: "app", accessibilityDescription: item.title),
              let image = Self.previewImage(artwork) else { return nil }
        images[key] = image
        return Preview(image: image)
    }

    /// Native Menu labels also use the image's intrinsic size, so all previews share a 24-point @2x canvas.
    static func previewImage(_ artwork: NSImage) -> CGImage? {
        let size = artwork.size
        guard size.width > 0, size.height > 0,
              let context = CGContext(data: nil, width: 48, height: 48, bitsPerComponent: 8,
                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let scale = min(48 / size.width, 48 / size.height)
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        context.interpolationQuality = .high
        artwork.draw(in: CGRect(x: (48 - target.width) / 2, y: (48 - target.height) / 2,
                                width: target.width, height: target.height),
                     from: .zero, operation: .sourceOver, fraction: 1)
        return context.makeImage()
    }

    func offlineItem(for key: String, annotatesAvailability: Bool = false) -> MenuBarItem? {
        if let item = remembered[key] { return item }
        let bundle = String(key.split(separator: ":", maxSplits: 1).first ?? "")
        guard !bundle.isEmpty else { return nil }
        return MenuBarItem(id: "offline:" + key, title: Self.applicationName(bundle) ?? bundle,
                           bundleID: bundle, frame: .zero, selectionKey: key, isVisible: false, canMove: false)
    }

    static func applicationName(_ bundleID: String) -> String? {
        if let name = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.localizedName {
            return name
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

@MainActor
final class AppIconProvider {
    static let shared = AppIconProvider()
    private var icons: [String: NSImage] = [:]
    func icon(pid: Int32?, bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let icon = icons[bundleID] { return icon }
        let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
        let icon = app?.icon ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
        icons[bundleID] = icon
        return icon
    }
}
