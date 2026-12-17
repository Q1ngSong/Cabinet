import AppKit

/// What releasing a dragged icon would do. A release that changes nothing sends the icon back.
enum MenuBarTrayDrop: Equatable {
    /// Where the drag began: a ⌘-press in the menu bar, or an icon in a tray row.
    enum Source: Equatable { case menuBar, row(Int) }
    /// What is under the pointer.
    enum Target: Equatable { case none, row(Int), menuBar }

    case outside
    case refused(Target, reason: String)
    /// Nothing would change: the destination already holds the icon and nothing leaves a row.
    case duplicate(Target)
    /// `moved` means the icon also leaves the row it came from.
    case apply(Target, rows: MenuBarRows, moved: Bool)
    /// The destination already holds the icon, so the two become one and `origin` loses its copy.
    case merge(Target, rows: MenuBarRows, origin: Int)

    var target: Target {
        switch self {
        case .outside: .none
        case .refused(let target, _), .duplicate(let target), .apply(let target, _, _), .merge(let target, _, _): target
        }
    }
    var row: Int? { if case .row(let row) = target { row } else { nil } }
    var rows: MenuBarRows? {
        switch self {
        case .apply(_, let rows, _), .merge(_, let rows, _): rows
        default: nil
        }
    }
    var accepted: Bool { rows != nil }

    /// The menu bar shows the row on display, so an icon dropped there joins that row.
    /// Either way the icon leaves the row it came from, unless ⌥ keeps a copy there;
    /// a destination that already holds it merges the two.
    static func plan(key: String, canMove: Bool, from source: Source, to target: Target, current: Int?,
                     copy: Bool, rows: MenuBarRows, editing: Bool) -> MenuBarTrayDrop {
        let destination: Int
        switch target {
        case .none: return .outside
        case .row(let row):
            guard rows.rows.indices.contains(row) else { return .outside }
            destination = row
        case .menuBar:
            // A menu bar icon released over the bar was never anywhere else.
            guard case .row = source else { return .outside }
            guard let current else { return .refused(target, reason: "tray.drag.showingAll") }
            destination = current
        }
        guard canMove, MenuBarRows.accepts(key) else { return .refused(target, reason: "tray.drag.readOnly") }
        guard !editing else { return .refused(target, reason: "tray.drag.pendingEdits") }
        let origin: Int? = switch source {
        case .menuBar: current
        case .row(let row): row
        }
        let present = rows.contains(key, in: destination)
        var next = rows
        if !present { next.insert(key, in: destination) }
        var leaves: Int?
        if !copy, let origin, origin != destination, next.contains(key, in: origin) {
            next.remove(key, from: origin); leaves = origin
        }
        if present {
            guard let leaves else { return .duplicate(target) }
            return .merge(target, rows: next, origin: leaves)
        }
        return .apply(target, rows: next, moved: leaves != nil)
    }

    /// The line at the top of the tray while dragging: the ⌥ reminder, unless two copies will merge
    /// or the drop is refused. The row and menu bar marks show the rest, so the tray keeps its size.
    var note: String {
        switch self {
        case .refused(_, let reason): L10n.text(reason)
        case .merge: L10n.text("tray.drag.merge")
        default: L10n.text("tray.drag.copyHint")
        }
    }

    /// Removing an icon from one row. An icon left in no row stays in the menu bar, as everywhere in Cabinet.
    struct Removal: Equatable { let rows: MenuBarRows; let alwaysVisible: Bool }
    static func removal(key: String, from row: Int, rows: MenuBarRows) -> Removal? {
        guard rows.contains(key, in: row) else { return nil }
        var next = rows
        next.remove(key, from: row)
        return Removal(rows: next, alwaysVisible: !next.selectedKeys.contains(key))
    }

    /// The smallest item under a Quartz point among those the current row leaves on the bar.
    /// Hidden items keep their last frames, which can overlap the icons now in their place.
    /// Cabinet's own icon carries nothing: it controls the rows and never joins one.
    static func item(at point: CGPoint, in items: [MenuBarItem], onBar: (MenuBarItem) -> Bool) -> MenuBarItem? {
        items.filter { $0.frame.width > 0 && $0.frame.contains(point)
                       && $0.bundleID != MenuBarItem.managerBundleID && onBar($0) }
            .min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }
}

/// Quartz (top-left origin) and AppKit screen coordinates share the main screen's top edge.
@MainActor enum ScreenSpace {
    static var top: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }
    static func appKit(_ point: CGPoint) -> NSPoint { NSPoint(x: point.x, y: top - point.y) }
    static func quartz(_ point: NSPoint) -> CGPoint { CGPoint(x: point.x, y: top - point.y) }
    static func appKit(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
    }
}

/// The icon that follows the pointer. The real menu bar item never moves during the drag.
@MainActor final class MenuBarDragGhost {
    private static let size: CGFloat = 30
    private let panel: NSPanel
    private let backing = NSView()
    private let image = NSImageView()
    /// An animation that ends after a newer drag began must leave the newer icon alone.
    private var generation = 0

    init() {
        panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: Self.size, height: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.ignoresMouseEvents = true; panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false; panel.animationBehavior = .none
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        image.imageScaling = .scaleProportionallyUpOrDown
        image.autoresizingMask = [.width, .height]
        backing.frame = CGRect(x: 0, y: 0, width: Self.size, height: Self.size)
        backing.autoresizingMask = [.width, .height]
        image.frame = backing.bounds.insetBy(dx: 4, dy: 4)
        backing.wantsLayer = true
        backing.layer?.cornerRadius = 8; backing.layer?.cornerCurve = .continuous
        backing.addSubview(image)
        panel.contentView = backing
    }

    /// Template artwork takes the label color, as in the tray, so dark glyphs stay visible in Dark Mode.
    func show(_ artwork: CGImage?, appearance: NSAppearance?, at point: CGPoint) {
        generation += 1
        panel.appearance = appearance
        var pixels = artwork
        panel.effectiveAppearance.performAsCurrentDrawingAppearance {
            backing.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.9).cgColor
            if let artwork { pixels = MenuBarTrayView.templateImage(artwork, color: .labelColor) ?? artwork }
        }
        image.image = pixels.map { NSImage(cgImage: $0, size: NSSize(width: Self.size, height: Self.size)) }
            ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)
        panel.setContentSize(NSSize(width: Self.size, height: Self.size))
        move(to: point, accepted: true)
        panel.orderFrontRegardless()
    }

    /// Quartz point; the icon sits just above and left of the pointer so the row under it stays visible.
    func move(to point: CGPoint, accepted: Bool) {
        let screen = ScreenSpace.appKit(point)
        panel.setFrameOrigin(NSPoint(x: screen.x - Self.size * 0.75, y: screen.y + 4))
        panel.alphaValue = accepted ? 1 : 0.55
    }

    /// Flies back to `home`, an AppKit screen rectangle, then fades out there.
    func returnHome(to home: CGRect, completion: @escaping @MainActor () -> Void = {}) {
        guard panel.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            hide(); completion(); return
        }
        let side = min(Self.size, max(16, min(home.width, home.height)))
        let target = CGRect(x: home.midX - side / 2, y: home.midY - side / 2, width: side, height: side)
        let distance = hypot(panel.frame.midX - target.midX, panel.frame.midY - target.midY)
        animate(to: target, duration: min(0.32, 0.16 + Double(distance) / 5000), alpha: 1, completion: completion)
    }

    /// Shrinks away where it was released, for a drop that was accepted.
    func land(completion: @escaping @MainActor () -> Void = {}) {
        guard panel.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            hide(); completion(); return
        }
        animate(to: panel.frame.insetBy(dx: Self.size * 0.2, dy: Self.size * 0.2), duration: 0.12, alpha: 0,
                completion: completion)
    }

    private func animate(to frame: CGRect, duration: TimeInterval, alpha: CGFloat,
                         completion: @escaping @MainActor () -> Void) {
        generation += 1
        let request = generation
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = alpha
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.fadeOut(request, duration: alpha == 0 ? 0 : 0.1, completion: completion) }
        }
    }

    private func fadeOut(_ request: Int, duration: TimeInterval, completion: @escaping @MainActor () -> Void) {
        guard generation == request else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == request else { return }
                self.panel.orderOut(nil)
                completion()
            }
        }
    }

    func hide() { generation += 1; panel.orderOut(nil) }
}

/// Tints the whole menu bar under the pointer while a tray icon is over it. macOS decides where in the
/// bar a returning icon goes, so the tint promises the bar, not a position in it.
@MainActor final class MenuBarDropHighlight {
    private let panel: NSPanel
    private let tint = NSView()

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.ignoresMouseEvents = true; panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false; panel.animationBehavior = .none
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        tint.wantsLayer = true
        panel.contentView = tint
    }

    /// `bar` is a Quartz rectangle, as the capture reports menu bars.
    func show(over bar: CGRect, accepted: Bool) {
        let color = accepted ? NSColor.controlAccentColor : NSColor.secondaryLabelColor
        // A plain rectangle exactly over the bar, no inset, border or corners. A built-in display's own
        // rounded corners hide what lies beyond them, so the tint takes each screen's shape by itself.
        tint.layer?.backgroundColor = color.withAlphaComponent(accepted ? 0.28 : 0.14).cgColor
        tint.layer?.borderWidth = 0
        let frame = ScreenSpace.appKit(bar)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() { panel.orderOut(nil) }
}
