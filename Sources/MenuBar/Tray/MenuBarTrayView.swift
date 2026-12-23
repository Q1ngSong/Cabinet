import AppKit

struct TrayIcon {
    let item: MenuBarItem
    let name: String
    let image: CGImage?
}

/// Horizontal icon strip; the enclosing row owns selection and styling.
@MainActor
final class MenuBarTrayView: NSView {
    private static let inset: CGFloat = 8
    private static let side: CGFloat = 32
    private static let gap: CGFloat = 4
    private let scroll = TrayIconScrollView()
    private let grid = TraySurfaceGrid()
    private var surfaces: [TraySurfaceView] = []
    var ink: NSColor = .labelColor { didSet { if ink != oldValue { surfaces.forEach { $0.ink = ink } } } }
    var onSelect: (() -> Void)?
    var onHoverName: ((String?) -> Void)?
    /// A drag of one icon: the item, its slot on screen (AppKit), and the gesture in Quartz points.
    var onDrag: ((MenuBarItem, CGRect, MenuBarDragGate.Signal) -> Void)?
    /// A press held still on an icon, which puts the tray into editing.
    var onLongPress: (() -> Void)?
    /// The ⊖ on an icon while editing.
    var onRemove: ((MenuBarItem) -> Void)?
    var editing = false { didSet { if editing != oldValue { surfaces.forEach { $0.editing = editing } } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false; scroll.hasHorizontalScroller = false
        scroll.horizontalScrollElasticity = .automatic; scroll.verticalScrollElasticity = .none
        scroll.documentView = grid; addSubview(scroll)
        setAccessibilityRole(.group); setAccessibilityLabel(L10n.text("tray.title"))
    }
    required init?(coder: NSCoder) { nil }

    /// Square slots preserve consistent spacing around app artwork.
    static func layout<Icon>(for icons: [Icon]) -> (frames: [CGRect], height: CGFloat) {
        let frames = icons.indices.map { index in
            CGRect(x: CGFloat(index) * (side + gap), y: 0, width: side, height: side)
        }
        return (frames, icons.isEmpty ? 0 : side)
    }

    /// Recolor only uniform black/white artwork; application colors stay intact.
    static func templateImage(_ image: CGImage, color: NSColor) -> CGImage? {
        guard let context = CGContext(data: nil, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data?.assumingMemoryBound(to: UInt8.self),
              let ink = color.usingColorSpace(.deviceRGB) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        var white = true, black = true, visible = false
        for y in 0..<image.height {
            for x in 0..<image.width {
                let i = y * context.bytesPerRow + x * 4, alpha = data[i + 3]
                guard alpha > 0 else { continue }
                visible = true
                white = white && data[i] == alpha && data[i + 1] == alpha && data[i + 2] == alpha
                black = black && data[i] == 0 && data[i + 1] == 0 && data[i + 2] == 0
                if !white && !black { return nil }
            }
        }
        guard visible else { return nil }
        for y in 0..<image.height {
            for x in 0..<image.width {
                let i = y * context.bytesPerRow + x * 4, alpha = CGFloat(data[i + 3])
                data[i] = UInt8((ink.redComponent * alpha).rounded())
                data[i + 1] = UInt8((ink.greenComponent * alpha).rounded())
                data[i + 2] = UInt8((ink.blueComponent * alpha).rounded())
            }
        }
        return context.makeImage()
    }

    func show(_ icons: [TrayIcon]) {
        if !surfaces.elementsEqual(icons, by: { $0.item.id == $1.item.id }) {
            var previous = Dictionary(uniqueKeysWithValues: surfaces.map { ($0.item.id, $0) })
            surfaces = icons.map { icon in
                if let existing = previous.removeValue(forKey: icon.item.id) { return existing }
                let surface = TraySurfaceView(item: icon.item)
                surface.onHoverName = { [weak self] name in
                    guard let self else { return }
                    // An exit can arrive after the next icon's enter event.
                    if name == nil && surfaces.contains(where: { $0.hovered }) { return }
                    onHoverName?(name)
                }
                surface.onClick = { [weak self] in self?.onSelect?() }
                surface.onDrag = { [weak self] in self?.onDrag?($0, $1, $2) }
                surface.onLongPress = { [weak self] in self?.onLongPress?() }
                surface.onRemove = { [weak self] in self?.onRemove?($0) }
                surface.editing = editing
                return surface
            }
            // Preserve tracking on reused icons when other slots change.
            grid.subviews = surfaces
            if previous.values.contains(where: { $0.hovered }) && !surfaces.contains(where: { $0.hovered }) {
                onHoverName?(nil)
            }
            needsLayout = true
        }
        for (surface, icon) in zip(surfaces, icons) { surface.show(icon, ink: ink) }
    }
    /// The icon being dragged out of this strip fades until the drag settles.
    func fade(_ id: String?) { surfaces.forEach { $0.alphaValue = $0.item.id == id ? 0.3 : 1 } }
    override func layout() {
        super.layout()
        let verticalInset = min(Self.inset, max(0, (bounds.height - Self.side) / 2))
        scroll.frame = CGRect(x: Self.inset, y: verticalInset, width: max(0, bounds.width - 2 * Self.inset),
                              height: bounds.height - 2 * verticalInset)
        let layout = Self.layout(for: surfaces)
        grid.frame = CGRect(x: 0, y: 0, width: max(scroll.contentSize.width, layout.frames.last?.maxX ?? 0),
                            height: max(scroll.contentSize.height, layout.height))
        let verticalOffset = (grid.bounds.height - layout.height) / 2
        for (surface, slot) in zip(surfaces, layout.frames) {
            surface.frame = slot.offsetBy(dx: 0, dy: verticalOffset)
        }
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsLayout = true }

}

private final class TrayIconScrollView: NSScrollView {
    private let fade = CAGradientLayer()
    private var fadedEdges = (false, false)

    override func reflectScrolledClipView(_ clip: NSClipView) {
        super.reflectScrolledClipView(clip)
        guard let layer, let documentView else { return }
        let metrics = IconStripMetrics(offset: clip.bounds.minX, width: clip.bounds.width,
                                       limit: documentView.frame.width - clip.bounds.width)
        let edges = (metrics.canScrollLeft, metrics.canScrollRight)
        guard edges != fadedEdges || fade.frame != bounds else { return }
        fadedEdges = edges
        guard metrics.canScrollLeft || metrics.canScrollRight else { layer.mask = nil; return }
        let solid = NSColor.black.cgColor, clear = NSColor.clear.cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
        fade.colors = [metrics.canScrollLeft ? clear : solid, solid, solid, metrics.canScrollRight ? clear : solid]
        fade.locations = [0, NSNumber(value: metrics.fadeInset), NSNumber(value: 1 - metrics.fadeInset), 1]
        layer.mask = fade
        CATransaction.commit()
    }
}

@MainActor private final class TraySurfaceGrid: NSView { override var isFlipped: Bool { true } }

@MainActor private final class TraySurfaceView: NSView {
    private(set) var item: MenuBarItem
    private var pixels: CGImage?
    var ink: NSColor = .labelColor { didSet { if ink != oldValue { updateArtwork() } } }
    private var artwork: NSImage?
    private var artworkInset: CGFloat = 0
    var onClick: (() -> Void)?
    var onHoverName: ((String?) -> Void)?
    private var displayName = ""
    var onDrag: ((MenuBarItem, CGRect, MenuBarDragGate.Signal) -> Void)?
    var onLongPress: (() -> Void)?
    var onRemove: ((MenuBarItem) -> Void)?
    /// Editing jiggles the icon and shows a ⊖ in its top right corner.
    var editing = false { didSet { if editing != oldValue { updateJiggle(); needsDisplay = true } } }
    /// Where the press began, in window coordinates; a drag starts once the pointer leaves its slop.
    private var press: NSPoint?
    private var dragging = false
    private var hold: Task<Void, Never>?
    private var heldLong = false
    private var pressedBadge = false
    private static let jiggle = "jiggle"
    private var tracking: NSTrackingArea?
    private(set) var hovered = false {
        didSet {
            guard oldValue != hovered else { return }
            toolTip = hovered ? nil : displayName
            onHoverName?(hovered ? displayName : nil)
            needsDisplay = true
        }
    }
    init(item: MenuBarItem) {
        self.item = item; super.init(frame: .zero)
        wantsLayer = true
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { nil }
    func show(_ icon: TrayIcon, ink: NSColor) {
        let sourceChanged = pixels !== icon.image || item.bundleID != icon.item.bundleID
            || item.systemIdentifier != icon.item.systemIdentifier || item.isCustom != icon.item.isCustom
        if item.canMove != icon.item.canMove { needsDisplay = true }
        item = icon.item
        pixels = icon.image
        if self.ink != ink { self.ink = ink } else if sourceChanged { updateArtwork() }
        if displayName != icon.name {
            displayName = icon.name
            if hovered { onHoverName?(displayName) } else { toolTip = displayName }
        }
        let help = L10n.text(item.isCustom ? "rows.settings.customHint"
            : !item.canMove ? "rows.settings.nativeReadOnly"
            : item.systemIdentifier != nil ? "rows.settings.nativeSystemItem" : "rows.settings.nativeLinked")
        setAccessibilityLabel(item.title); setAccessibilityHelp(help)
    }
    private func updateArtwork() {
        needsDisplay = true
        guard let pixels else { artwork = nil; return }
        // The 32-point tray can use a higher-resolution representation than the 24-point menu preview.
        if !item.isCustom, !MenuBarSystemIcons.isSystemItem(item),
           let icon = AppIconProvider.shared.icon(bundleID: item.bundleID) {
            artwork = icon
            artworkInset = 0
        } else {
            // Full-bleed glyphs need the same 3-point margin already present in macOS app artwork.
            let bitmap = NSBitmapImageRep(cgImage: pixels)
            let reachesEdge = (0..<pixels.height).contains {
                (bitmap.colorAt(x: pixels.width / 16, y: $0)?.alphaComponent ?? 0) > 0.5
            }
            artworkInset = reachesEdge ? 3 : 0
            effectiveAppearance.performAsCurrentDrawingAppearance {
                let tinted = MenuBarTrayView.templateImage(pixels, color: ink) ?? pixels
                artwork = NSImage(cgImage: tinted, size: NSSize(width: tinted.width, height: tinted.height))
            }
        }
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); updateArtwork() }
    override func draw(_ dirtyRect: NSRect) {
        if hovered || window?.firstResponder === self {
            ink.withAlphaComponent(0.07).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        }
        guard let artwork else { return }
        artwork.draw(in: bounds.insetBy(dx: artworkInset, dy: artworkInset), from: .zero,
                     operation: .sourceOver, fraction: item.canMove ? 1 : 0.55)
        guard editing else { return }
        let badge = badgeRect.insetBy(dx: 0.5, dy: 0.5)
        NSColor.systemRed.setFill()
        NSBezierPath(ovalIn: badge).fill()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: CGRect(x: badge.minX + 3.5, y: badge.midY - 0.9, width: badge.width - 7, height: 1.8),
                     xRadius: 0.9, yRadius: 0.9).fill()
    }
    /// Top right, inside the slot so the strip's clipping never cuts it.
    private var badgeRect: CGRect { CGRect(x: bounds.maxX - 14, y: bounds.maxY - 14, width: 14, height: 14) }
    override func layout() { super.layout(); if editing { updateJiggle() } }
    /// Rocks about the centre; AppKit layers turn about their corner, so the transform carries the centre itself.
    private func updateJiggle() {
        layer?.removeAnimation(forKey: Self.jiggle)
        guard editing, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let layer else { return }
        let centre = CGPoint(x: bounds.midX, y: bounds.midY)
        func turned(_ degrees: CGFloat) -> NSValue {
            var transform = CATransform3DMakeTranslation(centre.x, centre.y, 0)
            transform = CATransform3DRotate(transform, degrees * .pi / 180, 0, 0, 1)
            return NSValue(caTransform3D: CATransform3DTranslate(transform, -centre.x, -centre.y, 0))
        }
        let animation = CAKeyframeAnimation(keyPath: "transform")
        animation.values = [turned(-2.5), turned(2.5), turned(-2.5)]
        animation.duration = 0.26
        animation.repeatCount = .infinity
        // Out of step with its neighbours, as a group of separate icons would be.
        animation.timeOffset = Double.random(in: 0..<animation.duration)
        layer.add(animation, forKey: Self.jiggle)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        press = event.locationInWindow; dragging = false; heldLong = false
        pressedBadge = editing && badgeRect.contains(convert(event.locationInWindow, from: nil))
        hold?.cancel()
        guard !pressedBadge else { return }
        hold = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self, press != nil, !dragging else { return }
            heldLong = true
            onLongPress?()
        }
    }
    override func mouseDragged(with event: NSEvent) {
        guard !pressedBadge, let press, let slot = screenSlot, let point = screenPoint(event) else { return }
        let copy = event.modifierFlags.contains(.option)
        if !dragging {
            guard hypot(event.locationInWindow.x - press.x, event.locationInWindow.y - press.y) >= 4 else { return }
            dragging = true
            hold?.cancel()
            onDrag?(item, slot, .began(point))
        }
        onDrag?(item, slot, .moved(point, copy: copy))
    }
    override func mouseUp(with event: NSEvent) {
        let dragged = dragging, badge = pressedBadge, long = heldLong
        press = nil; dragging = false; pressedBadge = false; heldLong = false
        hold?.cancel()
        let location = convert(event.locationInWindow, from: nil)
        if badge {
            if badgeRect.contains(location) { onRemove?(item) }
        } else if long && !dragged {
            // The hold itself was the gesture.
        } else if dragged, let slot = screenSlot, let point = screenPoint(event) {
            onDrag?(item, slot, .ended(point, copy: event.modifierFlags.contains(.option)))
        } else if dragged {
            onDrag?(item, .zero, .cancelled)
        } else if bounds.contains(location) {
            onClick?()
        }
    }
    private var screenSlot: CGRect? { window?.convertToScreen(convert(bounds, to: nil)) }
    private func screenPoint(_ event: NSEvent) -> CGPoint? {
        window.map { ScreenSpace.quartz($0.convertPoint(toScreen: event.locationInWindow)) }
    }
    override func rightMouseDown(with event: NSEvent) {}
    override func rightMouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }
    override func accessibilityPerformPress() -> Bool { onClick?(); return true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self)
        addTrackingArea(area); tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
}
